import 'package:eet_fotak/services/cnb_kurz.dart';
import 'package:flutter_test/flutter_test.dart';

const _vzor = '''18.12.2026 #245
země|měna|množství|kód|kurz
EMU|euro|1|EUR|24,305
Japonsko|jen|100|JPY|15,512
''';

void main() {
  test('kurz ČNB z denního lístku', () {
    expect(CnbKurz.parse(_vzor, 'EUR'), closeTo(24.305, 1e-9));
    expect(CnbKurz.parse(_vzor, 'JPY'), closeTo(0.15512, 1e-9));
    expect(CnbKurz.parse(_vzor, 'USD'), isNull);
  });

  test('přepočet Kč na eura', () {
    expect(CnbKurz.prepocet(51550, 24.305), 2121); // 515,50 Kč = 21,21 €
  });
}
