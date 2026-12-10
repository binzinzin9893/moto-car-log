import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:moto_car_log/core/i18n/app_strings.dart';

/// Regression gate for the owner's i18n acceptance rule: switching to
/// English shows the ENTIRE interface in English, Vietnamese entirely in
/// Vietnamese — no mixed languages, no raw keys, including dialogs,
/// sheets, pushed routes and notifications. (Pantry shipped this bug
/// once; the gate exists so it cannot ship again.)
///
/// Layers: catalogue completeness (VI+EN, matching placeholders),
/// referenced keys exist, no hardcoded natural-language widget text.
/// Regex-based scan limits are the same as Pantry's gate.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const technicalLiterals = {
    'moto_car_log', // storage key / package name
    'vehicle_reminders', // Android notification channel ID
    'ui_strings', // asset file name
    'vehicle_templates', // asset file name
    'country_packs', // asset file name
  };

  late Map<String, Map<String, String>> table;
  late Map<String, String> sources;

  setUpAll(() async {
    final strings = await AppStrings.load();
    table = strings.table;
    sources = {
      for (final entity
          in Directory('lib').listSync(recursive: true).whereType<File>()
              .where((f) => f.path.endsWith('.dart')))
        entity.path: entity.readAsStringSync(),
    };
  });

  test('every catalogue key has non-empty VI and EN text', () {
    final problems = <String>[];
    for (final entry in table.entries) {
      for (final code in ['vi', 'en']) {
        final text = entry.value[code];
        if (text == null || text.trim().isEmpty) {
          problems.add('${entry.key}: missing/empty "$code"');
        }
      }
    }
    expect(problems, isEmpty, reason: problems.join('\n'));
  });

  test('dynamic strings use the same placeholders in VI and EN', () {
    final placeholderPattern = RegExp(r'\{[a-zA-Z]+\}');
    final problems = <String>[];
    for (final entry in table.entries) {
      final vi = placeholderPattern
          .allMatches(entry.value['vi'] ?? '')
          .map((m) => m.group(0))
          .toSet();
      final en = placeholderPattern
          .allMatches(entry.value['en'] ?? '')
          .map((m) => m.group(0))
          .toSet();
      if (vi.length != en.length || !vi.containsAll(en)) {
        problems.add('${entry.key}: VI placeholders $vi vs EN $en');
      }
    }
    expect(problems, isEmpty, reason: problems.join('\n'));
  });

  test('every key referenced from Dart code exists in the catalogue', () {
    final problems = <String>[];
    final lookupPattern = RegExp(r"""\.t\(\s*['"]([a-z0-9_]+)['"]""");
    final literalPattern = RegExp(r"'([a-z][a-z0-9]*(?:_[a-z0-9]+)+)'");

    for (final source in sources.entries) {
      for (final match in lookupPattern.allMatches(source.value)) {
        final key = match.group(1)!;
        if (!table.containsKey(key)) {
          problems.add('${source.key}: t() references missing key "$key"');
        }
      }
      for (final match in literalPattern.allMatches(source.value)) {
        final literal = match.group(1)!;
        if (table.containsKey(literal) ||
            technicalLiterals.contains(literal)) {
          continue;
        }
        // Onboarding keys are built as onboard_<n>_title/body.
        if (literal.startsWith('onboard_')) {
          continue;
        }
        problems.add(
          '${source.key}: snake_case literal "$literal" is neither a '
          'catalogue key nor a documented technical literal',
        );
      }
    }
    // Onboarding expansions must exist.
    for (var i = 1; i <= 3; i++) {
      for (final suffix in ['title', 'body']) {
        expect(table.containsKey('onboard_${i}_$suffix'), isTrue);
      }
    }
    expect(problems, isEmpty, reason: problems.join('\n'));
  });

  test('no hardcoded natural-language text in widget slots', () {
    final slotPatterns = [
      RegExp(r"""Text\(\s*'([^']*)'"""),
      RegExp(r'''Text\(\s*"([^"]*)"'''),
      RegExp(r"""tooltip:\s*'([^']*)'"""),
      RegExp(r"""labelText:\s*'([^']*)'"""),
      RegExp(r"""hintText:\s*'([^']*)'"""),
    ];
    final interpolation = RegExp(r'\$\{[^}]*\}|\$[a-zA-Z_][a-zA-Z0-9_]*');
    final letters = RegExp(r'[A-Za-zÀ-ỹ]');

    final problems = <String>[];
    for (final source in sources.entries) {
      for (final pattern in slotPatterns) {
        for (final match in pattern.allMatches(source.value)) {
          final remainder = match
              .group(1)!
              .replaceAll(interpolation, '')
              .trim();
          if (letters.hasMatch(remainder)) {
            problems.add(
              '${source.key}: hardcoded UI text "$remainder" — route it '
              'through the string catalogue',
            );
          }
        }
      }
    }
    expect(problems, isEmpty, reason: problems.join('\n'));
  });

  test('fallback: missing VI text falls back to English, not the key', () {
    final strings = AppStrings(
      language: AppLanguage.vi,
      table: {
        'only_en': {'en': 'English only'},
      },
    );
    expect(strings.t('only_en'), 'English only');
  });
}
