import 'package:eet_fotak/models/eet_settings.dart';
import 'package:eet_fotak/models/trzba.dart';
import 'package:eet_fotak/services/ares.dart';
import 'package:eet_fotak/services/receipt_mailer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() => initializeDateFormatting('cs_CZ'));

  test('kontrolní součet IČO', () {
    expect(isValidIco('00006947'), isTrue); // Ministerstvo financí
    expect(isValidIco('45274649'), isTrue);
    expect(isValidIco('45274648'), isFalse);
    expect(isValidIco('66666666'), isFalse); // AGROČERT – IČO jen do testů
    expect(isValidIco('1234567'), isFalse);
  });

  test('rozbor odpovědi ARES', () {
    final a = AresSubjekt.fromJson({
      'ico': '00006947',
      'obchodniJmeno': 'Ministerstvo financí',
      'dic': 'CZ00006947',
      'sidlo': {'textovaAdresa': 'Letenská 525/15, Malá Strana, 11800 Praha 1'},
      'seznamRegistraci': {'stavZdrojeDph': 'AKTIVNI'},
    });
    expect(a.nazev, 'Ministerstvo financí');
    expect(a.platceDph, isTrue);
    expect(a.sidlo, startsWith('Letenská'));
  });

  Trzba trzba() => Trzba(
        poradCis: '2027-000001',
        datTrzby: '2027-01-02T10:00:00+01:00',
        castkaHal: 25000,
        eic: 'CZ8551015704',
        idJednotky: '11',
        idPokl: 'P1',
        overeni: false,
        vytvoreno: DateTime(2027),
      );

  const osvc = EetSettings(
    nazevPoplatnika: 'AGROČERT, a.s.',
    ico: '66666666',
    adresaSidla: 'Praha',
    adresaProvozovny: 'Praha',
    eic: 'CZ8551015704',
    idJednotky: '11',
    idPokl: 'P1',
    predmetPlneni: 'Výkazy pro StB',
  );

  test('neplátce DPH: doklad o přijetí platby bez DPH a DIČ', () {
    final r = ReceiptText(trzba(), osvc);
    expect(r.typ, 'Doklad o přijetí platby');
    expect(r.text, isNot(contains('DIČ')));
    expect(r.text, contains('nejsem plátce DPH'));
    expect(r.text, isNot(contains('vč. DPH')));
  });

  test('plátce DPH: zjednodušený daňový doklad se sazbou', () {
    final r = ReceiptText(trzba(), osvc.copyWith(platceDph: true));
    expect(r.typ, 'Zjednodušený daňový doklad');
    expect(r.text, contains('DIČ CZ8551015704'));
    expect(r.text, contains('Sazba DPH: 21 %'));
  });
}
