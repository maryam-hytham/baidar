import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:latlong2/latlong.dart';

import '../l10n/strings.dart';
import '../logic/analysis.dart';
import '../models/models.dart';
import '../services/db.dart';
import '../theme.dart';
import '../widgets/anim.dart';
import '../widgets/common.dart';
import 'edit_field_screen.dart';
import 'shell.dart';

/// Everything entered about a field, simply: where it is, the crop, soil, area, season and device.
class FieldInfoScreen extends StatefulWidget {
  const FieldInfoScreen({super.key, required this.fieldId});
  final String fieldId;
  @override
  State<FieldInfoScreen> createState() => _FieldInfoScreenState();
}

class _FieldInfoScreenState extends State<FieldInfoScreen> {
  late final _field = Db.field(widget.fieldId);
  final _devices = Db.devices();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: PageBody(
      showBack: true,
      children: [
        StreamBuilder<List<Device>>(
          stream: _devices,
          builder: (context, dSnap) => StreamBuilder<Field?>(
            stream: _field,
            builder: (context, snap) {
              if (!snap.hasData) return const Loading();
              final f = snap.data!;
              final d = (dSnap.data ?? const <Device>[]).where((x) => x.id == f.deviceId).firstOrNull;
              return FieldInfoBody(field: f, device: d);
            },
          ),
        ),
      ],
    ),
  );
}

/// The field info page's content (also used by the sample-data preview).
class FieldInfoBody extends StatelessWidget {
  const FieldInfoBody({super.key, required this.field, required this.device, this.showMap = true, this.pastSeasons});
  final Field field;
  final Device? device;

  /// Harvests to list (sample data in the preview); null = read them from the database.
  final List<HistoryEntry>? pastSeasons;

  /// The map needs map tiles from the internet; the preview can turn it off.
  final bool showMap;

  @override
  Widget build(BuildContext context) {
    final f = field;
    final d = device;
    final loc = context.isAr ? 'ar' : 'en';
    final date = DateFormat('d MMMM y', loc);
    final age = DateTime.now().difference(f.seasonStart).inDays.clamp(0, 9999);
    final area = context.tr('dunum_x', {'x': f.area.toStringAsFixed(f.area % 1 == 0 ? 0 : 1)});
    final (devKey, devTone) = f.deviceId == null
        ? ('no_device', Tone.neutral)
        : ((d?.online ?? false) ? ('device_online', Tone.good) : ('device_offline', Tone.warn));
    final point = LatLng(f.lat, f.lng);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ---------- Crop picture with the field's name ----------
        ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: SizedBox(
            height: 150,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.asset(cropPhoto(f.crop), fit: BoxFit.cover, excludeFromSemantics: true),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x00000000), Color(0xCC2A2E22)],
                      stops: [0.3, 1],
                    ),
                  ),
                ),
                PositionedDirectional(
                  start: 14,
                  end: 14,
                  bottom: 12,
                  child: Row(
                    children: [
                      Hero(tag: 'crop-${f.id}', child: CropAvatar(f.crop, size: 50)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              f.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: displayStyle(context.isAr, size: 26, color: Colors.white),
                            ),
                            Row(
                              children: [
                                const Icon(Icons.location_on_rounded, size: 15, color: Colors.white),
                                const SizedBox(width: 3),
                                Expanded(
                                  child: PlaceText(
                                    f,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        gap16,

        // ---------- This season: the crop now, and "I harvested" ----------
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(context.tr('current_season'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              gap12,
              Row(
                children: [
                  CropAvatar(f.crop, size: 46, ring: C.cropBg),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.tr(cropById(f.crop).key),
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                        ),
                        Text(
                          '${date.format(f.seasonStart)} · ${context.tr('planted_ago', {'x': age})}',
                          style: const TextStyle(color: C.muted, fontSize: 12.5),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              gap12,
              FilledButton.tonalIcon(
                onPressed: () => showNewSeasonSheet(context, f),
                icon: const Icon(Icons.agriculture_rounded),
                label: Text(context.tr('harvested_btn')),
              ),
            ],
          ),
        ),
        gap12,

        // ---------- Past seasons (from "I harvested") ----------
        if (pastSeasons != null)
          _PastSeasons(pastSeasons!)
        else
          StreamBuilder<List<HistoryEntry>>(
            stream: Db.harvests(f.id),
            builder: (context, snap) => _PastSeasons(snap.data ?? const []),
          ),

        // ---------- What the farmer entered ----------
        AppCard(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(context.tr('your_data'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              gap8,
              _InfoRow(
                leading: CropAvatar(f.crop, size: 36, ring: C.cropBg),
                label: context.tr('crop_word'),
                value: context.tr(cropById(f.crop).key),
              ),
              _InfoRow(
                leading: const _IconBox(Icons.layers_rounded, C.soilBg, C.soilFg),
                label: context.tr('soil_word'),
                value: context.tr(soilById(f.soil).key),
              ),
              _InfoRow(
                leading: const _IconBox(Icons.square_foot_rounded, C.fertBg, C.fertFg),
                label: context.tr('area_word'),
                value: area,
              ),
              _InfoRow(
                leading: const _IconBox(Icons.event_rounded, C.cropBg, C.cropFg),
                label: context.tr('planted_on'),
                value: date.format(f.seasonStart),
              ),
              _InfoRow(
                leading: _IconBox(Icons.sensors_rounded, devTone.bg, devTone.fg),
                label: context.tr('device'),
                value: d == null ? context.tr(devKey) : '${d.name} · ${context.tr(devKey)}',
                last: true,
              ),
            ],
          ),
        ),
        gap12,

        // ---------- Location ----------
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (showMap)
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
                  child: SizedBox(
                    height: 170,
                    child: FlutterMap(
                      options: MapOptions(
                        initialCenter: point,
                        initialZoom: 13,
                        interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
                      ),
                      children: [
                        TileLayer(
                          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'com.baidar.baidar',
                        ),
                        MarkerLayer(
                          markers: [
                            Marker(
                              point: point,
                              width: 40,
                              height: 40,
                              alignment: Alignment.topCenter,
                              child: const Icon(Icons.location_on, size: 40, color: C.brown),
                            ),
                          ],
                        ),
                        const RichAttributionWidget(
                          attributions: [TextSourceAttribution('OpenStreetMap contributors')],
                        ),
                      ],
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Row(
                  children: [
                    const _IconBox(Icons.location_on_rounded, C.soilBg, C.brown),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(context.tr('location_word'), style: const TextStyle(color: C.muted, fontSize: 12)),
                          PlaceText(f, maxLines: 2, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                          Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(f.place, style: const TextStyle(color: C.muted, fontSize: 12)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        gap16,
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => EditFieldScreen(field: f))),
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: Text(context.tr('edit_field')),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.icon(
                onPressed: () {
                  final nav = Navigator.of(context);
                  showFieldOnHome(context, f.id); // closes this page when it sits on Home
                  if (nav.canPop()) nav.pop();
                },
                icon: const Icon(Icons.home_rounded, size: 18),
                label: Text(context.tr('open_on_home')),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// What was grown on this field before, newest first. Hidden until the first harvest.
class _PastSeasons extends StatelessWidget {
  const _PastSeasons(this.items);
  final List<HistoryEntry> items;
  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final date = DateFormat('d MMMM y', context.isAr ? 'ar' : 'en');
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(context.tr('past_seasons'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            gap8,
            for (var i = 0; i < items.length; i++)
              _InfoRow(
                leading: CropAvatar(items[i].resultKey.replaceFirst('crop_', ''), size: 36, ring: C.cropBg),
                label: context.tr(items[i].resultKey),
                value: context.tr('harvested_on', {'d': date.format(items[i].ts)}),
                last: i == items.length - 1,
              ),
          ],
        ),
      ),
    );
  }
}

class _IconBox extends StatelessWidget {
  const _IconBox(this.icon, this.bg, this.fg);
  final IconData icon;
  final Color bg, fg;
  @override
  Widget build(BuildContext context) => Container(
    width: 36,
    height: 36,
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
    child: Icon(icon, size: 20, color: fg),
  );
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.leading, required this.label, required this.value, this.last = false});
  final Widget leading;
  final String label, value;
  final bool last;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 9),
    decoration: BoxDecoration(
      border: last ? null : const Border(bottom: BorderSide(color: C.line)),
    ),
    child: Row(
      children: [
        leading,
        const SizedBox(width: 12),
        Text(label, style: const TextStyle(color: C.muted, fontSize: 13.5)),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
          ),
        ),
      ],
    ),
  );
}

/// "I harvested / change crop": choose the new crop and planting date, then start a new season.
Future<void> showNewSeasonSheet(BuildContext context, Field f) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useRootNavigator: true,
  showDragHandle: true,
  builder: (_) => _NewSeasonSheet(field: f),
);

class _NewSeasonSheet extends StatefulWidget {
  const _NewSeasonSheet({required this.field});
  final Field field;
  @override
  State<_NewSeasonSheet> createState() => _NewSeasonSheetState();
}

class _NewSeasonSheetState extends State<_NewSeasonSheet> {
  late String _crop = crops.firstWhere((c) => c.id != widget.field.crop, orElse: () => crops.first).id;
  DateTime _planted = DateTime.now();
  bool _busy = false;

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      await Db.startNewSeason(widget.field, newCrop: _crop, planted: _planted);
      if (!mounted) return;
      Navigator.pop(context);
      toast(context, context.tr('season_started'));
    } catch (_) {
      if (mounted) {
        setState(() => _busy = false);
        toast(context, context.tr('err_generic'));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.field;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.agriculture_rounded, color: C.brown, size: 26),
                const SizedBox(width: 8),
                Text(context.tr('harvest_title'), style: displayStyle(context.isAr, size: 24, color: C.brown)),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              context.tr('harvest_sub', {'crop': context.tr(cropById(f.crop).key)}),
              style: const TextStyle(color: C.muted, height: 1.4),
            ),
            gap16,
            Text(context.tr('new_crop'), style: const TextStyle(fontWeight: FontWeight.w800)),
            gap8,
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in crops)
                  _CropChoice(
                    crop: c.id,
                    label: context.tr(c.key),
                    selected: c.id == _crop,
                    onTap: () => setState(() => _crop = c.id),
                  ),
              ],
            ),
            gap16,
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: _planted,
                  firstDate: DateTime.now().subtract(const Duration(days: 365)),
                  lastDate: DateTime.now().add(const Duration(days: 365)),
                );
                if (d != null) setState(() => _planted = d);
              },
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: context.tr('planted_date'),
                  prefixIcon: const Icon(Icons.event_rounded),
                ),
                child: Text(MaterialLocalizations.of(context).formatMediumDate(_planted)),
              ),
            ),
            gap16,
            FilledButton.icon(
              onPressed: _busy ? null : _save,
              icon: _busy
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.check_rounded),
              label: Text(context.tr('start_season')),
            ),
          ],
        ),
      ),
    );
  }
}

/// A crop to pick: its picture and name; the chosen one is outlined in olive.
class _CropChoice extends StatelessWidget {
  const _CropChoice({required this.crop, required this.label, required this.selected, required this.onTap});
  final String crop, label;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      decoration: BoxDecoration(
        color: selected ? C.cropBg : Colors.white,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: selected ? C.olive : C.line, width: selected ? 2 : 1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(30),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(4, 4, 12, 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CropAvatar(crop, size: 30, ring: Colors.transparent),
              const SizedBox(width: 6),
              Text(label, style: TextStyle(fontWeight: selected ? FontWeight.w800 : FontWeight.w600, fontSize: 13)),
            ],
          ),
        ),
      ),
    ),
  );
}
