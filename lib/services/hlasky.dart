import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

/// Odlehčené hlášky na obrazovce při odesílání do EET.
/// Jen v aplikaci – do dokladů ani e-mailů zákazníkům se nikdy nedostanou.
const hlasky = [
  'Posílám paní ministryni Schillerové… ať má radost',
  'Účtenka letí do Prahy, na ministerstvu už si brousí tužku',
  'Hlásím státu: zase se pracovalo',
  'Paní ministryně, tady to máte – i s aviváží',
  'Doručuji tržbu státu, ať má na další formuláře',
  'Daně posíláme, prádlo si necháváme',
  'EET 2.0 – protože 1.0 nebylo dost otravné',
  'Finanční správa se třese blahem…',
  'Odesílám… paní Schillerová počítá každou korunu',
  'Ministerstvo financí děkuje za příspěvek na kafe',
  'Sušíme prádlo, stát suší naše peníze',
  'Ještě chvilku, úředník si nasazuje brýle',
  'Odesílám příspěvek na pávy…',
  'Posíláme Babišovi na tousty',
  'Tahle tržba půjde na krmení pávů na Čapím hnízdě',
  'Babiš děkuje, toustovač už hřeje',
  'Na šunku do toustu to snad bude',
  'Pávi hlásí: díky, podnikateli!',
  'Paní Schillerová přepočítává, kolik je to toustů',
];

String nahodnaHlaska([Random? r]) => hlasky[(r ?? Random()).nextInt(hlasky.length)];

const _klic = 'hlasky_zapnute';

Future<bool> hlaskyZapnute() async =>
    (await SharedPreferences.getInstance()).getBool(_klic) ?? true;

Future<void> nastavHlasky(bool v) async =>
    (await SharedPreferences.getInstance()).setBool(_klic, v);
