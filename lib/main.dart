import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'core/i18n/app_strings.dart';
import 'core/notifications/local_notifications_scheduler.dart';
import 'core/storage/file_local_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Production persistence: one JSON document in the app documents
  // directory, atomic writes, rolling backup (see CarRepository).
  final documentsDirectory = await getApplicationDocumentsDirectory();
  final localStore = FileLocalStore(documentsDirectory.path);

  // Notification channel name/description from the string catalogue so
  // system settings show localized text (Android freezes channel names
  // at creation — same platform limit as Pantry).
  var channelName = 'Vehicle reminders';
  var channelDescription =
      'Reminders for vehicle maintenance, insurance and inspection.';
  try {
    final strings = await AppStrings.load();
    channelName = strings.t('notif_channel_name');
    channelDescription = strings.t('notif_channel_description');
  } catch (_) {
    // Keep the English defaults above.
  }
  final scheduler = LocalNotificationsScheduler(
    channelName: channelName,
    channelDescription: channelDescription,
  );
  unawaited(scheduler.initialize());

  runApp(MotoCarLogApp(localStore: localStore, scheduler: scheduler));
}
