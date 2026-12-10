import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/app_strings.dart';
import '../application/car_controller.dart';
import '../domain/models.dart';
import '../domain/templates.dart';
import 'format.dart';

String confidenceKey(String? confidence) => switch (confidence) {
  'verified' => 'confidence_verified',
  'estimate' => 'confidence_estimate',
  _ => 'confidence_unverified',
};

/// Brand → model picker (spec 4.1). Ends with "Xe khác / nhập tay".
class VehiclePickerScreen extends StatelessWidget {
  const VehiclePickerScreen({super.key, required this.controller});

  final CarController controller;

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final library = controller.library;
    return Scaffold(
      appBar: AppBar(title: Text(strings.t('vehicle_pick_brand'))),
      body: ListView(
        children: [
          for (final brand in library.brands)
            ListTile(
              leading: const Icon(Icons.directions_car_outlined),
              title: Text(brand),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => _ModelPickerScreen(
                    controller: controller,
                    brand: brand,
                  ),
                ),
              ),
            ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: Text(strings.t('vehicle_other_manual')),
            subtitle: Text(strings.t('vehicle_generic_note')),
            onTap: () => _openForm(context, library.generic),
          ),
        ],
      ),
    );
  }

  void _openForm(BuildContext context, VehicleTemplate template) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            VehicleFormScreen(controller: controller, template: template),
      ),
    );
  }
}

class _ModelPickerScreen extends StatelessWidget {
  const _ModelPickerScreen({required this.controller, required this.brand});

  final CarController controller;
  final String brand;

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final models = controller.library.modelsForBrand(brand);
    return Scaffold(
      appBar: AppBar(title: Text(strings.t('vehicle_pick_model'))),
      body: ListView(
        children: [
          for (final template in models)
            ListTile(
              title: Text(template.model ?? template.id),
              subtitle: Text(
                '${strings.t(confidenceKey(template.confidence))} · '
                '${template.items.length}',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => _TemplatePreviewScreen(
                    controller: controller,
                    template: template,
                  ),
                ),
              ),
            ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: Text(strings.t('vehicle_other_manual')),
            subtitle: Text(strings.t('vehicle_generic_note')),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => VehicleFormScreen(
                  controller: controller,
                  template: controller.library.generic,
                  presetBrand: brand,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Preview of the schedule that will be loaded, with source/confidence
/// labels per item (spec 4.1).
class _TemplatePreviewScreen extends StatelessWidget {
  const _TemplatePreviewScreen({
    required this.controller,
    required this.template,
  });

  final CarController controller;
  final VehicleTemplate template;

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final lang = strings.language.code;
    return Scaffold(
      appBar: AppBar(title: Text(template.model ?? template.id)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            strings.t('vehicle_template_preview'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(
            strings.t(
              'vehicle_source_label',
              args: {'source': template.source},
            ),
          ),
          const SizedBox(height: 16),
          for (final item in template.items)
            ListTile(
              dense: true,
              title: Text(lang == 'en' ? item.nameEn : item.nameVi),
              subtitle: Text(
                [
                  if (item.intervalKm != null)
                    strings.t(
                      'home_km_value',
                      args: {'value': formatNumber(item.intervalKm!)},
                    ),
                  if (item.intervalMonths != null)
                    '${item.intervalMonths}',
                  strings.t(confidenceKey(item.confidence)),
                ].join(' · '),
              ),
            ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => VehicleFormScreen(
                  controller: controller,
                  template: template,
                ),
              ),
            ),
            child: Text(strings.t('btn_next')),
          ),
        ],
      ),
    );
  }
}

/// Create/edit vehicle profile (spec slice A fields).
class VehicleFormScreen extends StatefulWidget {
  const VehicleFormScreen({
    super.key,
    required this.controller,
    this.template,
    this.existing,
    this.presetBrand,
  });

  final CarController controller;
  final VehicleTemplate? template;
  final Vehicle? existing;
  final String? presetBrand;

  @override
  State<VehicleFormScreen> createState() => _VehicleFormScreenState();
}

class _VehicleFormScreenState extends State<VehicleFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _brand;
  late final TextEditingController _model;
  late final TextEditingController _year;
  late final TextEditingController _plate;
  late final TextEditingController _vin;
  late final TextEditingController _engineNo;
  late final TextEditingController _color;
  late final TextEditingController _startKm;
  late final TextEditingController _note;
  late DateTime _startDate;
  late VehicleType _type;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    final template = widget.template;
    _name = TextEditingController(
      text: existing?.name ?? template?.model ?? '',
    );
    _brand = TextEditingController(
      text: existing?.brand ?? widget.presetBrand ?? template?.brand ?? '',
    );
    _model = TextEditingController(
      text: existing?.model ?? template?.model ?? '',
    );
    _year = TextEditingController(text: existing?.year?.toString() ?? '');
    _plate = TextEditingController(text: existing?.plate ?? '');
    _vin = TextEditingController(text: existing?.vin ?? '');
    _engineNo = TextEditingController(text: existing?.engineNumber ?? '');
    _color = TextEditingController(text: existing?.color ?? '');
    _startKm = TextEditingController(
      text: existing?.startOdometerKm?.toString() ?? '0',
    );
    _note = TextEditingController(text: existing?.note ?? '');
    _startDate = existing?.startDate ?? DateTime.now();
    _type = existing?.type ?? VehicleType.car;
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _brand,
      _model,
      _year,
      _plate,
      _vin,
      _engineNo,
      _color,
      _startKm,
      _note,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _emptyToNull(String text) => text.trim().isEmpty ? null : text.trim();

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    final controller = widget.controller;
    final strings = context.strings;
    final existing = widget.existing;
    if (existing != null) {
      await controller.updateVehicle(
        existing.copyWith(
          name: _name.text.trim(),
          type: _type,
          brand: _emptyToNull(_brand.text),
          model: _emptyToNull(_model.text),
          year: int.tryParse(_year.text.trim()),
          plate: _emptyToNull(_plate.text),
          vin: _emptyToNull(_vin.text),
          engineNumber: _emptyToNull(_engineNo.text),
          color: _emptyToNull(_color.text),
          startDate: _startDate,
          startOdometerKm: parseNumber(_startKm.text),
          note: _emptyToNull(_note.text),
        ),
        strings: strings,
      );
    } else {
      final template = widget.template ?? controller.library.generic;
      await controller.addVehicle(
        Vehicle(
          id: controller.newId(),
          name: _name.text.trim(),
          type: _type,
          brand: _emptyToNull(_brand.text),
          model: _emptyToNull(_model.text),
          year: int.tryParse(_year.text.trim()),
          plate: _emptyToNull(_plate.text),
          vin: _emptyToNull(_vin.text),
          engineNumber: _emptyToNull(_engineNo.text),
          color: _emptyToNull(_color.text),
          startDate: _startDate,
          startOdometerKm: parseNumber(_startKm.text) ?? 0,
          note: _emptyToNull(_note.text),
          templateId: template.isGeneric ? null : template.id,
          countryCode: controller.settings.defaultCountryCode,
        ),
        template: template,
        strings: strings,
      );
    }
    if (mounted) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final isEdit = widget.existing != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          strings.t(isEdit ? 'vehicle_form_title_edit' : 'vehicle_form_title_add'),
        ),
        actions: [
          TextButton(
            onPressed: _save,
            child: Text(strings.t('btn_save')),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _name,
              decoration: InputDecoration(
                labelText: strings.t('field_vehicle_name'),
              ),
              validator: (value) => (value == null || value.trim().isEmpty)
                  ? strings.t('field_name_required')
                  : null,
            ),
            const SizedBox(height: 16),
            SegmentedButton<VehicleType>(
              segments: [
                ButtonSegment(
                  value: VehicleType.car,
                  label: Text(strings.t('vehicle_type_car')),
                ),
                ButtonSegment(
                  value: VehicleType.motorbike,
                  label: Text(strings.t('vehicle_type_motorbike')),
                ),
              ],
              selected: {_type},
              onSelectionChanged: (selection) =>
                  setState(() => _type = selection.first),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _brand,
              decoration: InputDecoration(labelText: strings.t('field_brand')),
            ),
            TextFormField(
              controller: _model,
              decoration: InputDecoration(labelText: strings.t('field_model')),
            ),
            TextFormField(
              controller: _year,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: strings.t('field_year')),
            ),
            TextFormField(
              controller: _plate,
              decoration: InputDecoration(labelText: strings.t('field_plate')),
            ),
            TextFormField(
              controller: _vin,
              decoration: InputDecoration(labelText: strings.t('field_vin')),
            ),
            TextFormField(
              controller: _engineNo,
              decoration: InputDecoration(
                labelText: strings.t('field_engine_no'),
              ),
            ),
            TextFormField(
              controller: _color,
              decoration: InputDecoration(labelText: strings.t('field_color')),
            ),
            const SizedBox(height: 16),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(strings.t('field_start_date')),
              subtitle: Text(formatDate(_startDate)),
              trailing: const Icon(Icons.calendar_month_outlined),
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _startDate,
                  firstDate: DateTime(1990),
                  lastDate: DateTime(2100),
                );
                if (picked != null) {
                  setState(() => _startDate = picked);
                }
              },
            ),
            TextFormField(
              controller: _startKm,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: strings.t('field_start_odometer'),
              ),
            ),
            TextFormField(
              controller: _note,
              decoration: InputDecoration(labelText: strings.t('field_note')),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _save,
              child: Text(strings.t('btn_save')),
            ),
          ],
        ),
      ),
    );
  }
}
