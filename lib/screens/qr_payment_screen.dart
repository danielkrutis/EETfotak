import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../services/cnb_kurz.dart';
import '../services/eet/eet_format.dart';
import '../services/qr_platba.dart';
import '../services/receipt_mailer.dart' show isValidEmail;

/// Výsledek QR platby: částka v Kč (pro EET) a případný e-mail zákazníka.
typedef QrPaymentResult = ({int castkaHal, DateTime cas, String? email});

/// Zadání částky (v Kč) a zobrazení QR Platby pro zákazníka. Po zaplacení
/// vrátí výsledek, který se zaeviduje do EET jako kontaktní platba.
class QrPaymentScreen extends StatefulWidget {
  const QrPaymentScreen({
    super.key,
    required this.iban,
    required this.prijemce,
    this.mena = 'CZK',
    this.zprava,
  });

  final String iban;
  final String prijemce;
  final String mena;
  final String? zprava;

  @override
  State<QrPaymentScreen> createState() => _QrPaymentScreenState();
}

class _QrPaymentScreenState extends State<QrPaymentScreen> {
  final _ctrl = TextEditingController();
  final _email = TextEditingController();
  String? _error;
  String? _emailError;
  int? _castkaKc;
  int? _castkaQr; // v měně účtu
  ({double kurz, bool aktualni})? _kurz;
  String? _vs;
  bool _loading = false;

  @override
  void dispose() {
    _ctrl.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _zobrazit() async {
    final v = parseCastkaInput(_ctrl.text);
    if (v == null || v <= 0) {
      setState(() => _error = 'Zadejte částku, např. 250 nebo 250,50');
      return;
    }
    final e = _email.text.trim();
    if (e.isNotEmpty && !isValidEmail(e)) {
      setState(() => _emailError = 'Neplatný e-mail');
      return;
    }
    setState(() => _loading = true);
    final kurz = await CnbKurz.kurz(widget.mena);
    if (!mounted) return;
    if (kurz == null) {
      setState(() {
        _loading = false;
        _error = 'Kurz ${widget.mena} se nepodařilo načíst (bez internetu)';
      });
      return;
    }
    HapticFeedback.mediumImpact();
    setState(() {
      _loading = false;
      _castkaKc = v;
      _kurz = kurz;
      _castkaQr = widget.mena == 'CZK' ? v : CnbKurz.prepocet(v, kurz.kurz);
      _vs = vsZCasu(DateTime.now());
      _error = null;
      _emailError = null;
    });
  }

  @override
  Widget build(BuildContext context) =>
      _castkaKc == null ? _zadani(context) : _qr(context);

  Widget _zadani(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('QR platba')),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text('Částka k zaplacení:',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _ctrl,
                    autofocus: true,
                    textAlign: TextAlign.right,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9,.\s]')),
                    ],
                    style: const TextStyle(
                        fontSize: 56, fontWeight: FontWeight.w700),
                    decoration: InputDecoration(
                      suffixText: 'Kč',
                      suffixStyle: const TextStyle(fontSize: 32),
                      errorText: _error,
                      errorStyle: const TextStyle(fontSize: 16),
                    ),
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                  ),
                  if (widget.mena != 'CZK')
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                          'Účet je v ${widget.mena} – QR se přepočte kurzem ČNB.'),
                    ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    autocorrect: false,
                    style: const TextStyle(fontSize: 20),
                    decoration: InputDecoration(
                      labelText: 'E-mail zákazníka pro doklad (nepovinné)',
                      prefixIcon: const Icon(Icons.alternate_email),
                      errorText: _emailError,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text('Na účet ${formatIban(widget.iban)}',
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: SizedBox(
                height: 88,
                child: FilledButton.icon(
                  onPressed: _loading ? null : _zobrazit,
                  icon: _loading
                      ? const SizedBox(
                          width: 32, height: 32,
                          child: CircularProgressIndicator(strokeWidth: 3))
                      : const Icon(Icons.qr_code_2, size: 36),
                  label: const Text('Zobrazit QR kód',
                      style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _qr(BuildContext context) {
    final data = spayd(
      iban: widget.iban,
      castkaHal: _castkaQr!,
      mena: widget.mena,
      variabilniSymbol: _vs,
      zprava: widget.zprava,
      prijemce: widget.prijemce,
    );
    final cizi = widget.mena != 'CZK';
    // QR vždy tmavý na bílém – bankovní aplikace jinak kód nemusí přečíst.
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        title: const Text('Naskenujte v bankovní aplikaci'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: QrImageView(
                    data: data,
                    version: QrVersions.auto,
                    errorCorrectionLevel: QrErrorCorrectLevel.M,
                    backgroundColor: Colors.white,
                    padding: const EdgeInsets.all(12),
                  ),
                ),
              ),
            ),
            Text(formatCastkaMena(_castkaQr!, widget.mena),
                style: const TextStyle(
                    fontSize: 48, fontWeight: FontWeight.w800, color: Colors.black)),
            if (cizi)
              Text(
                  '= ${formatCastkaCz(_castkaKc!)}  (kurz ČNB ${_kurz!.kurz.toStringAsFixed(3).replaceAll('.', ',')}'
                  '${_kurz!.aktualni ? '' : ', poslední známý'})',
                  style: const TextStyle(fontSize: 16, color: Colors.black54)),
            const SizedBox(height: 4),
            Text('VS $_vs  •  ${formatIban(widget.iban)}',
                style: const TextStyle(fontSize: 15, color: Colors.black54)),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: 80,
                    child: FilledButton.icon(
                      onPressed: () => Navigator.pop<QrPaymentResult>(context, (
                        castkaHal: _castkaKc!,
                        cas: DateTime.now(),
                        email: _email.text.trim().isEmpty ? null : _email.text.trim(),
                      )),
                      icon: const Icon(Icons.check_circle, size: 32),
                      label: const Text('Zaplaceno – zaevidovat',
                          style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => setState(() => _castkaKc = null),
                        child: const Text('Změnit částku'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Nezaplaceno'),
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
}
