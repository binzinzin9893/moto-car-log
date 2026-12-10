import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:moto_car_log/core/i18n/app_strings.dart';
import 'package:moto_car_log/core/notifications/notification_scheduler.dart';
import 'package:moto_car_log/core/paywall/pro_config.dart';
import 'package:moto_car_log/core/storage/file_local_store.dart';
import 'package:moto_car_log/core/storage/local_store.dart';
import 'package:moto_car_log/features/car/application/car_controller.dart';
import 'package:moto_car_log/features/car/domain/car_repository.dart';
import 'package:moto_car_log/features/car/domain/fuel_stats.dart';
import 'package:moto_car_log/features/car/domain/models.dart';
import 'package:moto_car_log/features/car/domain/reminder_engine.dart';
import 'package:moto_car_log/features/car/domain/templates.dart';

/// NOTE: the "CX-5 first year" scenario below is a TEST FIXTURE with
/// fictional data, mirroring the shape of spec 3.4. No real person's
/// vehicle data is seeded into the shipped app (owner instruction
/// 2026-12-10): the app starts empty with onboarding.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late TemplateLibrary library;
  late CountryPacks packs;
  late AppStrings stringsVi;
  late AppStrings stringsEn;

  setUpAll(() async {
    library = await TemplateLibrary.load();
    packs = await CountryPacks.load();
    stringsVi = await AppStrings.load();
    stringsEn = stringsVi.withLanguage(AppLanguage.en);
  });

  group('storage', () {
    test('round-trip preserves every vehicle field verbatim', () async {
      final store = InMemoryLocalStore();
      final repo = CarRepository(store);
      final data = CarData(
        vehicles: [
          Vehicle(
            id: 'v1',
            name: 'Xe nhà',
            brand: 'Mazda',
            model: 'CX-5',
            year: 2026,
            plate: '00A-000.00',
            vin: 'TESTVIN0000000001',
            engineNumber: 'TESTENG01',
            color: 'Trắng',
            startDate: DateTime(2026, 12, 17),
            startOdometerKm: 12,
            templateId: 'mazda-cx5',
          ),
        ],
        settings: const AppSettings(languageCode: 'en'),
      );
      await repo.save(data);
      final loaded = await repo.load();
      final vehicle = loaded.vehicles.single;
      expect(vehicle.plate, '00A-000.00');
      expect(vehicle.vin, 'TESTVIN0000000001');
      expect(vehicle.engineNumber, 'TESTENG01');
      expect(vehicle.startDate, DateTime(2026, 12, 17));
      expect(loaded.settings.languageCode, 'en');
    });

    test('corrupt main document falls back to rolling backup', () async {
      final store = InMemoryLocalStore();
      final repo = CarRepository(store);
      await repo.save(
        CarData(
          vehicles: [
            Vehicle(id: 'v1', name: 'A', startDate: DateTime(2026)),
          ],
        ),
      );
      await repo.save(
        CarData(
          vehicles: [
            Vehicle(id: 'v1', name: 'B', startDate: DateTime(2026)),
          ],
        ),
      );
      // Simulate a torn write corrupting the main document.
      await store.write('moto_car_log.v1', '{not json');
      final loaded = await repo.load();
      expect(loaded.vehicles.single.name, 'A');
    });

    test('old document missing new fields still loads (migration)', () async {
      final store = InMemoryLocalStore({
        'moto_car_log.v1': jsonEncode({
          'vehicles': [
            {'id': 'v1', 'name': 'Old', 'startDate': '2025-01-01T00:00:00.000'},
          ],
        }),
      });
      final loaded = await CarRepository(store).load();
      expect(loaded.vehicles.single.name, 'Old');
      expect(loaded.vehicles.single.countryCode, 'VN');
      expect(loaded.settings.reminderHour, 7);
      expect(loaded.settings.reminderMinute, 30);
    });

    test('file store survives restart (atomic write)', () async {
      final dir = await Directory.systemTemp.createTemp('moto_car_log_test');
      addTearDown(() => dir.delete(recursive: true));
      final repo = CarRepository(FileLocalStore(dir.path));
      await repo.save(
        CarData(
          vehicles: [Vehicle(id: 'v1', name: 'A', startDate: DateTime(2026))],
        ),
      );
      final reopened = CarRepository(FileLocalStore(dir.path));
      expect((await reopened.load()).vehicles.single.name, 'A');
    });

    test('app starts empty — no seeded personal vehicle', () async {
      final controller = CarController(
        repository: CarRepository(InMemoryLocalStore()),
        library: library,
        countryPacks: packs,
      );
      await controller.load();
      expect(controller.data.vehicles, isEmpty);
      expect(controller.selectedVehicle, isNull);
    });
  });

  group('templates & country pack', () {
    test('CX-5 template instantiates the full spec 3.3 schedule', () {
      var counter = 0;
      final template = library.byId('mazda-cx5')!;
      final rules = library.instantiate(
        template,
        vehicleId: 'v1',
        baseDate: DateTime(2026, 12, 17),
        baseOdometerKm: 0,
        newId: () => 'r${counter++}',
      );
      expect(rules.length, template.items.length);
      final oil = rules.firstWhere((r) => r.templateItemKey == 'engine_oil');
      expect(oil.kind, ReminderKind.combined);
      expect(oil.intervalKm, 5000);
      expect(oil.intervalMonths, 6);
      final first = rules.firstWhere(
        (r) => r.templateItemKey == 'first_inspection',
      );
      expect(first.intervalKm, 1000);
      expect(first.recurring, isFalse);
      // Estimate-flagged items keep their flag into the rules.
      final cabin = rules.firstWhere((r) => r.templateItemKey == 'cabin_filter');
      expect(cabin.confidence, 'estimate');
    });

    test('Toyota and VinFast frames exist with confidence flags', () {
      final toyota = library.byId('toyota-petrol-frame')!;
      expect(toyota.items.first.intervalKm, 1000);
      final vinfast = library.byId('vinfast-ev-frame')!;
      expect(vinfast.confidence, 'unverified');
      expect(
        vinfast.items.any((i) => i.intervalKm == 12000),
        isTrue,
      );
      // EV schedule must not contain engine-oil items.
      expect(
        vinfast.items.any((i) => i.key.contains('engine_oil')),
        isFalse,
      );
    });

    test('missing template falls back to generic, never crashes', () {
      final empty = TemplateLibrary.parse('{"templates": []}');
      expect(empty.generic.items, isEmpty);
      expect(empty.byId('mazda-cx5'), isNull);
      final generic = library.generic;
      expect(generic.isGeneric, isTrue);
      expect(generic.items, isNotEmpty);
    });

    test('VN country pack carries inspection/insurance rules as data', () {
      final vn = packs.byCode('VN')!;
      expect(vn.status, 'verified');
      expect(vn.newCarFirstCycleMonths, 36);
      expect(vn.newCarFirstInspectionExempt, isTrue);
      expect(vn.currency, 'VND');
      expect(vn.distanceUnit, 'km');
    });
  });

  group('fuel stats', () {
    FuelLog log(String id, int day, double km, double litres, double cost,
        {bool full = true}) {
      return FuelLog(
        id: id,
        vehicleId: 'v1',
        date: DateTime(2027, 1, day),
        odometerKm: km,
        litres: litres,
        totalCost: cost,
        fullTank: full,
      );
    }

    test('full-to-full consumption with a partial fill in between', () {
      // Full at 1000km, partial +10L, full at 1500km with +30L:
      // burned 40L over 500km = 8.0 L/100km.
      final stats = computeFuelStats([
        log('a', 1, 1000, 40, 800000),
        log('b', 10, 1250, 10, 200000, full: false),
        log('c', 20, 1500, 30, 600000),
      ]);
      expect(stats.consumptionLitresPer100Km, closeTo(8.0, 0.001));
      expect(stats.fuelCostPerKm, closeTo(1600, 0.001));
    });

    test('no closing full fill -> no consumption figure', () {
      final stats = computeFuelStats([log('a', 1, 1000, 40, 800000)]);
      expect(stats.hasConsumption, isFalse);
    });

    test('odometer going backwards is detected', () {
      final existing = [log('a', 1, 1000, 40, 800000)];
      expect(odometerGoesBackwards(existing, 900), isTrue);
      expect(odometerGoesBackwards(existing, 1100), isFalse);
      expect(odometerGoesBackwards(existing, 900, excludeId: 'a'), isFalse);
    });

    test('pace needs two points at least 7 days apart', () {
      final now = DateTime(2027, 2, 1);
      expect(
        computeDrivingPace(
          [OdometerPoint(date: DateTime(2027, 1, 30), km: 0)],
          now,
        ),
        isNull,
      );
      expect(
        computeDrivingPace(
          [
            OdometerPoint(date: DateTime(2027, 1, 28), km: 0),
            OdometerPoint(date: DateTime(2027, 1, 31), km: 90),
          ],
          now,
        ),
        isNull,
      );
      final pace = computeDrivingPace(
        [
          OdometerPoint(date: DateTime(2027, 1, 1), km: 0),
          OdometerPoint(date: DateTime(2027, 1, 31), km: 900),
        ],
        now,
      )!;
      expect(pace.kmPerDay, closeTo(30, 0.1));
      expect(pace.stale, isFalse);
      final stalePace = computeDrivingPace(
        [
          OdometerPoint(date: DateTime(2026, 11, 1), km: 0),
          OdometerPoint(date: DateTime(2026, 12, 1), km: 900),
        ],
        now,
      )!;
      expect(stalePace.stale, isTrue);
    });
  });

  group('reminder engine', () {
    ReminderRule dateRule({DateTime? base, int months = 12}) {
      return ReminderRule(
        id: 'r1',
        vehicleId: 'v1',
        nameVi: 'Bảo hiểm thân vỏ',
        nameEn: 'Body insurance',
        kind: ReminderKind.date,
        intervalMonths: months,
        baseDate: base ?? DateTime(2026, 12, 17),
      );
    }

    test('date rule plans 30/7/1 steps at 07:30', () {
      final now = DateTime(2027, 10, 1);
      final assessment = assessRule(dateRule(), now: now);
      expect(assessment.dueDate, DateTime(2027, 12, 17));
      final planned = planNotifications(
        assessments: [assessment],
        vehicleNames: {'v1': 'CX-5'},
        settings: const AppSettings(),
        strings: stringsVi,
        now: now,
      );
      final times = planned.map((p) => p.scheduledAt).toList();
      expect(times, contains(DateTime(2027, 11, 17, 7, 30)));
      expect(times, contains(DateTime(2027, 12, 10, 7, 30)));
      expect(times, contains(DateTime(2027, 12, 16, 7, 30)));
    });

    test('overdue date rule repeats weekly', () {
      final now = DateTime(2027, 12, 20);
      final assessment = assessRule(dateRule(), now: now);
      expect(assessment.status, ReminderStatus.overdue);
      final planned = planNotifications(
        assessments: [assessment],
        vehicleNames: {'v1': 'CX-5'},
        settings: const AppSettings(),
        strings: stringsVi,
        now: now,
      );
      expect(
        planned.map((p) => p.scheduledAt),
        contains(DateTime(2027, 12, 24, 7, 30)),
      );
    });

    test('snooze pushes notifications out by 7 days', () {
      final now = DateTime(2027, 12, 15);
      final rule = dateRule().copyWith(
        snoozedUntil: now.add(const Duration(days: 7)),
      );
      final planned = planNotifications(
        assessments: [assessRule(rule, now: now)],
        vehicleNames: {'v1': 'CX-5'},
        settings: const AppSettings(),
        strings: stringsVi,
        now: now,
      );
      expect(planned, isNotEmpty);
      for (final request in planned) {
        expect(
          request.scheduledAt.isBefore(DateTime(2027, 12, 22)),
          isFalse,
          reason: 'nothing fires before snooze expiry',
        );
      }
    });

    test('km rule forecasts from pace and fires at 500 then 100 km', () {
      final rule = ReminderRule(
        id: 'r-km',
        vehicleId: 'v1',
        nameVi: 'Kiểm tra tổng quát lần đầu',
        nameEn: 'First inspection',
        kind: ReminderKind.km,
        intervalKm: 1000,
        baseDate: DateTime(2026, 12, 17),
        baseOdometerKm: 0,
        recurring: false,
      );
      final now = DateTime(2027, 1, 1);
      final pace = DrivingPace(
        kmPerDay: 30,
        latestKm: 450,
        latestDate: now,
        stale: false,
      );
      final assessment = assessRule(
        rule,
        now: now,
        pace: pace,
        currentOdometerKm: 450,
      );
      expect(assessment.remainingKm, closeTo(550, 1));
      // 550 km at 30 km/day ≈ 18 days.
      expect(
        assessment.forecastKmDate!.difference(now).inDays,
        inInclusiveRange(17, 19),
      );
      final planned = planNotifications(
        assessments: [assessment],
        vehicleNames: {'v1': 'CX-5'},
        settings: const AppSettings(),
        strings: stringsVi,
        now: now,
        pace: pace,
      );
      expect(planned.length, 2);
      expect(planned.first.body, contains('500'));
    });

    test('combined rule: month dimension first (short-trip pattern)', () {
      final rule = ReminderRule(
        id: 'r-oil',
        vehicleId: 'v1',
        nameVi: 'Thay dầu động cơ + lọc dầu',
        nameEn: 'Engine oil change',
        kind: ReminderKind.combined,
        intervalKm: 5000,
        intervalMonths: 6,
        baseDate: DateTime(2026, 12, 17),
        baseOdometerKm: 0,
      );
      final now = DateTime(2027, 5, 1);
      // Slow pace: 10 km/day -> km mark far away, month mark 17/06/2027.
      final pace = DrivingPace(
        kmPerDay: 10,
        latestKm: 1350,
        latestDate: now,
        stale: false,
      );
      final assessment = assessRule(
        rule,
        now: now,
        pace: pace,
        currentOdometerKm: 1350,
      );
      expect(assessment.trigger, TriggerDimension.time);
      expect(assessment.dueDate, DateTime(2027, 6, 17));
    });

    test('combined rule: km dimension first (fast pace)', () {
      final rule = ReminderRule(
        id: 'r-oil',
        vehicleId: 'v1',
        nameVi: 'Thay dầu động cơ + lọc dầu',
        nameEn: 'Engine oil change',
        kind: ReminderKind.combined,
        intervalKm: 5000,
        intervalMonths: 6,
        baseDate: DateTime(2026, 12, 17),
        baseOdometerKm: 0,
      );
      final now = DateTime(2027, 2, 1);
      final pace = DrivingPace(
        kmPerDay: 100,
        latestKm: 4600,
        latestDate: now,
        stale: false,
      );
      final assessment = assessRule(
        rule,
        now: now,
        pace: pace,
        currentOdometerKm: 4600,
      );
      expect(assessment.trigger, TriggerDimension.km);
      expect(assessment.status, ReminderStatus.dueSoon);
    });

    test('three items same morning merge into one grouped notification', () {
      final now = DateTime(2027, 11, 1);
      final assessments = [
        for (var i = 0; i < 3; i++)
          assessRule(
            ReminderRule(
              id: 'r$i',
              vehicleId: 'v1',
              nameVi: 'Việc $i',
              nameEn: 'Task $i',
              kind: ReminderKind.date,
              intervalMonths: 12,
              baseDate: DateTime(2026, 12, 17),
            ),
            now: now,
          ),
      ];
      final planned = planNotifications(
        assessments: assessments,
        vehicleNames: {'v1': 'CX-5'},
        settings: const AppSettings(),
        strings: stringsVi,
        now: now,
      );
      final onNov17 = planned
          .where((p) => p.scheduledAt == DateTime(2027, 11, 17, 7, 30))
          .toList();
      expect(onNov17.length, 1);
      expect(onNov17.single.id, startsWith('group:'));
      expect(onNov17.single.body, contains('3 việc'));
    });

    test('notification copy follows language (VI vs EN)', () {
      final now = DateTime(2027, 11, 1);
      final assessment = assessRule(dateRule(), now: now);
      final vi = planNotifications(
        assessments: [assessment],
        vehicleNames: {'v1': 'CX-5'},
        settings: const AppSettings(),
        strings: stringsVi,
        now: now,
      );
      final en = planNotifications(
        assessments: [assessment],
        vehicleNames: {'v1': 'CX-5'},
        settings: const AppSettings(languageCode: 'en'),
        strings: stringsEn,
        now: now,
      );
      expect(vi.first.body, contains('hết hạn'));
      expect(en.first.body, contains('expires in 30 days'));
    });
  });

  group('CX-5 first-year scenario (fictional fixture, spec 3.4 shape)', () {
    test('seeded-by-hand vehicle produces the expected first-year dues',
        () async {
      final store = InMemoryLocalStore();
      final controller = CarController(
        repository: CarRepository(store),
        library: library,
        countryPacks: packs,
        now: () => DateTime(2026, 12, 17),
      );
      await controller.load();
      final vehicle = Vehicle(
        id: controller.newId(),
        name: 'CX-5',
        brand: 'Mazda',
        model: 'CX-5',
        plate: '00A-000.00',
        startDate: DateTime(2026, 12, 17),
        startOdometerKm: 0,
        templateId: 'mazda-cx5',
      );
      await controller.addVehicle(
        vehicle,
        template: library.byId('mazda-cx5'),
      );
      await controller.saveDocument(
        VehicleDocument(
          id: controller.newId(),
          vehicleId: vehicle.id,
          type: DocumentType.bodyInsurance,
          nameVi: 'Bảo hiểm thân vỏ',
          nameEn: 'Body insurance',
          startDate: DateTime(2026, 12, 17),
          expiryDate: DateTime(2027, 12, 17),
        ),
      );
      await controller.saveDocument(
        VehicleDocument(
          id: controller.newId(),
          vehicleId: vehicle.id,
          type: DocumentType.inspection,
          nameVi: 'Đăng kiểm',
          nameEn: 'Vehicle inspection',
          startDate: DateTime(2026, 12, 7),
          expiryDate: DateTime(2029, 12, 7),
        ),
      );

      final assessments = controller.assessmentsFor(vehicle);
      final oil = assessments.firstWhere(
        (a) => a.rule.templateItemKey == 'engine_oil',
      );
      expect(oil.dueDate, DateTime(2027, 6, 17));
      expect(oil.dueKm, 5000);
      final insurance = assessments.firstWhere(
        (a) => a.rule.id.startsWith('doc:') && a.dueDate?.year == 2027,
      );
      expect(insurance.dueDate, DateTime(2027, 12, 17));
      final inspection = assessments.firstWhere(
        (a) => a.dueDate?.year == 2029,
      );
      expect(inspection.dueDate, DateTime(2029, 12, 7));
    });
  });

  group('controller flows', () {
    Future<CarController> makeController(
      RecordingNotificationScheduler scheduler,
    ) async {
      final controller = CarController(
        repository: CarRepository(InMemoryLocalStore()),
        library: library,
        countryPacks: packs,
        scheduler: scheduler,
        now: () => DateTime(2027, 1, 15),
      );
      await controller.load();
      return controller;
    }

    test('complete recurring rule advances anchor and records event',
        () async {
      final scheduler = RecordingNotificationScheduler();
      final controller = await makeController(scheduler);
      final vehicle = Vehicle(
        id: controller.newId(),
        name: 'CX-5',
        startDate: DateTime(2026, 12, 17),
        startOdometerKm: 0,
        templateId: 'mazda-cx5',
      );
      await controller.addVehicle(
        vehicle,
        template: library.byId('mazda-cx5'),
        strings: stringsVi,
      );
      final oil = controller
          .rulesFor(vehicle.id)
          .firstWhere((r) => r.templateItemKey == 'engine_oil');
      await controller.completeRule(
        oil,
        odometerKm: 4800,
        strings: stringsVi,
      );
      final updated = controller
          .rulesFor(vehicle.id)
          .firstWhere((r) => r.id == oil.id);
      expect(updated.baseDate, DateTime(2027, 1, 15));
      expect(updated.baseOdometerKm, 4800);
      expect(controller.data.events.length, 1);
      expect(scheduler.scheduled, isNotEmpty);
    });

    test('fuel log generates exactly one fuel expense; delete + undo',
        () async {
      final scheduler = RecordingNotificationScheduler();
      final controller = await makeController(scheduler);
      final vehicle = Vehicle(
        id: controller.newId(),
        name: 'CX-5',
        startDate: DateTime(2026, 12, 17),
        startOdometerKm: 0,
      );
      await controller.addVehicle(vehicle, template: library.generic);
      final log = FuelLog(
        id: controller.newId(),
        vehicleId: vehicle.id,
        date: DateTime(2027, 1, 10),
        odometerKm: 500,
        litres: 30,
        totalCost: 600000,
      );
      expect(await controller.saveFuelLog(log, strings: stringsVi), isTrue);
      final fuelExpenses = controller
          .expensesFor(vehicle.id)
          .where((e) => e.category == ExpenseCategory.fuel)
          .toList();
      expect(fuelExpenses.length, 1);
      expect(fuelExpenses.single.amount, 600000);

      // Backwards odometer is refused.
      final bad = FuelLog(
        id: controller.newId(),
        vehicleId: vehicle.id,
        date: DateTime(2027, 1, 12),
        odometerKm: 400,
        litres: 10,
        totalCost: 200000,
      );
      expect(await controller.saveFuelLog(bad, strings: stringsVi), isFalse);

      final snapshot = await controller.deleteFuelLog(
        log.id,
        strings: stringsVi,
      );
      expect(controller.fuelLogsFor(vehicle.id), isEmpty);
      expect(
        controller
            .expensesFor(vehicle.id)
            .where((e) => e.category == ExpenseCategory.fuel),
        isEmpty,
      );
      await controller.restoreData(snapshot, strings: stringsVi);
      expect(controller.fuelLogsFor(vehicle.id).length, 1);
    });

    test('expense totals by month and category', () async {
      final scheduler = RecordingNotificationScheduler();
      final controller = await makeController(scheduler);
      final vehicle = Vehicle(
        id: controller.newId(),
        name: 'CX-5',
        startDate: DateTime(2026, 12, 17),
      );
      await controller.addVehicle(vehicle, template: library.generic);
      await controller.saveExpense(
        Expense(
          id: controller.newId(),
          vehicleId: vehicle.id,
          date: DateTime(2027, 1, 5),
          category: ExpenseCategory.accessory,
          amount: 15000000,
        ),
      );
      await controller.saveExpense(
        Expense(
          id: controller.newId(),
          vehicleId: vehicle.id,
          date: DateTime(2027, 1, 20),
          category: ExpenseCategory.care,
          amount: 100000,
        ),
      );
      await controller.saveExpense(
        Expense(
          id: controller.newId(),
          vehicleId: vehicle.id,
          date: DateTime(2026, 12, 20),
          category: ExpenseCategory.care,
          amount: 999000,
        ),
      );
      expect(
        controller.expenseTotalInMonth(vehicle.id, DateTime(2027, 1)),
        15100000,
      );
      final byCategory = controller.expenseByCategoryInMonth(
        vehicle.id,
        DateTime(2027, 1),
      );
      expect(byCategory[ExpenseCategory.accessory], 15000000);
      expect(byCategory[ExpenseCategory.care], 100000);
    });

    test('paywall gate respects injected placeholder limit', () {
      const config = ProConfig(freeVehicleLimit: 1);
      expect(config.vehicleLimitReached(vehicleCount: 0, isPro: false), isFalse);
      expect(config.vehicleLimitReached(vehicleCount: 1, isPro: false), isTrue);
      expect(config.vehicleLimitReached(vehicleCount: 5, isPro: true), isFalse);
      // Shipped default: undecided -> no limit enforced.
      expect(
        const ProConfig().vehicleLimitReached(vehicleCount: 99, isPro: false),
        isFalse,
      );
    });
  });
}
