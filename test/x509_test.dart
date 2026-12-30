import 'dart:io';

import 'package:eet_fotak/services/eet/eet_signer.dart';
import 'package:eet_fotak/services/eet/x509.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('X.509 z DER (iOS cesta): CN, vydavatel a platnost testovacího certifikátu', () {
    final der = File('test/fixtures/CZ00000019.cer').readAsBytesSync();
    final x = parseX509(der);
    final info = CertificateInfo(
        der: der, subject: x.subject, issuer: x.issuer, notBefore: x.notBefore, notAfter: x.notAfter);
    expect(info.cn, 'CZ00000019');
    expect(info.issuerCn, startsWith('playground EETv2'));
    expect(x.notBefore, DateTime.utc(2026, 5, 13, 9, 40, 23));
    expect(x.notAfter.year, 2027);
  });
}
