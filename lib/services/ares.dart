import 'dart:convert';

import 'package:http/http.dart' as http;

/// Údaje o podnikateli z veřejného registru ARES (Ministerstvo financí).
class AresSubjekt {
  const AresSubjekt({
    required this.ico,
    required this.nazev,
    required this.sidlo,
    this.dic,
    required this.platceDph,
  });

  final String ico;
  final String nazev;
  final String sidlo;
  final String? dic;
  final bool platceDph;

  /// Rozbor odpovědi REST API ARES (ekonomicke-subjekty/{ico}).
  factory AresSubjekt.fromJson(Map<String, dynamic> j) {
    final reg = j['seznamRegistraci'] as Map<String, dynamic>? ?? const {};
    final dph = reg['stavZdrojeDph'] as String?;
    return AresSubjekt(
      ico: j['ico'] as String,
      nazev: (j['obchodniJmeno'] as String? ?? '').trim(),
      sidlo: ((j['sidlo'] as Map<String, dynamic>?)?['textovaAdresa'] as String? ?? '').trim(),
      dic: j['dic'] as String?,
      platceDph: dph == 'AKTIVNI',
    );
  }
}

class AresException implements Exception {
  AresException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// IČO: 8 číslic, kontrolní součet mod 11.
bool isValidIco(String ico) {
  final v = ico.trim();
  if (!RegExp(r'^\d{8}$').hasMatch(v)) return false;
  var sum = 0;
  for (var i = 0; i < 7; i++) {
    sum += int.parse(v[i]) * (8 - i);
  }
  final c = (11 - sum % 11) % 10;
  return c == int.parse(v[7]);
}

/// Dotaz do ARES. Posílá se jen zadané IČO – nic jiného z aplikace neodchází.
Future<AresSubjekt> nactiZAres(String ico, {http.Client? client}) async {
  final c = client ?? http.Client();
  try {
    final r = await c
        .get(Uri.parse(
            'https://ares.gov.cz/ekonomicke-subjekty-v-be/rest/ekonomicke-subjekty/${ico.trim()}'))
        .timeout(const Duration(seconds: 10));
    if (r.statusCode == 404) throw AresException('IČO ${ico.trim()} v ARES není');
    if (r.statusCode != 200) throw AresException('ARES neodpovídá (HTTP ${r.statusCode})');
    return AresSubjekt.fromJson(
        jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>);
  } on AresException {
    rethrow;
  } catch (e) {
    throw AresException('ARES se nepodařilo načíst – zkontrolujte internet');
  } finally {
    if (client == null) c.close();
  }
}
