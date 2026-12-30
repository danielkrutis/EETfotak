import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/trzba.dart';
import '../services/eet/eet_format.dart';
import '../services/eet/eet_service.dart';
import '../services/eet/eet_signer.dart';
import '../services/hlasky.dart';
import '../services/ocr_service.dart';
import '../services/qr_platba.dart';
import '../services/receipt_mailer.dart' show isValidEmail;
import '../services/receipt_parser.dart';
import '../services/settings_repository.dart';
import 'confirm_dialog.dart';
import 'firma_screen.dart';
import 'qr_payment_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.eet,
    required this.settings,
    required this.signer,
  });

  final EetService eet;
  final SettingsRepository settings;
  final EetSigner signer;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _ocr = OcrService();
  final _picker = ImagePicker();
  StreamSubscription<void>? _sub;
  List<Trzba> _posledni = const [];
  int _fronta = 0;
  Trzba? _nejstarsi;
  bool _test = false;
  String _firma = '';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _sub = widget.eet.changes.listen((_) => _reload());
    _reload();
    WidgetsBinding.instance.addPostFrameCallback((_) => _pruvodce());
  }

  @override
  void dispose() {
    _sub?.cancel();
    _ocr.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    final p = await widget.eet.posledni(5);
    final f = await widget.eet.pocetVeFronte();
    final n = await widget.eet.nejstarsiVeFronte();
    final nast = await widget.settings.load();
    final test = nast.testovaciRezim;
    if (!mounted) return;
    setState(() {
      _posledni = p;
      _fronta = f;
      _nejstarsi = n;
      _test = test;
      _firma = nast.nazevPoplatnika;
    });
  }

  /// První spuštění: údaje o podnikateli (s načtením z ARES).
  Future<void> _pruvodce() async {
    if ((await widget.settings.load()).zalozeno || !mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => FirmaScreen(settings: widget.settings, pruvodce: true)));
    _reload();
  }

  void _snack(String text, {bool error = false}) {
    final cs = Theme.of(context).colorScheme;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(text, style: const TextStyle(fontSize: 17)),
        backgroundColor: error ? cs.error : null,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 4),
      ));
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => SettingsScreen(
            settings: widget.settings, signer: widget.signer, eet: widget.eet)));
    _reload();
  }

  Future<bool> _ensureSettings() async {
    final problemy = (await widget.settings.load()).problemy();
    if (problemy.isEmpty) return true;
    if (!mounted) return false;
    final go = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        icon: const Icon(Icons.settings, size: 40),
        title: const Text('Doplňte nastavení'),
        content: Text('Před odesláním do EET chybí:\n\n• ${problemy.join('\n• ')}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Později')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Otevřít nastavení')),
        ],
      ),
    );
    if (go == true) await _openSettings();
    return false;
  }

  Future<void> _vyfotit() async {
    if (_busy || !await _ensureSettings()) return;
    setState(() => _busy = true);
    try {
      final photo = await _picker.pickImage(
          source: ImageSource.camera, maxWidth: 2400, imageQuality: 90);
      if (photo == null) return;
      ParsedReceipt parsed;
      var faktura = false;
      try {
        final lines = await _ocr.readLines(photo.path);
        faktura = lines.any((l) => stripDiacritics(l).toUpperCase().contains('FAKTURA'));
        parsed = parseReceipt(lines);
      } catch (_) {
        parsed = const ParsedReceipt();
      }
      if (!mounted) return;
      await _potvrdit(parsed, photo.path, faktura: faktura);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _rucne() async {
    if (_busy || !await _ensureSettings()) return;
    await _potvrdit(const ParsedReceipt(), null);
  }

  /// Fotku přesuneme z dočasné složky, aby šla přiložit k e-mailu i později.
  Future<String?> _ulozFoto(String? path) async {
    if (path == null) return null;
    try {
      final dir = Directory(p.join((await getApplicationSupportDirectory()).path, 'doklady'));
      await dir.create(recursive: true);
      final cil = p.join(dir.path, '${DateTime.now().millisecondsSinceEpoch}.jpg');
      await File(path).copy(cil);
      return cil;
    } catch (_) {
      return null;
    }
  }

  Future<void> _potvrdit(ParsedReceipt parsed, String? photoPath, {bool faktura = false}) async {
    final result = await showConfirmDialog(context,
        parsed: parsed, photoPath: photoPath, faktura: faktura);
    if (result == null || !mounted) return;
    HapticFeedback.mediumImpact();
    await _evidovat(
      castkaHal: result.castkaHal,
      cas: result.cas,
      email: result.email,
      foto: await _ulozFoto(photoPath),
      faktura: result.faktura,
    );
  }

  Future<void> _qrPlatba() async {
    if (_busy || !await _ensureSettings()) return;
    final s = await widget.settings.load();
    final iban = parseUcet(s.qrUcet);
    if (iban == null) {
      _snack('Nejdřív v Nastavení zadejte číslo účtu pro QR platby', error: true);
      return _openSettings();
    }
    if (!mounted) return;
    final r = await Navigator.of(context).push<QrPaymentResult>(MaterialPageRoute(
        builder: (_) => QrPaymentScreen(
            iban: iban, prijemce: s.nazevPoplatnika, mena: s.qrMena, zprava: s.qrZprava)));
    if (r == null || !mounted) return;
    await _evidovat(
        castkaHal: r.castkaHal, cas: r.cas, email: r.email, zpusob: ZpusobPlatby.qr);
  }

  /// Během odesílání ukáže hlášku (lze vypnout v nastavení). Dialog je vidět
  /// aspoň 1,5 s, aby se dal přečíst.
  Future<T> _sHlaskou<T>(Future<T> prace) async {
    if (!await hlaskyZapnute() || !mounted) return prace;
    final text = nahodnaHlaska();
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            const SizedBox(height: 8),
            const CircularProgressIndicator(),
            const SizedBox(height: 24),
            Text(text,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
          ]),
        ),
      ),
    );
    try {
      final r = await Future.wait(
          [prace, Future<void>.delayed(const Duration(milliseconds: 1500))]);
      return r.first as T;
    } finally {
      if (mounted) Navigator.of(context, rootNavigator: true).pop();
    }
  }

  Future<void> _evidovat({
    required int castkaHal,
    required DateTime cas,
    String? email,
    String? foto,
    bool faktura = false,
    ZpusobPlatby zpusob = ZpusobPlatby.hotove,
  }) async {
    try {
      final odeslani = widget.eet.evidujTrzbu(
          castkaHal: castkaHal,
          cas: cas,
          zpusobPlatby: zpusob,
          emailZakaznika: email,
          foto: foto,
          faktura: faktura);
      final t = await _sHlaskou(odeslani);
      if (t.emailStav == EmailStav.chyba && mounted) {
        _snack('Do EET OK, ale e-mail: ${t.emailChyba}', error: true);
        return;
      }
      switch (t.stav) {
        case TrzbaStav.odeslano:
          _snack('Odesláno ✓  ${formatCastkaCz(t.castkaHal)}  POK ${_kratkyPok(t.pok)}');
        case TrzbaStav.overeno:
          _snack('Ověřovací mód: zpráva je v pořádku (nezaevidováno)');
        case TrzbaStav.fronta:
          _snack('Uloženo do fronty – odešle se automaticky (${t.chybaText ?? 'bez spojení'})');
        case TrzbaStav.chyba:
          _snack('EET odmítlo tržbu: ${t.chybaText}', error: true);
      }
    } on EetConfigException catch (e) {
      _snack(e.toString(), error: true);
    }
  }

  Future<void> _poslatEmail(Trzba t) async {
    final email = await _zeptatEmail(context, t.emailZakaznika);
    if (email == null || !mounted) return;
    if (email.isNotEmpty && !isValidEmail(email)) {
      _snack('Neplatný e-mail', error: true);
      return;
    }
    final r = await widget.eet.poslatDoklad(t, email: email);
    _snack(switch (r.emailStav) {
      EmailStav.odeslano => 'Doklad odeslán e-mailem ✓',
      EmailStav.ceka => 'E-mail se odešle, až bude spojení',
      _ => 'E-mail neodešel: ${r.emailChyba ?? ''}',
    }, error: r.emailStav == EmailStav.chyba);
  }

  Future<void> _odeslatFrontu() async {
    final n = await widget.eet.zpracujFrontu();
    final zbyva = await widget.eet.pocetVeFronte();
    _snack(zbyva == 0
        ? 'Fronta odeslána ($n)'
        : 'Odesláno $n, ve frontě zbývá $zbyva – zkusím to znovu později');
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        leading: Padding(
          padding: const EdgeInsets.all(8),
          child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.asset('assets/ikona.png')),
        ),
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('EET Foťák'),
          if (_firma.isNotEmpty)
            Text(_firma,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium),
        ]),
        actions: [
          if (_fronta > 0)
            IconButton(
              tooltip: 'Odeslat frontu',
              iconSize: 30,
              onPressed: _odeslatFrontu,
              icon: Badge.count(
                  count: _fronta, child: const Icon(Icons.cloud_upload_outlined)),
            ),
          IconButton(
            tooltip: 'Nastavení',
            iconSize: 30,
            onPressed: _openSettings,
            icon: const Icon(Icons.settings_outlined),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: RefreshIndicator(
                onRefresh: _reload,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  children: [
                    if (_test)
                      Card.filled(
                        color: cs.tertiaryContainer,
                        child: ListTile(
                          leading: Icon(Icons.science_outlined, color: cs.onTertiaryContainer),
                          title: Text('TESTOVACÍ REŽIM',
                              style: TextStyle(
                                  color: cs.onTertiaryContainer, fontWeight: FontWeight.w700)),
                          subtitle: Text('Tržby jdou na Playground FS, nic se neeviduje.',
                              style: TextStyle(color: cs.onTertiaryContainer)),
                          onTap: _openSettings,
                        ),
                      ),
                    if (_nejstarsi != null &&
                        DateTime.now().difference(_nejstarsi!.casTrzby).inHours >= 24)
                      Card.filled(
                        color: cs.errorContainer,
                        child: ListTile(
                          leading: Icon(Icons.warning_amber, color: cs.onErrorContainer),
                          title: Text('Tržby čekají na odeslání přes 24 h',
                              style: TextStyle(color: cs.onErrorContainer)),
                          subtitle: Text('EET je vyžaduje do 48 h – připojte se k internetu.',
                              style: TextStyle(color: cs.onErrorContainer)),
                          onTap: _odeslatFrontu,
                        ),
                      ),
                    Text('Poslední tržby',
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    if (_posledni.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Column(children: [
                          ClipRRect(
                              borderRadius: BorderRadius.circular(36),
                              child: Image.asset('assets/ikona.png', height: 160)),
                          const SizedBox(height: 16),
                          Text('Zatím žádné tržby',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: cs.onSurfaceVariant, fontSize: 18)),
                        ]),
                      ),
                    for (final t in _posledni)
                      _TrzbaTile(trzba: t, onTap: () => _detail(t)),
                  ],
                ),
              ),
            ),
            // Ovládání dole – dosažitelné palcem jedné ruky.
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: 140,
                    child: FilledButton.icon(
                      onPressed: _busy ? null : _vyfotit,
                      icon: _busy
                          ? const SizedBox(
                              width: 36, height: 36,
                              child: CircularProgressIndicator(strokeWidth: 3))
                          : const Icon(Icons.photo_camera, size: 48),
                      label: const Text('Vyfotit doklad',
                          style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700)),
                      style: FilledButton.styleFrom(
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(32)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _busy ? null : _rucne,
                        icon: const Icon(Icons.keyboard_outlined),
                        label: const Text('Ručně'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.tonalIcon(
                        onPressed: _busy ? null : _qrPlatba,
                        icon: const Icon(Icons.qr_code_2, size: 28),
                        label: const Text('QR platba'),
                        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                      ),
                    ),
                  ]),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _detail(Trzba t) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => _TrzbaDetail(
        trzba: t,
        onEmail: t.stav == TrzbaStav.odeslano || t.stav == TrzbaStav.overeno
            ? () async {
                Navigator.pop(c);
                await _poslatEmail(t);
              }
            : null,
        onRetry: t.stav == TrzbaStav.chyba || t.stav == TrzbaStav.fronta
            ? () async {
                Navigator.pop(c);
                try {
                  final r = await widget.eet.odeslatZnovu(t);
                  _snack(r.stav == TrzbaStav.odeslano
                      ? 'Odesláno ✓ POK ${_kratkyPok(r.pok)}'
                      : 'Neodesláno: ${r.chybaText ?? r.stav.name}',
                      error: r.stav == TrzbaStav.chyba);
                } on EetConfigException catch (e) {
                  _snack(e.toString(), error: true);
                }
              }
            : null,
      ),
    );
  }
}

Future<String?> _zeptatEmail(BuildContext context, String? puvodni) {
  final ctrl = TextEditingController(text: puvodni ?? '');
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Poslat doklad e-mailem'),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        keyboardType: TextInputType.emailAddress,
        decoration: const InputDecoration(
            labelText: 'E-mail zákazníka', helperText: 'Prázdné = jen kopie do vaší schránky'),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Zrušit')),
        FilledButton(onPressed: () => Navigator.pop(c, ctrl.text.trim()), child: const Text('Odeslat')),
      ],
    ),
  );
}

String _kratkyPok(String? pok) =>
    pok == null ? '' : '${pok.substring(0, 8)}…${pok.substring(pok.length - 2)}';

({String text, IconData icon, Color bg, Color fg}) _stavInfo(
    Trzba t, ColorScheme cs) {
  switch (t.stav) {
    case TrzbaStav.odeslano:
      return (
        text: 'POK ${_kratkyPok(t.pok)}',
        icon: Icons.check_circle,
        bg: cs.primaryContainer,
        fg: cs.onPrimaryContainer
      );
    case TrzbaStav.overeno:
      return (
        text: 'Ověřeno (test)',
        icon: Icons.verified_outlined,
        bg: cs.secondaryContainer,
        fg: cs.onSecondaryContainer
      );
    case TrzbaStav.fronta:
      return (
        text: 'Ve frontě',
        icon: Icons.schedule,
        bg: cs.tertiaryContainer,
        fg: cs.onTertiaryContainer
      );
    case TrzbaStav.chyba:
      return (
        text: 'Chyba ${t.chybaKod ?? ''}',
        icon: Icons.error,
        bg: cs.errorContainer,
        fg: cs.onErrorContainer
      );
  }
}

class _TrzbaTile extends StatelessWidget {
  const _TrzbaTile({required this.trzba, required this.onTap});
  final Trzba trzba;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final s = _stavInfo(trzba, cs);
    final cas = DateFormat('d. M. HH:mm', 'cs_CZ').format(trzba.casTrzby);
    return Card.filled(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(formatCastkaCz(trzba.castkaHal),
                      style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
                  Text(cas, style: TextStyle(color: cs.onSurfaceVariant, fontSize: 16)),
                ],
              ),
              const Spacer(),
              Chip(
                avatar: Icon(s.icon, color: s.fg, size: 20),
                label: Text(s.text, style: TextStyle(color: s.fg, fontSize: 15)),
                backgroundColor: s.bg,
                side: BorderSide.none,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TrzbaDetail extends StatelessWidget {
  const _TrzbaDetail({required this.trzba, this.onRetry, this.onEmail});
  final Trzba trzba;
  final VoidCallback? onRetry;
  final VoidCallback? onEmail;

  @override
  Widget build(BuildContext context) {
    final t = trzba;
    final df = DateFormat('d. M. y HH:mm:ss', 'cs_CZ');
    Widget row(String k, String? v, {bool copy = false}) => ListTile(
          dense: false,
          title: Text(k),
          subtitle: SelectableText(v ?? '—', style: const TextStyle(fontSize: 16)),
          trailing: copy && v != null
              ? IconButton(
                  icon: const Icon(Icons.copy),
                  onPressed: () => Clipboard.setData(ClipboardData(text: v)))
              : null,
        );
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(formatCastkaCz(t.castkaHal),
                  style: Theme.of(context).textTheme.headlineLarge),
            ),
            row('Stav', switch (t.stav) {
              TrzbaStav.odeslano => t.test
                  ? 'Odesláno na Playground (POK není platný)'
                  : 'Odesláno – zaevidováno',
              TrzbaStav.overeno => 'Ověřovací mód – tržba nebyla zaevidována',
              TrzbaStav.fronta => 'Čeká ve frontě (pokusů: ${t.pokusy})',
              TrzbaStav.chyba => 'Odmítnuto',
            }),
            if (t.pok != null) row('POK', t.pok, copy: true),
            if (t.chybaText != null)
              row('Poslední hlášení', '${t.chybaKod != null ? '[${t.chybaKod}] ' : ''}${t.chybaText}'),
            if (t.varovani.isNotEmpty) row('Varování', t.varovani.join('\n')),
            row('Platba', '${t.zpusobPlatby == ZpusobPlatby.qr ? 'QR platba' : 'Hotově'}${t.faktura ? ' – k faktuře' : ''}'),
            if (t.emailStav != EmailStav.zadny)
              row('E-mailový doklad', switch (t.emailStav) {
                EmailStav.odeslano => 'Odeslán${t.emailZakaznika != null ? ' na ${t.emailZakaznika}' : ' (kopie do vaší schránky)'}',
                EmailStav.ceka => 'Čeká na odeslání',
                EmailStav.chyba => 'Neodeslán: ${t.emailChyba ?? ''}',
                EmailStav.zadny => null,
              }),
            row('Pořadové číslo', t.poradCis),
            row('Datum tržby', df.format(t.casTrzby)),
            row('Pokladna / provozovna', '${t.idPokl} / ${t.idJednotky}'),
            if (t.transactionId != null) row('X-Global-Transaction-Id', t.transactionId, copy: true),
            if (onEmail != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: OutlinedButton.icon(
                  onPressed: onEmail,
                  icon: const Icon(Icons.email_outlined),
                  label: const Text('Poslat doklad e-mailem'),
                ),
              ),
            if (onRetry != null)
              Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.send),
                  label: const Text('Odeslat znovu'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
