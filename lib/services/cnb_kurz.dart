import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Denní kurz ČNB (Kč za 1 jednotku měny) s uložením poslední známé hodnoty.
class CnbKurz {
  static const _url =
      'https://www.cnb.cz/cs/financni-trhy/devizovy-trh/kurzy-devizoveho-trhu/kurzy-devizoveho-trhu/denni_kurz.txt';

  /// Rozbor řádku "EMU|euro|1|EUR|24,305".
  static double? parse(String text, String mena) {
    for (final line in text.split('\n')) {
      final c = line.trim().split('|');
      if (c.length == 5 && c[3] == mena) {
        final mnozstvi = int.tryParse(c[2]) ?? 1;
        final kurz = double.tryParse(c[4].replaceAll(',', '.'));
        if (kurz != null) return kurz / mnozstvi;
      }
    }
    return null;
  }

  /// Vrátí (kurz, je-li čerstvý). Bez internetu použije poslední uložený kurz.
  static Future<({double kurz, bool aktualni})?> kurz(String mena) async {
    if (mena == 'CZK') return (kurz: 1.0, aktualni: true);
    final prefs = await SharedPreferences.getInstance();
    try {
      final r = await http.get(Uri.parse(_url)).timeout(const Duration(seconds: 6));
      final k = r.statusCode == 200 ? parse(r.body, mena) : null;
      if (k != null) {
        await prefs.setDouble('kurz_$mena', k);
        return (kurz: k, aktualni: true);
      }
    } catch (_) {/* offline */}
    final ulozeny = prefs.getDouble('kurz_$mena');
    return ulozeny == null ? null : (kurz: ulozeny, aktualni: false);
  }

  /// Přepočet haléřů na centy cizí měny (zaokrouhleno na 0,01).
  static int prepocet(int halere, double kurz) => (halere / kurz).round();
}
