import 'dart:async';
import 'dart:developer' as developer;

import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/app_strings.dart';
import '../../../core/notifications/notification_scheduler.dart';
import '../../../core/paywall/pro_config.dart';
import '../domain/car_repository.dart';
import '../domain/fuel_stats.dart';
import '../domain/models.dart';
import '../domain/reminder_engine.dart';
import '../domain/templates.dart';

/// Application state for Moto/Car Log. Owns the [CarData] document,
/// persists every mutation, and re-syncs local notifications after each
/// change (including language switches — scheduled copy must follow the
/// UI language, the Pantry lesson).
class CarController extends ChangeNotifier {
  CarController({
    required this.repository,
    required this.library,
    required this.countryPacks,
    this.scheduler = const NoOpNotificationScheduler(),
    this.proConfig = const ProConfig(),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final CarRepository repository;
  final TemplateLibrary library;
  final CountryPacks countryPacks;
  final NotificationScheduler scheduler;
  final ProConfig proConfig;
  final DateTime Function() _now;

  CarData _data = const CarData();
  bool _loaded = false;
  int _idCounter = 0;

  /// Notification ids currently scheduled, so re-sync can cancel stale
  /// ones (done/snoozed/language change must not leave ghosts behind).
  Set<String> _scheduledIds = {};

  CarData get data => _data;
  bool get loaded => _loaded;
  AppSettings get settings => _data.settings;

  String newId() =>
      '${_now().microsecondsSinceEpoch}-${_idCounter++}';

  Vehicle? get selectedVehicle {
    final id = settings.selectedVehicleId;
    for (final vehicle in _data.vehicles) {
      if (vehicle.id == id) {
        return vehicle;
      }
    }
    return _data.vehicles.isEmpty ? null : _data.vehicles.first;
  }

  Future<void> load() async {
    final data = await repository.load();
    _data = data;
    _loaded = true;
    notifyListeners();
  }

  Future<void> _persist(CarData next, {AppStrings? strings}) async {
    _data = next;
    notifyListeners();
    await repository.save(next);
    if (strings != null) {
      await syncNotifications(strings);
    }
  }

  // --- vehicles -------------------------------------------------------

  bool get vehicleLimitReached => proConfig.vehicleLimitReached(
    vehicleCount: _data.vehicles.length,
    isPro: settings.isPro,
  );

  Future<Vehicle> addVehicle(
    Vehicle vehicle, {
    VehicleTemplate? template,
    AppStrings? strings,
  }) async {
    final chosen = template ?? library.generic;
    final rules = library.instantiate(
      chosen,
      vehicleId: vehicle.id,
      baseDate: vehicle.startDate,
      baseOdometerKm: vehicle.startOdometerKm ?? 0,
      newId: newId,
    );
    await _persist(
      _data.copyWith(
        vehicles: [..._data.vehicles, vehicle],
        rules: [..._data.rules, ...rules],
        settings: settings.copyWith(selectedVehicleId: vehicle.id),
      ),
      strings: strings,
    );
    return vehicle;
  }

  Future<void> updateVehicle(Vehicle vehicle, {AppStrings? strings}) async {
    await _persist(
      _data.copyWith(
        vehicles: [
          for (final v in _data.vehicles) v.id == vehicle.id ? vehicle : v,
        ],
      ),
      strings: strings,
    );
  }

  /// Deletes a vehicle and everything attached to it. Returns a snapshot
  /// for real undo (restore via [restoreData]).
  Future<CarData> deleteVehicle(String vehicleId, {AppStrings? strings}) async {
    final snapshot = _data;
    final vehicles = _data.vehicles.where((v) => v.id != vehicleId).toList();
    await _persist(
      _data.copyWith(
        vehicles: vehicles,
        fuelLogs: _data.fuelLogs.where((f) => f.vehicleId != vehicleId).toList(),
        expenses: _data.expenses.where((e) => e.vehicleId != vehicleId).toList(),
        rules: _data.rules.where((r) => r.vehicleId != vehicleId).toList(),
        events: _data.events.where((e) => e.vehicleId != vehicleId).toList(),
        documents:
            _data.documents.where((d) => d.vehicleId != vehicleId).toList(),
        settings: settings.copyWith(
          selectedVehicleId: vehicles.isEmpty ? null : vehicles.first.id,
        ),
      ),
      strings: strings,
    );
    return snapshot;
  }

  Future<void> restoreData(CarData snapshot, {AppStrings? strings}) =>
      _persist(snapshot, strings: strings);

  Future<void> selectVehicle(String vehicleId) async {
    await _persist(
      _data.copyWith(settings: settings.copyWith(selectedVehicleId: vehicleId)),
    );
  }

  // --- fuel -----------------------------------------------------------

  List<FuelLog> fuelLogsFor(String vehicleId) =>
      sortedFuelLogs(_data.fuelLogs.where((f) => f.vehicleId == vehicleId).toList());

  /// Returns false (and saves nothing) when the odometer goes backwards.
  Future<bool> saveFuelLog(FuelLog log, {AppStrings? strings}) async {
    final existing = fuelLogsFor(log.vehicleId);
    if (odometerGoesBackwards(existing, log.odometerKm, excludeId: log.id)) {
      return false;
    }
    final logs = [..._data.fuelLogs];
    final index = logs.indexWhere((f) => f.id == log.id);
    if (index >= 0) {
      logs[index] = log;
    } else {
      logs.add(log);
    }
    // Fuel expense is generated from the log, never entered twice.
    final expenses = _data.expenses.where((e) => e.fuelLogId != log.id).toList()
      ..add(
        Expense(
          id: 'fuel-expense-${log.id}',
          vehicleId: log.vehicleId,
          date: log.date,
          category: ExpenseCategory.fuel,
          amount: log.totalCost,
          odometerKm: log.odometerKm,
          fuelLogId: log.id,
        ),
      );
    await _persist(
      _data.copyWith(fuelLogs: logs, expenses: expenses),
      strings: strings,
    );
    return true;
  }

  Future<CarData> deleteFuelLog(String id, {AppStrings? strings}) async {
    final snapshot = _data;
    await _persist(
      _data.copyWith(
        fuelLogs: _data.fuelLogs.where((f) => f.id != id).toList(),
        expenses: _data.expenses.where((e) => e.fuelLogId != id).toList(),
      ),
      strings: strings,
    );
    return snapshot;
  }

  // --- expenses -------------------------------------------------------

  List<Expense> expensesFor(String vehicleId) {
    final list = _data.expenses.where((e) => e.vehicleId == vehicleId).toList();
    list.sort((a, b) => b.date.compareTo(a.date));
    return list;
  }

  Future<void> saveExpense(Expense expense, {AppStrings? strings}) async {
    final expenses = [..._data.expenses];
    final index = expenses.indexWhere((e) => e.id == expense.id);
    if (index >= 0) {
      expenses[index] = expense;
    } else {
      expenses.add(expense);
    }
    await _persist(_data.copyWith(expenses: expenses), strings: strings);
  }

  Future<CarData> deleteExpense(String id, {AppStrings? strings}) async {
    final snapshot = _data;
    await _persist(
      _data.copyWith(
        expenses: _data.expenses.where((e) => e.id != id).toList(),
      ),
      strings: strings,
    );
    return snapshot;
  }

  double expenseTotalInMonth(String vehicleId, DateTime month) {
    return expensesFor(vehicleId)
        .where((e) => e.date.year == month.year && e.date.month == month.month)
        .fold(0.0, (sum, e) => sum + e.amount);
  }

  Map<ExpenseCategory, double> expenseByCategoryInMonth(
    String vehicleId,
    DateTime month,
  ) {
    final totals = <ExpenseCategory, double>{};
    for (final expense in expensesFor(vehicleId)) {
      if (expense.date.year == month.year && expense.date.month == month.month) {
        totals[expense.category] =
            (totals[expense.category] ?? 0) + expense.amount;
      }
    }
    return totals;
  }

  // --- odometer / pace --------------------------------------------------

  List<OdometerPoint> odometerPointsFor(Vehicle vehicle) {
    final points = <OdometerPoint>[
      if (vehicle.startOdometerKm != null)
        OdometerPoint(date: vehicle.startDate, km: vehicle.startOdometerKm!),
      for (final log in fuelLogsFor(vehicle.id))
        OdometerPoint(date: log.date, km: log.odometerKm),
      for (final event in _data.events.where((e) => e.vehicleId == vehicle.id))
        if (event.odometerKm != null)
          OdometerPoint(date: event.completedDate, km: event.odometerKm!),
    ];
    points.sort((a, b) => a.date.compareTo(b.date));
    return points;
  }

  double? currentOdometerKm(Vehicle vehicle) {
    final points = odometerPointsFor(vehicle);
    return points.isEmpty ? null : points.last.km;
  }

  DrivingPace? paceFor(Vehicle vehicle) =>
      computeDrivingPace(odometerPointsFor(vehicle), _now());

  /// Manual odometer update without a fuel log (spec section 8: quick
  /// entry from home keeps forecasts fresh). Stored as a zero-litre
  /// marker? No — as a reminder event would pollute history, so it is a
  /// fuel log with 0 litres is also wrong. Instead it updates the
  /// vehicle's start odometer anchor only when no logs exist; otherwise
  /// it is recorded as an expense-free odometer point via a document?
  /// Simplest honest approach: a dedicated zero-cost expense is wrong too.
  /// We store it on the vehicle as the latest known odometer through
  /// [Vehicle.startOdometerKm] only pre-first-log; after that the fuel
  /// log is the odometer source. The UI therefore routes "update km"
  /// to the fuel form prefilled. This method exists for the pre-log case.
  Future<void> updateOdometerAnchor(
    Vehicle vehicle,
    double km, {
    AppStrings? strings,
  }) async {
    await updateVehicle(
      vehicle.copyWith(startOdometerKm: km),
      strings: strings,
    );
  }

  // --- reminders --------------------------------------------------------

  List<ReminderRule> rulesFor(String vehicleId) =>
      _data.rules.where((r) => r.vehicleId == vehicleId).toList();

  List<VehicleDocument> documentsFor(String vehicleId) =>
      _data.documents.where((d) => d.vehicleId == vehicleId).toList();

  List<ReminderAssessment> assessmentsFor(Vehicle vehicle) {
    final now = _now();
    final pace = paceFor(vehicle);
    final currentKm = currentOdometerKm(vehicle);
    final assessments = <ReminderAssessment>[
      for (final rule in rulesFor(vehicle.id))
        assessRule(
          rule,
          now: now,
          pace: pace,
          currentOdometerKm: currentKm,
          kmThreshold: settings.kmThreshold,
        ),
      for (final document in documentsFor(vehicle.id))
        assessDocument(document, now: now),
    ];
    assessments.sort((a, b) {
      int rank(ReminderAssessment x) => switch (x.status) {
        ReminderStatus.overdue => 0,
        ReminderStatus.dueSoon => 1,
        ReminderStatus.ok => 2,
        ReminderStatus.done => 3,
        ReminderStatus.disabled => 4,
      };
      final byRank = rank(a).compareTo(rank(b));
      if (byRank != 0) {
        return byRank;
      }
      final aDate = a.dueDate ?? a.forecastKmDate;
      final bDate = b.dueDate ?? b.forecastKmDate;
      if (aDate == null && bDate == null) {
        return 0;
      }
      if (aDate == null) {
        return 1;
      }
      if (bDate == null) {
        return -1;
      }
      return aDate.compareTo(bDate);
    });
    return assessments;
  }

  Future<void> saveRule(ReminderRule rule, {AppStrings? strings}) async {
    final rules = [..._data.rules];
    final index = rules.indexWhere((r) => r.id == rule.id);
    if (index >= 0) {
      rules[index] = rule;
    } else {
      rules.add(rule);
    }
    await _persist(_data.copyWith(rules: rules), strings: strings);
  }

  Future<CarData> deleteRule(String id, {AppStrings? strings}) async {
    final snapshot = _data;
    await _persist(
      _data.copyWith(rules: _data.rules.where((r) => r.id != id).toList()),
      strings: strings,
    );
    return snapshot;
  }

  /// "Đã làm": record the event, advance the cycle anchor for recurring
  /// rules, close one-shot rules (spec 3.1).
  Future<void> completeRule(
    ReminderRule rule, {
    double? odometerKm,
    AppStrings? strings,
  }) async {
    final now = _now();
    final event = ReminderEvent(
      id: newId(),
      ruleId: rule.id,
      vehicleId: rule.vehicleId,
      completedDate: now,
      odometerKm: odometerKm,
    );
    final updated = rule.recurring
        ? rule.copyWith(
            baseDate: now,
            baseOdometerKm: odometerKm ?? rule.baseOdometerKm,
            clearSnooze: true,
          )
        : rule.copyWith(completedAt: now, clearSnooze: true);
    await _persist(
      _data.copyWith(
        rules: [
          for (final r in _data.rules) r.id == rule.id ? updated : r,
        ],
        events: [..._data.events, event],
      ),
      strings: strings,
    );
  }

  /// "Nhắc lại sau 7 ngày".
  Future<void> snoozeRule(ReminderRule rule, {AppStrings? strings}) async {
    final updated = rule.copyWith(
      snoozedUntil: _now().add(const Duration(days: 7)),
    );
    await saveRule(updated, strings: strings);
  }

  Future<void> saveDocument(
    VehicleDocument document, {
    AppStrings? strings,
  }) async {
    final documents = [..._data.documents];
    final index = documents.indexWhere((d) => d.id == document.id);
    if (index >= 0) {
      documents[index] = document;
    } else {
      documents.add(document);
    }
    await _persist(_data.copyWith(documents: documents), strings: strings);
  }

  Future<CarData> deleteDocument(String id, {AppStrings? strings}) async {
    final snapshot = _data;
    await _persist(
      _data.copyWith(
        documents: _data.documents.where((d) => d.id != id).toList(),
      ),
      strings: strings,
    );
    return snapshot;
  }

  // --- settings ---------------------------------------------------------

  Future<void> updateSettings(
    AppSettings next, {
    AppStrings? strings,
  }) async {
    await _persist(_data.copyWith(settings: next), strings: strings);
  }

  // --- notification sync --------------------------------------------------

  /// Rebuilds the whole scheduled set from persisted data. Called on
  /// startup (reboot/timezone recovery), after every mutation, and on
  /// language switch. Failures are logged, never break the UI flow.
  Future<void> syncNotifications(AppStrings strings) async {
    try {
      final now = _now();
      final assessments = <ReminderAssessment>[];
      DrivingPace? pace;
      for (final vehicle in _data.vehicles) {
        pace = paceFor(vehicle);
        assessments.addAll(assessmentsFor(vehicle));
      }
      final requests = planNotifications(
        assessments: assessments,
        vehicleNames: {for (final v in _data.vehicles) v.id: v.displayName},
        settings: settings,
        strings: strings,
        now: now,
        pace: pace,
      );
      final nextIds = requests.map((r) => r.id).toSet();
      for (final staleId in _scheduledIds.difference(nextIds)) {
        await scheduler.cancel(staleId);
      }
      for (final request in requests) {
        await scheduler.schedule(request);
      }
      _scheduledIds = nextIds;
    } catch (error, stackTrace) {
      developer.log(
        'Notification sync failed: $error',
        name: 'MotoCarLog.Notifications',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }
}
