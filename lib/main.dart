import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/l10n.dart';
import 'core/permissions.dart';
import 'data/backup_service.dart';
import 'data/repository.dart';
import 'data/store.dart';
import 'state/app_state.dart';
import 'ui/screens/setup.dart';
import 'ui/screens/shell.dart';
import 'ui/theme.dart';

/// Startup state: the operator for this launch (the owner staff
/// row when one exists, otherwise the first staff row, otherwise
/// a built-in owner) and whether the first-run setup is needed.
/// Setup is needed only on a fresh install: no business name
/// saved and no staff rows. There is no login screen, so a
/// store failure never blocks startup: it falls back to the
/// built-in owner and skips setup, exactly as before.
Future<({SessionUser operator, bool needsSetup})> _startup() async {
  const fallback = SessionUser(
    staffId: 'local-owner',
    name: 'Pemilik',
    role: StaffRole.owner,
  );
  try {
    final store = createStore();
    final rows = await store.list('staff_users', orderBy: 'name');
    final biz = await Repository(store: store).business();
    final bizName = (biz?['name'] as String? ?? '').trim();
    if (rows.isEmpty) {
      return (operator: fallback, needsSetup: bizName.isEmpty);
    }
    Map<String, dynamic>? picked;
    for (final row in rows) {
      if (roleFromName(row['role'] as String?) == StaffRole.owner) {
        picked = row;
        break;
      }
    }
    picked ??= rows.first;
    return (
      operator: SessionUser(
        staffId: picked['id'] as String,
        name: picked['name'] as String,
        role: roleFromName(picked['role'] as String?),
        outletId: picked['outlet_id'] as String?,
      ),
      needsSetup: false,
    );
  } catch (_) {
    return (operator: fallback, needsSetup: false);
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final savedLang = prefs.getString('ranpos_language') ?? 'system';
  final savedTheme = prefs.getString('ranpos_theme_mode') ?? 'dark';
  // The daily backup never blocks startup: a failure here only
  // means this launch skips the check, the next launch tries
  // again, and the manual button in Settings always works.
  try {
    await BackupService().maybeAutoBackup();
  } catch (_) {}
  final startup = await _startup();
  final operator = startup.operator;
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
      child: RanPosApp(showSetup: startup.needsSetup),
    ),
  );
}

class RanPosApp extends ConsumerWidget {
  final bool showSetup;
  const RanPosApp({super.key, this.showSetup = false});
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
      home: showSetup ? const SetupPage() : const ShellPage(),
    );
  }
}
