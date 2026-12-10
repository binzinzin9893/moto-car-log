/// Domain models for Moto/Car Log (spec section 6.1).
///
/// All models serialize to/from plain JSON maps with tolerant defaults so
/// older stored documents keep loading after fields are added (migration
/// safety is covered by tests). Dates are stored as ISO-8601 strings;
/// odometer values are kilometres (internal canonical unit — display
/// units come from the country pack, spec 5.2d).
library;

enum VehicleType { car, motorbike }

enum ReminderKind { date, km, combined }

enum ExpenseCategory {
  maintenance,
  fuel,
  insurance,
  inspectionFee,
  accessory,
  care,
  parking,
  fine,
  other,
}

enum DocumentType {
  bodyInsurance,
  liabilityInsurance,
  inspection,
  roadFee,
  service,
  other,
}

DateTime? _dateOrNull(Object? value) =>
    value is String ? DateTime.tryParse(value) : null;

double? _doubleOrNull(Object? value) => value is num ? value.toDouble() : null;

class Vehicle {
  const Vehicle({
    required this.id,
    required this.name,
    this.type = VehicleType.car,
    this.brand,
    this.model,
    this.year,
    this.plate,
    this.vin,
    this.engineNumber,
    this.color,
    required this.startDate,
    this.startOdometerKm,
    this.note,
    this.templateId,
    this.countryCode = 'VN',
  });

  final String id;
  final String name;
  final VehicleType type;
  final String? brand;
  final String? model;
  final int? year;
  final String? plate;

  /// Stored verbatim, never reformatted (spec slice A acceptance).
  final String? vin;
  final String? engineNumber;
  final String? color;
  final DateTime startDate;
  final double? startOdometerKm;
  final String? note;

  /// Schedule template chosen at creation; null = "Xe khác / nhập tay".
  final String? templateId;
  final String countryCode;

  String get displayName {
    final plateText = plate;
    if (plateText == null || plateText.isEmpty) {
      return name;
    }
    return '$name ($plateText)';
  }

  Vehicle copyWith({
    String? name,
    VehicleType? type,
    String? brand,
    String? model,
    int? year,
    String? plate,
    String? vin,
    String? engineNumber,
    String? color,
    DateTime? startDate,
    double? startOdometerKm,
    String? note,
    String? templateId,
    String? countryCode,
  }) {
    return Vehicle(
      id: id,
      name: name ?? this.name,
      type: type ?? this.type,
      brand: brand ?? this.brand,
      model: model ?? this.model,
      year: year ?? this.year,
      plate: plate ?? this.plate,
      vin: vin ?? this.vin,
      engineNumber: engineNumber ?? this.engineNumber,
      color: color ?? this.color,
      startDate: startDate ?? this.startDate,
      startOdometerKm: startOdometerKm ?? this.startOdometerKm,
      note: note ?? this.note,
      templateId: templateId ?? this.templateId,
      countryCode: countryCode ?? this.countryCode,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'type': type.name,
    'brand': brand,
    'model': model,
    'year': year,
    'plate': plate,
    'vin': vin,
    'engineNumber': engineNumber,
    'color': color,
    'startDate': startDate.toIso8601String(),
    'startOdometerKm': startOdometerKm,
    'note': note,
    'templateId': templateId,
    'countryCode': countryCode,
  };

  factory Vehicle.fromJson(Map<String, dynamic> json) {
    return Vehicle(
      id: json['id'] as String,
      name: json['name'] as String? ?? '',
      type: VehicleType.values.firstWhere(
        (t) => t.name == json['type'],
        orElse: () => VehicleType.car,
      ),
      brand: json['brand'] as String?,
      model: json['model'] as String?,
      year: (json['year'] as num?)?.toInt(),
      plate: json['plate'] as String?,
      vin: json['vin'] as String?,
      engineNumber: json['engineNumber'] as String?,
      color: json['color'] as String?,
      startDate: _dateOrNull(json['startDate']) ?? DateTime(2026),
      startOdometerKm: _doubleOrNull(json['startOdometerKm']),
      note: json['note'] as String?,
      templateId: json['templateId'] as String?,
      countryCode: json['countryCode'] as String? ?? 'VN',
    );
  }
}

class FuelLog {
  const FuelLog({
    required this.id,
    required this.vehicleId,
    required this.date,
    required this.odometerKm,
    required this.litres,
    required this.totalCost,
    this.fullTank = true,
    this.station,
    this.note,
  });

  final String id;
  final String vehicleId;
  final DateTime date;
  final double odometerKm;
  final double litres;

  /// Total paid, in the country pack currency (VND for VN).
  final double totalCost;
  final bool fullTank;
  final String? station;
  final String? note;

  double get unitPrice => litres > 0 ? totalCost / litres : 0;

  FuelLog copyWith({
    DateTime? date,
    double? odometerKm,
    double? litres,
    double? totalCost,
    bool? fullTank,
    String? station,
    String? note,
  }) {
    return FuelLog(
      id: id,
      vehicleId: vehicleId,
      date: date ?? this.date,
      odometerKm: odometerKm ?? this.odometerKm,
      litres: litres ?? this.litres,
      totalCost: totalCost ?? this.totalCost,
      fullTank: fullTank ?? this.fullTank,
      station: station ?? this.station,
      note: note ?? this.note,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'vehicleId': vehicleId,
    'date': date.toIso8601String(),
    'odometerKm': odometerKm,
    'litres': litres,
    'totalCost': totalCost,
    'fullTank': fullTank,
    'station': station,
    'note': note,
  };

  factory FuelLog.fromJson(Map<String, dynamic> json) {
    return FuelLog(
      id: json['id'] as String,
      vehicleId: json['vehicleId'] as String,
      date: _dateOrNull(json['date']) ?? DateTime(2026),
      odometerKm: _doubleOrNull(json['odometerKm']) ?? 0,
      litres: _doubleOrNull(json['litres']) ?? 0,
      totalCost: _doubleOrNull(json['totalCost']) ?? 0,
      fullTank: json['fullTank'] != false,
      station: json['station'] as String?,
      note: json['note'] as String?,
    );
  }
}

class Expense {
  const Expense({
    required this.id,
    required this.vehicleId,
    required this.date,
    required this.category,
    required this.amount,
    this.odometerKm,
    this.note,
    this.fuelLogId,
  });

  final String id;
  final String vehicleId;
  final DateTime date;
  final ExpenseCategory category;
  final double amount;
  final double? odometerKm;
  final String? note;

  /// Set only for fuel expenses generated from a [FuelLog] (spec slice D:
  /// fuel costs are never entered twice by hand).
  final String? fuelLogId;

  bool get isFuelGenerated => fuelLogId != null;

  Expense copyWith({
    DateTime? date,
    ExpenseCategory? category,
    double? amount,
    double? odometerKm,
    String? note,
  }) {
    return Expense(
      id: id,
      vehicleId: vehicleId,
      date: date ?? this.date,
      category: category ?? this.category,
      amount: amount ?? this.amount,
      odometerKm: odometerKm ?? this.odometerKm,
      note: note ?? this.note,
      fuelLogId: fuelLogId,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'vehicleId': vehicleId,
    'date': date.toIso8601String(),
    'category': category.name,
    'amount': amount,
    'odometerKm': odometerKm,
    'note': note,
    'fuelLogId': fuelLogId,
  };

  factory Expense.fromJson(Map<String, dynamic> json) {
    return Expense(
      id: json['id'] as String,
      vehicleId: json['vehicleId'] as String,
      date: _dateOrNull(json['date']) ?? DateTime(2026),
      category: ExpenseCategory.values.firstWhere(
        (c) => c.name == json['category'],
        orElse: () => ExpenseCategory.other,
      ),
      amount: _doubleOrNull(json['amount']) ?? 0,
      odometerKm: _doubleOrNull(json['odometerKm']),
      note: json['note'] as String?,
      fuelLogId: json['fuelLogId'] as String?,
    );
  }
}

class ReminderRule {
  const ReminderRule({
    required this.id,
    required this.vehicleId,
    required this.nameVi,
    required this.nameEn,
    required this.kind,
    this.intervalMonths,
    this.intervalKm,
    required this.baseDate,
    this.baseOdometerKm,
    this.recurring = true,
    this.enabled = true,
    this.templateItemKey,
    this.sourceLabel,
    this.confidence,
    this.customized = false,
    this.snoozedUntil,
    this.completedAt,
  });

  final String id;
  final String vehicleId;

  /// Task names are data (from a schedule template or typed by the user),
  /// carried bilingually so notifications localize with the UI.
  final String nameVi;
  final String nameEn;
  final ReminderKind kind;
  final int? intervalMonths;
  final double? intervalKm;

  /// Anchor for the current cycle: start date / last completion date.
  final DateTime baseDate;

  /// Anchor odometer for the current cycle (km-kind rules).
  final double? baseOdometerKm;
  final bool recurring;
  final bool enabled;

  /// Set when generated from a schedule template item.
  final String? templateItemKey;
  final String? sourceLabel;

  /// verified | unverified | estimate — shown as a label in the UI.
  final String? confidence;

  /// User edited this rule after template instantiation (spec 4.1):
  /// future template updates must not overwrite it.
  final bool customized;

  /// "Nhắc lại sau 7 ngày" — no reminder fires before this date.
  final DateTime? snoozedUntil;

  /// One-shot rules: when the user marked it done.
  final DateTime? completedAt;

  String nameFor(String languageCode) =>
      languageCode == 'en' ? nameEn : nameVi;

  ReminderRule copyWith({
    String? nameVi,
    String? nameEn,
    ReminderKind? kind,
    int? intervalMonths,
    double? intervalKm,
    DateTime? baseDate,
    double? baseOdometerKm,
    bool? recurring,
    bool? enabled,
    bool? customized,
    DateTime? snoozedUntil,
    bool clearSnooze = false,
    DateTime? completedAt,
  }) {
    return ReminderRule(
      id: id,
      vehicleId: vehicleId,
      nameVi: nameVi ?? this.nameVi,
      nameEn: nameEn ?? this.nameEn,
      kind: kind ?? this.kind,
      intervalMonths: intervalMonths ?? this.intervalMonths,
      intervalKm: intervalKm ?? this.intervalKm,
      baseDate: baseDate ?? this.baseDate,
      baseOdometerKm: baseOdometerKm ?? this.baseOdometerKm,
      recurring: recurring ?? this.recurring,
      enabled: enabled ?? this.enabled,
      templateItemKey: templateItemKey,
      sourceLabel: sourceLabel,
      confidence: confidence,
      customized: customized ?? this.customized,
      snoozedUntil: clearSnooze ? null : (snoozedUntil ?? this.snoozedUntil),
      completedAt: completedAt ?? this.completedAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'vehicleId': vehicleId,
    'nameVi': nameVi,
    'nameEn': nameEn,
    'kind': kind.name,
    'intervalMonths': intervalMonths,
    'intervalKm': intervalKm,
    'baseDate': baseDate.toIso8601String(),
    'baseOdometerKm': baseOdometerKm,
    'recurring': recurring,
    'enabled': enabled,
    'templateItemKey': templateItemKey,
    'sourceLabel': sourceLabel,
    'confidence': confidence,
    'customized': customized,
    'snoozedUntil': snoozedUntil?.toIso8601String(),
    'completedAt': completedAt?.toIso8601String(),
  };

  factory ReminderRule.fromJson(Map<String, dynamic> json) {
    return ReminderRule(
      id: json['id'] as String,
      vehicleId: json['vehicleId'] as String,
      nameVi: json['nameVi'] as String? ?? '',
      nameEn: json['nameEn'] as String? ?? (json['nameVi'] as String? ?? ''),
      kind: ReminderKind.values.firstWhere(
        (k) => k.name == json['kind'],
        orElse: () => ReminderKind.date,
      ),
      intervalMonths: (json['intervalMonths'] as num?)?.toInt(),
      intervalKm: _doubleOrNull(json['intervalKm']),
      baseDate: _dateOrNull(json['baseDate']) ?? DateTime(2026),
      baseOdometerKm: _doubleOrNull(json['baseOdometerKm']),
      recurring: json['recurring'] != false,
      enabled: json['enabled'] != false,
      templateItemKey: json['templateItemKey'] as String?,
      sourceLabel: json['sourceLabel'] as String?,
      confidence: json['confidence'] as String?,
      customized: json['customized'] == true,
      snoozedUntil: _dateOrNull(json['snoozedUntil']),
      completedAt: _dateOrNull(json['completedAt']),
    );
  }
}

class ReminderEvent {
  const ReminderEvent({
    required this.id,
    required this.ruleId,
    required this.vehicleId,
    required this.completedDate,
    this.odometerKm,
    this.expenseId,
    this.note,
  });

  final String id;
  final String ruleId;
  final String vehicleId;
  final DateTime completedDate;
  final double? odometerKm;
  final String? expenseId;
  final String? note;

  Map<String, dynamic> toJson() => {
    'id': id,
    'ruleId': ruleId,
    'vehicleId': vehicleId,
    'completedDate': completedDate.toIso8601String(),
    'odometerKm': odometerKm,
    'expenseId': expenseId,
    'note': note,
  };

  factory ReminderEvent.fromJson(Map<String, dynamic> json) {
    return ReminderEvent(
      id: json['id'] as String,
      ruleId: json['ruleId'] as String,
      vehicleId: json['vehicleId'] as String,
      completedDate: _dateOrNull(json['completedDate']) ?? DateTime(2026),
      odometerKm: _doubleOrNull(json['odometerKm']),
      expenseId: json['expenseId'] as String?,
      note: json['note'] as String?,
    );
  }
}

class VehicleDocument {
  const VehicleDocument({
    required this.id,
    required this.vehicleId,
    required this.type,
    required this.nameVi,
    required this.nameEn,
    this.startDate,
    this.expiryDate,
    this.reminderEnabled = true,
    this.note,
  });

  final String id;
  final String vehicleId;
  final DocumentType type;
  final String nameVi;
  final String nameEn;
  final DateTime? startDate;

  /// Null while waiting for the user to read the paper document
  /// (e.g. TNDS certificate handed over with the car).
  final DateTime? expiryDate;
  final bool reminderEnabled;
  final String? note;

  String nameFor(String languageCode) =>
      languageCode == 'en' ? nameEn : nameVi;

  VehicleDocument copyWith({
    DocumentType? type,
    String? nameVi,
    String? nameEn,
    DateTime? startDate,
    DateTime? expiryDate,
    bool? reminderEnabled,
    String? note,
  }) {
    return VehicleDocument(
      id: id,
      vehicleId: vehicleId,
      type: type ?? this.type,
      nameVi: nameVi ?? this.nameVi,
      nameEn: nameEn ?? this.nameEn,
      startDate: startDate ?? this.startDate,
      expiryDate: expiryDate ?? this.expiryDate,
      reminderEnabled: reminderEnabled ?? this.reminderEnabled,
      note: note ?? this.note,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'vehicleId': vehicleId,
    'type': type.name,
    'nameVi': nameVi,
    'nameEn': nameEn,
    'startDate': startDate?.toIso8601String(),
    'expiryDate': expiryDate?.toIso8601String(),
    'reminderEnabled': reminderEnabled,
    'note': note,
  };

  factory VehicleDocument.fromJson(Map<String, dynamic> json) {
    return VehicleDocument(
      id: json['id'] as String,
      vehicleId: json['vehicleId'] as String,
      type: DocumentType.values.firstWhere(
        (t) => t.name == json['type'],
        orElse: () => DocumentType.other,
      ),
      nameVi: json['nameVi'] as String? ?? '',
      nameEn: json['nameEn'] as String? ?? (json['nameVi'] as String? ?? ''),
      startDate: _dateOrNull(json['startDate']),
      expiryDate: _dateOrNull(json['expiryDate']),
      reminderEnabled: json['reminderEnabled'] != false,
      note: json['note'] as String?,
    );
  }
}

class AppSettings {
  const AppSettings({
    this.languageCode = 'vi',
    this.reminderHour = 7,
    this.reminderMinute = 30,
    this.kmThreshold = 500,
    this.defaultCountryCode = 'VN',
    this.isPro = false,
    this.onboardingDone = false,
    this.selectedVehicleId,
  });

  final String languageCode;

  /// Default 07:30 (spec 3.1) — before the morning commute decision point.
  final int reminderHour;
  final int reminderMinute;

  /// Distance reminder threshold in km (spec default 500).
  final double kmThreshold;
  final String defaultCountryCode;

  /// Local Pro flag for testing flows before store billing exists.
  final bool isPro;
  final bool onboardingDone;
  final String? selectedVehicleId;

  AppSettings copyWith({
    String? languageCode,
    int? reminderHour,
    int? reminderMinute,
    double? kmThreshold,
    String? defaultCountryCode,
    bool? isPro,
    bool? onboardingDone,
    String? selectedVehicleId,
  }) {
    return AppSettings(
      languageCode: languageCode ?? this.languageCode,
      reminderHour: reminderHour ?? this.reminderHour,
      reminderMinute: reminderMinute ?? this.reminderMinute,
      kmThreshold: kmThreshold ?? this.kmThreshold,
      defaultCountryCode: defaultCountryCode ?? this.defaultCountryCode,
      isPro: isPro ?? this.isPro,
      onboardingDone: onboardingDone ?? this.onboardingDone,
      selectedVehicleId: selectedVehicleId ?? this.selectedVehicleId,
    );
  }

  Map<String, dynamic> toJson() => {
    'languageCode': languageCode,
    'reminderHour': reminderHour,
    'reminderMinute': reminderMinute,
    'kmThreshold': kmThreshold,
    'defaultCountryCode': defaultCountryCode,
    'isPro': isPro,
    'onboardingDone': onboardingDone,
    'selectedVehicleId': selectedVehicleId,
  };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    return AppSettings(
      languageCode: json['languageCode'] as String? ?? 'vi',
      reminderHour: (json['reminderHour'] as num?)?.toInt() ?? 7,
      reminderMinute: (json['reminderMinute'] as num?)?.toInt() ?? 30,
      kmThreshold: _doubleOrNull(json['kmThreshold']) ?? 500,
      defaultCountryCode: json['defaultCountryCode'] as String? ?? 'VN',
      isPro: json['isPro'] == true,
      onboardingDone: json['onboardingDone'] == true,
      selectedVehicleId: json['selectedVehicleId'] as String?,
    );
  }
}

/// The whole persisted document. One JSON file, atomic writes, rolling
/// backup (see repository).
class CarData {
  const CarData({
    this.vehicles = const [],
    this.fuelLogs = const [],
    this.expenses = const [],
    this.rules = const [],
    this.events = const [],
    this.documents = const [],
    this.settings = const AppSettings(),
  });

  final List<Vehicle> vehicles;
  final List<FuelLog> fuelLogs;
  final List<Expense> expenses;
  final List<ReminderRule> rules;
  final List<ReminderEvent> events;
  final List<VehicleDocument> documents;
  final AppSettings settings;

  CarData copyWith({
    List<Vehicle>? vehicles,
    List<FuelLog>? fuelLogs,
    List<Expense>? expenses,
    List<ReminderRule>? rules,
    List<ReminderEvent>? events,
    List<VehicleDocument>? documents,
    AppSettings? settings,
  }) {
    return CarData(
      vehicles: vehicles ?? this.vehicles,
      fuelLogs: fuelLogs ?? this.fuelLogs,
      expenses: expenses ?? this.expenses,
      rules: rules ?? this.rules,
      events: events ?? this.events,
      documents: documents ?? this.documents,
      settings: settings ?? this.settings,
    );
  }

  Map<String, dynamic> toJson() => {
    'schemaVersion': 1,
    'vehicles': vehicles.map((v) => v.toJson()).toList(),
    'fuelLogs': fuelLogs.map((f) => f.toJson()).toList(),
    'expenses': expenses.map((e) => e.toJson()).toList(),
    'rules': rules.map((r) => r.toJson()).toList(),
    'events': events.map((e) => e.toJson()).toList(),
    'documents': documents.map((d) => d.toJson()).toList(),
    'settings': settings.toJson(),
  };

  factory CarData.fromJson(Map<String, dynamic> json) {
    List<T> list<T>(String key, T Function(Map<String, dynamic>) parse) {
      final raw = json[key];
      if (raw is! List) {
        return const [];
      }
      return raw
          .whereType<Map<String, dynamic>>()
          .map(parse)
          .toList(growable: false);
    }

    final rawSettings = json['settings'];
    return CarData(
      vehicles: list('vehicles', Vehicle.fromJson),
      fuelLogs: list('fuelLogs', FuelLog.fromJson),
      expenses: list('expenses', Expense.fromJson),
      rules: list('rules', ReminderRule.fromJson),
      events: list('events', ReminderEvent.fromJson),
      documents: list('documents', VehicleDocument.fromJson),
      settings: rawSettings is Map<String, dynamic>
          ? AppSettings.fromJson(rawSettings)
          : const AppSettings(),
    );
  }
}
