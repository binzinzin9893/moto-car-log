import 'dart:developer' as developer;

/// A notification request expressed without feature-specific model types.
class VehicleReminderRequest {
  const VehicleReminderRequest({
    required this.id,
    required this.title,
    required this.body,
    required this.scheduledAt,
  });

  final String id;
  final String title;
  final String body;
  final DateTime scheduledAt;
}

/// Platform-neutral notification boundary (same shape as Pantry Expiry).
abstract interface class NotificationScheduler {
  /// One-time setup (plugin initialisation, timezone, channels). Safe to
  /// call more than once; implementations make it idempotent.
  Future<void> initialize();

  /// Asks the platform for notification permission. Called contextually,
  /// not at cold start.
  Future<bool> requestPermissions();

  Future<void> schedule(VehicleReminderRequest request);

  Future<void> cancel(String id);
}

/// Scheduler used in tests and previews.
class NoOpNotificationScheduler implements NotificationScheduler {
  const NoOpNotificationScheduler();

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> requestPermissions() async => true;

  @override
  Future<void> schedule(VehicleReminderRequest request) async {
    developer.log(
      'Notification not scheduled (no-op): ${request.id} '
      'at ${request.scheduledAt.toIso8601String()}',
      name: 'MotoCarLog.Notifications',
    );
  }

  @override
  Future<void> cancel(String id) async {
    developer.log(
      'Notification cancel ignored (no-op): $id',
      name: 'MotoCarLog.Notifications',
    );
  }
}

/// Scheduler that records requests — used by sync tests to assert exactly
/// what would be scheduled on device.
class RecordingNotificationScheduler implements NotificationScheduler {
  final Map<String, VehicleReminderRequest> scheduled = {};
  final List<String> cancelled = [];

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> requestPermissions() async => true;

  @override
  Future<void> schedule(VehicleReminderRequest request) async {
    scheduled[request.id] = request;
  }

  @override
  Future<void> cancel(String id) async {
    cancelled.add(id);
    scheduled.remove(id);
  }
}
