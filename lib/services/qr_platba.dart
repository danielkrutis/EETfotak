/// QR Platba (Short Payment Descriptor, SPAYD) – český standard ČBA
/// pro platební QR kódy, který čtou české bankovní aplikace.
library;

import 'eet/eet_format.dart';
import 'receipt_parser.dart' show stripDiacritics;

const _wPrefix = [10, 5, 8, 4, 2, 1];
const _wCislo = [6, 3, 7, 9, 10, 5, 8, 4, 2, 1];

bool _mod11(String digits, List<int> w) {
  final d = digits.padLeft(w.length, '0');
  var s = 0;
  for (var i = 0; i < w.length; i++) {
    s += int.parse(d[i]) * w[i];
  }
  return s % 11 == 0;
}

/// Zbytek po dělení 97 pro dlouhý číselný řetězec.
int _mod97(String digits) {
  var r = 0;
  for (final ch in digits.split('')) {
    r = (r * 10 + int.parse(ch)) % 97;
  }
  return r;
}

String _ibanDigits(String s) => s
    .split('')
    .map((c) => RegExp(r'[A-Z]').hasMatch(c)
        ? (c.codeUnitAt(0) - 55).toString()
        : c)
    .join();

bool isValidIban(String iban) {
  final s = iban.replaceAll(' ', '').toUpperCase();
  if (!RegExp(r'^[A-Z]{2}\d{2}[A-Z0-9]{10,30}$').hasMatch(s)) return false;
  if (s.startsWith('CZ') && s.length != 24) return false;
  return _mod97(_ibanDigits(s.substring(4) + s.substring(0, 4))) == 1;
}

/// České číslo účtu "[předčíslí-]číslo/kód banky" nebo IBAN -> IBAN (bez mezer).
/// Vrací null, pokud zápis nebo kontrolní součet nesedí.
String? parseUcet(String input) {
  final s = input.replaceAll(RegExp(r'\s'), '').toUpperCase();
  if (s.isEmpty) return null;
  if (RegExp(r'^[A-Z]{2}').hasMatch(s)) return isValidIban(s) ? s : null;

  final m = RegExp(r'^(?:(\d{1,6})-)?(\d{2,10})/(\d{4})$').firstMatch(s);
  if (m == null) return null;
  final prefix = m.group(1) ?? '';
  final cislo = m.group(2)!;
  final banka = m.group(3)!;
  if (prefix.isNotEmpty && !_mod11(prefix, _wPrefix)) return null;
  if (!_mod11(cislo, _wCislo)) return null;

  final bban = banka + prefix.padLeft(6, '0') + cislo.padLeft(10, '0');
  final check = 98 - _mod97('${bban}123500'); // "CZ" = 12 35
  return 'CZ${check.toString().padLeft(2, '0')}$bban';
}

/// IBAN po čtveřicích pro zobrazení.
String formatIban(String iban) =>
    RegExp(r'.{1,4}').allMatches(iban).map((m) => m.group(0)).join(' ');

/// Hodnota pole SPAYD: bez '*' a diakritiky (nejširší podpora bank).
String _pole(String v, int max) {
  final s = stripDiacritics(v).replaceAll('*', ' ').trim();
  return s.length > max ? s.substring(0, max) : s;
}

/// Sestaví řetězec QR Platby, např.
/// `SPD*1.0*ACC:CZ6508000000192000145399*AM:515.50*CC:CZK*X-VS:2612201042*MSG:...`
String spayd({
  required String iban,
  required int castkaHal,
  String mena = 'CZK',
  String? variabilniSymbol,
  String? zprava,
  String? prijemce,
}) {
  final parts = <String>[
    'SPD',
    '1.0',
    'ACC:${iban.replaceAll(' ', '').toUpperCase()}',
    'AM:${formatCastka(castkaHal)}',
    'CC:${mena.toUpperCase()}',
    if (prijemce != null && prijemce.isNotEmpty) 'RN:${_pole(prijemce, 35)}',
    if (variabilniSymbol != null && variabilniSymbol.isNotEmpty)
      'X-VS:$variabilniSymbol',
    if (zprava != null && zprava.isNotEmpty) 'MSG:${_pole(zprava, 60)}',
  ];
  return parts.join('*');
}

/// Měny nabízené pro QR platby (kód ISO 4217 -> symbol).
const qrMeny = {'CZK': 'Kč', 'EUR': '€'};

/// "1 234,50 Kč" / "1 234,50 €".
String formatCastkaMena(int halere, String mena) =>
    formatCastkaCz(halere).replaceFirst('Kč', qrMeny[mena] ?? mena);

/// Variabilní symbol z času: rrMMddHHmm (10 číslic, max. délka VS).
String vsZCasu(DateTime t) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(t.year % 100)}${two(t.month)}${two(t.day)}${two(t.hour)}${two(t.minute)}';
}
