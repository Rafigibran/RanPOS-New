import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ranpos/core/l10n.dart';
import 'package:ranpos/ui/theme.dart';
import 'package:ranpos/ui/widgets.dart';

/// Contrast and dark-mode readability for the frosted glass
/// design, plus the round 5 removal of three user-visible
/// strings. Body text needs at least 4.5:1 against the surface
/// it actually sits on: the translucent glass fill composited
/// over the gradient backdrop, checked at both gradient ends.
/// Large bold button text on the accent needs at least 3:1.
void main() {
  /// The effective card surface in light mode: the glass fill
  /// over the lightest and the darkest gradient stop. The
  /// darkest stop gives the lowest contrast for dark text, so
  /// it is the binding case.
  Color lightGlass(Color backdrop) =>
      RanTheme.compositeOver(const Color(0x9EFFFFFF), backdrop);

  /// The effective card surface in dark mode, same idea.
  Color darkGlass(Color backdrop) =>
      RanTheme.compositeOver(const Color(0x17FFFFFF), backdrop);

  group('glass theme contrast', () {
    test('light theme: main and secondary text pass 4.5 on glass', () {
      for (final backdrop in [
        RanTheme.lightGradientTop,
        RanTheme.lightGradientBottom,
      ]) {
        final surface = lightGlass(backdrop);
        expect(
          RanTheme.contrastRatio(RanTheme.ink, surface),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          RanTheme.contrastRatio(RanTheme.muted, surface),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          RanTheme.contrastRatio(RanTheme.scarlet, surface),
          greaterThanOrEqualTo(4.5),
        );
      }
    });

    test('light theme: tile text passes 4.5 on the tile tint', () {
      expect(
        RanTheme.contrastRatio(RanTheme.accentDark, RanTheme.lightTileTint),
        greaterThanOrEqualTo(4.5),
      );
    });

    test('dark theme: main and secondary text pass 4.5 on glass', () {
      for (final backdrop in [
        RanTheme.darkGradientTop,
        RanTheme.darkGradientBottom,
      ]) {
        final surface = darkGlass(backdrop);
        expect(
          RanTheme.contrastRatio(RanTheme.darkInk, surface),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          RanTheme.contrastRatio(RanTheme.darkMuted, surface),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          RanTheme.contrastRatio(RanTheme.darkDanger, surface),
          greaterThanOrEqualTo(4.5),
        );
      }
    });

    test('dark theme: tile text passes 4.5 on the dark tile tint', () {
      expect(
        RanTheme.contrastRatio(RanTheme.darkTileText, RanTheme.darkTileTint),
        greaterThanOrEqualTo(4.5),
      );
    });

    test('status chip colours stay readable on dark glass', () {
      // Chips render the lighter dark-mode variants, not the
      // base colours: base green reads 3.6:1 here.
      final surface = darkGlass(RanTheme.darkGradientBottom);
      expect(
        RanTheme.contrastRatio(RanTheme.darkGreen, surface),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        RanTheme.contrastRatio(RanTheme.darkAmber, surface),
        greaterThanOrEqualTo(4.5),
      );
    });

    testWidgets('StatusChip resolves base colours to dark variants', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: RanTheme.light(),
          darkTheme: RanTheme.dark(),
          themeMode: ThemeMode.dark,
          home: const Scaffold(
            body: StatusChip(
              label: 'Siap',
              color: RanTheme.green,
              icon: Icons.check_circle,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final text = tester.widget<Text>(find.text('Siap'));
      expect(text.style?.color, RanTheme.darkGreen);
    });

    test('white button text on the accent passes 3 for large bold text', () {
      expect(
        RanTheme.contrastRatio(Colors.white, RanTheme.accent),
        greaterThanOrEqualTo(3.0),
      );
    });

    test('dark theme scheme is dark with light text', () {
      final dark = RanTheme.dark();
      expect(dark.brightness, Brightness.dark);
      expect(dark.colorScheme.surface.computeLuminance(), lessThan(0.1));
      expect(dark.colorScheme.onSurface.computeLuminance(), greaterThan(0.5));
    });

    test('light theme scheme is light with dark text', () {
      final light = RanTheme.light();
      expect(light.brightness, Brightness.light);
      expect(light.colorScheme.surface, RanTheme.lightSurface);
      expect(light.colorScheme.onSurface, RanTheme.ink);
    });

    test('scaffolds are transparent so the gradient shows through', () {
      expect(RanTheme.light().scaffoldBackgroundColor, Colors.transparent);
      expect(RanTheme.dark().scaffoldBackgroundColor, Colors.transparent);
    });

    testWidgets('glass fills differ per brightness', (tester) async {
      final fills = <Brightness, Color>{};
      Widget probe(ThemeMode mode) {
        return MaterialApp(
          theme: RanTheme.light(),
          darkTheme: RanTheme.dark(),
          themeMode: mode,
          home: Builder(
            builder: (context) {
              fills[Theme.of(context).brightness] = RanTheme.glassFillOf(
                context,
              );
              return const SizedBox();
            },
          ),
        );
      }

      await tester.pumpWidget(probe(ThemeMode.light));
      await tester.pumpWidget(probe(ThemeMode.dark));
      // The theme change animates; settle it before reading
      // the resolved brightness, or the probe still sees light.
      await tester.pumpAndSettle();
      expect(fills[Brightness.light], const Color(0x9EFFFFFF));
      expect(fills[Brightness.dark], const Color(0x17FFFFFF));
      expect(fills[Brightness.light], isNot(fills[Brightness.dark]));
    });
  });

  group('glass card follows the theme', () {
    testWidgets('RanCard blurs the backdrop behind a glass surface', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: RanTheme.light(),
          darkTheme: RanTheme.dark(),
          themeMode: ThemeMode.dark,
          home: const Scaffold(body: RanCard(child: Text('Isi'))),
        ),
      );
      expect(find.byType(BackdropFilter), findsWidgets);
      expect(find.byType(ClipRRect), findsWidgets);
    });

    testWidgets('RanCard uses the glass decoration in both modes', (
      tester,
    ) async {
      for (final mode in [ThemeMode.light, ThemeMode.dark]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: RanTheme.light(),
            darkTheme: RanTheme.dark(),
            themeMode: mode,
            home: const Scaffold(body: RanCard(child: Text('Isi'))),
          ),
        );
        await tester.pump();
        final containers = tester.widgetList<Container>(find.byType(Container));
        final decorated = containers.where(
          (c) => c.decoration is BoxDecoration,
        );
        expect(
          decorated.any(
            (c) =>
                (c.decoration! as BoxDecoration).borderRadius ==
                BorderRadius.circular(20),
          ),
          isTrue,
        );
      }
    });

    testWidgets('dark mode menu text inherits light theme text, not white', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: RanTheme.light(),
          darkTheme: RanTheme.dark(),
          themeMode: ThemeMode.dark,
          home: const Scaffold(body: RanCard(child: Text('Kasir (POS)'))),
        ),
      );
      final text = tester.widget<Text>(find.text('Kasir (POS)'));
      final style = DefaultTextStyle.of(
        tester.element(find.text('Kasir (POS)')),
      ).style;
      expect(text.style, isNull);
      expect(style.color, isNot(Colors.white));
      expect(style.color!.computeLuminance(), greaterThan(0.5));
    });
  });

  group('removed user-visible strings stay gone', () {
    test('the three circled strings appear nowhere in lib', () {
      const removed = [
        'Setelah memilih, tautan pembayaran dibuka di luar aplikasi',
        'RanPOS 1.3.0',
        'com.rafdevplay.ranpos',
        'savedOnDevice',
        'Data tersimpan',
      ];
      final hits = <String>[];
      for (final file in Directory(
        'lib',
      ).listSync(recursive: true).whereType<File>()) {
        if (!file.path.endsWith('.dart')) continue;
        final text = file.readAsStringSync();
        for (final needle in removed) {
          if (text.contains(needle)) hits.add('${file.path}: $needle');
        }
      }
      expect(hits, isEmpty, reason: hits.join('\n'));
    });

    test('the savedOnDevice l10n key is gone in every language', () {
      for (final lang in L.supported) {
        expect(L.t(lang, 'savedOnDevice'), 'savedOnDevice');
      }
    });

    test('settings screen shows no version or package name', () {
      final text = File('lib/ui/screens/settings.dart').readAsStringSync();
      expect(text, isNot(contains('1.3.0')));
      expect(text, isNot(contains('com.rafdevplay')));
      expect(text, contains('Hapus semua data'));
    });
  });
}
