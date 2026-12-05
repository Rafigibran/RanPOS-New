import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/l10n.dart';
import 'core/permissions.dart';
import 'data/backup_service.dart';
import 'data/store.dart';
import 'state/app_state.dart';
import 'ui/screens/shell.dart';
import 'ui/theme.dart';

/// The operator for this launch: the owner staff row when one
/// exists, otherwise the first staff row, otherwise a built-in
/// owner. There is no login screen, so this never blocks
/// startup: a store failure falls back to the built-in owner.
Future<SessionUser> _resolveOperator() async {
  const fallback = SessionUser(
    staffId: 'local-owner',
    name: 'Pemilik',
    role: StaffRole.owner,
  );
  try {
    final rows = await createStore().list('staff_users', orderBy: 'name');
    if (rows.isEmpty) return fallback;
    Map<String, dynamic>? picked;
    for (final row in rows) {
      if (roleFromName(row['role'] as String?) == StaffRole.owner) {
        picked = row;
        break;
      }
    }
    picked ??= rows.first;
    return SessionUser(
      staffId: picked['id'] as String,
      name: picked['name'] as String,
      role: roleFromName(picked['role'] as String?),
      outletId: picked['outlet_id'] as String?,
    );
  } catch (_) {
    return fallback;
  }
}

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
  final operator = await _resolveOperator();
  runApp(
    ProviderScope(
      overrides: [
        languageProvider.overrideWith((_) => savedLang),
        themeModeProvider.overrideWith(
          (_) => savedTheme == 'dark' ? ThemeMode.dark : ThemeMode.light,
        ),
        currentSessionProvider.overrideWith((_) => operator),
        staffSessionProvider.overrideWith((_) => operator.toMap()),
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
      home: const ShellPage(),
    );
  }
}
