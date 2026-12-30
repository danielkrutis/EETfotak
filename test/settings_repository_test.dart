import 'package:eet_fotak/models/eet_settings.dart';
import 'package:eet_fotak/services/settings_repository.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Keystore, který jako na některých telefonech data "zapomene" / hází chyby.
class _RozbityKeystore extends FlutterSecureStorage {
  const _RozbityKeystore();
  @override
  Future<void> write({required String key, required String? value, AppleOptions? iOptions,
      AndroidOptions? aOptions, LinuxOptions? lOptions, WebOptions? webOptions,
      AppleOptions? mOptions, WindowsOptions? wOptions}) async {}
  @override
  Future<String?> read({required String key, AppleOptions? iOptions, AndroidOptions? aOptions,
      LinuxOptions? lOptions, WebOptions? webOptions, AppleOptions? mOptions,
      WindowsOptions? wOptions}) async => throw Exception('BadPaddingException');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('heslo přežije restart i s nefunkčním Keystore', () async {
    SharedPreferences.setMockInitialValues({});
    await SettingsRepository(secure: const _RozbityKeystore()).save(
        EetSettings.vychozi.copyWith(p12Heslo: 'tajne123', smtpHeslo: 'smtp456'));
    // "restart" = nová instance bez cache
    final s = await SettingsRepository(secure: const _RozbityKeystore()).load();
    expect(s.p12Heslo, 'tajne123');
    expect(s.smtpHeslo, 'smtp456');
  });

  test('neúplné nastavení (bez ID provozovny) se uloží', () async {
    SharedPreferences.setMockInitialValues({});
    await SettingsRepository(secure: const _RozbityKeystore())
        .save(EetSettings.vychozi.copyWith(idJednotky: '', qrUcet: '19-2000145399/0800'));
    final s = await SettingsRepository(secure: const _RozbityKeystore()).load();
    expect(s.qrUcet, '19-2000145399/0800');
  });
}
