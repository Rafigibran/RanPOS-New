import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ranpos/core/l10n.dart';
import 'package:ranpos/ui/theme.dart';
import 'package:ranpos/ui/widgets.dart';

/// Contrast and dark-mode readability, plus the round 5 removal
/// of three user-visible strings. Body text needs at least 4.5:1
/// against its surface in both modes; large bold button text on
/// the accent needs at least 3:1.
void main() {
  group('theme contrast', () {
    test('light theme: main and secondary text pass 4.5 on white', () {
      const surface = Colors.white;
      expect(
        RanTheme.contrastRatio(RanTheme.ink, surface),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        RanTheme.contrastRatio(RanTheme.muted, surface),
        greaterThanOrEqualTo(4.5),
      );
    });

    test('light theme: tile text passes 4.5 on the tile tint', () {
      expect(
        RanTheme.contrastRatio(RanTheme.accentDark, RanTheme.lightTileTint),
        greaterThanOrEqualTo(4.5),
      );
    });

    test('dark theme: main and secondary text pass 4.5 on dark surface', () {
      expect(
        RanTheme.contrastRatio(RanTheme.darkInk, RanTheme.darkSurface),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        RanTheme.contrastRatio(RanTheme.darkMuted, RanTheme.darkSurface),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        RanTheme.contrastRatio(RanTheme.darkMuted, RanTheme.darkBg),
        greaterThanOrEqualTo(4.5),
      );
    });

    test('dark theme: tile and danger text pass 4.5 on dark surfaces', () {
      expect(
        RanTheme.contrastRatio(RanTheme.darkTileText, RanTheme.darkTileTint),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        RanTheme.contrastRatio(RanTheme.darkDanger, RanTheme.darkSurface),
        greaterThanOrEqualTo(4.5),
      );
    });

    test('status chip colours stay readable on dark surfaces', () {
      expect(
        RanTheme.contrastRatio(RanTheme.green, RanTheme.darkSurface),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        RanTheme.contrastRatio(RanTheme.amber, RanTheme.darkSurface),
        greaterThanOrEqualTo(4.5),
      );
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
      expect(dark.scaffoldBackgroundColor.computeLuminance(), lessThan(0.1));
    });

    test('light theme scheme is light with dark text', () {
      final light = RanTheme.light();
      expect(light.brightness, Brightness.light);
      expect(light.colorScheme.surface, Colors.white);
      expect(light.colorScheme.onSurface, RanTheme.ink);
    });
  });

  group('shared card follows the theme', () {
    testWidgets('RanCard uses the dark surface in dark mode, not white', (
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
      final card = tester.widget<Card>(find.byType(Card));
      expect(card.color, RanTheme.darkSurface);
      expect(card.color, isNot(Colors.white));
    });

    testWidgets('RanCard uses white in light mode', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: RanTheme.light(),
          darkTheme: RanTheme.dark(),
          themeMode: ThemeMode.light,
          home: const Scaffold(body: RanCard(child: Text('Isi'))),
        ),
      );
      final card = tester.widget<Card>(find.byType(Card));
      expect(card.color, Colors.white);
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

    test('subscription screen keeps the plan buttons', () {
      final text = File('lib/ui/screens/subscription.dart').readAsStringSync();
      expect(text, contains("Text('Pilih \${planName(plan)}')"));
      expect(text, isNot(contains('Setelah memilih')));
    });
  });
}
