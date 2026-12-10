import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import 'models.dart';

/// Schedule template library + country packs, loaded from bundled JSON
/// data assets (spec sections 4 and 5). Adding a model or a country is a
/// data change, never a code change.
class ScheduleItemTemplate {
  const ScheduleItemTemplate({
    required this.key,
    required this.nameVi,
    required this.nameEn,
    required this.kind,
    this.intervalKm,
    this.intervalMonths,
    this.recurring = true,
    required this.source,
    required this.sourceTier,
    required this.confidence,
  });

  final String key;
  final String nameVi;
  final String nameEn;
  final ReminderKind kind;
  final double? intervalKm;
  final int? intervalMonths;
  final bool recurring;
  final String source;
  final int sourceTier;

  /// verified | unverified | estimate (spec 4.2).
  final String confidence;

  factory ScheduleItemTemplate.fromJson(Map<String, dynamic> json) {
    return ScheduleItemTemplate(
      key: json['key'] as String,
      nameVi: json['nameVi'] as String? ?? '',
      nameEn: json['nameEn'] as String? ?? '',
      kind: ReminderKind.values.firstWhere(
        (k) => k.name == json['kind'],
        orElse: () => ReminderKind.date,
      ),
      intervalKm: (json['intervalKm'] as num?)?.toDouble(),
      intervalMonths: (json['intervalMonths'] as num?)?.toInt(),
      recurring: json['recurring'] != false,
      source: json['source'] as String? ?? '',
      sourceTier: (json['sourceTier'] as num?)?.toInt() ?? 3,
      confidence: json['confidence'] as String? ?? 'unverified',
    );
  }
}

class VehicleTemplate {
  const VehicleTemplate({
    required this.id,
    this.brand,
    this.model,
    this.variant,
    required this.vehicleType,
    required this.engineType,
    required this.source,
    required this.sourceTier,
    required this.confidence,
    required this.items,
  });

  final String id;
  final String? brand;
  final String? model;
  final String? variant;
  final String vehicleType;
  final String engineType;
  final String source;
  final int sourceTier;
  final String confidence;
  final List<ScheduleItemTemplate> items;

  bool get isGeneric => brand == null;

  factory VehicleTemplate.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    return VehicleTemplate(
      id: json['id'] as String,
      brand: json['brand'] as String?,
      model: json['model'] as String?,
      variant: json['variant'] as String?,
      vehicleType: json['vehicleType'] as String? ?? 'car',
      engineType: json['engineType'] as String? ?? 'petrol',
      source: json['source'] as String? ?? '',
      sourceTier: (json['sourceTier'] as num?)?.toInt() ?? 3,
      confidence: json['confidence'] as String? ?? 'unverified',
      items: rawItems is List
          ? rawItems
                .whereType<Map<String, dynamic>>()
                .map(ScheduleItemTemplate.fromJson)
                .toList(growable: false)
          : const [],
    );
  }
}

class TemplateLibrary {
  const TemplateLibrary(this.templates);

  final List<VehicleTemplate> templates;

  static const String assetPath = 'assets/data/vehicle_templates.json';
  static const String genericTemplateId = 'generic-petrol-car';

  static Future<TemplateLibrary> load({
    Future<String> Function(String path)? readAsset,
  }) async {
    final read = readAsset ?? rootBundle.loadString;
    return parse(await read(assetPath));
  }

  static TemplateLibrary parse(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Template library must be a JSON object.');
    }
    final raw = decoded['templates'];
    return TemplateLibrary(
      raw is List
          ? raw
                .whereType<Map<String, dynamic>>()
                .map(VehicleTemplate.fromJson)
                .toList(growable: false)
          : const [],
    );
  }

  /// Brands in picker order, generic excluded (it is the manual fallback).
  List<String> get brands {
    final seen = <String>{};
    return [
      for (final t in templates)
        if (t.brand != null && seen.add(t.brand!)) t.brand!,
    ];
  }

  List<VehicleTemplate> modelsForBrand(String brand) =>
      templates.where((t) => t.brand == brand).toList(growable: false);

  VehicleTemplate? byId(String? id) {
    for (final t in templates) {
      if (t.id == id) {
        return t;
      }
    }
    return null;
  }

  /// The generic schedule. If even that is missing from the data pack
  /// (spec slice F acceptance: removing a template must not crash the
  /// app), returns an empty-items template so manual entry still works.
  VehicleTemplate get generic =>
      byId(genericTemplateId) ??
      const VehicleTemplate(
        id: genericTemplateId,
        vehicleType: 'car',
        engineType: 'petrol',
        source: 'Generic reference schedule',
        sourceTier: 3,
        confidence: 'estimate',
        items: [],
      );

  /// Instantiates a template's items as reminder rules anchored at the
  /// vehicle's start date / starting odometer (spec slice A).
  List<ReminderRule> instantiate(
    VehicleTemplate template, {
    required String vehicleId,
    required DateTime baseDate,
    double? baseOdometerKm,
    required String Function() newId,
  }) {
    return [
      for (final item in template.items)
        ReminderRule(
          id: newId(),
          vehicleId: vehicleId,
          nameVi: item.nameVi,
          nameEn: item.nameEn,
          kind: item.kind,
          intervalMonths: item.intervalMonths,
          intervalKm: item.intervalKm,
          baseDate: baseDate,
          baseOdometerKm: baseOdometerKm ?? 0,
          recurring: item.recurring,
          templateItemKey: item.key,
          sourceLabel: item.source,
          confidence: item.confidence,
        ),
    ];
  }
}

class CountryPack {
  const CountryPack({
    required this.countryCode,
    required this.status,
    required this.source,
    required this.distanceUnit,
    required this.fuelUnit,
    required this.currency,
    required this.dateFormat,
    required this.defaultLanguage,
    required this.inspectionNameVi,
    required this.inspectionNameEn,
    required this.newCarFirstCycleMonths,
    required this.newCarFirstInspectionExempt,
    required this.mandatoryInsuranceNameVi,
    required this.mandatoryInsuranceNameEn,
    required this.optionalInsuranceNameVi,
    required this.optionalInsuranceNameEn,
  });

  final String countryCode;

  /// verified | building — only verified packs may ship in their country
  /// (spec 5.4).
  final String status;
  final String source;
  final String distanceUnit;
  final String fuelUnit;
  final String currency;
  final String dateFormat;
  final String defaultLanguage;
  final String inspectionNameVi;
  final String inspectionNameEn;
  final int newCarFirstCycleMonths;
  final bool newCarFirstInspectionExempt;
  final String mandatoryInsuranceNameVi;
  final String mandatoryInsuranceNameEn;
  final String optionalInsuranceNameVi;
  final String optionalInsuranceNameEn;

  factory CountryPack.fromJson(Map<String, dynamic> json) {
    final inspection = json['inspection'] as Map<String, dynamic>? ?? const {};
    final insurance = json['insurance'] as Map<String, dynamic>? ?? const {};
    return CountryPack(
      countryCode: json['countryCode'] as String,
      status: json['status'] as String? ?? 'building',
      source: json['source'] as String? ?? '',
      distanceUnit: json['distanceUnit'] as String? ?? 'km',
      fuelUnit: json['fuelUnit'] as String? ?? 'litre',
      currency: json['currency'] as String? ?? 'VND',
      dateFormat: json['dateFormat'] as String? ?? 'dd/MM/yyyy',
      defaultLanguage: json['defaultLanguage'] as String? ?? 'vi',
      inspectionNameVi: inspection['nameVi'] as String? ?? '',
      inspectionNameEn: inspection['nameEn'] as String? ?? '',
      newCarFirstCycleMonths:
          (inspection['newCarFirstCycleMonths'] as num?)?.toInt() ?? 0,
      newCarFirstInspectionExempt:
          inspection['newCarFirstInspectionExempt'] == true,
      mandatoryInsuranceNameVi: insurance['mandatoryNameVi'] as String? ?? '',
      mandatoryInsuranceNameEn: insurance['mandatoryNameEn'] as String? ?? '',
      optionalInsuranceNameVi: insurance['optionalNameVi'] as String? ?? '',
      optionalInsuranceNameEn: insurance['optionalNameEn'] as String? ?? '',
    );
  }
}

class CountryPacks {
  const CountryPacks(this.packs);

  final List<CountryPack> packs;

  static const String assetPath = 'assets/data/country_packs.json';

  static Future<CountryPacks> load({
    Future<String> Function(String path)? readAsset,
  }) async {
    final read = readAsset ?? rootBundle.loadString;
    return parse(await read(assetPath));
  }

  static CountryPacks parse(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Country packs must be a JSON object.');
    }
    final raw = decoded['packs'];
    return CountryPacks(
      raw is List
          ? raw
                .whereType<Map<String, dynamic>>()
                .map(CountryPack.fromJson)
                .toList(growable: false)
          : const [],
    );
  }

  CountryPack? byCode(String code) {
    for (final pack in packs) {
      if (pack.countryCode == code) {
        return pack;
      }
    }
    return null;
  }
}
