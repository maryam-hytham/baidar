import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../l10n/strings.dart';
import '../models/models.dart';
import '../services/db.dart';
import '../services/thingspeak.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'add_field_screen.dart';

class PairDeviceScreen extends StatefulWidget {
  const PairDeviceScreen({super.key, this.fieldId});
  final String? fieldId;
  @override
  State<PairDeviceScreen> createState() => _PairDeviceScreenState();
}

class _PairDeviceScreenState extends State<PairDeviceScreen> {
  final _fieldsStream = Db.fields();
  final _id = TextEditingController();
  final _name = TextEditingController();
  late String? _fieldId = widget.fieldId;
  bool _busy = false;
  bool _linked = false; // device has a live data source (registered station)
  Stream<Reading?>? _pairedReading;
  List<Field> _fields = const [];

  @override
  void dispose() {
    _id.dispose();
    _name.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_name.text.isEmpty) _name.text = context.isAr ? 'محطة الحقل' : 'Field station';
  }

  /// Accepts a raw ID or a URL/path such as baidar://device/ABC123.
  String _clean(String raw) {
    final parts = raw.trim().split(RegExp(r'[/\\]')).where((s) => s.isNotEmpty).toList();
    return parts.isEmpty ? '' : parts.last.replaceAll(RegExp(r'[^A-Za-z0-9_\-]'), '');
  }

  Future<void> _scan() async {
    final code = await Navigator.of(
      context,
      rootNavigator: true,
    ).push<String>(MaterialPageRoute(builder: (_) => const _ScannerScreen()));
    if (code != null) setState(() => _id.text = _clean(code));
  }

  Future<void> _pair() async {
    final id = _clean(_id.text);
    if (id.isEmpty) return toast(context, context.tr('err_required'));
    if (_fieldId == null) return toast(context, context.tr('err_need_field'));
    setState(() => _busy = true);
    try {
      final linked = await Db.pairDevice(
        deviceId: id,
        name: _name.text.trim().isEmpty ? id : _name.text.trim(),
        fieldId: _fieldId!,
      );
      setState(() {
        _linked = linked;
        _pairedReading = Db.latestReading(_fieldId!);
      });
      if (linked) await _syncNow(quiet: true);
    } on DeviceUnknownException {
      if (mounted) toast(context, context.tr('err_device_unknown'));
    } on DeviceTakenException {
      if (mounted) toast(context, context.tr('err_device_taken'));
    } catch (_) {
      if (mounted) toast(context, context.tr('err_generic'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Pulls the device's latest readings now (the app also does this every minute).
  Future<void> _syncNow({bool quiet = false}) async {
    try {
      final f = await Db.getField(_fieldId!);
      final d = f?.deviceId == null ? null : await Db.getDevice(f!.deviceId!);
      if (f == null || d == null) return;
      final n = await ThingSpeak.sync(f, d);
      if (mounted && !quiet) toast(context, context.tr(n == 0 ? 'ts_no_entries' : 'ts_synced', {'n': n}));
    } catch (_) {
      if (mounted && !quiet) toast(context, context.tr('err_network'));
    }
  }

  double? get _fieldArea => _fields.where((f) => f.id == _fieldId).firstOrNull?.area;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: PageBody(
      showBack: true,
      children: [
        DisplayTitle(context.tr('pair_a'), context.tr('device_word')),
        gap12,
        gap16,
        AppCard(
          onTap: _pairedReading == null ? _scan : null,
          padding: const EdgeInsets.symmetric(vertical: 26),
          child: Column(
            children: [
              const Icon(Icons.qr_code_scanner_rounded, size: 56, color: C.olive),
              gap8,
              Text(context.tr('scan_qr'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            ],
          ),
        ),
        gap12,
        Center(
          child: Text(context.tr('or_enter_id'), style: const TextStyle(color: C.muted)),
        ),
        TextField(
          controller: _id,
          enabled: _pairedReading == null,
          decoration: InputDecoration(labelText: context.tr('device_id'), prefixIcon: const Icon(Icons.tag)),
        ),
        gap12,
        TextField(
          controller: _name,
          enabled: _pairedReading == null,
          decoration: InputDecoration(labelText: context.tr('device_name')),
        ),
        gap12,
        StreamBuilder<List<Field>>(
          stream: _fieldsStream,
          builder: (context, snap) {
            final fields = snap.data ?? const <Field>[];
            if (_fields.length != fields.length) {
              // Show the coverage note for the chosen field once the fields have loaded.
              WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? setState(() => _fields = fields) : null);
            }
            if (snap.hasData && fields.isEmpty) {
              return Column(
                children: [
                  InfoBanner(context.tr('err_need_field'), tone: Tone.warn),
                  gap8,
                  OutlinedButton(
                    onPressed: () =>
                        Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const AddFieldScreen())),
                    child: Text(context.tr('add_field')),
                  ),
                ],
              );
            }
            if (_fieldId == null && fields.isNotEmpty) _fieldId = fields.first.id;
            return DropdownButtonFormField<String>(
              key: ValueKey(fields.length),
              initialValue: fields.any((f) => f.id == _fieldId) ? _fieldId : null,
              decoration: InputDecoration(labelText: context.tr('field')),
              items: [for (final f in fields) DropdownMenuItem(value: f.id, child: Text(f.name))],
              onChanged: _pairedReading == null ? (v) => setState(() => _fieldId = v) : null,
            );
          },
        ),
        gap16,
        Text(context.tr('pair_note'), style: const TextStyle(color: C.muted, fontSize: 14.5)),
        if (_fieldArea != null) ...[
          gap8,
          Text(
            context.tr('pair_cover', {'a': _fieldArea!.toStringAsFixed(_fieldArea! % 1 == 0 ? 0 : 1)}),
            style: const TextStyle(color: C.muted, fontSize: 14.5),
          ),
        ],
        gap16,
        if (_pairedReading == null) ...[
          FilledButton(
            onPressed: _busy ? null : _pair,
            child: _busy
                ? const SizedBox.square(
                    dimension: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                  )
                : Text(context.tr('pair_device')),
          ),
          TextButton(onPressed: () => Navigator.maybePop(context), child: Text(context.tr('skip_now'))),
        ] else ...[
          StreamBuilder<Reading?>(
            stream: _pairedReading,
            builder: (context, snap) {
              final r = snap.data;
              return AppCard(
                color: C.cropBg,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        StatusChip(context.tr('connected'), Tone.good),
                        const SizedBox(width: 8),
                        Text(
                          context.tr(r == null ? 'waiting_title' : 'device_working'),
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                    gap8,
                    if (r != null)
                      Text(context.tr('first_reading', {'m': r.moisture.round(), 'p': r.ph.toStringAsFixed(1)}))
                    else if (_linked) ...[
                      Text(context.tr('ts_no_entries'), style: const TextStyle(color: C.muted)),
                      gap8,
                      OutlinedButton.icon(
                        onPressed: _syncNow,
                        icon: const Icon(Icons.refresh),
                        label: Text(context.tr('ts_sync_now')),
                      ),
                    ] else ...[
                      Text(context.tr('demo_note'), style: const TextStyle(color: C.muted)),
                      gap8,
                      OutlinedButton.icon(
                        onPressed: () => Db.sendTestReading(_fieldId!),
                        icon: const Icon(Icons.science_outlined),
                        label: Text(context.tr('send_test_reading')),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
          gap16,
          FilledButton(onPressed: () => Navigator.maybePop(context), child: Text(context.tr('done'))),
        ],
      ],
    ),
  );
}

class _ScannerScreen extends StatefulWidget {
  const _ScannerScreen();
  @override
  State<_ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<_ScannerScreen> {
  bool _done = false;
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(title: Text(context.tr('scan_qr')), backgroundColor: Colors.black, foregroundColor: Colors.white),
    body: Stack(
      children: [
        MobileScanner(
          onDetect: (capture) {
            final v = capture.barcodes.firstOrNull?.rawValue;
            if (_done || v == null || v.isEmpty) return;
            _done = true;
            Navigator.pop(context, v);
          },
        ),
        Center(
          child: Container(
            width: 240,
            height: 240,
            decoration: BoxDecoration(
              border: Border.all(color: Colors.white, width: 3),
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
        Positioned(
          left: 24,
          right: 24,
          bottom: 40,
          child: Text(
            context.tr('point_camera'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontSize: 16),
          ),
        ),
      ],
    ),
  );
}
