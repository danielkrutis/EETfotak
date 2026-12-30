import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:uuid/uuid.dart';

import '../../models/eet_settings.dart';
import '../../models/trzba.dart';
import '../receipt_mailer.dart';
import '../settings_repository.dart';
import 'eet_format.dart';
import 'eet_signer.dart';
import 'eet_soap.dart';
import 'eet_transport.dart';
import 'trzba_repository.dart';

class EetConfigException implements Exception {
  EetConfigException(this.problemy);
  final List<String> problemy;
  @override
  String toString() => 'Doplňte nastavení: ${problemy.join(', ')}';
}

/// Servisní vrstva EET 2.0.
///
/// * [evidujTrzbu] tržbu nejdřív uloží do lokální fronty (SQLite) a hned se ji
///   pokusí odeslat. Při výpadku internetu nebo dočasné chybě (kód -1) zůstane
///   ve frontě a odešle se automaticky, jakmile je spojení.
/// * Opakované zaslání má vždy nové `uuid_zpravy` a `prvni_zaslani="false"`,
///   ostatní položky zprávy zůstávají beze změny (jde o tutéž tržbu).
class EetService {
  EetService({
    required this.repo,
    required this.transport,
    required this.settings,
    this.mailer,
    this.retryInterval = const Duration(minutes: 1),
    Stream<List<ConnectivityResult>>? connectivity,
  }) : _connectivity = connectivity;

  final TrzbaRepository repo;
  final EetTransport transport;
  final SettingsRepository settings;
  final ReceiptMailer? mailer;
  final Duration retryInterval;
  final Stream<List<ConnectivityResult>>? _connectivity;

  final _changes = StreamController<void>.broadcast();
  StreamSubscription<List<ConnectivityResult>>? _connSub;
  Timer? _timer;
  Future<void> _tail = Future.value();

  /// Událost při každé změně tržeb (pro obnovení UI).
  Stream<void> get changes => _changes.stream;

  /// Spustí automatické odesílání fronty (časovač + změna připojení).
  void start() {
    _timer ??= Timer.periodic(retryInterval, (_) => zpracujFrontu());
    _connSub ??= (_connectivity ?? Connectivity().onConnectivityChanged)
        .listen((r) {
      if (r.any((c) => c != ConnectivityResult.none)) zpracujFrontu();
    });
    zpracujFrontu();
  }

  Future<void> dispose() async {
    _timer?.cancel();
    await _connSub?.cancel();
    await _changes.close();
  }

  /// Všechna odesílání běží za sebou, aby se tatáž tržba neposlala dvakrát.
  Future<T> _serial<T>(Future<T> Function() f) {
    final c = Completer<T>();
    _tail = _tail.then((_) async {
      try {
        c.complete(await f());
      } catch (e, st) {
        c.completeError(e, st);
      }
    });
    return c.future;
  }

  Future<EetSettings> _platneNastaveni() async {
    final s = await settings.load();
    final p = s.problemy();
    if (p.isNotEmpty) throw EetConfigException(p);
    return s;
  }

  /// Zaeviduje hotovostní tržbu. Vrací uloženou tržbu po prvním pokusu
  /// o odeslání (stav odeslano / fronta / chyba). Výjimku hází jen při
  /// neúplném nastavení – pak se nic neuloží.
  Future<Trzba> evidujTrzbu({
    required int castkaHal,
    required DateTime cas,
    ZpusobPlatby zpusobPlatby = ZpusobPlatby.hotove,
    String? emailZakaznika,
    String? foto,
    bool faktura = false,
  }) async {
    final s = await _platneNastaveni();
    final email = emailZakaznika?.trim();
    // Kopie podnikateli jen při vyplněném SMTP; e-mail zákazníkovi vždy (chybu pak ukážeme).
    final chceEmail =
        (email != null && email.isNotEmpty) || (s.emailKopie && s.emailNastaven);
    final t = await repo.insertNew(Trzba(
      poradCis: 'TMP',
      datTrzby: formatEetDateTime(cas),
      castkaHal: castkaHal,
      eic: s.eic,
      idJednotky: s.idJednotky,
      idPokl: s.idPokl,
      overeni: s.overovaciMod,
      vytvoreno: DateTime.now(),
      zpusobPlatby: zpusobPlatby,
      emailZakaznika: (email?.isEmpty ?? true) ? null : email,
      emailStav: chceEmail && mailer != null ? EmailStav.ceka : EmailStav.zadny,
      foto: foto,
      faktura: faktura,
    ));
    _notify();
    return _serial(() async => _poslatEmail(await _odeslat(t, s), s));
  }

  /// Pošle (znovu) e-mailový doklad, případně na nově zadanou adresu.
  Future<Trzba> poslatDoklad(Trzba t, {String? email}) => _serial(() async {
        final s = await settings.load();
        var akt = await repo.byId(t.id!) ?? t;
        akt = akt.copyWith(
          emailZakaznika: (email != null && email.trim().isNotEmpty) ? email.trim() : null,
          emailStav: EmailStav.ceka,
          clearEmailChyba: true,
        );
        await repo.update(akt);
        return _poslatEmail(akt, s);
      });

  /// Odeslání e-mailu po výsledku z EET; bez spojení zůstane ve stavu "ceka".
  Future<Trzba> _poslatEmail(Trzba t, EetSettings s) async {
    if (mailer == null ||
        t.emailStav != EmailStav.ceka ||
        (t.stav != TrzbaStav.odeslano && t.stav != TrzbaStav.overeno)) {
      return t;
    }
    Trzba r;
    try {
      await mailer!.poslat(t, s);
      r = t.copyWith(emailStav: EmailStav.odeslano, clearEmailChyba: true);
    } on MailException catch (e) {
      // Chybějící heslo = trvalá chyba; jinak (spojení) se zkusí znovu s frontou.
      final trvala = !s.emailNastaven;
      r = t.copyWith(
          emailStav: trvala ? EmailStav.chyba : EmailStav.ceka, emailChyba: e.message);
    }
    await repo.update(r);
    _notify();
    return r;
  }

  /// Nejstarší neodeslaná tržba – EET 2.0 vyžaduje odeslání do 48 hodin.
  Future<Trzba?> nejstarsiVeFronte() => repo.nejstarsiVeFronte();

  /// Ruční opakování (např. tržby ve stavu chyba po opravě nastavení).
  Future<Trzba> odeslatZnovu(Trzba t) async {
    final s = await _platneNastaveni();
    return _serial(() async {
      final aktualni = await repo.byId(t.id!) ?? t;
      if (aktualni.stav == TrzbaStav.odeslano) return aktualni;
      return _odeslat(aktualni, s);
    });
  }

  /// Odešle čekající tržby. Při ztrátě spojení skončí a zkusí to později.
  /// Vrací počet nově potvrzených tržeb.
  Future<int> zpracujFrontu() => _serial(() async {
        final s = await settings.load();
        if (s.problemy().isNotEmpty) return 0;
        var ok = 0;
        for (final t in await repo.fronta()) {
          final r = await _poslatEmail(await _odeslat(t, s), s);
          if (r.stav == TrzbaStav.odeslano || r.stav == TrzbaStav.overeno) ok++;
          if (r.stav == TrzbaStav.fronta) break; // stále bez spojení
        }
        for (final t in await repo.cekajiciEmaily()) {
          final r = await _poslatEmail(t, s);
          if (r.emailStav == EmailStav.ceka) break;
        }
        return ok;
      });

  Future<int> pocetVeFronte() => repo.pocetVeFronte();
  Future<List<Trzba>> posledni([int n = 5]) => repo.posledni(n);

  /// Ověření spojení a certifikátu (overeni="true"); nic se neeviduje ani neukládá.
  Future<EetOdpoved> overitSpojeni() async {
    final s = await _platneNastaveni();
    final now = DateTime.now();
    return transport.odeslat(
      EetRequest(
        uuidZpravy: const Uuid().v4(),
        datOdesl: formatEetDateTime(now),
        prvniZaslani: true,
        overeni: true,
        eicPopl: s.eic,
        idJednotky: s.idJednotky,
        idPokl: s.idPokl,
        poradCis: 'TEST-${now.millisecondsSinceEpoch % 100000000}',
        datTrzby: formatEetDateTime(now),
        celkTrzba: '1.00',
      ),
      s,
    );
  }

  Future<Trzba> _odeslat(Trzba t, EetSettings s) async {
    final request = EetRequest(
      uuidZpravy: const Uuid().v4(),
      datOdesl: formatEetDateTime(DateTime.now()),
      prvniZaslani: t.pokusy == 0,
      overeni: t.overeni,
      eicPopl: t.eic,
      idJednotky: t.idJednotky,
      idPokl: t.idPokl,
      poradCis: t.poradCis,
      datTrzby: t.datTrzby,
      celkTrzba: formatCastka(t.castkaHal),
    );

    Trzba vysledek;
    try {
      final o = await transport.odeslat(request, s);
      final varovani = o.varovani.map((v) => v.toString()).toList();
      if (o.potvrzeno) {
        vysledek = t.copyWith(
          stav: TrzbaStav.odeslano,
          pok: o.pok,
          varovani: varovani,
          pokusy: t.pokusy + 1,
          odeslano: DateTime.now(),
          test: o.test,
          transactionId: o.transactionId,
          clearChyba: true,
        );
      } else if (o.overenoOk) {
        vysledek = t.copyWith(
          stav: TrzbaStav.overeno,
          chybaKod: 0,
          chybaText: o.chybaText,
          varovani: varovani,
          pokusy: t.pokusy + 1,
          odeslano: DateTime.now(),
          test: o.test,
          transactionId: o.transactionId,
        );
      } else {
        vysledek = t.copyWith(
          stav: o.docasnaChyba ? TrzbaStav.fronta : TrzbaStav.chyba,
          chybaKod: o.chybaKod,
          chybaText: o.chybaText,
          pokusy: t.pokusy + 1,
          test: o.test,
          transactionId: o.transactionId,
        );
      }
    } on EetConnectionException catch (e) {
      vysledek = t.copyWith(
          stav: TrzbaStav.fronta, chybaText: e.message, pokusy: t.pokusy + 1);
    } on EetSignerException catch (e) {
      // Zpráva neodešla – prvni_zaslani zůstává true (pokusy se nezvyšují).
      vysledek = t.copyWith(stav: TrzbaStav.fronta, chybaText: e.message);
    }
    await repo.update(vysledek);
    _notify();
    return vysledek;
  }

  void _notify() {
    if (!_changes.isClosed) _changes.add(null);
  }
}
