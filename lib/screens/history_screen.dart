import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:share_plus/share_plus.dart';

import '../l10n/strings.dart';
import '../models/models.dart';
import '../platform/file_download.dart';
import '../services/db.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'shell.dart';

const _types = {
  'soil': ('soil_health', Icons.layers_outlined, C.soilBg, C.soilFg),
  'crop': ('crop_rec', Icons.eco_outlined, C.cropBg, C.cropFg),
  'fertilizer': ('fertilizer', Icons.shopping_bag_outlined, C.fertBg, C.fertFg),
  'irrigation': ('irrigation', Icons.water_drop_outlined, C.irrBg, C.irrFg),
};

/// Saves [entries] as a CSV file: a download on the web (Downloads folder), the share sheet on phones.
/// Opens correctly in Excel, including Arabic. Used by History and by Settings.
Future<void> exportHistoryCsv(BuildContext context, List<HistoryEntry> entries) async {
  if (entries.isEmpty) {
    toast(context, context.tr('csv_empty'));
    return;
  }
  String esc(String s) => '"${s.replaceAll('"', '""')}"';
  final fmt = DateFormat('yyyy-MM-dd HH:mm');
  final csv = [
    'Date,Field,Type,Result,Model',
    for (final e in entries)
      [
        fmt.format(e.ts),
        esc(e.fieldName),
        esc(context.tr(_types[e.type]?.$1 ?? e.type)),
        esc(context.tr(e.resultKey)),
        e.model,
      ].join(','),
  ].join('\r\n');
  final name = 'baidar-history-${DateFormat('yyyy-MM-dd').format(DateTime.now())}.csv';
  final saved = context.tr('csv_saved', {'n': name});
  if (downloadTextFile(name, csv)) {
    toast(context, saved);
    return;
  }
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile.fromData(Uint8List.fromList(utf8.encode('\ufeff$csv')), mimeType: 'text/csv', name: name)],
      fileNameOverrides: [name],
      subject: name,
    ),
  );
}

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});
  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final _history = Db.history();
  String? _filter;
  List<HistoryEntry> _last = const [];

  Future<void> _export() => exportHistoryCsv(context, _last);

  @override
  Widget build(BuildContext context) => Scaffold(
    body: PageBody(
      onMenu: () => openMenu(context),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(child: DisplayTitle(context.tr('history'))),
            OutlinedButton.icon(
              onPressed: _export,
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 38)),
              icon: const Icon(Icons.download_outlined, size: 18),
              label: Text(context.tr('export_csv')),
            ),
          ],
        ),
        gap12,
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final t in [null, ..._types.keys])
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: ChoiceChip(
                    label: Text(context.tr(t == null ? 'all' : _types[t]!.$1)),
                    selected: _filter == t,
                    onSelected: (_) => setState(() => _filter = t),
                    selectedColor: C.soilBg,
                    showCheckmark: false,
                  ),
                ),
            ],
          ),
        ),
        gap12,
        StreamBuilder<List<HistoryEntry>>(
          stream: _history,
          builder: (context, snap) {
            if (!snap.hasData) return const Loading();
            final items = snap.data!.where((e) => _filter == null || e.type == _filter).toList();
            _last = items;
            if (items.isEmpty) return Text(context.tr('no_history'), style: const TextStyle(color: C.muted));
            return Column(
              children: [
                for (final e in items) ...[_HistoryTile(e), gap8],
              ],
            );
          },
        ),
      ],
    ),
  );
}

class _HistoryTile extends StatelessWidget {
  const _HistoryTile(this.e);
  final HistoryEntry e;
  @override
  Widget build(BuildContext context) {
    final (title, icon, bg, fg) = _types[e.type] ?? _types['soil']!;
    return AppCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: bg,
            child: Icon(icon, color: fg, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${context.tr(title)} · ${context.tr(e.resultKey)}',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                Text(fmtDate(context, e.ts), style: const TextStyle(color: C.muted, fontSize: 14.5)),
                Text(e.fieldName, style: const TextStyle(color: C.muted, fontSize: 14.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
