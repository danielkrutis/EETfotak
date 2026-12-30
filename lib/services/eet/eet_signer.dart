import 'package:flutter/services.dart';

import 'x509.dart';

class CertificateInfo {
  CertificateInfo({
    required this.der,
    required this.subject,
    required this.issuer,
    required this.notBefore,
    required this.notAfter,
  });

  final Uint8List der;
  final String subject;
  final String issuer;
  final DateTime notBefore;
  final DateTime notAfter;

  /// CN pokladního certifikátu = EIČ poplatníka.
  String? get cn => RegExp(r'(?:^|,)\s*CN=([^,]+)').firstMatch(subject)?.group(1);
  String? get issuerCn =>
      RegExp(r'(?:^|,)\s*CN=([^,]+)').firstMatch(issuer)?.group(1);

  bool get platny {
    final now = DateTime.now();
    return now.isAfter(notBefore) && now.isBefore(notAfter);
  }
}

class EetSignerException implements Exception {
  EetSignerException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Podepisování zpráv klíčem z pokladního certifikátu.
abstract class EetSigner {
  Future<CertificateInfo> info(String p12Path, String password);
  Future<Uint8List> signRsaSha256(String p12Path, String password, Uint8List data);
}

/// Nativní implementace: Android KeyStore (MainActivity.kt) a iOS
/// Security.framework (AppDelegate.swift). Klíč neopouští nativní vrstvu.
class NativeEetSigner implements EetSigner {
  static const _ch = MethodChannel('cz.eetfotak/signer');

  Never _rethrow(PlatformException e) {
    if (e.code == 'P12_LOAD') {
      throw EetSignerException(
          'Certifikát nelze otevřít – zkontrolujte heslo a soubor .p12');
    }
    throw EetSignerException('Chyba podpisu: ${e.message}');
  }

  @override
  Future<CertificateInfo> info(String p12Path, String password) async {
    try {
      final m = await _ch.invokeMapMethod<String, Object?>(
          'info', {'path': p12Path, 'password': password});
      final der = m!['certificate'] as Uint8List;
      if (m['subject'] == null) {
        // iOS vrací jen DER – zbytek přečteme sami.
        final x = parseX509(der);
        return CertificateInfo(
            der: der,
            subject: x.subject,
            issuer: x.issuer,
            notBefore: x.notBefore,
            notAfter: x.notAfter);
      }
      return CertificateInfo(
        der: der,
        subject: m['subject'] as String,
        issuer: m['issuer'] as String,
        notBefore: DateTime.fromMillisecondsSinceEpoch(m['notBefore'] as int),
        notAfter: DateTime.fromMillisecondsSinceEpoch(m['notAfter'] as int),
      );
    } on PlatformException catch (e) {
      _rethrow(e);
    }
  }

  @override
  Future<Uint8List> signRsaSha256(
      String p12Path, String password, Uint8List data) async {
    try {
      final sig = await _ch.invokeMethod<Uint8List>(
          'sign', {'path': p12Path, 'password': password, 'data': data});
      return sig!;
    } on PlatformException catch (e) {
      _rethrow(e);
    }
  }
}
