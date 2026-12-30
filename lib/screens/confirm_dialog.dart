import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../services/eet/eet_format.dart';
import '../services/receipt_mailer.dart' show isValidEmail;
import '../services/receipt_parser.dart';

typedef ConfirmResult = ({int castkaHal, DateTime cas, String? email, bool faktura});

/// Celoobrazovkové potvrzení: velké pole s částkou, čas tržby, tlačítko odeslat.
Future<ConfirmResult?> showConfirmDialog(
  BuildContext context, {
  required ParsedReceipt parsed,
  String? photoPath,
  bool faktura = false,
}) =>
    Navigator.of(context).push<ConfirmResult>(MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _ConfirmPage(parsed: parsed, photoPath: photoPath, faktura: faktura),
    ));

class _ConfirmPage extends StatefulWidget {
  const _ConfirmPage({required this.parsed, this.photoPath, this.faktura = false});
  final ParsedReceipt parsed;
  final String? photoPath;
  final bool faktura;

  @override
  State<_ConfirmPage> createState() => _ConfirmPageState();
}

class _ConfirmPageState extends State<_ConfirmPage> {
  late final TextEditingController _ctrl;
  late final FocusNode _focus;
  final _email = TextEditingController();
  String? _emailError;
  late bool _faktura = widget.faktura;
  late DateTime _cas;
  late bool _casZDokladu;
  String? _error;

  @override
  void initState() {
    super.initState();
    final c = widget.parsed.castkaHal;
    _ctrl = TextEditingController(
        text: c == null ? '' : formatCastka(c).replaceAll('.', ','));
    _focus = FocusNode();
    // Datum z dokladu použijeme, jen pokud je věrohodné (EET varuje, když je
    // tržba o víc než 2 h v budoucnosti).
    final now = DateTime.now();
    final d = widget.parsed.datum;
    _casZDokladu = d != null &&
        d.isBefore(now.add(const Duration(hours: 2))) &&
        d.isAfter(now.subtract(const Duration(days: 7)));
    _cas = _casZDokladu ? d! : now;
    // Když OCR částku nenašlo, rovnou otevřít klávesnici.
    if (c == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    _email.dispose();
    super.dispose();
  }

  void _submit() {
    final v = parseCastkaInput(_ctrl.text);
    if (v == null || v <= 0) {
      setState(() => _error = 'Zadejte částku, např. 250 nebo 250,50');
      _focus.requestFocus();
      return;
    }
    final e = _email.text.trim();
    if (e.isNotEmpty && !isValidEmail(e)) {
      setState(() => _emailError = 'Neplatný e-mail');
      return;
    }
    Navigator.pop<ConfirmResult>(
        context, (castkaHal: v, cas: _cas, email: e.isEmpty ? null : e, faktura: _faktura));
  }

  Future<void> _zmenitCas() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _cas,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now(),
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(
        context: context, initialTime: TimeOfDay.fromDateTime(_cas));
    if (t == null) return;
    setState(() {
      _cas = DateTime(d.year, d.month, d.day, t.hour, t.minute);
      _casZDokladu = false;
    });
  }

  void _showPhoto() => showDialog<void>(
        context: context,
        builder: (c) => Dialog.fullscreen(
          child: Stack(children: [
            InteractiveViewer(
                maxScale: 6,
                child: Center(child: Image.file(File(widget.photoPath!)))),
            Positioned(
              top: 16,
              right: 16,
              child: IconButton.filled(
                  iconSize: 32,
                  onPressed: () => Navigator.pop(c),
                  icon: const Icon(Icons.close)),
            ),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final nalezeno = widget.parsed.castkaHal != null;
    return Scaffold(
      appBar: AppBar(title: const Text('Potvrdit tržbu')),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (widget.photoPath != null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: InkWell(
                        onTap: _showPhoto,
                        borderRadius: BorderRadius.circular(12),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.file(File(widget.photoPath!),
                              height: 120, fit: BoxFit.cover),
                        ),
                      ),
                    ),
                  if (widget.photoPath != null) ...[
                    const SizedBox(height: 12),
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(value: false, label: Text('Účtenka'), icon: Icon(Icons.receipt_long)),
                        ButtonSegment(value: true, label: Text('Faktura'), icon: Icon(Icons.description)),
                      ],
                      selected: {_faktura},
                      onSelectionChanged: (v) => setState(() => _faktura = v.first),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Text(
                    nalezeno
                        ? 'Částka z dokladu (${widget.parsed.zdroj}) – zkontrolujte:'
                        : 'Částku se nepodařilo přečíst – zadejte ji:',
                    style: tt.titleMedium?.copyWith(
                        color: nalezeno ? null : cs.error),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _ctrl,
                    focusNode: _focus,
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
                    onTap: () => _ctrl.selection = TextSelection(
                        baseOffset: 0, extentOffset: _ctrl.text.length),
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                    onSubmitted: (_) => _submit(),
                  ),
                  const SizedBox(height: 16),
                  Card.outlined(
                    child: ListTile(
                      leading: const Icon(Icons.schedule, size: 32),
                      title: Text(
                          DateFormat('d. M. y  HH:mm', 'cs_CZ').format(_cas),
                          style: const TextStyle(fontSize: 20)),
                      subtitle: Text(_casZDokladu ? 'čas z dokladu' : 'čas tržby'),
                      trailing: const Icon(Icons.edit),
                      onTap: _zmenitCas,
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    autocorrect: false,
                    style: const TextStyle(fontSize: 20),
                    decoration: InputDecoration(
                      labelText: 'E-mail zákazníka pro doklad (nepovinné)',
                      helperText: 'Zadáním e-mailu zákazník souhlasí s dokladem elektronicky',
                      prefixIcon: const Icon(Icons.alternate_email),
                      errorText: _emailError,
                    ),
                    onChanged: (_) {
                      if (_emailError != null) setState(() => _emailError = null);
                    },
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: 88,
                    child: FilledButton.icon(
                      onPressed: _submit,
                      icon: const Icon(Icons.send, size: 32),
                      label: const Text('Odeslat do EET',
                          style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Zrušit'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
