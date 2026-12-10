import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/app_strings.dart';
import '../application/car_controller.dart';
import '../domain/fuel_stats.dart';
import '../domain/models.dart';
import '../domain/reminder_engine.dart';
import 'entry_forms.dart';
import 'format.dart';
import 'vehicle_screens.dart';

/// Bottom-navigation shell: Home / Reminders / Fuel / Expenses / Settings
/// (spec screens 2, 5, 6, 7, 9; picker/profile/paywall are pushed routes).
class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.controller,
    required this.onToggleLanguage,
  });

  final CarController controller;
  final VoidCallback onToggleLanguage;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final controller = widget.controller;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final vehicle = controller.selectedVehicle;
        final pages = <Widget>[
          _HomeTab(controller: controller),
          _RemindersTab(controller: controller),
          _FuelTab(controller: controller),
          _ExpensesTab(controller: controller),
          _SettingsTab(
            controller: controller,
            onToggleLanguage: widget.onToggleLanguage,
          ),
        ];
        return Scaffold(
          appBar: AppBar(
            title: Text(vehicle?.displayName ?? strings.t('app_name')),
            actions: [
              IconButton(
                tooltip: strings.t(
                  strings.language == AppLanguage.vi
                      ? 'language_name_en'
                      : 'language_name_vi',
                ),
                icon: const Icon(Icons.language_outlined),
                onPressed: widget.onToggleLanguage,
              ),
            ],
          ),
          body: IndexedStack(index: _tab, children: pages),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (index) => setState(() => _tab = index),
            destinations: [
              NavigationDestination(
                icon: const Icon(Icons.home_outlined),
                label: strings.t('nav_home'),
              ),
              NavigationDestination(
                icon: const Icon(Icons.notifications_outlined),
                label: strings.t('nav_reminders'),
              ),
              NavigationDestination(
                icon: const Icon(Icons.local_gas_station_outlined),
                label: strings.t('nav_fuel'),
              ),
              NavigationDestination(
                icon: const Icon(Icons.receipt_long_outlined),
                label: strings.t('nav_expenses'),
              ),
              NavigationDestination(
                icon: const Icon(Icons.settings_outlined),
                label: strings.t('nav_settings'),
              ),
            ],
          ),
        );
      },
    );
  }
}

void _showUndo(
  BuildContext context,
  CarController controller,
  CarData snapshot,
  String message,
) {
  final strings = context.strings;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      action: SnackBarAction(
        label: strings.t('btn_undo'),
        onPressed: () => controller.restoreData(snapshot, strings: strings),
      ),
    ),
  );
}

String _assessmentSubtitle(
  BuildContext context,
  ReminderAssessment assessment,
) {
  final strings = context.strings;
  final parts = <String>[];
  switch (assessment.status) {
    case ReminderStatus.overdue:
      final days = assessment.daysUntilDue;
      if (days != null && days < 0) {
        parts.add(strings.t('reminder_overdue', args: {'days': '${-days}'}));
      } else if (assessment.remainingKm != null) {
        parts.add(
          strings.t(
            'reminder_km_left',
            args: {'km': '${assessment.remainingKm!.round()}'},
          ),
        );
      }
    case ReminderStatus.dueSoon:
    case ReminderStatus.ok:
      if (assessment.remainingKm != null &&
          assessment.trigger == TriggerDimension.km) {
        parts.add(
          strings.t(
            'reminder_km_left',
            args: {'km': '${assessment.remainingKm!.round()}'},
          ),
        );
        if (assessment.forecastKmDate != null) {
          parts.add(
            strings.t(
              'reminder_forecast',
              args: {'date': formatDate(assessment.forecastKmDate!)},
            ),
          );
        }
      } else if (assessment.daysUntilDue != null) {
        parts.add(
          assessment.daysUntilDue == 0
              ? strings.t('reminder_due_today')
              : strings.t(
                  'reminder_in_days',
                  args: {'days': '${assessment.daysUntilDue}'},
                ),
        );
        if (assessment.dueDate != null) {
          parts.add(formatDate(assessment.dueDate!));
        }
      }
    case ReminderStatus.done:
      parts.add(strings.t('btn_done'));
    case ReminderStatus.disabled:
      parts.add(strings.t('reminder_disabled'));
  }
  if (assessment.rule.kind == ReminderKind.combined &&
      assessment.trigger != null) {
    parts.add(
      strings.t(
        assessment.trigger == TriggerDimension.km
            ? 'reminder_by_km'
            : 'reminder_by_time',
      ),
    );
  }
  if (assessment.rule.customized) {
    parts.add(strings.t('reminder_customized'));
  }
  if (assessment.rule.confidence != null &&
      assessment.rule.confidence != 'verified') {
    parts.add(strings.t(confidenceKey(assessment.rule.confidence)));
  }
  return parts.join(' · ');
}

class _HomeTab extends StatelessWidget {
  const _HomeTab({required this.controller});

  final CarController controller;

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final vehicle = controller.selectedVehicle;
    if (vehicle == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(strings.t('home_no_vehicle'), textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => VehiclePickerScreen(controller: controller),
                  ),
                ),
                child: Text(strings.t('home_add_vehicle')),
              ),
            ],
          ),
        ),
      );
    }

    final assessments = controller
        .assessmentsFor(vehicle)
        .where((a) => a.status != ReminderStatus.disabled)
        .take(3)
        .toList();
    final currentKm = controller.currentOdometerKm(vehicle);
    final stats = computeFuelStats(controller.fuelLogsFor(vehicle.id));
    final monthTotal = controller.expenseTotalInMonth(
      vehicle.id,
      DateTime.now(),
    );

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (controller.data.vehicles.length > 1)
          Wrap(
            spacing: 8,
            children: [
              for (final v in controller.data.vehicles)
                ChoiceChip(
                  label: Text(v.displayName),
                  selected: v.id == vehicle.id,
                  onSelected: (_) => controller.selectVehicle(v.id),
                ),
            ],
          ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.speed_outlined),
            title: Text(strings.t('home_odometer')),
            subtitle: Text(
              currentKm == null
                  ? strings.t('home_odometer_unknown')
                  : strings.t(
                      'home_km_value',
                      args: {'value': formatNumber(currentKm)},
                    ),
            ),
          ),
        ),
        if (stats.hasConsumption)
          Card(
            child: ListTile(
              leading: const Icon(Icons.local_gas_station_outlined),
              title: Text(strings.t('home_consumption')),
              subtitle: Text(
                strings.t(
                  'home_per_100km',
                  args: {
                    'value': formatNumber(stats.consumptionLitresPer100Km!),
                  },
                ),
              ),
            ),
          ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.receipt_long_outlined),
            title: Text(strings.t('home_month_expense')),
            subtitle: Text(strings.t('money_value', args: {'value': formatMoney(monthTotal)})),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          strings.t('home_upcoming'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (assessments.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(strings.t('home_no_upcoming')),
          ),
        for (final assessment in assessments)
          ListTile(
            leading: Icon(
              assessment.status == ReminderStatus.overdue
                  ? Icons.warning_amber_outlined
                  : Icons.event_outlined,
            ),
            title: Text(assessment.rule.nameFor(strings.language.code)),
            subtitle: Text(_assessmentSubtitle(context, assessment)),
          ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              icon: const Icon(Icons.local_gas_station_outlined),
              label: Text(strings.t('home_quick_fuel')),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      FuelFormScreen(controller: controller, vehicle: vehicle),
                ),
              ),
            ),
            FilledButton.icon(
              icon: const Icon(Icons.receipt_long_outlined),
              label: Text(strings.t('home_quick_expense')),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ExpenseFormScreen(
                    controller: controller,
                    vehicle: vehicle,
                  ),
                ),
              ),
            ),
            OutlinedButton.icon(
              icon: const Icon(Icons.badge_outlined),
              label: Text(strings.t('home_vehicle_detail')),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => VehicleDetailScreen(
                    controller: controller,
                    vehicleId: vehicle.id,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Vehicle profile + documents (spec screen 4).
class VehicleDetailScreen extends StatelessWidget {
  const VehicleDetailScreen({
    super.key,
    required this.controller,
    required this.vehicleId,
  });

  final CarController controller;
  final String vehicleId;

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final vehicle = controller.data.vehicles
            .where((v) => v.id == vehicleId)
            .firstOrNull;
        if (vehicle == null) {
          return Scaffold(
            appBar: AppBar(title: Text(strings.t('home_vehicle_detail'))),
            body: Center(child: Text(strings.t('home_no_vehicle'))),
          );
        }
        final documents = controller.documentsFor(vehicle.id);
        return Scaffold(
          appBar: AppBar(
            title: Text(vehicle.displayName),
            actions: [
              IconButton(
                tooltip: strings.t('btn_edit'),
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => VehicleFormScreen(
                      controller: controller,
                      existing: vehicle,
                    ),
                  ),
                ),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (vehicle.brand != null)
                ListTile(
                  title: Text(strings.t('field_brand')),
                  subtitle: Text(vehicleBrandModel(vehicle)),
                ),
              if (vehicle.year != null)
                ListTile(
                  title: Text(strings.t('field_year')),
                  subtitle: Text('${vehicle.year}'),
                ),
              if (vehicle.plate != null)
                ListTile(
                  title: Text(strings.t('field_plate')),
                  subtitle: Text(vehicle.plate!),
                ),
              if (vehicle.vin != null)
                ListTile(
                  title: Text(strings.t('field_vin')),
                  subtitle: Text(vehicle.vin!),
                ),
              if (vehicle.engineNumber != null)
                ListTile(
                  title: Text(strings.t('field_engine_no')),
                  subtitle: Text(vehicle.engineNumber!),
                ),
              ListTile(
                title: Text(strings.t('field_start_date')),
                subtitle: Text(formatDate(vehicle.startDate)),
              ),
              const Divider(),
              Text(
                strings.t('docs_title'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (documents.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(strings.t('docs_empty')),
                ),
              for (final document in documents)
                ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: Text(document.nameFor(strings.language.code)),
                  subtitle: Text(
                    document.expiryDate == null
                        ? strings.t('docs_no_expiry')
                        : strings.t(
                            'docs_expiry',
                            args: {'date': formatDate(document.expiryDate!)},
                          ),
                  ),
                  trailing: IconButton(
                    tooltip: strings.t('btn_delete'),
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () async {
                      final snapshot = await controller.deleteDocument(
                        document.id,
                        strings: strings,
                      );
                      if (context.mounted) {
                        _showUndo(
                          context,
                          controller,
                          snapshot,
                          strings.t('btn_delete'),
                        );
                      }
                    },
                  ),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => DocumentFormScreen(
                        controller: controller,
                        vehicle: vehicle,
                        existing: document,
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                icon: const Icon(Icons.add),
                label: Text(strings.t('docs_add')),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => DocumentFormScreen(
                      controller: controller,
                      vehicle: vehicle,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                strings.t('docs_disclaimer'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _RemindersTab extends StatelessWidget {
  const _RemindersTab({required this.controller});

  final CarController controller;

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final vehicle = controller.selectedVehicle;
    if (vehicle == null) {
      return Center(child: Text(strings.t('home_no_vehicle')));
    }
    final assessments = controller.assessmentsFor(vehicle);
    final pace = controller.paceFor(vehicle);
    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (pace == null)
            Card(
              child: ListTile(
                leading: const Icon(Icons.info_outline),
                title: Text(strings.t('reminder_no_forecast')),
              ),
            )
          else if (pace.stale)
            Card(
              child: ListTile(
                leading: const Icon(Icons.info_outline),
                title: Text(strings.t('reminder_stale_data')),
              ),
            ),
          if (assessments.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(
                strings.t('reminders_empty'),
                textAlign: TextAlign.center,
              ),
            ),
          for (final assessment in assessments)
            Card(
              child: ListTile(
                leading: Icon(
                  assessment.status == ReminderStatus.overdue
                      ? Icons.warning_amber_outlined
                      : Icons.event_outlined,
                ),
                title: Text(assessment.rule.nameFor(strings.language.code)),
                subtitle: Text(_assessmentSubtitle(context, assessment)),
                trailing: assessment.rule.id.startsWith('doc:')
                    ? null
                    : PopupMenuButton<String>(
                        onSelected: (action) async {
                          final rule = controller
                              .rulesFor(vehicle.id)
                              .where((r) => r.id == assessment.rule.id)
                              .firstOrNull;
                          if (rule == null) {
                            return;
                          }
                          switch (action) {
                            case 'done':
                              await controller.completeRule(
                                rule,
                                odometerKm: controller.currentOdometerKm(
                                  vehicle,
                                ),
                                strings: strings,
                              );
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      strings.t('reminder_done_toast'),
                                    ),
                                  ),
                                );
                              }
                            case 'snooze':
                              await controller.snoozeRule(
                                rule,
                                strings: strings,
                              );
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      strings.t('reminder_snoozed_toast'),
                                    ),
                                  ),
                                );
                              }
                            case 'edit':
                              if (context.mounted) {
                                await Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => ReminderFormScreen(
                                      controller: controller,
                                      vehicle: vehicle,
                                      existing: rule,
                                    ),
                                  ),
                                );
                              }
                            case 'delete':
                              final snapshot = await controller.deleteRule(
                                rule.id,
                                strings: strings,
                              );
                              if (context.mounted) {
                                _showUndo(
                                  context,
                                  controller,
                                  snapshot,
                                  strings.t('btn_delete'),
                                );
                              }
                          }
                        },
                        itemBuilder: (context) => [
                          PopupMenuItem(
                            value: 'done',
                            child: Text(strings.t('btn_done')),
                          ),
                          PopupMenuItem(
                            value: 'snooze',
                            child: Text(strings.t('btn_snooze')),
                          ),
                          PopupMenuItem(
                            value: 'edit',
                            child: Text(strings.t('btn_edit')),
                          ),
                          PopupMenuItem(
                            value: 'delete',
                            child: Text(strings.t('btn_delete')),
                          ),
                        ],
                      ),
              ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab-reminders',
        icon: const Icon(Icons.add),
        label: Text(strings.t('reminders_add_custom')),
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                ReminderFormScreen(controller: controller, vehicle: vehicle),
          ),
        ),
      ),
    );
  }
}

class _FuelTab extends StatelessWidget {
  const _FuelTab({required this.controller});

  final CarController controller;

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final vehicle = controller.selectedVehicle;
    if (vehicle == null) {
      return Center(child: Text(strings.t('home_no_vehicle')));
    }
    final logs = controller.fuelLogsFor(vehicle.id).reversed.toList();
    final stats = computeFuelStats(controller.fuelLogsFor(vehicle.id));
    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (stats.hasConsumption)
            Card(
              child: ListTile(
                leading: const Icon(Icons.analytics_outlined),
                title: Text(
                  strings.t(
                    'fuel_stats_consumption',
                    args: {
                      'value': formatNumber(stats.consumptionLitresPer100Km!),
                    },
                  ),
                ),
                subtitle: Text(
                  strings.t(
                    'fuel_stats_cost_km',
                    args: {'value': formatMoney(stats.fuelCostPerKm!)},
                  ),
                ),
              ),
            ),
          if (logs.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(
                strings.t('fuel_empty'),
                textAlign: TextAlign.center,
              ),
            ),
          for (final log in logs)
            ListTile(
              leading: const Icon(Icons.local_gas_station_outlined),
              title: Text(
                '${formatDate(log.date)} · '
                '${strings.t('home_km_value', args: {'value': formatNumber(log.odometerKm)})}',
              ),
              subtitle: Text(
                [
                  strings.t(
                    'fuel_litres_value',
                    args: {'value': formatNumber(log.litres)},
                  ),
                  strings.t('money_value', args: {'value': formatMoney(log.totalCost)}),
                  if (log.fullTank) strings.t('fuel_full_tank_badge'),
                  if (log.station != null) log.station!,
                ].join(' · '),
              ),
              trailing: IconButton(
                tooltip: strings.t('btn_delete'),
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  final snapshot = await controller.deleteFuelLog(
                    log.id,
                    strings: strings,
                  );
                  if (context.mounted) {
                    _showUndo(
                      context,
                      controller,
                      snapshot,
                      strings.t('fuel_deleted'),
                    );
                  }
                },
              ),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => FuelFormScreen(
                    controller: controller,
                    vehicle: vehicle,
                    existing: log,
                  ),
                ),
              ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab-fuel',
        icon: const Icon(Icons.add),
        label: Text(strings.t('fuel_add')),
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                FuelFormScreen(controller: controller, vehicle: vehicle),
          ),
        ),
      ),
    );
  }
}

class _ExpensesTab extends StatelessWidget {
  const _ExpensesTab({required this.controller});

  final CarController controller;

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final vehicle = controller.selectedVehicle;
    if (vehicle == null) {
      return Center(child: Text(strings.t('home_no_vehicle')));
    }
    final now = DateTime.now();
    final expenses = controller.expensesFor(vehicle.id);
    final monthTotal = controller.expenseTotalInMonth(vehicle.id, now);
    final byCategory = controller.expenseByCategoryInMonth(vehicle.id, now);
    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.receipt_long_outlined),
              title: Text(
                strings.t(
                  'expenses_month_total',
                  args: {'value': formatMoney(monthTotal)},
                ),
              ),
              subtitle: byCategory.isEmpty
                  ? null
                  : Text(
                      byCategory.entries
                          .map(
                            (e) =>
                                '${strings.t(expenseCategoryKey(e.key))}: '
                                '${strings.t('money_value', args: {'value': formatMoney(e.value)})}',
                          )
                          .join('\n'),
                    ),
            ),
          ),
          if (expenses.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(
                strings.t('expenses_empty'),
                textAlign: TextAlign.center,
              ),
            ),
          for (final expense in expenses)
            ListTile(
              leading: const Icon(Icons.payments_outlined),
              title: Text(
                '${strings.t(expenseCategoryKey(expense.category))} · '
                '${strings.t('money_value', args: {'value': formatMoney(expense.amount)})}',
              ),
              subtitle: Text(
                [
                  formatDate(expense.date),
                  if (expense.note != null) expense.note!,
                  if (expense.isFuelGenerated)
                    strings.t('expense_from_fuel_note'),
                ].join(' · '),
              ),
              trailing: expense.isFuelGenerated
                  ? null
                  : IconButton(
                      tooltip: strings.t('btn_delete'),
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        final snapshot = await controller.deleteExpense(
                          expense.id,
                          strings: strings,
                        );
                        if (context.mounted) {
                          _showUndo(
                            context,
                            controller,
                            snapshot,
                            strings.t('expense_deleted'),
                          );
                        }
                      },
                    ),
              onTap: expense.isFuelGenerated
                  ? null
                  : () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => ExpenseFormScreen(
                          controller: controller,
                          vehicle: vehicle,
                          existing: expense,
                        ),
                      ),
                    ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab-expenses',
        icon: const Icon(Icons.add),
        label: Text(strings.t('expenses_add')),
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                ExpenseFormScreen(controller: controller, vehicle: vehicle),
          ),
        ),
      ),
    );
  }
}

class _SettingsTab extends StatelessWidget {
  const _SettingsTab({
    required this.controller,
    required this.onToggleLanguage,
  });

  final CarController controller;
  final VoidCallback onToggleLanguage;

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final settings = controller.settings;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ListTile(
          leading: const Icon(Icons.language_outlined),
          title: Text(strings.t('settings_language')),
          subtitle: Text(
            strings.t(
              strings.language == AppLanguage.vi
                  ? 'language_name_vi'
                  : 'language_name_en',
            ),
          ),
          trailing: const Icon(Icons.swap_horiz_outlined),
          onTap: onToggleLanguage,
        ),
        ListTile(
          leading: const Icon(Icons.schedule_outlined),
          title: Text(strings.t('settings_reminder_time')),
          subtitle: Text(reminderTimeLabel(settings)),
          onTap: () async {
            final picked = await showTimePicker(
              context: context,
              initialTime: TimeOfDay(
                hour: settings.reminderHour,
                minute: settings.reminderMinute,
              ),
            );
            if (picked != null) {
              await controller.updateSettings(
                settings.copyWith(
                  reminderHour: picked.hour,
                  reminderMinute: picked.minute,
                ),
                strings: strings,
              );
            }
          },
        ),
        ListTile(
          leading: const Icon(Icons.straighten_outlined),
          title: Text(strings.t('settings_km_threshold')),
          subtitle: Text(
            strings.t(
              'settings_km_threshold_value',
              args: {'value': formatNumber(settings.kmThreshold)},
            ),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.public_outlined),
          title: Text(strings.t('settings_country_pack')),
          subtitle: Text(settings.defaultCountryCode),
        ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.directions_car_outlined),
          title: Text(strings.t('settings_vehicles')),
          subtitle: Text('${controller.data.vehicles.length}'),
          trailing: IconButton(
            tooltip: strings.t('home_add_vehicle'),
            icon: const Icon(Icons.add),
            onPressed: () {
              if (controller.vehicleLimitReached) {
                showPaywallSheet(context, controller);
                return;
              }
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => VehiclePickerScreen(controller: controller),
                ),
              );
            },
          ),
        ),
        for (final vehicle in controller.data.vehicles)
          ListTile(
            title: Text(vehicle.displayName),
            subtitle: Text(vehicleBrandModel(vehicle)),
            trailing: IconButton(
              tooltip: strings.t('btn_delete'),
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                final snapshot = await controller.deleteVehicle(
                  vehicle.id,
                  strings: strings,
                );
                if (context.mounted) {
                  _showUndo(
                    context,
                    controller,
                    snapshot,
                    strings.t('vehicle_deleted'),
                  );
                }
              },
            ),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => VehicleDetailScreen(
                  controller: controller,
                  vehicleId: vehicle.id,
                ),
              ),
            ),
          ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.workspace_premium_outlined),
          title: Text(strings.t('settings_pro')),
          subtitle: Text(
            strings.t(
              settings.isPro ? 'settings_pro_unlocked' : 'settings_pro_locked',
            ),
          ),
          onTap: () => showPaywallSheet(context, controller),
        ),
        ListTile(
          leading: const Icon(Icons.info_outline),
          title: Text(strings.t('settings_about')),
          subtitle: Text(strings.t('settings_about_body')),
        ),
      ],
    );
  }
}

/// Static paywall placeholder (spec slice E): limits/pricing pending the
/// owner's decision; the local unlock exists only to exercise flows.
void showPaywallSheet(BuildContext context, CarController controller) {
  final strings = context.strings;
  showModalBottomSheet<void>(
    context: context,
    builder: (sheetContext) {
      final sheetStrings = sheetContext.strings;
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              sheetStrings.t('paywall_title'),
              style: Theme.of(sheetContext).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            Text(sheetStrings.t('paywall_body')),
            if (controller.vehicleLimitReached) ...[
              const SizedBox(height: 12),
              Text(sheetStrings.t('paywall_vehicle_limit')),
            ],
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () async {
                await controller.updateSettings(
                  controller.settings.copyWith(isPro: true),
                  strings: strings,
                );
                if (sheetContext.mounted) {
                  Navigator.of(sheetContext).pop();
                }
              },
              child: Text(sheetStrings.t('paywall_unlock_testing')),
            ),
          ],
        ),
      );
    },
  );
}


String vehicleBrandModel(Vehicle vehicle) =>
    [vehicle.brand, vehicle.model].whereType<String>().join(' ');

String reminderTimeLabel(AppSettings settings) =>
    '${settings.reminderHour.toString().padLeft(2, '0')}:'
    '${settings.reminderMinute.toString().padLeft(2, '0')}';
