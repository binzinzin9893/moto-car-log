import '../../../core/i18n/app_strings.dart';
import '../../../core/notifications/notification_scheduler.dart';
import 'fuel_stats.dart';
import 'models.dart';

/// Reminder evaluation + notification planning (spec section 3).
///
/// Pure functions over domain data: the same code drives the reminder
/// list UI and the scheduled local notifications, and is unit-tested
/// against the CX-5 first-year scenario from spec 3.4.

DateTime addMonths(DateTime date, int months) {
  final monthIndex = date.month - 1 + months;
  final year = date.year + monthIndex ~/ 12;
  final month = monthIndex % 12 + 1;
  final lastDay = DateTime(year, month + 1, 0).day;
  final day = date.day > lastDay ? lastDay : date.day;
  return DateTime(year, month, day, date.hour, date.minute);
}

enum ReminderStatus { ok, dueSoon, overdue, done, disabled }

/// Which dimension of a combined reminder fires first.
enum TriggerDimension { time, km }

class ReminderAssessment {
  const ReminderAssessment({
    required this.rule,
    required this.status,
    this.dueDate,
    this.dueKm,
    this.remainingKm,
    this.forecastKmDate,
    this.trigger,
    this.daysUntilDue,
  });

  final ReminderRule rule;
  final ReminderStatus status;

  /// Date-dimension due date (date and combined rules).
  final DateTime? dueDate;

  /// Odometer value at which the km dimension is due.
  final double? dueKm;

  /// Estimated km remaining (needs a known odometer; forecast needs pace).
  final double? remainingKm;

  /// Forecast date the km dimension is reached, when pace is known.
  final DateTime? forecastKmDate;

  final TriggerDimension? trigger;
  final int? daysUntilDue;

  bool get isActionable =>
      status == ReminderStatus.dueSoon || status == ReminderStatus.overdue;
}

ReminderAssessment assessRule(
  ReminderRule rule, {
  required DateTime now,
  DrivingPace? pace,
  double? currentOdometerKm,
  double kmThreshold = 500,
}) {
  if (!rule.enabled) {
    return ReminderAssessment(rule: rule, status: ReminderStatus.disabled);
  }
  if (rule.completedAt != null && !rule.recurring) {
    return ReminderAssessment(rule: rule, status: ReminderStatus.done);
  }

  DateTime? dueDate;
  if (rule.kind != ReminderKind.km && rule.intervalMonths != null) {
    dueDate = addMonths(rule.baseDate, rule.intervalMonths!);
  }

  double? dueKm;
  double? remainingKm;
  DateTime? forecastKmDate;
  if (rule.kind != ReminderKind.date && rule.intervalKm != null) {
    dueKm = (rule.baseOdometerKm ?? 0) + rule.intervalKm!;
    final estimatedNow = pace?.estimatedKmAt(now) ?? currentOdometerKm;
    if (estimatedNow != null) {
      remainingKm = dueKm - estimatedNow;
      if (pace != null && pace.kmPerDay > 0) {
        forecastKmDate = now.add(
          Duration(hours: (remainingKm / pace.kmPerDay * 24).round()),
        );
      }
    }
  }

  // Combined rules fire on whichever dimension arrives first (spec 3.1).
  TriggerDimension? trigger;
  if (rule.kind == ReminderKind.combined) {
    if (dueDate != null && forecastKmDate != null) {
      trigger = forecastKmDate.isBefore(dueDate)
          ? TriggerDimension.km
          : TriggerDimension.time;
    } else if (dueDate != null) {
      trigger = TriggerDimension.time;
    } else if (forecastKmDate != null) {
      trigger = TriggerDimension.km;
    }
  } else if (rule.kind == ReminderKind.km) {
    trigger = TriggerDimension.km;
  } else {
    trigger = TriggerDimension.time;
  }

  final daysUntilDue = dueDate == null
      ? null
      : DateTime(
          dueDate.year,
          dueDate.month,
          dueDate.day,
        ).difference(DateTime(now.year, now.month, now.day)).inDays;

  var status = ReminderStatus.ok;
  final dateOverdue = dueDate != null && now.isAfter(dueDate);
  final kmOverdue = remainingKm != null && remainingKm <= 0;
  // For combined rules only the firing dimension decides overdue/dueSoon,
  // mirroring the notification rule (spec 3.2).
  final overdue = switch (rule.kind) {
    ReminderKind.date => dateOverdue,
    ReminderKind.km => kmOverdue,
    ReminderKind.combined =>
      trigger == TriggerDimension.km ? kmOverdue : dateOverdue,
  };
  final dateSoon = daysUntilDue != null && daysUntilDue <= 30;
  final kmSoon = remainingKm != null && remainingKm <= kmThreshold;
  final dueSoon = switch (rule.kind) {
    ReminderKind.date => dateSoon,
    ReminderKind.km => kmSoon,
    ReminderKind.combined =>
      trigger == TriggerDimension.km ? kmSoon : dateSoon,
  };
  if (overdue) {
    status = ReminderStatus.overdue;
  } else if (dueSoon) {
    status = ReminderStatus.dueSoon;
  }

  return ReminderAssessment(
    rule: rule,
    status: status,
    dueDate: dueDate,
    dueKm: dueKm,
    remainingKm: remainingKm,
    forecastKmDate: forecastKmDate,
    trigger: trigger,
    daysUntilDue: daysUntilDue,
  );
}

/// Assessment for a document expiry (date-kind reminder, spec 6.1).
ReminderAssessment assessDocument(
  VehicleDocument document, {
  required DateTime now,
}) {
  final synthetic = ReminderRule(
    id: 'doc:${document.id}',
    vehicleId: document.vehicleId,
    nameVi: document.nameVi,
    nameEn: document.nameEn,
    kind: ReminderKind.date,
    intervalMonths: 0,
    baseDate: document.expiryDate ?? now,
    recurring: false,
    enabled: document.reminderEnabled && document.expiryDate != null,
  );
  if (document.expiryDate == null || !document.reminderEnabled) {
    return ReminderAssessment(
      rule: synthetic,
      status: ReminderStatus.disabled,
    );
  }
  return assessRule(synthetic, now: now);
}

String _fmtDate(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/'
    '${date.month.toString().padLeft(2, '0')}/${date.year}';

class _PlannedItem {
  _PlannedItem({
    required this.id,
    required this.vehicleId,
    required this.vehicleName,
    required this.taskName,
    required this.title,
    required this.body,
    required this.at,
  });

  final String id;
  final String vehicleId;
  final String vehicleName;
  final String taskName;
  final String title;
  final String body;
  final DateTime at;
}

/// Builds the concrete local notifications to schedule.
///
/// Rules (spec 3.1/3.2/8):
/// - date dimension: steps at due−30/7/1 days, then weekly while overdue;
/// - km dimension: at ~[kmThreshold] km remaining, again at ~100 km;
/// - combined: only the dimension that arrives first notifies;
/// - snooze is absolute — nothing fires before `snoozedUntil`;
/// - at most one notification per vehicle per morning: same-day items
///   merge into one grouped notification;
/// - horizon capped at 90 days (iOS pending-notification limit); farther
///   steps are created by later re-syncs.
List<VehicleReminderRequest> planNotifications({
  required List<ReminderAssessment> assessments,
  required Map<String, String> vehicleNames,
  required AppSettings settings,
  required AppStrings strings,
  required DateTime now,
  DrivingPace? pace,
}) {
  final horizon = now.add(const Duration(days: 90));
  final items = <_PlannedItem>[];

  DateTime atReminderTime(DateTime day) => DateTime(
    day.year,
    day.month,
    day.day,
    settings.reminderHour,
    settings.reminderMinute,
  );

  for (final assessment in assessments) {
    final rule = assessment.rule;
    if (assessment.status == ReminderStatus.disabled ||
        assessment.status == ReminderStatus.done) {
      continue;
    }
    final vehicleName = vehicleNames[rule.vehicleId] ?? rule.vehicleId;
    final taskName = rule.nameFor(strings.language.code);
    final snooze = rule.snoozedUntil;

    void addItem(String step, String title, String body, DateTime at) {
      var when = at;
      if (snooze != null && when.isBefore(snooze)) {
        when = atReminderTime(snooze);
      }
      if (!when.isAfter(now) || when.isAfter(horizon)) {
        return;
      }
      items.add(
        _PlannedItem(
          id: '${rule.id}:$step',
          vehicleId: rule.vehicleId,
          vehicleName: vehicleName,
          taskName: taskName,
          title: title,
          body: body,
          at: when,
        ),
      );
    }

    final useKmDimension =
        rule.kind == ReminderKind.km ||
        (rule.kind == ReminderKind.combined &&
            assessment.trigger == TriggerDimension.km);

    if (!useKmDimension && assessment.dueDate != null) {
      final due = assessment.dueDate!;
      for (final stepDays in const [30, 7, 1]) {
        addItem(
          'd$stepDays',
          strings.t(
            'notif_date_title',
            args: {'vehicle': vehicleName, 'task': taskName},
          ),
          strings.t(
            'notif_date_body',
            args: {
              'vehicle': vehicleName,
              'task': taskName,
              'days': '$stepDays',
              'date': _fmtDate(due),
            },
          ),
          atReminderTime(due.subtract(Duration(days: stepDays))),
        );
      }
      // Weekly overdue repeats: schedule the next few within horizon.
      var overdueAt = due.add(const Duration(days: 7));
      var guard = 0;
      while (!overdueAt.isAfter(horizon) && guard < 13) {
        final overdueDays = overdueAt.difference(due).inDays;
        addItem(
          'overdue$overdueDays',
          strings.t(
            'notif_overdue_title',
            args: {'vehicle': vehicleName, 'task': taskName},
          ),
          strings.t(
            'notif_overdue_body',
            args: {
              'vehicle': vehicleName,
              'task': taskName,
              'days': '$overdueDays',
              'date': _fmtDate(due),
            },
          ),
          atReminderTime(overdueAt),
        );
        overdueAt = overdueAt.add(const Duration(days: 7));
        guard++;
      }
    }

    // Pace for this rule: derive from its own forecast when available
    // (correct per vehicle), else fall back to the supplied pace.
    double? kmPerDay = pace?.kmPerDay;
    final forecast = assessment.forecastKmDate;
    if (forecast != null && assessment.remainingKm != null) {
      final forecastDays = forecast.difference(now).inHours / 24;
      if (forecastDays > 0 && assessment.remainingKm! > 0) {
        kmPerDay = assessment.remainingKm! / forecastDays;
      }
    }
    if (useKmDimension &&
        assessment.remainingKm != null &&
        kmPerDay != null &&
        kmPerDay > 0) {
      final remaining = assessment.remainingKm!;
      for (final threshold in [settings.kmThreshold, 100.0]) {
        if (threshold >= settings.kmThreshold && threshold != settings.kmThreshold) {
          continue;
        }
        final daysUntil = (remaining - threshold) / kmPerDay;
        final fireDay = daysUntil <= 0
            ? now.add(const Duration(days: 1))
            : now.add(Duration(hours: (daysUntil * 24).round()));
        final forecast = assessment.forecastKmDate ?? fireDay;
        final isCombined = rule.kind == ReminderKind.combined;
        addItem(
          'km${threshold.round()}',
          strings.t(
            'notif_km_title',
            args: {'vehicle': vehicleName, 'task': taskName},
          ),
          isCombined
              ? strings.t(
                  'notif_combined_km_body',
                  args: {
                    'vehicle': vehicleName,
                    'task': taskName,
                    'km': '${remaining.round()}',
                  },
                )
              : strings.t(
                  'notif_km_body',
                  args: {
                    'vehicle': vehicleName,
                    'task': taskName,
                    'km': '${threshold.round()}',
                    'date': _fmtDate(forecast),
                  },
                ),
          atReminderTime(fireDay),
        );
      }
    }

    // Combined rule firing on the time dimension uses the combined copy
    // for its nearest step: replace the d1 body when it exists. (The
    // 30/7-day steps keep the generic date copy.)
    if (rule.kind == ReminderKind.combined &&
        assessment.trigger == TriggerDimension.time &&
        assessment.dueDate != null) {
      final idx = items.indexWhere((i) => i.id == '${rule.id}:d1');
      if (idx >= 0) {
        final old = items[idx];
        items[idx] = _PlannedItem(
          id: old.id,
          vehicleId: old.vehicleId,
          vehicleName: old.vehicleName,
          taskName: old.taskName,
          title: old.title,
          body: strings.t(
            'notif_combined_time_body',
            args: {
              'vehicle': vehicleName,
              'task': taskName,
              'date': _fmtDate(assessment.dueDate!),
            },
          ),
          at: old.at,
        );
      }
    }
  }

  // Group same vehicle + same morning into a single notification.
  final byDay = <String, List<_PlannedItem>>{};
  for (final item in items) {
    final key =
        '${item.vehicleId}:${item.at.year}-${item.at.month}-${item.at.day}';
    byDay.putIfAbsent(key, () => []).add(item);
  }

  final requests = <VehicleReminderRequest>[];
  for (final group in byDay.values) {
    if (group.length == 1) {
      final item = group.single;
      requests.add(
        VehicleReminderRequest(
          id: item.id,
          title: item.title,
          body: item.body,
          scheduledAt: item.at,
        ),
      );
    } else {
      final first = group.first;
      final names = group.map((i) => i.taskName).toSet().join(', ');
      requests.add(
        VehicleReminderRequest(
          id:
              'group:${first.vehicleId}:${first.at.year}-${first.at.month}-${first.at.day}',
          title: strings.t(
            'notif_group_title',
            args: {'vehicle': first.vehicleName, 'count': '${group.length}'},
          ),
          body: strings.t(
            'notif_group_body',
            args: {
              'vehicle': first.vehicleName,
              'count': '${group.length}',
              'items': names,
            },
          ),
          scheduledAt: first.at,
        ),
      );
    }
  }
  requests.sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
  return requests;
}
