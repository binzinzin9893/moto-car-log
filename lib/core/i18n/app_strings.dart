import 'dart:convert';
import 'dart:developer' as developer;

import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

/// UI languages shipped with the app. Vietnamese is the default.
enum AppLanguage {
  vi('vi'),
  en('en');

  const AppLanguage(this.code);

  final String code;

  AppLanguage get toggled =>
      this == AppLanguage.vi ? AppLanguage.en : AppLanguage.vi;
}

/// Minimal bilingual string table backed by the bundled
/// `assets/i18n/ui_strings.json` catalogue.
///
/// The catalogue is a nested JSON object: section -> key -> {vi, en}.
/// Lookups flatten it to plain keys (`home_title`, `btn_save`, ...).
/// A key missing in the active language falls back to its English text;
/// a key missing entirely falls back to the key itself and is logged, so
/// a catalogue gap degrades visibly instead of crashing. The coverage
/// test in `test/core/i18n/catalogue_coverage_test.dart` fails the build
/// long before either fallback can trigger in production.
class AppStrings {
  const AppStrings({required this.language, required this.table});

  final AppLanguage language;

  /// Flattened key -> language code -> text. Treated as immutable: it is
  /// built once by [AppStrings.parse] and shared across language switches.
  final Map<String, Map<String, String>> table;

  static const String assetPath = 'assets/i18n/ui_strings.json';

  /// Empty table used before the catalogue has loaded (and in previews
  /// that never load it): every lookup returns its key.
  static const AppStrings unloaded = AppStrings(language: AppLanguage.vi, table: {});

  static Future<AppStrings> load({
    AppLanguage language = AppLanguage.vi,
    Future<String> Function(String path)? readAsset,
  }) async {
    final read = readAsset ?? rootBundle.loadString;
    return parse(await read(assetPath), language: language);
  }

  static AppStrings parse(String rawJson, {AppLanguage language = AppLanguage.vi}) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('String catalogue must be a JSON object.');
    }
    final table = <String, Map<String, String>>{};
    for (final section in decoded.entries) {
      if (section.key == 'meta' || section.value is! Map) {
        continue;
      }
      for (final entry in (section.value as Map).entries) {
        final values = entry.value;
        if (values is! Map) {
          continue;
        }
        table[entry.key as String] = {
          for (final pair in values.entries)
            pair.key as String: pair.value as String,
        };
      }
    }
    return AppStrings(language: language, table: table);
  }

  AppStrings withLanguage(AppLanguage next) =>
      AppStrings(language: next, table: table);

  /// Looks up [key] in the current language.
  ///
  /// `{name}` placeholders in the catalogue text are filled from [args].
  String t(String key, {Map<String, String> args = const {}}) {
    final entry = table[key];
    final resolved = entry?[language.code] ?? entry?[AppLanguage.en.code];
    if (resolved == null) {
      developer.log('Missing catalogue key: $key', name: 'MotoCarLog.I18n');
    }
    var text = resolved ?? key;
    for (final arg in args.entries) {
      text = text.replaceAll('{${arg.key}}', arg.value);
    }
    return text;
  }

  bool has(String key) => table.containsKey(key);

  int get keyCount => table.length;
}

/// Provides the active [AppStrings] to the widget tree.
class AppStringsScope extends InheritedWidget {
  const AppStringsScope({super.key, required this.strings, required super.child});

  final AppStrings strings;

  static AppStrings of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppStringsScope>();
    return scope?.strings ?? AppStrings.unloaded;
  }

  @override
  bool updateShouldNotify(AppStringsScope oldWidget) =>
      strings.language != oldWidget.strings.language ||
      !identical(strings, oldWidget.strings);
}

extension AppStringsContext on BuildContext {
  /// The active UI strings for this context.
  AppStrings get strings => AppStringsScope.of(this);
}
