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
import 'detail_common.dart' show showManualEntry;
import 'edit_field_screen.dart';
import 'field_info_screen.dart';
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

/// Fields and their devices: one card per field with its station, pairing and actions.
class FieldsScreen extends StatefulWidget {
  const FieldsScreen({super.key});
  @override
  State<FieldsScreen> createState() => _FieldsScreenState();
}

class _FieldsScreenState extends State<FieldsScreen> {
  final _fields = Db.fields();
  final _devices = Db.devices();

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

  Future<void> _unpair(Device d) async {
    if (!await confirm(context, context.tr('unpair_q'), context.tr('unpair'))) return;
    try {
      await Db.unpairDevice(d);
    } catch (_) {
      if (mounted) toast(context, context.tr('err_generic'));
    }
  }

  Future<void> _test(Field f) async {
    try {
      await Db.sendTestReading(f.id);
      if (mounted) toast(context, context.tr('test_sent'));
    } catch (_) {
      if (mounted) toast(context, context.tr('err_generic'));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () => _push(const AddFieldScreen()),
      icon: const Icon(Icons.add),
      label: Text(context.tr('add_field')),
    ),
    body: PageBody(
      onMenu: () => openMenu(context),
      children: [
        DisplayTitle(context.tr('my_fields')),
        gap16,
        StreamBuilder<List<Device>>(
          stream: _devices,
          builder: (context, dSnap) => StreamBuilder<List<Field>>(
            stream: _fields,
            builder: (context, snap) {
              if (!snap.hasData) return const Loading();
              final fields = snap.data!;
              if (fields.isEmpty) {
                return EmptyState(
                  icon: Icons.add_location_alt_outlined,
                  title: context.tr('no_fields_title'),
                  body: context.tr('no_fields_sub'),
                );
              }
              final devices = dSnap.data ?? const <Device>[];
              return Column(
                children: [
                  for (final f in fields) ...[
                    _FieldCard(
                      field: f,
                      device: devices.where((d) => d.id == f.deviceId).firstOrNull,
                      onOpen: () => _push(FieldInfoScreen(fieldId: f.id)),
                      onHome: () => showFieldOnHome(context, f.id),
                      onEdit: () => _push(EditFieldScreen(field: f)),
                      onPair: () => _push(PairDeviceScreen(fieldId: f.id)),
                      onUnpair: _unpair,
                      onTest: () => _test(f),
                      onManual: () => showManualEntry(context, f, null),
                      onDelete: () => _delete(f),
                    ),
                    gap12,
                  ],
                  const SizedBox(height: 72), // room for the add button
                ],
              );
            },
          ),
        ),
      ],
    ),
  );
}

class _FieldCard extends StatelessWidget {
  const _FieldCard({
    required this.field,
    required this.device,
    required this.onOpen,
    required this.onHome,
    required this.onEdit,
    required this.onPair,
    required this.onUnpair,
    required this.onTest,
    required this.onManual,
    required this.onDelete,
  });

  final Field field;
  final Device? device;
  final VoidCallback onOpen, onHome, onEdit, onPair, onTest, onManual, onDelete;
  final ValueChanged<Device> onUnpair;

  @override
  Widget build(BuildContext context) {
    final f = field;
    final d = device;
    final area = context.tr('dunum_x', {'x': f.area.toStringAsFixed(f.area % 1 == 0 ? 0 : 1)});
    final (statusKey, tone) = d == null
        ? ('no_device', Tone.neutral)
        : (d.online ? ('online', Tone.good) : ('offline_short', Tone.warn));
    return AppCard(
      onTap: onOpen,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 4, 8),
            child: Row(
              children: [
                CropAvatar(f.crop, size: 50, ring: C.cropBg),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(f.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                      Row(
                        children: [
                          const Icon(Icons.location_on_rounded, size: 14, color: C.brown),
                          const SizedBox(width: 3),
                          Expanded(
                            child: PlaceText(
                              f,
                              style: const TextStyle(color: C.brown, fontSize: 12.5, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                      Text(
                        '${context.tr(cropById(f.crop).key)} · ${context.tr(soilById(f.soil).key)} · $area',
                        style: const TextStyle(color: C.muted, fontSize: 14.5),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  onSelected: (v) => switch (v) {
                    'home' => onHome(),
                    'season' => showNewSeasonSheet(context, f),
                    'edit' => onEdit(),
                    'manual' => onManual(),
                    _ => onDelete(),
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(value: 'home', child: Text(context.tr('open_on_home'))),
                    PopupMenuItem(value: 'season', child: Text(context.tr('harvested_btn'))),
                    PopupMenuItem(value: 'edit', child: Text(context.tr('edit_field'))),
                    PopupMenuItem(value: 'manual', child: Text(context.tr('enter_by_hand'))),
                    PopupMenuItem(
                      value: 'delete',
                      child: Text(context.tr('delete'), style: TextStyle(color: Tone.bad.fg)),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: C.line),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
            child: Row(
              children: [
                Icon(Icons.sensors, size: 20, color: tone.fg),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              d?.id ?? context.tr('no_device'),
                              style: const TextStyle(fontWeight: FontWeight.w700),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (d != null) StatusChip(context.tr(statusKey), tone),
                        ],
                      ),
                      if (d != null)
                        Text(
                          context.tr('last_reading_ago', {'t': timeAgo(context, d.lastSeen)}),
                          style: const TextStyle(color: C.muted, fontSize: 13.5),
                        ),
                    ],
                  ),
                ),
                if (d == null)
                  FilledButton.tonalIcon(
                    onPressed: onPair,
                    style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                    icon: const Icon(Icons.qr_code_scanner, size: 18),
                    label: Text(context.tr('pair_device')),
                  )
                else
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.more_horiz),
                    onSelected: (v) => v == 'test' ? onTest() : onUnpair(d),
                    itemBuilder: (_) => [
                      // Test readings only for demo devices without a real data source.
                      if (!d.isThingSpeak) PopupMenuItem(value: 'test', child: Text(context.tr('send_test_reading'))),
                      PopupMenuItem(value: 'unpair', child: Text(context.tr('unpair'))),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
