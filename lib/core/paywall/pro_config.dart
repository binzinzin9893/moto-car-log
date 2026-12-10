/// Free/Pro configuration (spec slice E).
///
/// PLACEHOLDER — the free-tier limits and Pro pricing are explicitly
/// PENDING the owner's decision (spec section 7, item 2). Nothing here is
/// a decided commercial number: [freeVehicleLimit] ships as `null`
/// (no limit enforced) until the owner chốt, and the paywall screen says
/// so in the UI. Tests inject a concrete limit to prove the gate works.
class ProConfig {
  const ProConfig({this.freeVehicleLimit});

  /// Maximum vehicles on the free plan, or null while undecided.
  final int? freeVehicleLimit;

  bool vehicleLimitReached({required int vehicleCount, required bool isPro}) {
    final limit = freeVehicleLimit;
    if (isPro || limit == null) {
      return false;
    }
    return vehicleCount >= limit;
  }
}
