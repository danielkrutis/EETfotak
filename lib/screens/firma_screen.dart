import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/eet_settings.dart';
import '../services/ares.dart';
import '../services/settings_repository.dart';

/// Údaje o podnikateli. Při prvním spuštění slouží jako průvodce.
class FirmaScreen extends StatefulWidget {
  const FirmaScreen({super.key, required this.settings, this.pruvodce = false});

  final SettingsRepository settings;

  /// První spuštění: bez šipky zpět, po uložení pokračuje na hlavní obrazovku.
  final bool pruvodce;

  @override
  State<FirmaScreen> createState() => _FirmaScreenState();
}

class _FirmaScreenState extends State<FirmaScreen> {
  final _form = GlobalKey<FormState>();
  final _ico = TextEditingController();
  final _nazev = TextEditingController();
  final _sidlo = TextEditingController();
  final _provozovna = TextEditingController();
  final _predmet = TextEditingController();
  EetSettings? _s;
  bool _platce = false;
  bool _nacitam = false;
  String? _dic;

  @override
  void initState() {
    super.initState();
    widget.settings.load().then((s) {
      _ico.text = s.ico;
      _nazev.text = s.nazevPoplatnika;
      _sidlo.text = s.adresaSidla;
      _provozovna.text = s.adresaProvozovny;
      _predmet.text = s.predmetPlneni;
      setState(() {
        _s = s;
        _platce = s.platceDph;
        _dic = s.eic.isEmpty ? null : s.eic;
      });
    });
  }

  @override
  void dispose() {
    for (final c in [_ico, _nazev, _sidlo, _provozovna, _predmet]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _ares() async {
    if (!isValidIco(_ico.text)) {
      _form.currentState!.validate();
      return;
    }
    setState(() => _nacitam = true);
    try {
      final a = await nactiZAres(_ico.text);
      setState(() {
        _nazev.text = a.nazev;
        _sidlo.text = a.sidlo;
        if (_provozovna.text.trim().isEmpty) _provozovna.text = a.sidlo;
        _platce = a.platceDph;
        _dic = a.dic;
      });
    } on AresException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _nacitam = false);
    }
  }

  Future<void> _ulozit() async {
    if (!_form.currentState!.validate()) return;
    final s = _s!;
    final ico = _ico.text.trim();
    // EIČ pro EET: u plátců DIČ, jinak CZ + IČO (u FO může FS přidělit jiné –
    // rozhoduje CN v pokladním certifikátu, aplikace na rozdíl upozorní).
    final eic = s.eic.isNotEmpty && !s.testovaciRezim ? s.eic : (_dic ?? 'CZ$ico');
    await widget.settings.save(s.copyWith(
      ico: ico,
      nazevPoplatnika: _nazev.text.trim(),
      adresaSidla: _sidlo.text.trim(),
      adresaProvozovny: _provozovna.text.trim(),
      predmetPlneni: _predmet.text.trim(),
      platceDph: _platce,
      eic: s.testovaciRezim ? s.eic : eic,
    ));
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 16);
    final tt = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.pruvodce,
        title: Text(widget.pruvodce ? 'Vítejte v EET Foťáku' : 'Údaje o podnikateli'),
      ),
      body: _s == null
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _form,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (widget.pruvodce) ...[
                    Text('Nejdřív pár údajů na doklady. Zůstávají jen v tomto telefonu.',
                        style: tt.bodyLarge),
                    gap,
                  ],
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      child: TextFormField(
                        controller: _ico,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        maxLength: 8,
                        style: const TextStyle(fontSize: 20),
                        decoration: const InputDecoration(labelText: 'IČO', counterText: ''),
                        validator: (v) => isValidIco(v!) ? null : 'Neplatné IČO',
                        onFieldSubmitted: (_) => _ares(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      height: 60,
                      child: FilledButton.tonal(
                        onPressed: _nacitam ? null : _ares,
                        style: FilledButton.styleFrom(minimumSize: const Size(0, 60)),
                        child: _nacitam
                            ? const SizedBox(
                                width: 24, height: 24,
                                child: CircularProgressIndicator(strokeWidth: 2))
                            : const Text('Načíst z ARES'),
                      ),
                    ),
                  ]),
                  gap,
                  TextFormField(
                    controller: _nazev,
                    decoration: const InputDecoration(labelText: 'Jméno / název firmy'),
                    validator: (v) => v!.trim().isEmpty ? 'Vyplňte' : null,
                  ),
                  gap,
                  TextFormField(
                    controller: _sidlo,
                    decoration: const InputDecoration(labelText: 'Sídlo / místo podnikání'),
                  ),
                  gap,
                  TextFormField(
                    controller: _provozovna,
                    decoration: const InputDecoration(
                        labelText: 'Adresa provozovny (kde se platí)'),
                  ),
                  gap,
                  TextFormField(
                    controller: _predmet,
                    decoration: const InputDecoration(
                      labelText: 'Co prodáváte (na doklad)',
                      hintText: 'např. Kadeřnické služby',
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Jsem plátce DPH'),
                    subtitle: Text(_platce
                        ? 'Doklad e-mailem bude zjednodušený daňový doklad'
                        : 'Doklad e-mailem bude doklad o přijetí platby (bez DPH)'),
                    value: _platce,
                    onChanged: (v) => setState(() => _platce = v),
                  ),
                  if (_dic != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text('DIČ z ARES: $_dic'),
                    ),
                  gap,
                  FilledButton.icon(
                    onPressed: _ulozit,
                    icon: Icon(widget.pruvodce ? Icons.arrow_forward : Icons.save),
                    label: Text(widget.pruvodce ? 'Pokračovat' : 'Uložit'),
                  ),
                ],
              ),
            ),
    );
  }
}
