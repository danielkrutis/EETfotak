import 'package:eet_fotak/models/eet_settings.dart';
import 'package:eet_fotak/models/trzba.dart';
import 'package:eet_fotak/services/eet/eet_service.dart';
import 'package:eet_fotak/services/eet/eet_soap.dart';
import 'package:eet_fotak/services/eet/eet_transport.dart';
import 'package:eet_fotak/services/eet/trzba_repository.dart';
import 'package:eet_fotak/services/receipt_mailer.dart';
import 'package:eet_fotak/services/settings_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Plátce DPH se založenými údaji (EIČ z testovacího certifikátu FS).
const _nastaveni = EetSettings(
  nazevPoplatnika: 'AGROČERT, a.s.',
  ico: '00000019',
  adresaSidla: 'Praha',
  adresaProvozovny: 'Praha',
  eic: 'CZ00000019',
  idJednotky: '',
  idPokl: 'POKLADNA-1',
  platceDph: true,
  emailFirmy: 'firma@example.cz',
);

class _FakeSettings extends SettingsRepository {
  _FakeSettings(this.s);
  EetSettings s;
  @override
  Future<EetSettings> load() async => s;
}

/// Simuluje výpadek internetu a pak úspěšná odeslání.
class _FakeTransport implements EetTransport {
  bool online = false;
  final requests = <EetRequest>[];
  @override
  Future<EetOdpoved> odeslat(EetRequest r, EetSettings s) async {
    requests.add(r);
    if (!online) throw EetConnectionException('Bez spojení');
    return EetOdpoved(
        pok: 'b3a09b52-7c87-4014-a496-4c7a53cf9125-ff', test: true);
  }
}

void main() {
  sqfliteFfiInit();
  group('e-mail', mailTests);

  late TrzbaRepository repo;
  late _FakeTransport transport;
  late EetService eet;

  setUp(() async {
    repo = await TrzbaRepository.open(
        path: inMemoryDatabasePath, factory: databaseFactoryFfiNoIsolate);
    transport = _FakeTransport();
    eet = EetService(
      repo: repo,
      transport: transport,
      settings: _FakeSettings(_nastaveni.copyWith(
          idJednotky: '11', p12Path: '/tmp/x.p12', p12Heslo: 'Heslo123')),
      connectivity: const Stream.empty(),
    );
  });

  tearDown(() => repo.close());

  test('bez internetu jde tržba do fronty a pak se odešle se stejnými daty', () async {
    final t = await eet.evidujTrzbu(
        castkaHal: 45550, cas: DateTime(2026, 12, 19, 14, 32));
    expect(t.stav, TrzbaStav.fronta);
    expect(t.poradCis, '2026-000001');
    expect(await eet.pocetVeFronte(), 1);

    transport.online = true;
    expect(await eet.zpracujFrontu(), 1);
    final sent = (await eet.posledni()).single;
    expect(sent.stav, TrzbaStav.odeslano);
    expect(sent.pok, endsWith('-ff'));
    expect(await eet.pocetVeFronte(), 0);

    final [first, second] = transport.requests;
    expect(first.prvniZaslani, isTrue);
    expect(second.prvniZaslani, isFalse);
    expect(second.uuidZpravy, isNot(first.uuidZpravy));
    expect(second.data, first.data); // tatáž tržba
    expect(first.data['celk_trzba'], '455.50');
  });

  test('neúplné nastavení nic neuloží', () async {
    final e = EetService(
      repo: repo,
      transport: transport,
      settings: _FakeSettings(EetSettings.vychozi),
      connectivity: const Stream.empty(),
    );
    expect(() => e.evidujTrzbu(castkaHal: 100, cas: DateTime.now()),
        throwsA(isA<EetConfigException>()));
    expect(await repo.posledni(5), isEmpty);
  });
}

class _FakeMailer implements ReceiptMailer {
  bool online = true;
  final sent = <Trzba>[];
  @override
  Future<void> poslat(Trzba t, EetSettings s) async {
    if (!online) throw MailException('Bez spojení');
    sent.add(t);
  }
}

void mailTests() {
  late TrzbaRepository repo;
  late _FakeTransport transport;
  late _FakeMailer mailer;
  late EetService eet;

  setUp(() async {
    repo = await TrzbaRepository.open(
        path: inMemoryDatabasePath, factory: databaseFactoryFfiNoIsolate);
    transport = _FakeTransport()..online = true;
    mailer = _FakeMailer();
    eet = EetService(
      repo: repo,
      transport: transport,
      mailer: mailer,
      settings: _FakeSettings(_nastaveni.copyWith(
          idJednotky: '11', p12Path: '/tmp/x.p12', p12Heslo: 'Heslo123',
          smtpHeslo: 'tajne')),
      connectivity: const Stream.empty(),
    );
  });

  tearDown(() => repo.close());

  test('QR platba k faktuře: do EET a pak e-mail s fotkou', () async {
    final t = await eet.evidujTrzbu(
        castkaHal: 128000,
        cas: DateTime(2026, 12, 20, 10, 0),
        zpusobPlatby: ZpusobPlatby.qr,
        emailZakaznika: 'zakaznik@example.cz',
        foto: '/doklady/1.jpg',
        faktura: true);
    expect(t.stav, TrzbaStav.odeslano);
    expect(t.emailStav, EmailStav.odeslano);
    final m = mailer.sent.single;
    expect(m.foto, '/doklady/1.jpg');
    expect(m.faktura, isTrue);
    expect(ReceiptText(m, _nastaveni).typ, contains('faktuře'));
    final ulozena = (await eet.posledni()).single;
    expect(ulozena.zpusobPlatby, ZpusobPlatby.qr);
    expect(ulozena.emailZakaznika, 'zakaznik@example.cz');
  });

  test('e-mail bez spojení počká a odešle se s frontou', () async {
    mailer.online = false;
    final t = await eet.evidujTrzbu(
        castkaHal: 30000, cas: DateTime(2026, 12, 20, 10, 0),
        emailZakaznika: 'zakaznik@example.cz');
    expect(t.stav, TrzbaStav.odeslano);
    expect(t.emailStav, EmailStav.ceka);
    mailer.online = true;
    await eet.zpracujFrontu();
    expect((await eet.posledni()).single.emailStav, EmailStav.odeslano);
    expect(ReceiptText(mailer.sent.single, _nastaveni).typ,
        'Zjednodušený daňový doklad');
  });
}