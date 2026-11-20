import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../logic/alerts.dart';
import '../logic/analysis.dart';
import '../logic/reference.dart';
import '../models/models.dart';
import '../services/db.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/reference_table.dart';
import 'add_field_screen.dart';
import 'alerts_screen.dart';
import 'crop_screen.dart';
import 'fertilizer_screen.dart';
import 'irrigation_screen.dart';
import 'pair_device_screen.dart';
import 'shell.dart';
import 'soil_health_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _fields = Db.fields();
  final _devices = Db.devices();

  @override
  Widget build(BuildContext context) {
    final selectedId = context.select<AppState, String?>((a) => a.selectedFieldId);
    return Scaffold(
      body: PageBody(
        onMenu: () => openMenu(context),
        children: [
          DisplayTitle(context.tr('hi_short'), context.tr('my_field')),
          gap8,
          StreamBuilder<List<Device>>(
            stream: _devices,
            builder: (context, dSnap) => StreamBuilder<List<Field>>(
              stream: _fields,
              builder: (context, snap) {
                if (!snap.hasData) return const Loading();
                final fields = snap.data!;
                if (fields.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: EmptyState(
                      icon: Icons.add_location_alt_outlined,
                      title: context.tr('no_fields_title'),
                      body: context.tr('no_fields_sub'),
                      action: FilledButton.icon(
                        onPressed: () =>
                            Navigator.push(context, MaterialPageRoute(builder: (_) => const AddFieldScreen())),
                        icon: const Icon(Icons.add),
                        label: Text(context.tr('add_field')),
                      ),
                    ),
                  );
                }
                final field = fields.firstWhere((f) => f.id == selectedId, orElse: () => fields.first);
                return FieldScope(
                  fieldId: field.id,
                  builder: (context, f, r, w) =>
                      _HomeContent(field: f, reading: r, weather: w, fields: fields, devices: dSnap.data ?? const []),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _HomeContent extends StatelessWidget {
  const _HomeContent({
    required this.field,
    required this.reading,
    required this.weather,
    required this.fields,
    required this.devices,
  });

  final Field field;
  final Reading? reading;
  final Weather? weather;
  final List<Field> fields;
  final List<Device> devices;

  void _push(BuildContext context, Widget page) => Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  void _switchField(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final f in fields)
              ListTile(
                leading: Icon(f.id == field.id ? Icons.radio_button_checked : Icons.radio_button_off, color: C.olive),
                title: Text(f.name),
                subtitle: Text(context.tr(cropById(f.crop).key)),
                onTap: () {
                  context.read<AppState>().selectField(f.id);
                  Navigator.pop(sheet);
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = reading;
    final device = devices.where((d) => d.id == field.deviceId).firstOrNull;
    final hasDevice = field.deviceId != null;
    final online = device?.online ?? false;
    final stale = r != null && !r.fresh && !r.manual; // device went quiet
    final a = r == null ? null : analyze(field, r, weather);
    final alerts = alertsFor(field, r, device, weather);

    final statusColor = !hasDevice ? Tone.neutral.fg : (online ? Tone.good.fg : Tone.warn.fg);
    final statusText = [
      field.name,
      context.tr(!hasDevice ? 'no_device' : (online ? 'device_online' : 'device_offline')),
      if (r != null) context.tr('last_reading_ago', {'t': timeAgo(context, r.ts)}),
    ].join(' · ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.circle, size: 10, color: statusColor),
            const SizedBox(width: 6),
            Expanded(
              child: Text(statusText, style: const TextStyle(color: C.muted)),
            ),
            if (fields.length > 1)
              IconButton(
                tooltip: context.tr('switch_field'),
                onPressed: () => _switchField(context),
                icon: const Icon(Icons.swap_horiz, color: C.olive),
              ),
          ],
        ),
        gap12,

        // ---------- State banners ----------
        if (r == null && !hasDevice)
          EmptyState(
            icon: Icons.sensors_off_outlined,
            title: context.tr('no_device_title'),
            body: context.tr('no_device_sub'),
            action: FilledButton(
              onPressed: () => _push(context, PairDeviceScreen(fieldId: field.id)),
              child: Text(context.tr('pair_a_device')),
            ),
          )
        else if (r == null)
          EmptyState(
            icon: Icons.hourglass_top_rounded,
            title: context.tr('waiting_title'),
            body: '${context.tr('waiting_sub')}\n\n${context.tr('demo_note')}',
            action: OutlinedButton.icon(
              onPressed: () => Db.sendTestReading(field.id),
              icon: const Icon(Icons.science_outlined),
              label: Text(context.tr('send_test_reading')),
            ),
          )
        else if (stale)
          InfoBanner(
            context.tr('offline_banner', {'d': fmtDate(context, r.ts), 't': timeAgo(context, r.ts)}),
            tone: Tone.warn,
            icon: Icons.cloud_off_outlined,
          )
        else if (!hasDevice)
          AppCard(
            child: Row(
              children: [
                const Icon(Icons.sensors_off_outlined, color: C.muted),
                const SizedBox(width: 10),
                Expanded(child: Text(context.tr('no_device_title'))),
                TextButton(
                  onPressed: () => _push(context, PairDeviceScreen(fieldId: field.id)),
                  child: Text(context.tr('pair_a_device')),
                ),
              ],
            ),
          ),

        // ---------- Live overview ----------
        if (a != null && !stale) ...[
          if (!hasDevice) gap12,
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(context.tr('season_progress'), style: const TextStyle(fontWeight: FontWeight.w800)),
                    const Spacer(),
                    Text(
                      context.tr('day_x_of_y', {'x': field.seasonDay, 'y': field.seasonDays}),
                      style: const TextStyle(color: C.muted),
                    ),
                  ],
                ),
                gap8,
                Bar(field.seasonDay / field.seasonDays, const Color(0xFF7FA526)),
              ],
            ),
          ),
          gap8,
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _MoistureTile(field: field, reading: r!),
                ),
                const SizedBox(width: 8),
                Expanded(child: _DevicesTile(devices: devices)),
              ],
            ),
          ),
        ],
        const SizedBox(height: 20),

        // ---------- Alerts & advice (also when the device is offline) ----------
        if (r != null || hasDevice) FieldAlerts(field: field, alerts: alerts),
        Text(context.tr('results'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
        gap12,

        // ---------- Feature cards ----------
        ..._cards(context, a, r, stale),

        if (stale) ...[gap8, Text(context.tr('offline_tip'), style: const TextStyle(color: C.muted))],
        if (r != null) ...[
          gap8,
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(context.tr('your_readings'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                gap8,
                ReferenceTable(refRows(fertSpecs, r)),
              ],
            ),
          ),
        ],
      ],
    );
  }

  List<Widget> _cards(BuildContext context, Analysis? a, Reading? r, bool stale) {
    final id = field.id;
    final specs = [
      (Icons.layers_outlined, 'soil_health', C.soilBg, C.soilFg, SoilHealthScreen(fieldId: id)),
      (Icons.eco_outlined, 'crop_rec', C.cropBg, C.cropFg, CropScreen(fieldId: id)),
      (Icons.shopping_bag_outlined, 'fertilizer', C.fertBg, C.fertFg, FertilizerScreen(fieldId: id)),
      (Icons.water_drop_outlined, 'irrigation', C.irrBg, C.irrFg, IrrigationScreen(fieldId: id)),
    ];
    final out = <Widget>[];
    for (var i = 0; i < specs.length; i++) {
      final (icon, title, bg, fg, page) = specs[i];
      Widget? chip, trailing;
      String? body;
      var expanded = false;

      final comingSoon = i < 2; // Soil Health and Crop: models not added yet
      if (comingSoon) {
        chip = StatusChip(context.tr('coming_soon'), Tone.neutral);
        body = context.tr('model_soon_card');
      } else if (a == null) {
        chip = StatusChip(context.tr('no_data'), Tone.neutral);
      } else if (stale) {
        chip = StatusChip(context.tr('outdated'), Tone.neutral);
        body = context.tr('last_reading_at', {'d': fmtDate(context, r!.ts)});
      } else if (i == 2) {
        final f = a.fert;
        chip = StatusChip(context.tr(f.locked ? 'locked' : 'ready'), f.locked ? Tone.bad : Tone.good);
        trailing = Icon(f.locked ? Icons.lock_outline : Icons.check_circle_outline, color: fg);
        body = f.locked ? context.tr('fert_card_locked') : context.tr('fert_card_ready', {'f': context.tr(f.bestKey!)});
      } else {
        final l = a.irr.level;
        chip = StatusChip(context.tr(l.key), l.tone);
        trailing = ScaleBar(tones: const [Tone.good, Tone.ok, Tone.warn, Tone.bad], active: l.index, width: 16);
        final when = context.tr(l.whenKey);
        body = l == IrrLevel.urgent ? context.tr('irr_card_urgent', {'when': when}) : when;
        expanded = l == IrrLevel.urgent;
      }

      out
        ..add(
          _FeatureCard(
            icon: icon,
            title: context.tr(title),
            bg: bg,
            fg: fg,
            chip: chip,
            trailing: trailing,
            body: body,
            expanded: expanded,
            dimmed: a == null || i < 2,
            onTap: a == null || i < 2 ? null : () => _push(context, page),
          ),
        )
        ..add(gap8);
    }
    return out;
  }
}

class _FeatureCard extends StatelessWidget {
  const _FeatureCard({
    required this.icon,
    required this.title,
    required this.bg,
    required this.fg,
    this.chip,
    this.trailing,
    this.body,
    this.expanded = false,
    this.dimmed = false,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final Color bg, fg;
  final Widget? chip, trailing;
  final String? body;
  final bool expanded, dimmed;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: dimmed ? 0.6 : 1,
    child: AppCard(
      color: bg,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 19,
                backgroundColor: fg,
                child: Icon(icon, color: Colors.white, size: 19),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    if (chip != null) ...[const SizedBox(height: 4), chip!],
                  ],
                ),
              ),
              ?trailing,
              if (onTap != null && !expanded) ...[
                const SizedBox(width: 6),
                Icon(
                  Directionality.of(context) == TextDirection.rtl ? Icons.chevron_left : Icons.chevron_right,
                  color: C.muted,
                ),
              ],
            ],
          ),
          if (body != null) ...[const SizedBox(height: 8), Text(body!)],
          if (expanded && onTap != null) ...[
            gap12,
            OutlinedButton(
              onPressed: onTap,
              style: OutlinedButton.styleFrom(backgroundColor: Colors.white.withValues(alpha: 0.6)),
              child: Text(context.tr('view_details')),
            ),
          ],
        ],
      ),
    ),
  );
}

class _MoistureTile extends StatelessWidget {
  const _MoistureTile({required this.field, required this.reading});
  final Field field;
  final Reading reading;
  @override
  Widget build(BuildContext context) {
    final (key, tone, fill) = moistureLevel(reading);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.tr('soil_moisture'), style: const TextStyle(fontWeight: FontWeight.w700)),
          gap8,
          Bar(fill, C.irrFg),
          gap8,
          Row(
            children: [
              Text('${reading.moisture.round()}%', style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(width: 6),
              StatusChip(context.tr(key), tone),
            ],
          ),
        ],
      ),
    );
  }
}

class _DevicesTile extends StatelessWidget {
  const _DevicesTile({required this.devices});
  final List<Device> devices;
  @override
  Widget build(BuildContext context) {
    final paired = devices.where((d) => d.fieldId != null).toList();
    final onlineCount = paired.where((d) => d.online).length;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.tr('devices'), style: const TextStyle(fontWeight: FontWeight.w700)),
          gap8,
          Wrap(
            spacing: 5,
            runSpacing: 4,
            children: [
              for (final d in paired.take(8))
                Icon(Icons.circle, size: 12, color: d.online ? Tone.good.fg : Tone.warn.fg),
              if (paired.isEmpty) Icon(Icons.circle, size: 12, color: Tone.neutral.bg),
            ],
          ),
          gap8,
          Text(context.tr('x_online', {'x': onlineCount}), style: const TextStyle(color: C.muted)),
        ],
      ),
    );
  }
}
