import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/l10n.dart';
import 'data/backup_service.dart';
import 'state/app_state.dart';
import 'ui/screens/login.dart';
import 'ui/screens/shell.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final savedLang = prefs.getString('ranpos_language') ?? 'system';
  final savedTheme = prefs.getString('ranpos_theme_mode') ?? 'light';
  // The daily backup never blocks startup: a failure here only
  // means this launch skips the check, the next launch tries
  // again, and the manual button in Settings always works.
  try {
    await BackupService().maybeAutoBackup();
  } catch (_) {}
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
      builder: (context, child) => GlassBackdrop(child: child!),
      home: const AuthGate(),
      routes: {'/login': (_) => const LoginPage()},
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
