import 'dart:convert';
import 'dart:typed_data';

import 'package:pointycastle/asn1.dart';

/// Minimální čtení X.509 certifikátu (subjekt, vydavatel, platnost) z DER.
/// Používá se na iOS, kde Security.framework tyto údaje veřejně nevydá.
class X509Udaje {
  X509Udaje(this.subject, this.issuer, this.notBefore, this.notAfter);
  final String subject;
  final String issuer;
  final DateTime notBefore;
  final DateTime notAfter;
}

const _oidNames = {
  '2.5.4.3': 'CN',
  '2.5.4.6': 'C',
  '2.5.4.7': 'L',
  '2.5.4.8': 'ST',
  '2.5.4.10': 'O',
  '2.5.4.11': 'OU',
  '2.5.4.13': 'OID.2.5.4.13',
  '2.5.4.97': 'OID.2.5.4.97',
};

X509Udaje parseX509(Uint8List der) {
  final cert = ASN1Parser(der).nextObject() as ASN1Sequence;
  final tbs = cert.elements![0] as ASN1Sequence;
  final e = tbs.elements!;
  // [0] verze je nepovinná (explicitně tagovaná)
  var i = (e[0].tag == 0xA0) ? 1 : 0;
  i += 2; // sériové číslo, algoritmus podpisu
  final issuer = _name(e[i] as ASN1Sequence);
  final validity = e[i + 1] as ASN1Sequence;
  final subject = _name(e[i + 2] as ASN1Sequence);
  return X509Udaje(subject, issuer, _time(validity.elements![0]), _time(validity.elements![1]));
}

String _name(ASN1Sequence seq) {
  final parts = <String>[];
  for (final rdn in seq.elements!) {
    for (final atv in (rdn as ASN1Set).elements!) {
      final pair = (atv as ASN1Sequence).elements!;
      final oid = (pair[0] as ASN1ObjectIdentifier).objectIdentifierAsString ?? '?';
      parts.add('${_oidNames[oid] ?? 'OID.$oid'}=${_text(pair[1])}');
    }
  }
  // stejné pořadí jako X500Principal.getName() na Androidu (od nejkonkrétnějšího)
  return parts.reversed.join(',');
}

String _text(ASN1Object o) {
  final v = o.valueBytes ?? Uint8List(0);
  if (o.tag == 0x1E) {
    // BMPString (UTF-16BE)
    final codes = <int>[for (var k = 0; k + 1 < v.length; k += 2) (v[k] << 8) | v[k + 1]];
    return String.fromCharCodes(codes);
  }
  return utf8.decode(v, allowMalformed: true);
}

DateTime _time(ASN1Object o) {
  final s = ascii.decode(o.valueBytes!);
  if (o.tag == 0x17) {
    // UTCTime YYMMDDHHMMSSZ
    final yy = int.parse(s.substring(0, 2));
    return DateTime.utc(yy < 50 ? 2000 + yy : 1900 + yy, int.parse(s.substring(2, 4)),
        int.parse(s.substring(4, 6)), int.parse(s.substring(6, 8)),
        int.parse(s.substring(8, 10)), int.parse(s.substring(10, 12)));
  }
  // GeneralizedTime YYYYMMDDHHMMSSZ
  return DateTime.utc(int.parse(s.substring(0, 4)), int.parse(s.substring(4, 6)),
      int.parse(s.substring(6, 8)), int.parse(s.substring(8, 10)),
      int.parse(s.substring(10, 12)), int.parse(s.substring(12, 14)));
}
