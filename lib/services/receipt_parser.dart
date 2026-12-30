/// Rozbor textu dokladu z OCR: celková částka v Kč a datum/čas.
library;

class ParsedReceipt {
  const ParsedReceipt({this.castkaHal, this.datum, this.zdroj});

  /// Celková částka v haléřích, null = nenalezena.
  final int? castkaHal;

  /// Datum a čas z dokladu (lokální čas), null = nenalezeno.
  final DateTime? datum;

  /// Odkud částka pochází (pro ladění / zobrazení), např. "K ÚHRADĚ".
  final String? zdroj;
}

/// Klíčová slova (bez diakritiky, velkými) a jejich priorita.
/// Vyšší číslo = spolehlivější označení konečné částky.
const _klicovaSlova = <String, int>{
  'K UHRADE': 100,
  'K ZAPLACENI': 100,
  'CELKEM K UHRADE': 110,
  'CELKEM KC': 90,
  'CELKOVA CASTKA': 90,
  'CELKEM': 80,
  'ZAPLACENO': 70,
  'SUMA': 70,
  'TOTAL': 60,
  'CELK': 50, // OCR často useknuté "CELK."
};

/// Řádky, které obsahují klíčové slovo, ale nejde o konečnou částku.
final _vyloucit = RegExp(
    r'BEZ DPH|ZAKLAD|DPH \d|\d+ ?% ?DPH|SAZBA|VRACENO|VRATIT|ZBYVA|PRIJATO|SLEVA');

/// Částka: 1 234,50 / 1234.50 / 1.234,50 / 120,- ; ne datum (19.12.2026).
final _castkaRe = RegExp(
  r'(?<![\d.,:/])(-?\d{1,3}(?:[ \u00A0.]\d{3})+|-?\d{1,7})'
  r'(?:([.,])(\d{2})|,-|\.-)'
  r'(?![\d]|[.,]\d)',
);

final _datumRe = RegExp(
    r'(?<!\d)(\d{1,2})\s?\.\s?(\d{1,2})\s?\.\s?(\d{4}|\d{2})(?!\d)');
final _datumIsoRe = RegExp(r'(?<!\d)(\d{4})-(\d{2})-(\d{2})(?!\d)');
final _casRe = RegExp(r'(?<!\d)([01]?\d|2[0-3])\s?:\s?([0-5]\d)(?:\s?:\s?([0-5]\d))?(?!\d)');

String stripDiacritics(String s) {
  const from = 'áäčďéěëíňóöřšťúůüýžÁÄČĎÉĚËÍŇÓÖŘŠŤÚŮÜÝŽ';
  const to = 'aacdeeeinoorstuuuyzAACDEEEINOORSTUUUYZ';
  final b = StringBuffer();
  for (final ch in s.split('')) {
    final i = from.indexOf(ch);
    b.write(i >= 0 ? to[i] : ch);
  }
  return b.toString();
}

/// Všechny částky (v haléřích) nalezené v řádku.
List<int> amountsInLine(String line) {
  final out = <int>[];
  for (final m in _castkaRe.allMatches(line)) {
    final whole = m.group(1)!.replaceAll(RegExp(r'[ \u00A0.]'), '');
    final kc = int.tryParse(whole);
    if (kc == null) continue;
    final hal = int.parse(m.group(3) ?? '0');
    final neg = kc < 0 || whole.startsWith('-');
    final v = kc.abs() * 100 + hal;
    out.add(neg ? -v : v);
  }
  return out;
}

/// [lines] = řádky dokladu shora dolů (viz OcrService, které skládá řádky
/// podle polohy, aby "CELKEM" a částka vpravo byly na jednom řádku).
ParsedReceipt parseReceipt(List<String> lines, {DateTime? now}) {
  final norm = lines.map((l) => stripDiacritics(l).toUpperCase()).toList();

  int? best;
  int bestScore = -1;
  String? zdroj;

  for (var i = 0; i < norm.length; i++) {
    final line = norm[i];
    if (_vyloucit.hasMatch(line)) continue;
    int prio = -1;
    String? slovo;
    for (final e in _klicovaSlova.entries) {
      if (RegExp('(^|[^A-Z])${e.key}').hasMatch(line) && e.value > prio) {
        prio = e.value;
        slovo = e.key;
      }
    }
    if (prio < 0) continue;

    // Částka na stejném řádku, jinak na následujícím (OCR rozdělí sloupce).
    var amounts = amountsInLine(line).where((a) => a > 0).toList();
    if (amounts.isEmpty && i + 1 < norm.length && !_vyloucit.hasMatch(norm[i + 1])) {
      amounts = amountsInLine(norm[i + 1]).where((a) => a > 0).toList();
    }
    if (amounts.isEmpty) continue;

    // Na řádku bývá jen jedna částka; když víc, bereme poslední (pravý sloupec).
    final v = amounts.last;
    // Při shodné prioritě vyhrává pozdější výskyt (konečný součet je dole).
    final score = prio * 1000 + i;
    if (score > bestScore) {
      bestScore = score;
      best = v;
      zdroj = slovo;
    }
  }

  // Záloha: nejvyšší částka s desetinnou čárkou/tečkou na celém dokladu.
  if (best == null) {
    for (final line in norm) {
      if (_datumRe.hasMatch(line) && amountsInLine(line).isEmpty) continue;
      for (final a in amountsInLine(line)) {
        if (a > 0 && (best == null || a > best)) best = a;
      }
    }
    if (best != null) zdroj = 'nejvyšší částka';
  }

  return ParsedReceipt(
      castkaHal: best, datum: _parseDatum(norm, now ?? DateTime.now()), zdroj: zdroj);
}

DateTime? _parseDatum(List<String> lines, DateTime now) {
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    int? y, mo, d;
    final m = _datumRe.firstMatch(line);
    if (m != null) {
      d = int.parse(m.group(1)!);
      mo = int.parse(m.group(2)!);
      y = int.parse(m.group(3)!);
      if (y < 100) y += 2000;
    } else {
      final iso = _datumIsoRe.firstMatch(line);
      if (iso != null) {
        y = int.parse(iso.group(1)!);
        mo = int.parse(iso.group(2)!);
        d = int.parse(iso.group(3)!);
      }
    }
    if (y == null || mo! < 1 || mo > 12 || d! < 1 || d > 31) continue;
    if (y < now.year - 2 || y > now.year + 1) continue;

    // Čas hledáme na stejném řádku, případně na sousedním.
    RegExpMatch? t = _casRe.firstMatch(line.substring(m?.end ?? 0));
    t ??= i + 1 < lines.length ? _casRe.firstMatch(lines[i + 1]) : null;
    t ??= i > 0 ? _casRe.firstMatch(lines[i - 1]) : null;

    final dt = DateTime(y, mo, d, t != null ? int.parse(t.group(1)!) : 0,
        t != null ? int.parse(t.group(2)!) : 0,
        t?.group(3) != null ? int.parse(t!.group(3)!) : 0);
    if (dt.month != mo) continue; // 31.2. apod.
    return dt;
  }
  return null;
}
