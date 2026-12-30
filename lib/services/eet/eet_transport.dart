import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../../models/eet_settings.dart';
import 'eet_signer.dart';
import 'eet_soap.dart';

/// Chyba spojení (bez internetu, timeout, HTTP chyba bez odpovědi EET).
/// Tržba zůstává ve frontě a odešle se později.
class EetConnectionException implements Exception {
  EetConnectionException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Rozhraní pro jedno odeslání datové zprávy do systému EET.
abstract class EetTransport {
  Future<EetOdpoved> odeslat(EetRequest request, EetSettings settings);
}

/// SOAP 1.1 / HTTPS transport pro EET 2.0 (Playground i produkce).
class SoapEetTransport implements EetTransport {
  SoapEetTransport({
    required this.signer,
    http.Client? client,
    this.timeout = const Duration(seconds: 10),
  }) : _client = client ?? http.Client();

  final EetSigner signer;
  final http.Client _client;
  final Duration timeout;

  @override
  Future<EetOdpoved> odeslat(EetRequest request, EetSettings s) async {
    final cert = await signer.info(s.p12Path!, s.p12Heslo);
    final envelope = await buildSignedEnvelope(
      request: request,
      certificateDer: cert.der,
      idSuffix: const Uuid().v4().replaceAll('-', '').toUpperCase(),
      sign: (data) => signer.signRsaSha256(s.p12Path!, s.p12Heslo, data),
    );

    final http.Response resp;
    try {
      resp = await _client
          .post(
            Uri.parse(s.url),
            headers: {
              'Content-Type': 'text/xml; charset=utf-8',
              'SOAPAction': '"$soapAction"',
            },
            body: utf8.encode(envelope),
          )
          .timeout(timeout);
    } on TimeoutException {
      throw EetConnectionException('Vypršel časový limit spojení');
    } on SocketException catch (e) {
      throw EetConnectionException('Bez spojení: ${e.message}');
    } on HandshakeException catch (e) {
      throw EetConnectionException('Chyba TLS: ${e.message}');
    } on http.ClientException catch (e) {
      throw EetConnectionException('Chyba spojení: ${e.message}');
    }

    final txId = resp.headers['x-global-transaction-id'];
    final text = utf8.decode(resp.bodyBytes, allowMalformed: true);
    try {
      return parseOdpoved(text, transactionId: txId);
    } on EetResponseFormatException catch (e) {
      // Bez elementu Odpoved: brána / výpadek / odmítnutí na vstupu.
      throw EetConnectionException('HTTP ${resp.statusCode}: ${e.message}');
    }
  }
}
