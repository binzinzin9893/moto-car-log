import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'notification_scheduler.dart';

/// Maps a stable string reminder id to the integer id the platform plugin
/// requires, using FNV-1a (32-bit). Deterministic across runs and devices —
/// unlike `String.hashCode`, which Dart does not guarantee to be stable —
/// so [LocalNotificationsScheduler.cancel] always finds the notification
/// that [LocalNotificationsScheduler.schedule] created.
int notificationIdForKey(String key) {
  var hash = 0x811c9dc5;
  for (final unit in key.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return hash & 0x7fffffff;
}

/// Production [NotificationScheduler] backed by `flutter_local_notifications`.
///
/// Platform setup that lives outside this file:
/// - Android: permissions and receivers in `AndroidManifest.xml`, core
///   library desugaring in `android/app/build.gradle.kts`.
/// - iOS: permission requests happen through [requestPermissions]; the
///   initialization settings below deliberately do NOT request at startup so
///   the prompt can appear in context (SPEC section 5.1).
/// - Windows: toast notifications via the plugin's Windows implementation.
///   Known platform limit: without MSIX package identity, `cancel` is a
///   no-op on Windows, so a reminder rescheduled there may still show its
///   earlier toast; in-app reminder lists always reflect current data.
///
/// Behaviour on a real device (permission prompts, exact-alarm delivery,
/// reboot rescheduling) is NOT verified in the build sandbox — see the
/// "not yet verified on a real device" section of the project README.
class LocalNotificationsScheduler implements NotificationScheduler {
  LocalNotificationsScheduler({
    FlutterLocalNotificationsPlugin? plugin,
    String channelName = 'Vehicle reminders',
    String channelDescription =
        'Reminders for vehicle maintenance, insurance and inspection.',
  }) : _plugin = plugin ?? FlutterLocalNotificationsPlugin(),
       _androidChannelName = channelName,
       _androidChannelDescription = channelDescription;

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;

  static const String _androidChannelId = 'vehicle_reminders';

  /// Channel name/description shown in the system notification settings.
  /// Localized by the caller from the string catalogue (`notif_channel_*`
  /// keys) at startup. Android freezes a channel's name/description at
  /// creation, so a later in-app language switch cannot rename it — the
  /// same platform limit every localized app lives with.
  final String _androidChannelName;
  final String _androidChannelDescription;

  @override
  Future<void> initialize() async {
    if (_initialized) {
      return;
    }
    tz_data.initializeTimeZones();
    try {
      final localTimezone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(localTimezone.identifier));
    } catch (_) {
      // Fall back to the timezone package default (UTC). Reminders would
      // fire at 07:30 UTC instead of 07:30 local — degraded, not broken,
      // and only when the platform refuses to report its timezone.
    }

    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(
        // Permissions are requested contextually via requestPermissions(),
        // not when the app first opens.
        requestAlertPermission: false,
        requestSoundPermission: false,
        requestBadgePermission: false,
      ),
      windows: WindowsInitializationSettings(
        // Working title / temporary bundle id — official store name
        // pending owner decision; rename together with the bundle id.
        appName: 'Moto/Car Log',
        appUserModelId: 'com.motocarlog.moto_car_log',
        // Fixed activation-callback GUID for this app; must stay stable
        // across releases or scheduled toasts lose their identity.
        guid: '3d71b6bb-7012-4df1-9331-2748878ca4ca',
      ),
    );
    await _plugin.initialize(settings: settings);
    _initialized = true;
  }

  @override
  Future<bool> requestPermissions() async {
    await initialize();

    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      final granted = await android.requestNotificationsPermission();
      // Exact alarms make the 07:30 reminder time reliable; if the user
      // declines, scheduling falls back to inexact mode instead of failing.
      await android.requestExactAlarmsPermission();
      return granted ?? false;
    }

    final ios = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    if (ios != null) {
      final granted = await ios.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
      );
      return granted ?? false;
    }

    return true;
  }

  @override
  Future<void> schedule(VehicleReminderRequest request) async {
    await initialize();
    final scheduled = tz.TZDateTime.from(request.scheduledAt, tz.local);
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _androidChannelId,
        _androidChannelName,
        channelDescription: _androidChannelDescription,
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: const DarwinNotificationDetails(),
      windows: const WindowsNotificationDetails(),
    );

    try {
      await _plugin.zonedSchedule(
        id: notificationIdForKey(request.id),
        title: request.title,
        body: request.body,
        scheduledDate: scheduled,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        payload: request.id,
      );
    } on Exception {
      // Exact-alarm permission missing (Android 14+) or another platform
      // refusal: retry inexact so the reminder still exists, just possibly
      // a few minutes late.
      await _plugin.zonedSchedule(
        id: notificationIdForKey(request.id),
        title: request.title,
        body: request.body,
        scheduledDate: scheduled,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: request.id,
      );
    }
  }

  @override
  Future<void> cancel(String id) async {
    await initialize();
    await _plugin.cancel(id: notificationIdForKey(id));
  }
}
