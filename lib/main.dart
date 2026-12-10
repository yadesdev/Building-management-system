import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'database/store.dart';
import 'localization/app_localizations.dart';
import 'screens/auth/gate.dart';
import 'widgets/startup_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(RentalApp(initializeStore: Store.open));
}

class RentalApp extends StatefulWidget {
  final Locale initialLocale;
  final String? startupError;
  final Future<void> Function()? initializeStore;

  const RentalApp({
    super.key,
    this.initialLocale = const Locale('en'),
    this.startupError,
    this.initializeStore,
  });

  @override
  State<RentalApp> createState() => _RentalAppState();
}

class _RentalAppState extends State<RentalApp> {
  late Locale _locale;
  late bool _starting;
  late String? _startupError;

  @override
  void initState() {
    super.initState();
    _locale = widget.initialLocale;
    _startupError = widget.startupError;
    final initializeStore = widget.initializeStore;
    _starting = initializeStore != null;
    if (initializeStore != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _initialize(initializeStore);
      });
    }
  }

  Future<void> _initialize(Future<void> Function() initializeStore) async {
    Locale locale = widget.initialLocale;
    try {
      final preferences = await SharedPreferences.getInstance();
      locale = AppLocalizations.localeFromCode(
        preferences.getString('app_locale'),
      );
    } catch (_) {
      // The default locale remains usable if preferences are unavailable.
    }
    if (!mounted) return;
    if (_locale != locale) setState(() => _locale = locale);

    String? startupError;
    try {
      await initializeStore();
    } catch (error) {
      startupError = error.toString();
    }
    if (!mounted) return;
    setState(() {
      _startupError = startupError;
      _starting = false;
    });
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
        locale: _locale,
        supportedLocales: const [Locale('en'), Locale('am')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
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
        home: _starting
            ? const StartupScreen()
            : _startupError == null
            ? const Gate()
            : Builder(
                builder: (context) => Scaffold(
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
                            Text(
                              context.tr('startupProblem'),
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(_startupError!, textAlign: TextAlign.center),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
