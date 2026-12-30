import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/eet_settings.dart';

/// Ukládání nastavení. Hesla jsou v šifrovaném úložišti (Android Keystore),
/// certifikát se kopíruje do soukromé složky aplikace.
///
/// Na některých telefonech Keystore po restartu nedokáže data dešifrovat;
/// knihovna je pak ve výchozím stavu potichu smaže (resetOnError). Proto:
/// resetOnError vypnuté, každý zápis se ověří zpětným čtením a když
/// šifrované úložiště nefunguje, heslo se uloží do soukromých nastavení
/// aplikace (vedle certifikátu, bez zálohování – allowBackup=false).
class SettingsRepository {
  SettingsRepository({FlutterSecureStorage? secure})
      : _secure = secure ??
            const FlutterSecureStorage(
                aOptions: AndroidOptions(resetOnError: false));

  final FlutterSecureStorage _secure;
  static const _kHeslo = 'p12_heslo';
  static const _kSmtp = 'smtp_heslo';

  EetSettings? _cache;

  Future<EetSettings> load() async {
    if (_cache != null) return _cache!;
    final prefs = await SharedPreferences.getInstance();
    const d = EetSettings.vychozi;
    final path = prefs.getString('p12_path');
    _cache = EetSettings(
      nazevPoplatnika: prefs.getString('nazev') ?? d.nazevPoplatnika,
      ico: prefs.getString('ico') ?? d.ico,
      adresaSidla: prefs.getString('adresa_sidla') ?? d.adresaSidla,
      adresaProvozovny: prefs.getString('adresa_provozovny') ?? d.adresaProvozovny,
      eic: prefs.getString('eic') ?? d.eic,
      idJednotky: prefs.getString('id_jednotky') ?? d.idJednotky,
      idPokl: prefs.getString('id_pokl') ?? d.idPokl,
      p12Path: path != null && File(path).existsSync() ? path : null,
      p12Nazev: prefs.getString('p12_nazev'),
      p12Heslo: await _cti(prefs, _kHeslo),
      url: prefs.getString('url') ?? d.url,
      overovaciMod: prefs.getBool('overovaci_mod') ?? d.overovaciMod,
      qrUcet: prefs.getString('qr_ucet') ?? d.qrUcet,
      qrMena: prefs.getString('qr_mena') ?? d.qrMena,
      qrZprava: prefs.getString('qr_zprava') ?? d.qrZprava,
      emailFirmy: prefs.getString('email_firmy') ?? d.emailFirmy,
      emailKopie: prefs.getBool('email_kopie') ?? d.emailKopie,
      smtpServer: prefs.getString('smtp_server') ?? d.smtpServer,
      smtpPort: prefs.getInt('smtp_port') ?? d.smtpPort,
      smtpHeslo: await _cti(prefs, _kSmtp),
      predmetPlneni: prefs.getString('predmet_plneni') ?? d.predmetPlneni,
      sazbaDph: prefs.getInt('sazba_dph') ?? d.sazbaDph,
      platceDph: prefs.getBool('platce_dph') ?? d.platceDph,
    );
    return _cache!;
  }

  Future<void> save(EetSettings s) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('nazev', s.nazevPoplatnika);
    await prefs.setString('ico', s.ico);
    await prefs.setString('adresa_sidla', s.adresaSidla);
    await prefs.setString('adresa_provozovny', s.adresaProvozovny);
    await prefs.setString('eic', s.eic);
    await prefs.setString('id_jednotky', s.idJednotky);
    await prefs.setString('id_pokl', s.idPokl);
    if (s.p12Path != null) {
      await prefs.setString('p12_path', s.p12Path!);
      await prefs.setString('p12_nazev', s.p12Nazev ?? p.basename(s.p12Path!));
    } else {
      await prefs.remove('p12_path');
      await prefs.remove('p12_nazev');
    }
    await prefs.setString('url', s.url);
    await prefs.setBool('overovaci_mod', s.overovaciMod);
    await prefs.setString('qr_ucet', s.qrUcet);
    await prefs.setString('qr_mena', s.qrMena);
    await prefs.setString('qr_zprava', s.qrZprava);
    await prefs.setString('email_firmy', s.emailFirmy);
    await prefs.setBool('email_kopie', s.emailKopie);
    await prefs.setString('smtp_server', s.smtpServer);
    await prefs.setInt('smtp_port', s.smtpPort);
    await _zapis(prefs, _kSmtp, s.smtpHeslo);
    await prefs.setString('predmet_plneni', s.predmetPlneni);
    await prefs.setInt('sazba_dph', s.sazbaDph);
    await prefs.setBool('platce_dph', s.platceDph);
    await _zapis(prefs, _kHeslo, s.p12Heslo);
    _cache = s;
  }

  static String _zaloha(String key) => '${key}_zaloha';

  Future<String> _cti(SharedPreferences prefs, String key) async {
    String? v;
    try {
      v = await _secure.read(key: key);
    } catch (_) {
      v = null; // Keystore selhal – použijeme zálohu
    }
    if (v != null && v.isNotEmpty) return v;
    return prefs.getString(_zaloha(key)) ?? '';
  }

  Future<void> _zapis(SharedPreferences prefs, String key, String value) async {
    var ok = false;
    try {
      await _secure.write(key: key, value: value);
      ok = await _secure.read(key: key) == value;
    } catch (_) {
      ok = false;
    }
    if (ok) {
      await prefs.remove(_zaloha(key));
    } else {
      await prefs.setString(_zaloha(key), value);
    }
  }

  /// Uloží vybraný certifikát do soukromé složky aplikace a vrátí cestu.
  Future<String> importCertificate(Uint8List bytes) async {
    final dir = Directory(
        p.join((await getApplicationSupportDirectory()).path, 'cert'));
    await dir.create(recursive: true);
    final file = File(p.join(dir.path, 'pokladni_certifikat.p12'));
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }
}
