import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/app_strings.dart';
import '../application/car_controller.dart';
import '../domain/models.dart';
import 'format.dart';

Future<DateTime?> pickDate(BuildContext context, DateTime initial) {
  return showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: DateTime(1990),
    lastDate: DateTime(2100),
  );
}

String expenseCategoryKey(ExpenseCategory category) => switch (category) {
  ExpenseCategory.maintenance => 'cat_maintenance',
  ExpenseCategory.fuel => 'cat_fuel',
  ExpenseCategory.insurance => 'cat_insurance',
  ExpenseCategory.inspectionFee => 'cat_inspection_fee',
  ExpenseCategory.accessory => 'cat_accessory',
  ExpenseCategory.care => 'cat_care',
  ExpenseCategory.parking => 'cat_parking',
  ExpenseCategory.fine => 'cat_fine',
  ExpenseCategory.other => 'cat_other',
};

String documentTypeKey(DocumentType type) => switch (type) {
  DocumentType.bodyInsurance => 'doc_type_body_insurance',
  DocumentType.liabilityInsurance => 'doc_type_liability_insurance',
  DocumentType.inspection => 'doc_type_inspection',
  DocumentType.roadFee => 'doc_type_road_fee',
  DocumentType.service => 'doc_type_service',
  DocumentType.other => 'doc_type_other',
};

class FuelFormScreen extends StatefulWidget {
  const FuelFormScreen({
    super.key,
    required this.controller,
    required this.vehicle,
    this.existing,
  });

  final CarController controller;
  final Vehicle vehicle;
  final FuelLog? existing;

  @override
  State<FuelFormScreen> createState() => _FuelFormScreenState();
}

class _FuelFormScreenState extends State<FuelFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _odometer;
  late final TextEditingController _litres;
  late final TextEditingController _total;
  late final TextEditingController _station;
  late DateTime _date;
  late bool _fullTank;
  String? _error;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _odometer = TextEditingController(
      text: existing?.odometerKm.toString() ?? '',
    );
    _litres = TextEditingController(text: existing?.litres.toString() ?? '');
    _total = TextEditingController(
      text: existing == null ? '' : formatMoney(existing.totalCost),
    );
    _station = TextEditingController(text: existing?.station ?? '');
    _date = existing?.date ?? DateTime.now();
    _fullTank = existing?.fullTank ?? true;
  }

  @override
  void dispose() {
    _odometer.dispose();
    _litres.dispose();
    _total.dispose();
    _station.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final strings = context.strings;
    final odometer = parseNumber(_odometer.text);
    final litres = parseNumber(_litres.text);
    final total = parseNumber(_total.text);
    if (odometer == null || litres == null || litres <= 0 || total == null) {
      setState(() => _error = strings.t('fuel_invalid_number'));
      return;
    }
    final log = FuelLog(
      id: widget.existing?.id ?? widget.controller.newId(),
      vehicleId: widget.vehicle.id,
      date: _date,
      odometerKm: odometer,
      litres: litres,
      totalCost: total,
      fullTank: _fullTank,
      station: _station.text.trim().isEmpty ? null : _station.text.trim(),
    );
    final saved = await widget.controller.saveFuelLog(log, strings: strings);
    if (!saved) {
      setState(() => _error = strings.t('fuel_odometer_decrease'));
      return;
    }
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          strings.t(widget.existing == null ? 'fuel_add' : 'fuel_edit'),
        ),
        actions: [
          TextButton(onPressed: _save, child: Text(strings.t('btn_save'))),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(strings.t('field_fuel_date')),
              subtitle: Text(formatDate(_date)),
              trailing: const Icon(Icons.calendar_month_outlined),
              onTap: () async {
                final picked = await pickDate(context, _date);
                if (picked != null) {
                  setState(() => _date = picked);
                }
              },
            ),
            TextFormField(
              controller: _odometer,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: strings.t('field_fuel_odometer'),
              ),
            ),
            TextFormField(
              controller: _litres,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: strings.t('field_fuel_litres'),
              ),
            ),
            TextFormField(
              controller: _total,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: strings.t('field_fuel_total'),
              ),
            ),
            TextFormField(
              controller: _station,
              decoration: InputDecoration(
                labelText: strings.t('field_fuel_station'),
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(strings.t('field_fuel_full_tank')),
              value: _fullTank,
              onChanged: (value) => setState(() => _fullTank = value),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _save, child: Text(strings.t('btn_save'))),
          ],
        ),
      ),
    );
  }
}

class ExpenseFormScreen extends StatefulWidget {
  const ExpenseFormScreen({
    super.key,
    required this.controller,
    required this.vehicle,
    this.existing,
  });

  final CarController controller;
  final Vehicle vehicle;
  final Expense? existing;

  @override
  State<ExpenseFormScreen> createState() => _ExpenseFormScreenState();
}

class _ExpenseFormScreenState extends State<ExpenseFormScreen> {
  late final TextEditingController _amount;
  late final TextEditingController _odometer;
  late final TextEditingController _note;
  late DateTime _date;
  late ExpenseCategory _category;
  String? _error;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _amount = TextEditingController(
      text: existing == null ? '' : formatMoney(existing.amount),
    );
    _odometer = TextEditingController(
      text: existing?.odometerKm?.toString() ?? '',
    );
    _note = TextEditingController(text: existing?.note ?? '');
    _date = existing?.date ?? DateTime.now();
    _category = existing?.category ?? ExpenseCategory.maintenance;
  }

  @override
  void dispose() {
    _amount.dispose();
    _odometer.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final strings = context.strings;
    final amount = parseNumber(_amount.text);
    if (amount == null || amount <= 0) {
      setState(() => _error = strings.t('fuel_invalid_number'));
      return;
    }
    await widget.controller.saveExpense(
      Expense(
        id: widget.existing?.id ?? widget.controller.newId(),
        vehicleId: widget.vehicle.id,
        date: _date,
        category: _category,
        amount: amount,
        odometerKm: parseNumber(_odometer.text),
        note: _note.text.trim().isEmpty ? null : _note.text.trim(),
      ),
      strings: strings,
    );
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          strings.t(widget.existing == null ? 'expenses_add' : 'expenses_edit'),
        ),
        actions: [
          TextButton(onPressed: _save, child: Text(strings.t('btn_save'))),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          DropdownButtonFormField<ExpenseCategory>(
            initialValue: _category,
            decoration: InputDecoration(
              labelText: strings.t('field_expense_category'),
            ),
            items: [
              for (final category in ExpenseCategory.values)
                if (category != ExpenseCategory.fuel)
                  DropdownMenuItem(
                    value: category,
                    child: Text(strings.t(expenseCategoryKey(category))),
                  ),
            ],
            onChanged: (value) {
              if (value != null) {
                setState(() => _category = value);
              }
            },
          ),
          TextFormField(
            controller: _amount,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: strings.t('field_expense_amount'),
            ),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(strings.t('field_expense_date')),
            subtitle: Text(formatDate(_date)),
            trailing: const Icon(Icons.calendar_month_outlined),
            onTap: () async {
              final picked = await pickDate(context, _date);
              if (picked != null) {
                setState(() => _date = picked);
              }
            },
          ),
          TextFormField(
            controller: _odometer,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: strings.t('field_expense_odometer'),
            ),
          ),
          TextFormField(
            controller: _note,
            decoration: InputDecoration(labelText: strings.t('field_note')),
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: _save, child: Text(strings.t('btn_save'))),
        ],
      ),
    );
  }
}

class ReminderFormScreen extends StatefulWidget {
  const ReminderFormScreen({
    super.key,
    required this.controller,
    required this.vehicle,
    this.existing,
  });

  final CarController controller;
  final Vehicle vehicle;
  final ReminderRule? existing;

  @override
  State<ReminderFormScreen> createState() => _ReminderFormScreenState();
}

class _ReminderFormScreenState extends State<ReminderFormScreen> {
  late final TextEditingController _name;
  late final TextEditingController _months;
  late final TextEditingController _km;
  late final TextEditingController _baseKm;
  late ReminderKind _kind;
  late DateTime _baseDate;
  late bool _enabled;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _name = TextEditingController(text: existing?.nameVi ?? '');
    _months = TextEditingController(
      text: existing?.intervalMonths?.toString() ?? '',
    );
    _km = TextEditingController(text: existing?.intervalKm?.toString() ?? '');
    _baseKm = TextEditingController(
      text: existing?.baseOdometerKm?.toString() ?? '',
    );
    _kind = existing?.kind ?? ReminderKind.combined;
    _baseDate = existing?.baseDate ?? DateTime.now();
    _enabled = existing?.enabled ?? true;
  }

  @override
  void dispose() {
    _name.dispose();
    _months.dispose();
    _km.dispose();
    _baseKm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final strings = context.strings;
    if (_name.text.trim().isEmpty) {
      return;
    }
    final existing = widget.existing;
    final name = _name.text.trim();
    final rule = ReminderRule(
      id: existing?.id ?? widget.controller.newId(),
      vehicleId: widget.vehicle.id,
      // User-typed task name is used in both languages (it is user data).
      nameVi: name,
      nameEn: existing != null && existing.nameVi == name
          ? existing.nameEn
          : name,
      kind: _kind,
      intervalMonths: _kind == ReminderKind.km
          ? null
          : int.tryParse(_months.text.trim()),
      intervalKm: _kind == ReminderKind.date
          ? null
          : parseNumber(_km.text),
      baseDate: _baseDate,
      baseOdometerKm: parseNumber(_baseKm.text) ?? 0,
      recurring: existing?.recurring ?? true,
      enabled: _enabled,
      templateItemKey: existing?.templateItemKey,
      sourceLabel: existing?.sourceLabel,
      confidence: existing?.confidence,
      // Editing a template rule marks it customized (spec 4.1).
      customized: existing?.templateItemKey != null
          ? true
          : (existing?.customized ?? false),
      snoozedUntil: existing?.snoozedUntil,
      completedAt: existing?.completedAt,
    );
    await widget.controller.saveRule(rule, strings: strings);
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          strings.t(
            widget.existing == null
                ? 'reminder_form_title_add'
                : 'reminder_form_title_edit',
          ),
        ),
        actions: [
          TextButton(onPressed: _save, child: Text(strings.t('btn_save'))),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextFormField(
            controller: _name,
            decoration: InputDecoration(
              labelText: strings.t('field_reminder_name'),
            ),
          ),
          const SizedBox(height: 16),
          SegmentedButton<ReminderKind>(
            segments: [
              ButtonSegment(
                value: ReminderKind.date,
                label: Text(strings.t('kind_date')),
              ),
              ButtonSegment(
                value: ReminderKind.km,
                label: Text(strings.t('kind_km')),
              ),
              ButtonSegment(
                value: ReminderKind.combined,
                label: Text(strings.t('kind_combined')),
              ),
            ],
            selected: {_kind},
            onSelectionChanged: (selection) =>
                setState(() => _kind = selection.first),
          ),
          if (_kind != ReminderKind.km)
            TextFormField(
              controller: _months,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: strings.t('field_interval_months'),
              ),
            ),
          if (_kind != ReminderKind.date) ...[
            TextFormField(
              controller: _km,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: strings.t('field_interval_km'),
              ),
            ),
            TextFormField(
              controller: _baseKm,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: strings.t('field_base_km'),
              ),
            ),
          ],
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(strings.t('field_base_date')),
            subtitle: Text(formatDate(_baseDate)),
            trailing: const Icon(Icons.calendar_month_outlined),
            onTap: () async {
              final picked = await pickDate(context, _baseDate);
              if (picked != null) {
                setState(() => _baseDate = picked);
              }
            },
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(strings.t('field_reminder_enabled')),
            value: _enabled,
            onChanged: (value) => setState(() => _enabled = value),
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: _save, child: Text(strings.t('btn_save'))),
        ],
      ),
    );
  }
}

class DocumentFormScreen extends StatefulWidget {
  const DocumentFormScreen({
    super.key,
    required this.controller,
    required this.vehicle,
    this.existing,
  });

  final CarController controller;
  final Vehicle vehicle;
  final VehicleDocument? existing;

  @override
  State<DocumentFormScreen> createState() => _DocumentFormScreenState();
}

class _DocumentFormScreenState extends State<DocumentFormScreen> {
  late final TextEditingController _name;
  late final TextEditingController _note;
  late DocumentType _type;
  DateTime? _startDate;
  DateTime? _expiryDate;
  late bool _reminderEnabled;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _name = TextEditingController(text: existing?.nameVi ?? '');
    _note = TextEditingController(text: existing?.note ?? '');
    _type = existing?.type ?? DocumentType.bodyInsurance;
    _startDate = existing?.startDate;
    _expiryDate = existing?.expiryDate;
    _reminderEnabled = existing?.reminderEnabled ?? true;
  }

  @override
  void dispose() {
    _name.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final strings = context.strings;
    final existing = widget.existing;
    final typedName = _name.text.trim();
    final fallbackVi = strings.withLanguage(AppLanguage.vi).t(
      documentTypeKey(_type),
    );
    final fallbackEn = strings.withLanguage(AppLanguage.en).t(
      documentTypeKey(_type),
    );
    await widget.controller.saveDocument(
      VehicleDocument(
        id: existing?.id ?? widget.controller.newId(),
        vehicleId: widget.vehicle.id,
        type: _type,
        nameVi: typedName.isEmpty ? fallbackVi : typedName,
        nameEn: typedName.isEmpty
            ? fallbackEn
            : (existing != null && existing.nameVi == typedName
                  ? existing.nameEn
                  : typedName),
        startDate: _startDate,
        expiryDate: _expiryDate,
        reminderEnabled: _reminderEnabled,
        note: _note.text.trim().isEmpty ? null : _note.text.trim(),
      ),
      strings: strings,
    );
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    return Scaffold(
      appBar: AppBar(
        title: Text(strings.t('docs_add')),
        actions: [
          TextButton(onPressed: _save, child: Text(strings.t('btn_save'))),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          DropdownButtonFormField<DocumentType>(
            initialValue: _type,
            decoration: InputDecoration(
              labelText: strings.t('field_doc_type'),
            ),
            items: [
              for (final type in DocumentType.values)
                DropdownMenuItem(
                  value: type,
                  child: Text(strings.t(documentTypeKey(type))),
                ),
            ],
            onChanged: (value) {
              if (value != null) {
                setState(() => _type = value);
              }
            },
          ),
          TextFormField(
            controller: _name,
            decoration: InputDecoration(
              labelText: strings.t('field_doc_name'),
            ),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(strings.t('field_doc_start')),
            subtitle: Text(
              _startDate == null
                  ? strings.t('docs_no_expiry')
                  : formatDate(_startDate!),
            ),
            trailing: const Icon(Icons.calendar_month_outlined),
            onTap: () async {
              final picked = await pickDate(context, _startDate ?? DateTime.now());
              if (picked != null) {
                setState(() => _startDate = picked);
              }
            },
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(strings.t('field_doc_expiry')),
            subtitle: Text(
              _expiryDate == null
                  ? strings.t('docs_no_expiry')
                  : formatDate(_expiryDate!),
            ),
            trailing: const Icon(Icons.calendar_month_outlined),
            onTap: () async {
              final picked = await pickDate(
                context,
                _expiryDate ?? DateTime.now(),
              );
              if (picked != null) {
                setState(() => _expiryDate = picked);
              }
            },
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(strings.t('field_doc_reminder')),
            value: _reminderEnabled,
            onChanged: (value) => setState(() => _reminderEnabled = value),
          ),
          TextFormField(
            controller: _note,
            decoration: InputDecoration(labelText: strings.t('field_note')),
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: _save, child: Text(strings.t('btn_save'))),
          Text(
            strings.t('docs_disclaimer'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
