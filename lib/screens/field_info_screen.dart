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
  const FieldInfoBody({super.key, required this.field, required this.device, this.showMap = true});
  final Field field;
  final Device? device;

  /// The map needs map tiles from the internet; the preview can turn it off.
  final bool showMap;

  @override
  Widget build(BuildContext context) {
    final f = field;
    final d = device;
    final loc = context.isAr ? 'ar' : 'en';
    final date = DateFormat('d MMMM y', loc);
    final harvest = f.seasonStart.add(Duration(days: f.seasonDays));
    final progress = (f.seasonDay / f.seasonDays).clamp(0, 1).toDouble();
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
                                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13),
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

        // ---------- Season ----------
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.eco_rounded, color: C.olive, size: 20),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(context.tr('season_word'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  ),
                  Text(
                    context.tr('day_x_of_y', {'x': f.seasonDay, 'y': f.seasonDays}),
                    style: const TextStyle(fontWeight: FontWeight.w700, color: C.olive),
                  ),
                ],
              ),
              gap12,
              CountUp(
                value: progress,
                duration: const Duration(milliseconds: 1200),
                builder: (context, v) => ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: v,
                    minHeight: 10,
                    color: C.oliveSoft,
                    backgroundColor: C.cropBg,
                  ),
                ),
              ),
              gap8,
              Row(
                children: [
                  _Stage(Icons.grass_rounded, context.tr('planted_on'), date.format(f.seasonStart)),
                  const Spacer(),
                  _Stage(Icons.agriculture_rounded, context.tr('harvest_on'), date.format(harvest), end: true),
                ],
              ),
            ],
          ),
        ),
        gap12,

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
                leading: const _IconBox(Icons.date_range_rounded, C.cropBg, C.cropFg),
                label: context.tr('season_word'),
                value: context.tr('days_x', {'x': f.seasonDays}),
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

class _Stage extends StatelessWidget {
  const _Stage(this.icon, this.label, this.value, {this.end = false});
  final IconData icon;
  final String label, value;
  final bool end;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: end ? CrossAxisAlignment.end : CrossAxisAlignment.start,
    children: [
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: C.muted),
          const SizedBox(width: 4),
          Text(label, style: const TextStyle(color: C.muted, fontSize: 12)),
        ],
      ),
      Text(value, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
    ],
  );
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
