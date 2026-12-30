import 'package:eet_fotak/services/receipt_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 19, 15, 0);

  test('K ÚHRADĚ má přednost před mezisoučty a DPH', () {
    final r = parseReceipt([
      'AGROČERT, a.s.',
      'Hlavní 1, Praha',
      'Datum: 19.12.2026 14:32',
      'Výkazy pro StB  2x  180,00   360,00',
      'Skartace svazku             95,50',
      'Mezisoučet                 455,50',
      'Základ DPH 21%              376,45',
      'DPH 21 %                     79,05',
      'CELKEM BEZ DPH              376,45',
      'K ÚHRADĚ                  455,50 Kč',
      'Hotově                    500,00',
      'Vráceno                    44,50',
    ], now: now);
    expect(r.castkaHal, 45550);
    expect(r.datum, DateTime(2026, 12, 19, 14, 32));
  });

  test('OCR bez diakritiky a částka na dalším řádku', () {
    final r = parseReceipt([
      'CELKEM',
      '1 245,00',
      '18. 12. 26',
      '09:15:02',
    ], now: now);
    expect(r.castkaHal, 124500);
    expect(r.datum, DateTime(2026, 12, 18, 9, 15, 2));
  });

  test('SUMA s tečkou a tisícovou tečkou', () {
    expect(parseReceipt(['SUMA  CZK 1.350,90'], now: now).castkaHal, 135090);
    expect(parseReceipt(['Suma: 89.00'], now: now).castkaHal, 8900);
  });

  test('záloha: nejvyšší částka s desetinnou čárkou; datum není částka', () {
    final r = parseReceipt([
      '19.12.2026',
      'Prani 120,00',
      'Suseni 60,00',
      '180,00',
      'Tel. 777 117 761',
    ], now: now);
    expect(r.castkaHal, 18000);
    expect(r.zdroj, 'nejvyšší částka');
  });

  test('ISO datum a celé koruny 250,-', () {
    final r = parseReceipt(['2026-12-19 08:05', 'Celkem 250,-'], now: now);
    expect(r.castkaHal, 25000);
    expect(r.datum, DateTime(2026, 12, 19, 8, 5));
  });

  test('nic nenalezeno', () {
    final r = parseReceipt(['Děkujeme za návštěvu'], now: now);
    expect(r.castkaHal, isNull);
    expect(r.datum, isNull);
  });
}
