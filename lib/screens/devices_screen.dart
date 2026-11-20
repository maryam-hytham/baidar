import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../models/models.dart';
import '../services/db.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'fields_screen.dart' show confirm;
import 'pair_device_screen.dart';
import 'shell.dart';

class DevicesScreen extends StatefulWidget {
  const DevicesScreen({super.key});
  @override
  State<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends State<DevicesScreen> {
  final _devices = Db.devices();
  final _fields = Db.fields();

  Future<void> _unpair(Device d) async {
    if (!await confirm(context, context.tr('unpair_q'), context.tr('unpair'))) return;
    try {
      await Db.unpairDevice(d);
    } catch (_) {
      if (mounted) toast(context, context.tr('err_generic'));
    }
  }

  Future<void> _test(Device d) async {
    try {
      await Db.sendTestReading(d.fieldId!);
      if (mounted) toast(context, context.tr('test_sent'));
    } catch (_) {
      if (mounted) toast(context, context.tr('err_generic'));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: PageBody(
      onMenu: () => openMenu(context),
      children: [
        DisplayTitle(context.tr('devices')),
        gap16,
        StreamBuilder<List<Field>>(
          stream: _fields,
          builder: (context, fSnap) => StreamBuilder<List<Device>>(
            stream: _devices,
            builder: (context, snap) {
              if (!snap.hasData) return const Loading();
              final devices = snap.data!;
              if (devices.isEmpty) return Text(context.tr('no_devices'), style: const TextStyle(color: C.muted));
              final names = {for (final f in fSnap.data ?? const <Field>[]) f.id: f.name};
              return Column(
                children: [
                  for (final d in devices) ...[
                    _DeviceCard(d, names[d.fieldId], onTest: _test, onUnpair: _unpair),
                    gap8,
                  ],
                ],
              );
            },
          ),
        ),
        gap8,
        FilledButton.icon(
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PairDeviceScreen())),
          icon: const Icon(Icons.qr_code_scanner),
          label: Text(context.tr('pair_a_device')),
        ),
        gap12,
        Text(context.tr('demo_note'), style: const TextStyle(color: C.muted, fontSize: 13)),
      ],
    ),
  );
}

class _DeviceCard extends StatelessWidget {
  const _DeviceCard(this.d, this.fieldName, {required this.onTest, required this.onUnpair});
  final Device d;
  final String? fieldName;
  final ValueChanged<Device> onTest, onUnpair;

  @override
  Widget build(BuildContext context) {
    final (label, tone) = d.fieldId == null
        ? ('not_paired', Tone.neutral)
        : (d.online ? ('online', Tone.good) : ('stale', Tone.warn));
    final meta = d.fieldId == null
        ? context.tr('not_paired')
        : (d.online || d.lastSeen == null)
        ? context.tr('paired_field_meta', {'f': fieldName ?? '—', 't': timeAgo(context, d.lastSeen)})
        : context.tr('stale_meta', {'d': fmtDate(context, d.lastSeen!)});
    return AppCard(
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: tone.bg,
            child: Icon(Icons.sensors, color: tone.fg),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(d.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    ),
                    const SizedBox(width: 8),
                    StatusChip(context.tr(label), tone),
                  ],
                ),
                const SizedBox(height: 2),
                Text(meta, style: const TextStyle(color: C.muted, fontSize: 13)),
                Text('ID ${d.id}', style: const TextStyle(color: C.muted, fontSize: 11)),
              ],
            ),
          ),
          PopupMenuButton<String>(
            onSelected: (v) => v == 'test' ? onTest(d) : onUnpair(d),
            itemBuilder: (_) => [
              if (d.fieldId != null) PopupMenuItem(value: 'test', child: Text(context.tr('send_test_reading'))),
              PopupMenuItem(value: 'unpair', child: Text(context.tr('unpair'))),
            ],
          ),
        ],
      ),
    );
  }
}
