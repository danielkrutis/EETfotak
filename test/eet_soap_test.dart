import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:eet_fotak/services/eet/eet_format.dart';
import 'package:eet_fotak/services/eet/eet_soap.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pointycastle/asn1.dart';
import 'package:pointycastle/export.dart';
import 'package:xml/xml.dart';

/// Veřejný klíč RSA z X.509 certifikátu (DER).
RSAPublicKey publicKeyFromCert(Uint8List der) {
  final cert = ASN1Parser(der).nextObject() as ASN1Sequence;
  final tbs = cert.elements![0] as ASN1Sequence;
  // tbsCertificate: [0]version, serial, sigAlg, issuer, validity, subject, spki
  final spki = tbs.elements![6] as ASN1Sequence;
  final bits = spki.elements![1] as ASN1BitString;
  final rsa = ASN1Parser(Uint8List.fromList(bits.stringValues!)).nextObject()
      as ASN1Sequence;
  return RSAPublicKey((rsa.elements![0] as ASN1Integer).integer!,
      (rsa.elements![1] as ASN1Integer).integer!);
}

bool verifyRsaSha256(RSAPublicKey key, Uint8List data, Uint8List sig) {
  final v = RSASigner(SHA256Digest(), '0609608648016503040201')
    ..init(false, PublicKeyParameter<RSAPublicKey>(key));
  return v.verifySignature(data, RSASignature(sig));
}

Map<String, String> attrsOf(XmlElement e) =>
    {for (final a in e.attributes) a.name.qualified: a.value};

void main() {
  final sample =
      File('test/fixtures/CZ00000019.eet.v4.req.xml').readAsStringSync();
  final doc = XmlDocument.parse(sample);
  XmlElement el(String local) =>
      doc.descendantElements.firstWhere((e) => e.name.local == local);

  final bodyId = el('Body').getAttribute('wsu:Id')!;
  final hl = attrsOf(el('Hlavicka'));
  final data = attrsOf(el('Data'));
  final expectedDigest = el('DigestValue').innerText;
  final signatureValue = base64.decode(el('SignatureValue').innerText);
  final certDer = base64.decode(el('BinarySecurityToken').innerText);

  test('kanonický Body odpovídá DigestValue vzorové zprávy FS', () {
    expect(sha256B64(canonicalBody(bodyId, hl, data)), expectedDigest);
  });

  test('kanonický SignedInfo ověří podpis vzorové zprávy FS', () {
    final si = canonicalSignedInfo(bodyId, expectedDigest);
    expect(
        verifyRsaSha256(publicKeyFromCert(certDer),
            Uint8List.fromList(utf8.encode(si)), signatureValue),
        isTrue);
  });

  test('vlastní podepsaná obálka je platné XML a podpis sedí', () async {
    final rnd = FortunaRandom()
      ..seed(KeyParameter(Uint8List.fromList(
          List.generate(32, (_) => Random.secure().nextInt(256)))));
    final gen = RSAKeyGenerator()
      ..init(ParametersWithRandom(
          RSAKeyGeneratorParameters(BigInt.from(65537), 2048, 64), rnd));
    final pair = gen.generateKeyPair();
    final priv = pair.privateKey;
    final pub = pair.publicKey;

    final req = EetRequest(
      uuidZpravy: 'b3a09b52-7c87-4014-a496-4c7a53cf9125',
      datOdesl: '2027-01-08T21:19:40+01:00',
      prvniZaslani: true,
      eicPopl: 'CZ66666666',
      idJednotky: '11',
      idPokl: 'POKLADNA-1',
      poradCis: '2027-000001',
      datTrzby: '2027-01-08T21:19:00+01:00',
      celkTrzba: formatCastka(25050),
    );
    final env = await buildSignedEnvelope(
      request: req,
      certificateDer: certDer,
      idSuffix: 'TEST1',
      sign: (d) async {
        final s = RSASigner(SHA256Digest(), '0609608648016503040201')
          ..init(true, PrivateKeyParameter<RSAPrivateKey>(priv));
        return s.generateSignature(d).bytes;
      },
    );
    final d = XmlDocument.parse(env);
    XmlElement e(String l) =>
        d.descendantElements.firstWhere((x) => x.name.local == l);
    expect(e('Data').getAttribute('celk_trzba'), '250.50');
    expect(e('Data').getAttribute('eic_poverujiciho'), isNull);
    expect(e('Hlavicka').getAttribute('overeni'), 'false');
    // Digest v obálce odpovídá kanonickému Body.
    expect(
        e('DigestValue').innerText,
        sha256B64(canonicalBody('id-TEST1', attrsOf(e('Hlavicka')),
            attrsOf(e('Data')))));
    final si = canonicalSignedInfo('id-TEST1', e('DigestValue').innerText);
    expect(
        verifyRsaSha256(pub, Uint8List.fromList(utf8.encode(si)),
            base64.decode(e('SignatureValue').innerText)),
        isTrue);
    expect(utf8.encode(env).length, lessThan(12 * 1024));
  });

  group('parseOdpoved', () {
    test('potvrzení z playgroundu s varováním', () {
      final o = parseOdpoved('''
<soapenv:Envelope xmlns:soapenv="http://schemas.xmlsoap.org/soap/envelope/"><soapenv:Body>
<tns:Odpoved xmlns:tns="http://fs.gov.cz/eet/schema/v4">
 <tns:Hlavicka uuid_zpravy="123e4567-e89b-42d3-a456-426655440000" dat_prij="2027-03-04T18:25:21+01:00" />
 <tns:Potvrzeni pok="987a6be5-6af5-44f3-b4fc-987654321000-ff" test="true" />
 <tns:Varovani kod_varov="1"> EIC poplatnika v datove zprave se neshoduje s EIC
 v certifikatu </tns:Varovani>
</tns:Odpoved></soapenv:Body></soapenv:Envelope>''');
      expect(o.potvrzeno, isTrue);
      expect(o.pok, '987a6be5-6af5-44f3-b4fc-987654321000-ff');
      expect(o.test, isTrue);
      expect(o.varovani.single.kod, 1);
      expect(o.varovani.single.text,
          'EIC poplatnika v datove zprave se neshoduje s EIC v certifikatu');
    });

    test('dočasná chyba -1', () {
      final o = parseOdpoved('''
<tns:Odpoved xmlns:tns="http://fs.gov.cz/eet/schema/v4">
 <tns:Hlavicka dat_odmit="2027-03-04T18:25:21+01:00" />
 <tns:Chyba kod="-1">Docasna technicka chyba zpracovani</tns:Chyba>
</tns:Odpoved>''');
      expect(o.potvrzeno, isFalse);
      expect(o.docasnaChyba, isTrue);
    });
  });

  group('formát', () {
    test('částky', () {
      expect(formatCastka(0), '0.00');
      expect(formatCastka(-5), '-0.05');
      expect(formatCastka(123450), '1234.50');
      expect(parseCastkaInput('1 234,5'), 123450);
      expect(parseCastkaInput('99'), 9900);
      expect(parseCastkaInput('12,345'), isNull);
    });
    test('datum a čas', () {
      expect(formatEetDateTime(DateTime(2027, 1, 9, 4, 25, 28)),
          matches(RegExp(r'^2027-01-09T04:25:28[+-]\d\d:\d\d$')));
    });
  });
}
