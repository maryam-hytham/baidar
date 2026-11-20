import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../logic/analysis.dart';
import '../models/models.dart';
import '../services/db.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'add_field_screen.dart';
import 'edit_field_screen.dart';
import 'pair_device_screen.dart';
import 'shell.dart';

Future<bool> confirm(BuildContext context, String text, String action) async =>
    await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(context.tr('cancel'))),
          TextButton(
            onPressed: () => Navigator.pop(d, true),
            style: TextButton.styleFrom(foregroundColor: Tone.bad.fg),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

class FieldsScreen extends StatefulWidget {
  const FieldsScreen({super.key});
  @override
  State<FieldsScreen> createState() => _FieldsScreenState();
}

class _FieldsScreenState extends State<FieldsScreen> {
  final _fields = Db.fields();

  void _push(Widget page) => Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  Future<void> _delete(Field f) async {
    if (!await confirm(context, context.tr('delete_field_q'), context.tr('delete'))) return;
    if (!mounted) return;
    final app = context.read<AppState>();
    try {
      await Db.deleteField(f);
      if (app.selectedFieldId == f.id) app.selectField(null);
    } catch (_) {
      if (mounted) toast(context, context.tr('err_generic'));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: PageBody(
      onMenu: () => openMenu(context),
      children: [
        DisplayTitle(context.tr('my_fields')),
        gap16,
        StreamBuilder<List<Field>>(
          stream: _fields,
          builder: (context, snap) {
            if (!snap.hasData) return const Loading();
            final fields = snap.data!;
            if (fields.isEmpty) {
              return Text(context.tr('no_fields_list'), style: const TextStyle(color: C.muted));
            }
            return Column(
              children: [
                for (final f in fields) ...[
                  AppCard(
                    onTap: () => showFieldOnHome(context, f.id),
                    child: Row(
                      children: [
                        const CircleAvatar(
                          backgroundColor: C.cropBg,
                          child: Icon(Icons.landscape_outlined, color: C.cropFg),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(f.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                              const SizedBox(height: 2),
                              Text(
                                context.tr('field_meta', {
                                  'loc': f.place,
                                  'area': context.tr('dunum_x', {'x': f.area.toStringAsFixed(f.area % 1 == 0 ? 0 : 1)}),
                                  'dev': context.tr(f.deviceId == null ? 'none' : 'paired'),
                                }),
                                style: const TextStyle(color: C.muted, fontSize: 13),
                              ),
                              Text(
                                context.tr(cropById(f.crop).key),
                                style: const TextStyle(color: C.cropFg, fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                        PopupMenuButton<String>(
                          onSelected: (v) => switch (v) {
                            'open' => showFieldOnHome(context, f.id),
                            'pair' => _push(PairDeviceScreen(fieldId: f.id)),
                            'edit' => _push(EditFieldScreen(field: f)),
                            _ => _delete(f),
                          },
                          itemBuilder: (_) => [
                            PopupMenuItem(value: 'open', child: Text(context.tr('open'))),
                            PopupMenuItem(value: 'edit', child: Text(context.tr('edit_field'))),
                            PopupMenuItem(value: 'pair', child: Text(context.tr('pair_a_device'))),
                            PopupMenuItem(value: 'delete', child: Text(context.tr('delete'))),
                          ],
                        ),
                      ],
                    ),
                  ),
                  gap8,
                ],
              ],
            );
          },
        ),
        gap8,
        FilledButton.icon(
          onPressed: () => _push(const AddFieldScreen()),
          icon: const Icon(Icons.add),
          label: Text(context.tr('add_field')),
        ),
      ],
    ),
  );
}
