import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/env_config.dart';
import 'core/l10n.dart';
import 'data/firebase_config.dart';
import 'data/supabase_config.dart';
import 'state/app_state.dart';
import 'ui/screens/login.dart';
import 'ui/screens/shell.dart';
import 'ui/screens/subscription.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SupabaseConfig.initIfConfigured();
  await FirebaseConfig.initIfConfigured();
  final prefs = await SharedPreferences.getInstance();
  final savedLang = prefs.getString('ranpos_language') ?? 'system';
  final savedTheme = prefs.getString('ranpos_theme_mode') ?? 'light';
  runApp(
    ProviderScope(
      overrides: [
        languageProvider.overrideWith((_) => savedLang),
        themeModeProvider.overrideWith(
          (_) => savedTheme == 'dark' ? ThemeMode.dark : ThemeMode.light,
        ),
      ],
      child: const RanPosApp(),
    ),
  );
}

class RanPosApp extends ConsumerWidget {
  const RanPosApp({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final langChoice = ref.watch(languageProvider);
    final themeMode = ref.watch(themeModeProvider);
    return MaterialApp(
      title: 'RanPOS',
      debugShowCheckedModeBanner: false,
      theme: RanTheme.light(),
      darkTheme: RanTheme.dark(),
      themeMode: themeMode,
      supportedLocales: const [
        Locale('id'),
        Locale('en'),
        Locale('ja'),
        Locale('zh'),
        Locale('es'),
        Locale('ar'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      locale: langChoice == 'system' ? null : Locale(langChoice),
      localeResolutionCallback: (device, supported) {
        if (langChoice != 'system') return Locale(langChoice);
        final resolved = L.resolve(device?.toLanguageTag(), 'system');
        return Locale(resolved);
      },
      home: supabaseConfigured ? const AuthGate() : const SetupNeededPage(),
      routes: {
        '/login': (_) => const LoginPage(),
        '/subscription': (_) => const SubscriptionPage(),
      },
    );
  }
}

/// Shown when the build received no configuration. There are no
/// input fields here on purpose: the connection is set when the
/// app is built, never typed into the app. Nothing is saved
/// locally and the login screen is never reached in this state.
class SetupNeededPage extends StatelessWidget {
  const SetupNeededPage({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(height: 40),
              Text(
                'RanPOS',
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
              ),
              SizedBox(height: 8),
              Text(
                'Aplikasi belum siap dipakai.',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              SizedBox(height: 8),
              Text(
                'Minta pemilik menyelesaikan penyiapan, lalu tutup dan buka lagi aplikasi ini. Data tidak tersimpan di HP ini sebelum penyiapan selesai.',
                style: TextStyle(
                  color: RanTheme.mutedOf(context),
                  fontSize: 15,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The app gate: without a signed-in session the user sees only
/// the login screen (which also creates the first owner account
/// on first use). Every screen inside the shell therefore always
/// has a real session to enforce permissions from.
class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(currentSessionProvider);
    final locked = ref.watch(autoLockedProvider);
    if (session == null) return LoginPage(locked: locked);
    return const ShellPage();
  }
}
