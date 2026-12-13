import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../logic/analysis.dart';
import '../models/models.dart';
import '../services/db.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Change a field's name, area, crop, soil and season.
class EditFieldScreen extends StatefulWidget {
  const EditFieldScreen({super.key, required this.field});
  final Field field;
  @override
  State<EditFieldScreen> createState() => _EditFieldScreenState();
}

class _EditFieldScreenState extends State<EditFieldScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.field.name);
  late final _area = TextEditingController(text: _num(widget.field.area));
  late final _days = TextEditingController(text: '${widget.field.seasonDays}');
  // A crop/soil from an older app version is not offered any more: the farmer has to choose again.
  late String? _crop = isOfferedCrop(widget.field.crop) ? widget.field.crop : null;
  late String? _soil = isOfferedSoil(widget.field.soil) ? widget.field.soil : null;
  late DateTime _start = widget.field.seasonStart;
  bool _busy = false;

  static String _num(double v) => v % 1 == 0 ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

  @override
  void dispose() {
    _name.dispose();
    _area.dispose();
    _days.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await Db.updateField(widget.field.id, {
        'name': _name.text.trim(),
        'area': double.parse(_area.text.trim().replaceAll(',', '.')),
        'crop': _crop,
        'soil': _soil,
        'seasonStart': Timestamp.fromDate(_start),
        'seasonDays': int.parse(_days.text.trim()),
      });
      if (mounted) {
        toast(context, context.tr('saved'));
        Navigator.pop(context);
      }
    } catch (_) {
      if (mounted) toast(context, context.tr('err_generic'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: PageBody(
      showBack: true,
      children: [
        DisplayTitle(context.tr('edit_field')),
        gap16,
        if (_crop == null || _soil == null) ...[
          InfoBanner(context.tr('al_old_crop_b'), tone: Tone.warn, icon: Icons.info_outline),
          gap12,
        ],
        Form(
          key: _form,
          child: Column(
            children: [
              TextFormField(
                controller: _name,
                decoration: InputDecoration(labelText: context.tr('field_name')),
                validator: (v) => (v ?? '').trim().isEmpty ? context.tr('err_required') : null,
              ),
              gap12,
              TextFormField(
                controller: _area,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: context.tr('area_dunum')),
                validator: (v) => (double.tryParse((v ?? '').trim().replaceAll(',', '.')) ?? -1) > 0
                    ? null
                    : context.tr('err_number'),
              ),
              gap12,
              DropdownButtonFormField<String>(
                initialValue: _crop,
                decoration: InputDecoration(labelText: context.tr('crop_type')),
                items: [for (final c in crops) DropdownMenuItem(value: c.id, child: Text(context.tr(c.key)))],
                onChanged: (v) => setState(() => _crop = v),
                validator: (v) => v == null ? context.tr('err_required') : null,
              ),
              gap12,
              DropdownButtonFormField<String>(
                initialValue: _soil,
                decoration: InputDecoration(labelText: context.tr('soil_type')),
                items: [for (final s in soils) DropdownMenuItem(value: s.id, child: Text(context.tr(s.key)))],
                onChanged: (v) => setState(() => _soil = v),
                validator: (v) => v == null ? context.tr('err_required') : null,
              ),
              gap12,
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () async {
                        final d = await showDatePicker(
                          context: context,
                          initialDate: _start,
                          firstDate: DateTime.now().subtract(const Duration(days: 730)),
                          lastDate: DateTime.now().add(const Duration(days: 365)),
                        );
                        if (d != null) setState(() => _start = d);
                      },
                      child: InputDecorator(
                        decoration: InputDecoration(labelText: context.tr('season_start')),
                        child: Text(MaterialLocalizations.of(context).formatMediumDate(_start)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _days,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(labelText: context.tr('season_length')),
                      validator: (v) => (int.tryParse((v ?? '').trim()) ?? 0) > 0 ? null : context.tr('err_number'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        FilledButton(onPressed: _busy ? null : _save, child: Text(context.tr('save'))),
        gap8,
        Text(context.tr('crops_note'), style: const TextStyle(color: C.muted, fontSize: 13.5)),
      ],
    ),
  );
}
