import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../logic/analysis.dart';
import '../services/db.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'pair_device_screen.dart';

/// Map starts over Sohar / Al-Batinah until the farmer picks a place.
const _defaultCenter = LatLng(24.35, 56.71);

class AddFieldScreen extends StatefulWidget {
  const AddFieldScreen({super.key});
  @override
  State<AddFieldScreen> createState() => _AddFieldScreenState();
}

class _AddFieldScreenState extends State<AddFieldScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _area = TextEditingController();
  final _days = TextEditingController(text: '120');
  final _map = MapController();
  String _crop = 'wheat', _soil = 'loamy';
  DateTime _start = DateTime.now();
  LatLng? _point;
  bool _busy = false, _locating = false;

  void _setPoint(LatLng p, {bool move = true}) {
    setState(() => _point = p);
    if (move) _map.move(p, 15);
  }

  Future<void> _useLocation() async {
    setState(() => _locating = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) throw Exception('off');
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) throw Exception('denied');
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
      _setPoint(LatLng(pos.latitude, pos.longitude));
    } catch (_) {
      if (mounted) toast(context, context.tr('loc_denied'));
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _pickOnMap() async {
    final p = await Navigator.of(
      context,
      rootNavigator: true,
    ).push<LatLng>(MaterialPageRoute(builder: (_) => _MapPicker(initial: _point)));
    if (p != null) _setPoint(p);
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_point == null) {
      toast(context, context.tr('loc_needed'));
      return;
    }
    setState(() => _busy = true);
    try {
      final id = await Db.addField(
        name: _name.text.trim(),
        lat: _point!.latitude,
        lng: _point!.longitude,
        area: double.tryParse(_area.text.trim()) ?? 0,
        crop: _crop,
        soil: _soil,
        seasonStart: _start,
        seasonDays: int.tryParse(_days.text.trim()) ?? 120,
      );
      if (!mounted) return;
      context.read<AppState>().selectField(id);
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => PairDeviceScreen(fieldId: id)));
    } catch (_) {
      if (mounted) toast(context, context.tr('err_generic'));
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    String? numValidator(String? v) => double.tryParse((v ?? '').trim()) == null ? context.tr('err_number') : null;
    return Scaffold(
      body: PageBody(
        showBack: true,
        children: [
          DisplayTitle(context.tr('add'), context.tr('field_word')),
          gap16,
          Text(context.tr('where_field'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          gap8,
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _locating ? null : _useLocation,
                  icon: _locating
                      ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.my_location, size: 18),
                  label: Text(context.tr('use_location')),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickOnMap,
                  icon: const Icon(Icons.map_outlined, size: 18),
                  label: Text(context.tr('pick_map')),
                ),
              ),
            ],
          ),
          gap8,
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              height: 210,
              child: _MapView(controller: _map, point: _point, onTap: (p) => _setPoint(p, move: false)),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _point == null
                ? context.tr('map_hint')
                : '${_point!.latitude.toStringAsFixed(4)}°, ${_point!.longitude.toStringAsFixed(4)}°',
            style: const TextStyle(color: C.muted, fontSize: 13.5),
          ),
          const SizedBox(height: 20),
          Text(context.tr('about_field'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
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
                  validator: numValidator,
                ),
                gap12,
                DropdownButtonFormField<String>(
                  initialValue: _crop,
                  decoration: InputDecoration(labelText: context.tr('crop_type')),
                  items: [for (final c in crops) DropdownMenuItem(value: c.id, child: Text(context.tr(c.key)))],
                  onChanged: (v) => setState(() => _crop = v ?? _crop),
                ),
                gap12,
                DropdownButtonFormField<String>(
                  initialValue: _soil,
                  decoration: InputDecoration(labelText: context.tr('soil_type')),
                  items: [for (final s in soils) DropdownMenuItem(value: s.id, child: Text(context.tr(s.key)))],
                  onChanged: (v) => setState(() => _soil = v ?? _soil),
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
                            firstDate: DateTime.now().subtract(const Duration(days: 365)),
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
          FilledButton(onPressed: _busy ? null : _save, child: Text(context.tr('save_field'))),
        ],
      ),
    );
  }
}

class _MapView extends StatelessWidget {
  const _MapView({required this.controller, required this.point, required this.onTap});
  final MapController controller;
  final LatLng? point;
  final ValueChanged<LatLng> onTap;
  @override
  Widget build(BuildContext context) => FlutterMap(
    mapController: controller,
    options: MapOptions(
      initialCenter: point ?? _defaultCenter,
      initialZoom: point == null ? 8 : 15,
      onTap: (_, ll) => onTap(ll),
    ),
    children: [
      TileLayer(
        urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
        userAgentPackageName: 'com.baidar.baidar',
      ),
      if (point != null)
        MarkerLayer(
          markers: [
            Marker(
              point: point!,
              width: 44,
              height: 44,
              alignment: Alignment.topCenter,
              child: const Icon(Icons.location_on, size: 44, color: C.brown),
            ),
          ],
        ),
      const RichAttributionWidget(attributions: [TextSourceAttribution('OpenStreetMap contributors')]),
    ],
  );
}

class _MapPicker extends StatefulWidget {
  const _MapPicker({this.initial});
  final LatLng? initial;
  @override
  State<_MapPicker> createState() => _MapPickerState();
}

class _MapPickerState extends State<_MapPicker> {
  final _map = MapController();
  late LatLng? _p = widget.initial;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.tr('pick_map')), backgroundColor: C.bg),
    body: Stack(
      children: [
        _MapView(controller: _map, point: _p, onTap: (p) => setState(() => _p = p)),
        Positioned(
          left: 16,
          right: 16,
          bottom: 24,
          child: Column(
            children: [
              if (_p == null) InfoBanner(context.tr('map_hint'), icon: Icons.touch_app_outlined),
              gap8,
              FilledButton(
                onPressed: _p == null ? null : () => Navigator.pop(context, _p),
                child: Text(context.tr('done')),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
