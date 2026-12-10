import 'models.dart';

/// Fuel consumption and cost calculations (spec slice B).
///
/// Consumption uses the full-tank-to-full-tank method: only spans between
/// two consecutive full-tank fills count, and partial fills in between are
/// accumulated into the span. The litres burned over a span are the litres
/// added after the opening full fill up to and including the closing full
/// fill.
class FuelStats {
  const FuelStats({
    this.consumptionLitresPer100Km,
    this.fuelCostPerKm,
    this.validSpanKm = 0,
    this.validSpanLitres = 0,
  });

  final double? consumptionLitresPer100Km;
  final double? fuelCostPerKm;
  final double validSpanKm;
  final double validSpanLitres;

  bool get hasConsumption => consumptionLitresPer100Km != null;
}

List<FuelLog> sortedFuelLogs(List<FuelLog> logs) {
  final sorted = [...logs];
  sorted.sort((a, b) {
    final byDate = a.date.compareTo(b.date);
    return byDate != 0 ? byDate : a.odometerKm.compareTo(b.odometerKm);
  });
  return sorted;
}

FuelStats computeFuelStats(List<FuelLog> logs) {
  final sorted = sortedFuelLogs(logs);
  var spanKm = 0.0;
  var spanLitres = 0.0;
  var spanCost = 0.0;

  FuelLog? openingFull;
  var pendingLitres = 0.0;
  var pendingCost = 0.0;
  for (final log in sorted) {
    if (openingFull == null) {
      if (log.fullTank) {
        openingFull = log;
        pendingLitres = 0;
        pendingCost = 0;
      }
      continue;
    }
    pendingLitres += log.litres;
    pendingCost += log.totalCost;
    if (log.fullTank) {
      final distance = log.odometerKm - openingFull.odometerKm;
      if (distance > 0) {
        spanKm += distance;
        spanLitres += pendingLitres;
        spanCost += pendingCost;
      }
      openingFull = log;
      pendingLitres = 0;
      pendingCost = 0;
    }
  }

  if (spanKm <= 0) {
    return const FuelStats();
  }
  return FuelStats(
    consumptionLitresPer100Km: spanLitres / spanKm * 100,
    fuelCostPerKm: spanCost / spanKm,
    validSpanKm: spanKm,
    validSpanLitres: spanLitres,
  );
}

/// Total fuel cost in the calendar month containing [month].
double fuelCostInMonth(List<FuelLog> logs, DateTime month) {
  return logs
      .where((l) => l.date.year == month.year && l.date.month == month.month)
      .fold(0.0, (sum, l) => sum + l.totalCost);
}

/// True when [candidateOdometerKm] would move the odometer backwards
/// versus the latest existing entry (spec slice B: warn, never save
/// silently — a backwards odometer poisons every km forecast).
bool odometerGoesBackwards(
  List<FuelLog> existing,
  double candidateOdometerKm, {
  String? excludeId,
}) {
  double? latest;
  for (final log in existing) {
    if (log.id == excludeId) {
      continue;
    }
    if (latest == null || log.odometerKm > latest) {
      latest = log.odometerKm;
    }
  }
  return latest != null && candidateOdometerKm < latest;
}

/// One odometer observation, from any source (fuel log, vehicle start,
/// manual update, reminder completion).
class OdometerPoint {
  const OdometerPoint({required this.date, required this.km});

  final DateTime date;
  final double km;
}

/// Driving pace derived from odometer history (spec 3.1, km reminders).
class DrivingPace {
  const DrivingPace({
    required this.kmPerDay,
    required this.latestKm,
    required this.latestDate,
    required this.stale,
  });

  final double kmPerDay;
  final double latestKm;
  final DateTime latestDate;

  /// No odometer point for over 45 days: forecasts lose confidence
  /// (spec section 8) and the UI asks for an update instead.
  final bool stale;

  /// Estimated current odometer extrapolated to [now].
  double estimatedKmAt(DateTime now) {
    final days = now.difference(latestDate).inHours / 24;
    if (days <= 0) {
      return latestKm;
    }
    return latestKm + kmPerDay * days;
  }
}

/// Returns null until there are at least two points at least 7 days apart
/// (spec: never forecast from insufficient data).
DrivingPace? computeDrivingPace(List<OdometerPoint> points, DateTime now) {
  if (points.length < 2) {
    return null;
  }
  final sorted = [...points]..sort((a, b) => a.date.compareTo(b.date));
  final first = sorted.first;
  final last = sorted.last;
  final spanDays = last.date.difference(first.date).inHours / 24;
  if (spanDays < 7) {
    return null;
  }
  final distance = last.km - first.km;
  if (distance <= 0) {
    return null;
  }
  return DrivingPace(
    kmPerDay: distance / spanDays,
    latestKm: last.km,
    latestDate: last.date,
    stale: now.difference(last.date).inDays > 45,
  );
}
