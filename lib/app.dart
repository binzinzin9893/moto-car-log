import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'core/i18n/app_strings.dart';
import 'core/notifications/notification_scheduler.dart';
import 'core/storage/local_store.dart';
import 'core/theme/app_theme.dart';
import 'features/car/application/car_controller.dart';
import 'features/car/domain/car_repository.dart';
import 'features/car/domain/templates.dart';
import 'features/car/presentation/home_shell.dart';
import 'features/car/presentation/onboarding_screen.dart';

/// Root widget. AppStringsScope wraps MaterialApp from the start — the
/// Pantry lesson: dialogs, sheets and pushed routes live in the
/// Navigator overlay, so a scope inside `home` is invisible to them and
/// their lookups degrade to raw keys.
class MotoCarLogApp extends StatefulWidget {
  const MotoCarLogApp({
    super.key,
    required this.localStore,
    this.scheduler = const NoOpNotificationScheduler(),
    this.appStrings,
    this.library,
    this.countryPacks,
  });

  final LocalStore localStore;
  final NotificationScheduler scheduler;

  /// Test injection points (asset futures inside a widget test's
  /// fake-async zone may never complete in later tests of a file).
  final AppStrings? appStrings;
  final TemplateLibrary? library;
  final CountryPacks? countryPacks;

  @override
  State<MotoCarLogApp> createState() => _MotoCarLogAppState();
}

class _MotoCarLogAppState extends State<MotoCarLogApp> {
  AppStrings? _strings;
  CarController? _controller;
  AppLanguage _language = AppLanguage.vi;
  bool _showOnboarding = false;

  @override
  void initState() {
    super.initState();
    unawaited(_bootstrap());
  }

  Future<void> _bootstrap() async {
    AppStrings strings;
    try {
      strings =
          widget.appStrings ?? await AppStrings.load(language: _language);
    } catch (_) {
      strings = AppStrings.unloaded.withLanguage(_language);
    }
    final library =
        widget.library ??
        await TemplateLibrary.load().catchError(
          (_) => const TemplateLibrary([]),
        );
    final packs =
        widget.countryPacks ??
        await CountryPacks.load().catchError((_) => const CountryPacks([]));
    final controller = CarController(
      repository: CarRepository(widget.localStore),
      library: library,
      countryPacks: packs,
      scheduler: widget.scheduler,
    );
    await controller.load();
    final storedLanguage = controller.settings.languageCode;
    _language = storedLanguage == 'en' ? AppLanguage.en : AppLanguage.vi;
    strings = strings.withLanguage(_language);
    if (!mounted) {
      return;
    }
    setState(() {
      _strings = strings;
      _controller = controller;
      _showOnboarding = !controller.settings.onboardingDone;
    });
    // Startup re-sync: restores the schedule after reboot / timezone
    // change from persisted data (spec section 8).
    unawaited(controller.syncNotifications(strings));
  }

  Future<void> _finishOnboarding() async {
    final controller = _controller;
    setState(() => _showOnboarding = false);
    if (controller != null) {
      await controller.updateSettings(
        controller.settings.copyWith(onboardingDone: true),
        strings: _strings,
      );
    }
  }

  void _toggleLanguage() {
    final strings = _strings;
    final controller = _controller;
    if (strings == null || controller == null) {
      return;
    }
    setState(() {
      _language = _language.toggled;
      _strings = strings.withLanguage(_language);
    });
    unawaited(
      controller.updateSettings(
        controller.settings.copyWith(languageCode: _language.code),
        strings: _strings,
      ),
    );
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = _strings;
    final controller = _controller;
    return AppStringsScope(
      strings: strings ?? AppStrings.unloaded.withLanguage(_language),
      child: MaterialApp(
        // Working title only — official store name pending (spec 7.1).
        title: 'Moto/Car Log',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: ThemeMode.system,
        // Desktop (Windows) minimal adaptation: cap the content column
        // so lists/forms do not stretch across a wide window. Below the
        // threshold (phones, small windows) layout is untouched.
        builder: (context, child) {
          return LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth <= 820 || child == null) {
                return child ?? const SizedBox.shrink();
              }
              return ColoredBox(
                color: Theme.of(context).colorScheme.surfaceContainerLowest,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: child,
                  ),
                ),
              );
            },
          );
        },
        home: (strings == null || controller == null)
            ? const Scaffold(body: Center(child: CircularProgressIndicator()))
            : _showOnboarding
            ? OnboardingScreen(onFinished: () => unawaited(_finishOnboarding()))
            : HomeShell(
                controller: controller,
                onToggleLanguage: _toggleLanguage,
              ),
      ),
    );
  }
}
