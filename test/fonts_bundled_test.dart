import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lockout/theme/lockout_theme.dart';

/// Parses the `fonts:` section of pubspec.yaml into family -> weights.
Map<String, Set<int>> _declaredFamilies() {
  final declared = <String, Set<int>>{};
  String? family;
  for (final line in File('pubspec.yaml').readAsLinesSync()) {
    final name = RegExp(r'^\s*- family:\s*(\S+)').firstMatch(line);
    if (name != null) {
      family = name.group(1);
      declared[family!] = <int>{};
      continue;
    }
    final weight = RegExp(r'^\s*weight:\s*(\d+)').firstMatch(line);
    if (weight != null && family != null) {
      declared[family]!.add(int.parse(weight.group(1)!));
    }
  }
  return declared;
}

void main() {
  group('Plus Jakarta Sans is bundled, not downloaded', () {
    const files = [
      'assets/fonts/PlusJakartaSans-Regular.ttf',
      'assets/fonts/PlusJakartaSans-Medium.ttf',
      'assets/fonts/PlusJakartaSans-SemiBold.ttf',
      'assets/fonts/PlusJakartaSans-Bold.ttf',
      'assets/fonts/PlusJakartaSans-ExtraBold.ttf',
    ];

    test('the five static weights exist on disk', () {
      for (final path in files) {
        final file = File(path);
        expect(file.existsSync(), isTrue, reason: '$path is missing');
        expect(file.lengthSync(), greaterThan(10000),
            reason: '$path is too small to be a real typeface');
      }
    });

    test('the family ships its licence', () {
      expect(File('assets/fonts/OFL-PlusJakartaSans.txt').existsSync(), isTrue);
    });

    test('the licence is declared as an asset so it ships', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      expect(
        RegExp(r'^\s*- assets/fonts/OFL-PlusJakartaSans\.txt\s*$',
                multiLine: true)
            .hasMatch(pubspec),
        isTrue,
      );
    });

    test('pubspec declares PlusJakartaSans at 400/500/600/700/800', () {
      final declared = _declaredFamilies();
      expect(declared['PlusJakartaSans'], {400, 500, 600, 700, 800});
      final pubspec = File('pubspec.yaml').readAsStringSync();
      for (final path in files) {
        expect(pubspec.contains('asset: $path'), isTrue,
            reason: '$path is not declared');
      }
    });

    test('the variable font is not shipped', () {
      final variable = Directory('assets/fonts')
          .listSync()
          .map((e) => e.path)
          .where((p) => p.contains('PlusJakartaSans') && p.contains('['));
      expect(variable, isEmpty);
    });

    test('no typeface is resolved over the network', () {
      final declarations = File('pubspec.yaml')
          .readAsLinesSync()
          .where((line) => !line.trimLeft().startsWith('#'))
          .join('\n');
      expect(declarations.contains('google_fonts:'), isFalse);
      expect(declarations.contains('dynamic_color:'), isFalse);
    });
  });

  group('the type scale uses the bundled family', () {
    for (final b in Brightness.values) {
      test('every style in the $b theme is Plus Jakarta Sans at a bundled '
          'weight', () {
        final text = LockoutTheme.build(b).textTheme;
        final bundled = _declaredFamilies()['PlusJakartaSans']!;
        for (final style in [
          text.displaySmall, text.headlineLarge, text.headlineMedium,
          text.headlineSmall, text.titleLarge, text.titleMedium,
          text.titleSmall, text.bodyLarge, text.bodyMedium, text.bodySmall,
          text.labelLarge, text.labelMedium, text.labelSmall,
        ]) {
          expect(style!.fontFamily, LockoutTheme.fontFamily);
          expect(bundled, contains(style.fontWeight!.value));
        }
      });
    }
  });
}
