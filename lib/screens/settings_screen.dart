import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../models/eet_settings.dart';
import '../services/eet/eet_format.dart';
import '../services/eet/eet_service.dart';
import '../services/eet/eet_signer.dart';
import '../services/hlasky.dart';
import '../services/qr_platba.dart';
import '../services/receipt_mailer.dart' show isValidEmail;
import '../services/settings_repository.dart';
import 'firma_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.settings,
    required this.signer,
    required this.eet,
  });

  final SettingsRepository settings;
  final EetSigner signer;
  final EetService eet;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _form = GlobalKey<FormState>();
  final _eic = TextEditingController();
  final _idJednotky = TextEditingController();
  final _idPokl = TextEditingController();
  final _heslo = TextEditingController();
  final _url = TextEditingController();
  final _ucet = TextEditingController();
  final _zprava = TextEditingController();
  final _emailPr = TextEditingController();
  final _smtpHeslo = TextEditingController();
  final _smtpServer = TextEditingController();
  final _smtpPort = TextEditingController();
  final _predmet = TextEditingController();
  final _dph = TextEditingController();
  EetSettings? _s;
  CertificateInfo? _cert;
  String? _certError;
  bool _showHeslo = false;
  bool _testing = false;
  bool _hlasky = true;
  Timer? _autosave;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _autosave?.cancel();
    for (final c in [_eic, _idJednotky, _idPokl, _heslo, _url, _ucet, _zprava,
        _emailPr, _smtpHeslo, _smtpServer, _smtpPort, _predmet, _dph]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final s = await widget.settings.load();
    _eic.text = s.eic;
    _idJednotky.text = s.idJednotky;
    _idPokl.text = s.idPokl;
    _heslo.text = s.p12Heslo;
    _url.text = s.url;
    _ucet.text = s.qrUcet;
    _zprava.text = s.qrZprava;
    _emailPr.text = s.emailFirmy;
    _smtpHeslo.text = s.smtpHeslo;
    _smtpServer.text = s.smtpServer;
    _smtpPort.text = '${s.smtpPort}';
    _predmet.text = s.predmetPlneni;
    _dph.text = '${s.sazbaDph}';
    _hlasky = await hlaskyZapnute();
    setState(() => _s = s);
    _readCert();
  }

  EetSettings _current() => _s!.copyWith(
        eic: _eic.text.trim().toUpperCase(),
        idJednotky: _idJednotky.text.trim(),
        idPokl: _idPokl.text.trim(),
        p12Heslo: _heslo.text,
        url: _url.text.trim(),
        qrUcet: _ucet.text.trim(),
        qrZprava: _zprava.text.trim(),
        emailFirmy: _emailPr.text.trim(),
        smtpHeslo: _smtpHeslo.text,
        smtpServer: _smtpServer.text.trim(),
        smtpPort: int.tryParse(_smtpPort.text.trim()) ?? 465,
        sazbaDph: int.tryParse(_dph.text.trim()) ?? 21,
      );

  Future<void> _readCert() async {
    final s = _current();
    if (s.p12Path == null || s.p12Heslo.isEmpty) {
      setState(() {
        _cert = null;
        _certError = null;
      });
      return;
    }
    try {
      final c = await widget.signer.info(s.p12Path!, s.p12Heslo);
      setState(() {
        _cert = c;
        _certError = null;
      });
    } on EetSignerException catch (e) {
      setState(() {
        _cert = null;
        _certError = e.message;
      });
    }
  }

  Future<void> _pickCert() async {
    final r = await FilePicker.pickFiles(type: FileType.any, withData: true);
    final f = r?.files.single;
    if (f == null || f.bytes == null) return;
    final ext = f.name.toLowerCase();
    if (!ext.endsWith('.p12') && !ext.endsWith('.pfx')) {
      _snack('Vyberte soubor certifikátu .p12 nebo .pfx');
      return;
    }
    final path = await widget.settings.importCertificate(f.bytes!);
    setState(() => _s = _s!.copyWith(p12Path: path, p12Nazev: f.name));
    await widget.settings.save(_current());
    _readCert();
  }

  /// Zapne / vypne odesílání na Playground s veřejným testovacím certifikátem FS.
  Future<void> _testovaciRezim(bool zapnout) async {
    var s = _current();
    if (zapnout) {
      final data = await rootBundle.load(playgroundCertAsset);
      final path = await widget.settings.importCertificate(data.buffer.asUint8List());
      s = s.copyWith(
        p12Path: path,
        p12Nazev: playgroundCertNazev,
        p12Heslo: playgroundCertHeslo,
        eic: playgroundEic,
        idJednotky: isValidIdJednotky(s.idJednotky) ? s.idJednotky : '11',
        url: playgroundUrl,
        overovaciMod: false,
      );
    } else {
      s = s.copyWith(
        clearP12: true,
        p12Heslo: '',
        eic: s.ico.isEmpty ? '' : 'CZ${s.ico}',
        url: produkceUrl,
        idJednotky: s.idJednotky == '11' ? '' : s.idJednotky,
      );
    }
    _eic.text = s.eic;
    _idJednotky.text = s.idJednotky;
    _heslo.text = s.p12Heslo;
    _url.text = s.url;
    await widget.settings.save(s);
    setState(() => _s = s);
    await _readCert();
    _snack(zapnout
        ? 'Testovací režim zapnut – tržby jdou na Playground, nic se neeviduje'
        : 'Testovací režim vypnut – nahrajte ostrý certifikát');
  }

  /// Uloží vždy – i neúplné nastavení (např. bez čísla evidenční jednotky).
  /// Vrací, jestli je vše vyplněné správně.
  Future<bool> _save() async {
    _autosave?.cancel();
    final ok = _form.currentState?.validate() ?? false;
    final s = _current();
    await widget.settings.save(s);
    _s = s;
    await _readCert();
    return ok;
  }

  /// Průběžné ukládání při psaní (bez kontroly a bez čtení certifikátu).
  void _ulozPriPsani() {
    if (_s == null) return;
    _autosave?.cancel();
    _autosave = Timer(const Duration(milliseconds: 700), () async {
      final s = _current();
      await widget.settings.save(s);
      _s = s;
    });
  }

  Future<void> _test() async {
    if (!await _save()) {
      _snack('Nejdřív doplňte údaje označené červeně');
      return;
    }
    setState(() => _testing = true);
    try {
      final o = await widget.eet.overitSpojeni();
      final ok = o.overenoOk;
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          icon: Icon(ok ? Icons.check_circle : Icons.error,
              size: 48,
              color: ok ? Colors.green : Theme.of(context).colorScheme.error),
          title: Text(ok ? 'Spojení a podpis v pořádku' : 'EET vrátilo chybu'),
          content: Text([
            '[${o.chybaKod}] ${o.chybaText ?? ''}',
            if (o.test) 'Prostředí: Playground (neprodukční)',
            for (final v in o.varovani) 'Varování $v',
          ].join('\n\n')),
          actions: [
            FilledButton(onPressed: () => Navigator.pop(c), child: const Text('OK')),
          ],
        ),
      );
    } catch (e) {
      _snack('Ověření selhalo: $e');
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  void _snack(String t) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(t, style: const TextStyle(fontSize: 17))));

  @override
  Widget build(BuildContext context) {
    final s = _s;
    final cs = Theme.of(context).colorScheme;
    const gap = SizedBox(height: 16);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (_s != null) await _save();
        if (context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Nastavení EET')),
        body: s == null
            ? const Center(child: CircularProgressIndicator())
            : Form(
                key: _form,
                onChanged: _ulozPriPsani,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Card.filled(
                      child: ListTile(
                        leading: const Icon(Icons.storefront, size: 40),
                        title: Text(s.nazevPoplatnika,
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text('IČO ${s.ico}${s.platceDph ? ' · plátce DPH' : ''}\n'
                            'Provozovna: ${s.adresaProvozovny}'),
                        isThreeLine: true,
                        trailing: const Icon(Icons.edit),
                        onTap: () async {
                          await _save();
                          if (!context.mounted) return;
                          await Navigator.of(context).push(MaterialPageRoute(
                              builder: (_) => FirmaScreen(settings: widget.settings)));
                          await _load();
                        },
                      ),
                    ),
                    gap,
                    Card.outlined(
                      color: s.testovaciRezim ? cs.tertiaryContainer : null,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(children: [
                              Icon(Icons.science_outlined, color: cs.tertiary),
                              const SizedBox(width: 8),
                              Text(s.testovaciRezim
                                      ? 'Testovací režim je ZAPNUTÝ'
                                      : 'Testovací režim (Playground)',
                                  style: Theme.of(context).textTheme.titleMedium),
                            ]),
                            const SizedBox(height: 4),
                            Text(s.testovaciRezim
                                ? 'Tržby se posílají do testovacího prostředí finanční správy. '
                                    'Nic se neeviduje, POK končí na -ff a není platný.'
                                : 'Vyzkoušení celé appky bez ostrého certifikátu: použije se '
                                    'veřejný testovací certifikát finanční správy.'),
                            const SizedBox(height: 8),
                            s.testovaciRezim
                                ? OutlinedButton(
                                    onPressed: () => _testovaciRezim(false),
                                    child: const Text('Vypnout testovací režim'))
                                : FilledButton.tonalIcon(
                                    onPressed: () => _testovaciRezim(true),
                                    icon: const Icon(Icons.play_arrow),
                                    label: const Text('Zapnout testovací režim')),
                          ],
                        ),
                      ),
                    ),
                    gap,
                    TextFormField(
                      controller: _eic,
                      textCapitalization: TextCapitalization.characters,
                      style: const TextStyle(fontSize: 20),
                      decoration: const InputDecoration(
                        labelText: 'DIČ / EIČ poplatníka',
                        helperText: 'Musí se shodovat s CN pokladního certifikátu',
                      ),
                      validator: (v) => isValidEic(v!.trim().toUpperCase())
                          ? null
                          : 'Tvar CZ + 8 až 10 číslic',
                    ),
                    gap,
                    TextFormField(
                      controller: _idJednotky,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(fontSize: 20),
                      decoration: const InputDecoration(
                        labelText: 'ID provozovny (evidenční jednotka)',
                        helperText: 'Číslo přidělené na portálu MOJE daně (DIS+)',
                      ),
                      validator: (v) {
                        if (!isValidIdJednotky(v!.trim())) return 'Celé číslo 1–999999999';
                        return null;
                      },
                    ),
                    if (_idJednotky.text.isNotEmpty &&
                        isValidIdJednotky(_idJednotky.text) &&
                        !looksLikeDisIdJednotky(_idJednotky.text))
                      Padding(
                        padding: const EdgeInsets.only(top: 4, left: 12),
                        child: Text(
                            'Čísla z DIS+ mají ≥ 2 číslice a končí 1–4; EET vrátí varování.',
                            style: TextStyle(color: cs.tertiary)),
                      ),
                    gap,
                    TextFormField(
                      controller: _idPokl,
                      style: const TextStyle(fontSize: 20),
                      decoration: const InputDecoration(labelText: 'ID pokladny'),
                      validator: (v) => isValidIdPokl(v!.trim())
                          ? null
                          : '1–20 znaků: A–Z 0–9 . , : ; / # - _ mezera',
                    ),
                    const SizedBox(height: 24),
                    Text('Pokladní certifikát',
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: _pickCert,
                      icon: const Icon(Icons.file_open_outlined),
                      label: Text(s.p12Path == null
                          ? 'Vybrat soubor .p12'
                          : 'Změnit (${s.p12Nazev ?? 'certifikát.p12'})'),
                    ),
                    gap,
                    TextFormField(
                      controller: _heslo,
                      obscureText: !_showHeslo,
                      style: const TextStyle(fontSize: 20),
                      decoration: InputDecoration(
                        labelText: 'Heslo k certifikátu',
                        suffixIcon: IconButton(
                          icon: Icon(_showHeslo ? Icons.visibility_off : Icons.visibility),
                          onPressed: () => setState(() => _showHeslo = !_showHeslo),
                        ),
                      ),
                      onFieldSubmitted: (_) => _save(),
                    ),
                    const SizedBox(height: 8),
                    _CertStatus(cert: _cert, error: _certError, eic: _eic.text.trim().toUpperCase()),
                    const SizedBox(height: 24),
                    Text('QR platby', style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _ucet,
                      style: const TextStyle(fontSize: 20),
                      decoration: InputDecoration(
                        labelText: 'Číslo účtu nebo IBAN',
                        helperText: parseUcet(_ucet.text) == null
                            ? 'např. 123456789/0800'
                            : 'IBAN ${formatIban(parseUcet(_ucet.text)!)}',
                      ),
                      onChanged: (_) => setState(() {}),
                      validator: (v) => v!.trim().isEmpty || parseUcet(v) != null
                          ? null
                          : 'Neplatné číslo účtu (zkontrolujte překlep)',
                    ),
                    gap,
                    SegmentedButton<String>(
                      segments: [
                        for (final m in qrMeny.keys) ButtonSegment(value: m, label: Text(m)),
                      ],
                      selected: {s.qrMena},
                      onSelectionChanged: (v) => setState(() => _s = s.copyWith(qrMena: v.first)),
                    ),
                    if (s.qrMena != 'CZK')
                      const Padding(
                        padding: EdgeInsets.only(top: 4, left: 12),
                        child: Text('Účet v cizí měně: částka se zadává v Kč a přepočte '
                            'denním kurzem ČNB; do EET jde vždy v Kč.'),
                      ),
                    gap,
                    TextFormField(
                      controller: _zprava,
                      decoration: const InputDecoration(labelText: 'Zpráva pro příjemce'),
                    ),
                    const SizedBox(height: 24),
                    Text('Doklad e-mailem', style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _emailPr,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                          labelText: 'Váš e-mail (odesílatel dokladů)'),
                      validator: (v) => v!.trim().isEmpty || isValidEmail(v)
                          ? null
                          : 'Neplatný e-mail',
                    ),
                    gap,
                    TextFormField(
                      controller: _smtpHeslo,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'Heslo k e-mailu',
                        helperText: 'Seznam: heslo pro aplikace (nastavení účtu → Zabezpečení)',
                      ),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Kopie každého dokladu i mně'),
                      value: s.emailKopie,
                      onChanged: (v) => setState(() => _s = s.copyWith(emailKopie: v)),
                    ),
                    if (s.platceDph)
                    TextFormField(
                      controller: _dph,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                          labelText: 'Sazba DPH (%)', helperText: 'Ověřte s účetní'),
                      validator: (v) => const [0, 12, 21].contains(int.tryParse(v!.trim()))
                          ? null
                          : '0, 12 nebo 21',
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Vtipné hlášky při odesílání'),
                      subtitle: const Text('Jen na obrazovce, do dokladů se nedostanou'),
                      value: _hlasky,
                      onChanged: (v) {
                        nastavHlasky(v);
                        setState(() => _hlasky = v);
                      },
                    ),
                    const SizedBox(height: 24),
                    ExpansionTile(
                      title: const Text('Pokročilé'),
                      tilePadding: EdgeInsets.zero,
                      children: [
                        TextFormField(
                          controller: _url,
                          keyboardType: TextInputType.url,
                          decoration: const InputDecoration(
                              labelText: 'Adresa služby EET'),
                          validator: (v) => v!.trim().startsWith('https://')
                              ? null
                              : 'Musí začínat https://',
                        ),
                        Row(children: [
                          Expanded(
                            flex: 3,
                            child: TextFormField(
                              controller: _smtpServer,
                              decoration: const InputDecoration(labelText: 'SMTP server'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextFormField(
                              controller: _smtpPort,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(labelText: 'Port'),
                            ),
                          ),
                        ]),
                        TextButton(
                          onPressed: () => setState(() => _url.text = playgroundUrl),
                          child: const Text('Obnovit Playground'),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Ověřovací mód'),
                          subtitle: const Text(
                              'Zprávy se jen ověří (overeni="true"), tržby se neevidují'),
                          value: s.overovaciMod,
                          onChanged: (v) => setState(() => _s = s.copyWith(overovaciMod: v)),
                        ),
                      ],
                    ),
                    gap,
                    FilledButton.tonalIcon(
                      onPressed: _testing ? null : _test,
                      icon: _testing
                          ? const SizedBox(
                              width: 24, height: 24,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.wifi_tethering),
                      label: const Text('Otestovat spojení s EET'),
                    ),
                    gap,
                    FilledButton.icon(
                      onPressed: () async {
                        final ok = await _save();
                        if (!context.mounted) return;
                        if (ok) {
                          Navigator.pop(context);
                        } else {
                          _snack('Uloženo. Některé údaje ještě chybí – jsou označené červeně.');
                        }
                      },
                      icon: const Icon(Icons.save),
                      label: const Text('Uložit'),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

class _CertStatus extends StatelessWidget {
  const _CertStatus({this.cert, this.error, required this.eic});
  final CertificateInfo? cert;
  final String? error;
  final String eic;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (error != null) {
      return ListTile(
        leading: Icon(Icons.error, color: cs.error),
        title: Text(error!, style: TextStyle(color: cs.error)),
      );
    }
    final c = cert;
    if (c == null) return const SizedBox.shrink();
    final df = DateFormat('d. M. y', 'cs_CZ');
    final shoda = c.cn == eic;
    return Card.outlined(
      child: Column(children: [
        ListTile(
          leading: Icon(c.platny ? Icons.verified : Icons.gpp_bad,
              color: c.platny ? Colors.green : cs.error, size: 32),
          title: Text('CN ${c.cn ?? '?'}'),
          subtitle: Text('Platnost do ${df.format(c.notAfter)}\n${c.issuerCn ?? c.issuer}'),
          isThreeLine: true,
        ),
        if (!shoda)
          ListTile(
            leading: Icon(Icons.warning_amber, color: cs.tertiary),
            title: Text(
                'EIČ v certifikátu (${c.cn ?? '?'}) se liší od zadaného $eic. '
                'EET tržbu přijme, ale vrátí varování 1. Na Playgroundu se '
                'používají sdílené testovací certifikáty (např. CZ00000019).'),
          ),
      ]),
    );
  }
}
