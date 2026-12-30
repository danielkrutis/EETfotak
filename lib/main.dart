import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'screens/home_screen.dart';
import 'services/eet/eet_service.dart';
import 'services/eet/eet_signer.dart';
import 'services/eet/eet_transport.dart';
import 'services/eet/trzba_repository.dart';
import 'services/receipt_mailer.dart';
import 'services/settings_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('cs_CZ');

  final settings = SettingsRepository();
  final signer = NativeEetSigner();
  final eet = EetService(
    repo: await TrzbaRepository.open(),
    transport: SoapEetTransport(signer: signer),
    settings: settings,
    mailer: SmtpReceiptMailer(),
  )..start();

  runApp(EetApp(eet: eet, settings: settings, signer: signer));
}

class EetApp extends StatelessWidget {
  const EetApp({
    super.key,
    required this.eet,
    required this.settings,
    required this.signer,
  });

  final EetService eet;
  final SettingsRepository settings;
  final EetSigner signer;

  ThemeData _theme(Brightness b) {
    final scheme = ColorScheme.fromSeed(
        seedColor: const Color(0xFF2B7BC0), brightness: b);
    final base = ThemeData(useMaterial3: true, colorScheme: scheme);
    return base.copyWith(
      textTheme: base.textTheme.apply(fontSizeFactor: 1.1),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(64),
          textStyle: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(56),
          textStyle: const TextStyle(fontSize: 18),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      ),
      listTileTheme: const ListTileThemeData(minVerticalPadding: 12),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'EET Foťák',
      debugShowCheckedModeBanner: false,
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      locale: const Locale('cs', 'CZ'),
      supportedLocales: const [Locale('cs', 'CZ')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: HomeScreen(eet: eet, settings: settings, signer: signer),
    );
  }
}
