/// Sestavení a podpis SOAP zprávy EET 2.0 (rozhraní v4.1) a rozbor odpovědi.
///
/// Zpráva se skládá přímo v kanonickém tvaru (Exclusive XML Canonicalization),
/// takže podepisované bajty jsou totožné s odesílanými. Struktura odpovídá
/// vzorové zprávě Finanční správy (CZ00000019.eet.v4.req.xml):
/// WS-Security BinarySecurityToken + XML-DSig rsa-sha256, digest sha256 nad
/// `<soapenv:Body>`.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:xml/xml.dart';

class EetNs {
  static const soapenv = 'http://schemas.xmlsoap.org/soap/envelope/';
  static const v4 = 'http://fs.gov.cz/eet/schema/v4';
  static const wsse =
      'http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-wssecurity-secext-1.0.xsd';
  static const wsu =
      'http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-wssecurity-utility-1.0.xsd';
  static const ds = 'http://www.w3.org/2000/09/xmldsig#';
  static const excC14n = 'http://www.w3.org/2001/10/xml-exc-c14n#';
  static const rsaSha256 = 'http://www.w3.org/2001/04/xmldsig-more#rsa-sha256';
  static const sha256 = 'http://www.w3.org/2001/04/xmlenc#sha256';
  static const base64Binary =
      'http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-soap-message-security-1.0#Base64Binary';
  static const x509v3 =
      'http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-x509-token-profile-1.0#X509v3';
}

const soapAction = 'http://fs.gov.cz/eet/OdeslaniTrzby';

/// Obsah elementu `<Trzba>`: atributy Hlavicka a Data přesně podle XSD.
class EetRequest {
  EetRequest({
    required this.uuidZpravy,
    required this.datOdesl,
    required this.prvniZaslani,
    this.overeni = false,
    required this.eicPopl,
    required this.idJednotky,
    required this.idPokl,
    required this.poradCis,
    required this.datTrzby,
    required this.celkTrzba,
    this.eicPoverujiciho,
  });

  final String uuidZpravy;
  final String datOdesl;
  final bool prvniZaslani;
  final bool overeni;
  final String eicPopl;
  final String idJednotky;
  final String idPokl;
  final String poradCis;
  final String datTrzby;
  final String celkTrzba;
  final String? eicPoverujiciho;

  Map<String, String> get hlavicka => {
        'dat_odesl': datOdesl,
        'overeni': overeni ? 'true' : 'false',
        'prvni_zaslani': prvniZaslani ? 'true' : 'false',
        'uuid_zpravy': uuidZpravy,
      };

  /// Prázdné nepovinné položky se do zprávy nesmí uvádět (kap. 3.3.2).
  Map<String, String> get data => {
        'celk_trzba': celkTrzba,
        'dat_trzby': datTrzby,
        'eic_popl': eicPopl,
        if (eicPoverujiciho != null && eicPoverujiciho!.isNotEmpty)
          'eic_poverujiciho': eicPoverujiciho!,
        'id_jednotky': idJednotky,
        'id_pokl': idPokl,
        'porad_cis': poradCis,
      };
}

/// Escapování hodnoty atributu dle C14N.
String _attrEsc(String v) => v
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('"', '&quot;')
    .replaceAll('\t', '&#x9;')
    .replaceAll('\n', '&#xA;')
    .replaceAll('\r', '&#xD;');

/// Nekvalifikované atributy v kanonickém pořadí (podle jména).
String _attrs(Map<String, String> m) {
  final keys = m.keys.toList()..sort();
  return keys.map((k) => ' $k="${_attrEsc(m[k]!)}"').join();
}

/// Kanonický tvar `<soapenv:Body>` (exc-c14n, InclusiveNamespaces "v4").
String canonicalBody(String bodyId, Map<String, String> hlavicka,
        Map<String, String> data) =>
    '<soapenv:Body xmlns:soapenv="${EetNs.soapenv}" xmlns:v4="${EetNs.v4}" '
    'xmlns:wsu="${EetNs.wsu}" wsu:Id="${_attrEsc(bodyId)}">'
    '<v4:Trzba>'
    '<v4:Hlavicka${_attrs(hlavicka)}></v4:Hlavicka>'
    '<v4:Data${_attrs(data)}></v4:Data>'
    '</v4:Trzba>'
    '</soapenv:Body>';

/// Kanonický tvar `<ds:SignedInfo>` (exc-c14n, InclusiveNamespaces "soapenv v4").
String canonicalSignedInfo(String bodyId, String digestB64) =>
    '<ds:SignedInfo xmlns:ds="${EetNs.ds}" xmlns:soapenv="${EetNs.soapenv}" '
    'xmlns:v4="${EetNs.v4}">'
    '<ds:CanonicalizationMethod Algorithm="${EetNs.excC14n}">'
    '<ec:InclusiveNamespaces xmlns:ec="${EetNs.excC14n}" PrefixList="soapenv v4">'
    '</ec:InclusiveNamespaces></ds:CanonicalizationMethod>'
    '<ds:SignatureMethod Algorithm="${EetNs.rsaSha256}"></ds:SignatureMethod>'
    '<ds:Reference URI="#${_attrEsc(bodyId)}">'
    '<ds:Transforms><ds:Transform Algorithm="${EetNs.excC14n}">'
    '<ec:InclusiveNamespaces xmlns:ec="${EetNs.excC14n}" PrefixList="v4">'
    '</ec:InclusiveNamespaces></ds:Transform></ds:Transforms>'
    '<ds:DigestMethod Algorithm="${EetNs.sha256}"></ds:DigestMethod>'
    '<ds:DigestValue>$digestB64</ds:DigestValue>'
    '</ds:Reference>'
    '</ds:SignedInfo>';

String sha256B64(String s) =>
    base64.encode(sha256.convert(utf8.encode(s)).bytes);

typedef RsaSha256Signer = Future<Uint8List> Function(Uint8List data);

/// Sestaví kompletní podepsanou SOAP obálku.
Future<String> buildSignedEnvelope({
  required EetRequest request,
  required Uint8List certificateDer,
  required RsaSha256Signer sign,
  required String idSuffix,
}) async {
  final bodyId = 'id-$idSuffix';
  final tokenId = 'X509-$idSuffix';
  final body = canonicalBody(bodyId, request.hlavicka, request.data);
  final signedInfo = canonicalSignedInfo(bodyId, sha256B64(body));
  final signature = await sign(Uint8List.fromList(utf8.encode(signedInfo)));

  return '<soapenv:Envelope xmlns:soapenv="${EetNs.soapenv}" xmlns:v4="${EetNs.v4}">'
      '<soapenv:Header>'
      '<wsse:Security xmlns:wsse="${EetNs.wsse}" xmlns:wsu="${EetNs.wsu}">'
      '<wsse:BinarySecurityToken EncodingType="${EetNs.base64Binary}" '
      'ValueType="${EetNs.x509v3}" wsu:Id="$tokenId">'
      '${base64.encode(certificateDer)}</wsse:BinarySecurityToken>'
      '<ds:Signature xmlns:ds="${EetNs.ds}" Id="SIG-$idSuffix">'
      '$signedInfo'
      '<ds:SignatureValue>${base64.encode(signature)}</ds:SignatureValue>'
      '<ds:KeyInfo Id="KI-$idSuffix">'
      '<wsse:SecurityTokenReference wsu:Id="STR-$idSuffix">'
      '<wsse:Reference URI="#$tokenId" ValueType="${EetNs.x509v3}"/>'
      '</wsse:SecurityTokenReference></ds:KeyInfo>'
      '</ds:Signature>'
      '</wsse:Security>'
      '</soapenv:Header>'
      '$body'
      '</soapenv:Envelope>';
}

/// Rozebraná odpověď `<Odpoved>` (potvrzení nebo chyba).
class EetOdpoved {
  EetOdpoved({
    this.uuidZpravy,
    this.datPrij,
    this.datOdmit,
    this.pok,
    this.chybaKod,
    this.chybaText,
    this.test = false,
    this.varovani = const [],
    this.transactionId,
  });

  final String? uuidZpravy;
  final String? datPrij;
  final String? datOdmit;
  final String? pok;
  final int? chybaKod;
  final String? chybaText;
  final bool test;
  final List<EetVarovani> varovani;
  final String? transactionId;

  bool get potvrzeno => pok != null;

  /// Kód 0 = zpráva v ověřovacím módu zpracována bez chyb.
  bool get overenoOk => chybaKod == 0;

  /// Záporné kódy (-1 = dočasná technická chyba) => odeslat znovu později.
  bool get docasnaChyba => chybaKod != null && chybaKod! < 0;
}

class EetVarovani {
  const EetVarovani(this.kod, this.text);
  final int kod;
  final String text;
  @override
  String toString() => '$kod: $text';
}

class EetResponseFormatException implements Exception {
  EetResponseFormatException(this.message);
  final String message;
  @override
  String toString() => message;
}

String _norm(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();

bool _bool(String? v) => v == 'true' || v == '1';

EetOdpoved parseOdpoved(String xmlText, {String? transactionId}) {
  final XmlDocument doc;
  try {
    doc = XmlDocument.parse(xmlText);
  } on XmlException catch (e) {
    throw EetResponseFormatException('Odpověď není platné XML: ${e.message}');
  }
  final odp = doc.descendantElements
      .where((e) => e.name.local == 'Odpoved')
      .firstOrNull;
  if (odp == null) {
    final fault = doc.descendantElements
        .where((e) => e.name.local == 'faultstring')
        .firstOrNull;
    throw EetResponseFormatException(fault != null
        ? 'SOAP Fault: ${_norm(fault.innerText)}'
        : 'Odpověď neobsahuje element Odpoved');
  }
  XmlElement? child(String n) =>
      odp.childElements.where((e) => e.name.local == n).firstOrNull;

  final hl = child('Hlavicka');
  final potv = child('Potvrzeni');
  final chyba = child('Chyba');
  final varovani = odp.childElements
      .where((e) => e.name.local == 'Varovani')
      .map((e) => EetVarovani(
          int.tryParse(e.getAttribute('kod_varov') ?? '') ?? 0,
          _norm(e.innerText)))
      .toList();

  return EetOdpoved(
    uuidZpravy: hl?.getAttribute('uuid_zpravy'),
    datPrij: hl?.getAttribute('dat_prij'),
    datOdmit: hl?.getAttribute('dat_odmit'),
    pok: potv?.getAttribute('pok'),
    chybaKod:
        chyba != null ? int.tryParse(chyba.getAttribute('kod') ?? '') : null,
    chybaText: chyba != null ? _norm(chyba.innerText) : null,
    test: _bool(potv?.getAttribute('test') ?? chyba?.getAttribute('test')),
    varovani: varovani,
    transactionId: transactionId,
  );
}
