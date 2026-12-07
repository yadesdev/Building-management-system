import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'database/store.dart';
import 'localization/app_localizations.dart';
import 'screens/auth/gate.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Platform-aware database initialization
  // sqflite_common_ffi uses FFI which is NOT supported on web
  if (!kIsWeb) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }
  String? startupError;
  try {
    await Store.open();
  } catch (error) {
    startupError = 'Could not open local database: $error';
  }

  Locale savedLocale = const Locale('en');
  try {
    final preferences = await SharedPreferences.getInstance();
    savedLocale = AppLocalizations.localeFromCode(
      preferences.getString('app_locale'),
    );
  } catch (_) {
    savedLocale = const Locale('en');
  }
  runApp(RentalApp(initialLocale: savedLocale, startupError: startupError));
}

class RentalApp extends StatefulWidget {
  final Locale initialLocale;
  final String? startupError;

  const RentalApp({
    super.key,
    this.initialLocale = const Locale('en'),
    this.startupError,
  });

  @override
  State<RentalApp> createState() => _RentalAppState();
}

class _RentalAppState extends State<RentalApp> {
  late Locale _locale;

  @override
  void initState() {
    super.initState();
    _locale = widget.initialLocale;
  }

  Future<void> _setLocale(Locale locale) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString('app_locale', locale.languageCode);
    if (mounted) setState(() => _locale = locale);
  }

  @override
  Widget build(BuildContext context) {
    return AppLocalizations(
      locale: _locale,
      onLocaleChanged: _setLocale,
      child: MaterialApp(
        locale: const Locale('en'),
        supportedLocales: const [Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        localeResolutionCallback: (locale, supportedLocales) {
          return const Locale('en');
        },
        title: 'BMS ET| Building Manager',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          snackBarTheme: const SnackBarThemeData(showCloseIcon: true),
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xff176b5b),
            brightness: Brightness.light,
          ),
          scaffoldBackgroundColor: const Color(0xfff5f7f6),
          fontFamily: 'Arial',
        ),
        home: widget.startupError == null
            ? const Gate()
            : Scaffold(
                body: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.error_outline,
                            size: 48,
                            color: Colors.red,
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'Startup problem',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            widget.startupError!,
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
