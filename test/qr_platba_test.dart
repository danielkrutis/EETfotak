import 'package:eet_fotak/services/qr_platba.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('české číslo účtu -> IBAN (vzor ČNB)', () {
    expect(parseUcet('19-2000145399/0800'), 'CZ6508000000192000145399');
    expect(parseUcet(' 19-2000145399 / 0800 '), 'CZ6508000000192000145399');
  });

  test('IBAN se přijme i s mezerami', () {
    expect(parseUcet('cz65 0800 0000 1920 0014 5399'), 'CZ6508000000192000145399');
  });

  test('překlep v čísle účtu nebo IBANu se odmítne', () {
    expect(parseUcet('19-2000145398/0800'), isNull); // mod 11
    expect(parseUcet('CZ6508000000192000145398'), isNull); // mod 97
    expect(parseUcet('2000145399'), isNull); // chybí kód banky
  });

  test('SPAYD řetězec', () {
    expect(
      spayd(
        iban: 'CZ6508000000192000145399',
        castkaHal: 51550,
        variabilniSymbol: '2612201042',
        zprava: 'Výkazy pro StB*',
        prijemce: 'AGROČERT, a.s.',
      ),
      'SPD*1.0*ACC:CZ6508000000192000145399*AM:515.50*CC:CZK'
      '*RN:AGROCERT, a.s.*X-VS:2612201042*MSG:Vykazy pro StB',
    );
  });

  test('VS z času má 10 číslic', () {
    expect(vsZCasu(DateTime(2026, 12, 20, 10, 42)), '2612201042');
  });
}
