/// Formátování a validace položek datové zprávy EET 2.0
/// (Popis datového rozhraní, kap. 3.3.3).
library;

final _eicRe = RegExp(r'^CZ[0-9]{8,10}$');
final _idJednotkyRe = RegExp(r'^[1-9][0-9]{0,8}$');
final _idPoklRe = RegExp(r'^[0-9a-zA-Z.,:;/#\-_ ]{1,20}$');
final _poradCisRe = RegExp(r'^[0-9a-zA-Z.,:;/#\-_ ]{1,25}$');

bool isValidEic(String v) => _eicRe.hasMatch(v);
bool isValidIdJednotky(String v) => _idJednotkyRe.hasMatch(v);
bool isValidIdPokl(String v) => _idPoklRe.hasMatch(v);
bool isValidPoradCis(String v) => _poradCisRe.hasMatch(v);

/// Propustná kontrola č. 5: číslo evidenční jednotky z DIS+ má alespoň
/// dvě číslice a končí 1, 2, 3 nebo 4. Jinak systém vrátí varování 6.
bool looksLikeDisIdJednotky(String v) =>
    isValidIdJednotky(v) && v.length >= 2 && '1234'.contains(v[v.length - 1]);

/// Částka v haléřích -> "1234.50" (právě dvě desetinná místa, tečka,
/// bez vedoucích nul, bez "-0.00").
String formatCastka(int halere) {
  final neg = halere < 0;
  final a = halere.abs();
  final s = '${a ~/ 100}.${(a % 100).toString().padLeft(2, '0')}';
  return neg ? '-$s' : s;
}

/// Uživatelský vstup ("1 234,5", "99", "120.00") -> haléře; null = neplatné.
int? parseCastkaInput(String input) {
  var s = input.replaceAll(RegExp(r'[\s\u00A0]'), '').replaceAll(',', '.');
  s = s.replaceAll(RegExp(r'(Kč|Kc|KČ|KC|,-|\.-)$'), '');
  final m = RegExp(r'^(-?)(\d{1,8})(?:\.(\d{1,2}))?$').firstMatch(s);
  if (m == null) return null;
  final kc = int.parse(m.group(2)!);
  final hal = int.parse((m.group(3) ?? '0').padRight(2, '0'));
  final v = kc * 100 + hal;
  return m.group(1) == '-' ? -v : v;
}

/// Lidský zápis částky pro UI: "1 234,50 Kč".
String formatCastkaCz(int halere) {
  final neg = halere < 0;
  final a = halere.abs();
  final kc = (a ~/ 100).toString();
  final buf = StringBuffer();
  for (var i = 0; i < kc.length; i++) {
    if (i > 0 && (kc.length - i) % 3 == 0) buf.write('\u00A0');
    buf.write(kc[i]);
  }
  return '${neg ? '-' : ''}$buf,${(a % 100).toString().padLeft(2, '0')}\u00A0Kč';
}

String _two(int v) => v.toString().padLeft(2, '0');

/// Datum a čas ve formátu rrrr-mm-ddThh:mm:ss±hh:mm v lokální časové zóně
/// zařízení (v ČR +01:00 SEČ / +02:00 SELČ), kap. 3.3.3.2.
String formatEetDateTime(DateTime t) {
  final l = t.toLocal();
  final off = l.timeZoneOffset;
  final sign = off.isNegative ? '-' : '+';
  final om = off.inMinutes.abs();
  return '${l.year.toString().padLeft(4, '0')}-${_two(l.month)}-${_two(l.day)}'
      'T${_two(l.hour)}:${_two(l.minute)}:${_two(l.second)}'
      '$sign${_two(om ~/ 60)}:${_two(om % 60)}';
}
