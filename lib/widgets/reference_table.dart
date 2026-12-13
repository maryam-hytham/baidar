import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../logic/analysis.dart';
import '../logic/reference.dart';
import '../theme.dart';
import 'common.dart';

/// Reading · your value · normal range · status, then what each out-of-range value means.
class ReferenceTable extends StatelessWidget {
  const ReferenceTable(this.rows, {super.key, this.showMeanings = true});
  final List<RefRow> rows;
  final bool showMeanings;

  static String _fmt(double v) => v % 1 == 0 || v >= 20 ? v.round().toString() : v.toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    const head = TextStyle(color: C.muted, fontSize: 13.5, fontWeight: FontWeight.w700);
    const cell = TextStyle(fontSize: 14.5);
    final off = rows.where((r) => !r.normal).toList();
    Widget pad(Widget w) => Padding(padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2), child: w);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Table(
          columnWidths: const {
            0: FlexColumnWidth(3.2),
            1: FlexColumnWidth(2.2),
            2: FlexColumnWidth(2.6),
            3: FlexColumnWidth(2.2),
          },
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          border: const TableBorder(horizontalInside: BorderSide(color: Color(0x14000000))),
          children: [
            TableRow(
              children: [
                pad(Text(context.tr('t_reading'), style: head)),
                pad(Text(context.tr('t_yours'), style: head)),
                pad(Text(context.tr('t_normal'), style: head)),
                pad(Text(context.tr('t_status'), style: head)),
              ],
            ),
            for (final r in rows)
              TableRow(
                children: [
                  pad(
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(context.tr(r.spec.labelKey), style: cell.copyWith(fontWeight: FontWeight.w700)),
                        if (r.spec.subUnit != null)
                          Text(context.tr('unit_mgkg'), style: const TextStyle(color: C.muted, fontSize: 12.5)),
                      ],
                    ),
                  ),
                  pad(Text(_fmt(r.value), style: cell.copyWith(fontWeight: FontWeight.w700))),
                  pad(Text(r.spec.rangeText, style: cell.copyWith(color: C.muted))),
                  pad(
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: StatusChip(
                        context.tr('cond_${r.band.name}'),
                        r.normal ? Tone.good : (r.band == Band.low ? Tone.bad : Tone.warn),
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
        if (showMeanings) ...[
          gap12,
          Text(context.tr('what_means'), style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          if (off.isEmpty)
            Text(context.tr('all_normal'), style: const TextStyle(color: C.muted))
          else
            for (final r in off)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '${context.tr(r.spec.labelKey)} (${context.tr('cond_${r.band.name}')}): ',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      TextSpan(text: context.tr(r.spec.meaningKey(r.band))),
                    ],
                  ),
                ),
              ),
        ],
      ],
    );
  }
}

/// Compact "Latest readings" card for Home: one coloured tile per reading, what the out-of-range
/// ones mean, and the full normal-range table on request.
class ReadingsOverview extends StatefulWidget {
  const ReadingsOverview({super.key, required this.rows, required this.time});
  final List<RefRow> rows;
  final DateTime time;
  @override
  State<ReadingsOverview> createState() => _ReadingsOverviewState();
}

class _ReadingsOverviewState extends State<ReadingsOverview> {
  bool _table = false;

  @override
  Widget build(BuildContext context) {
    final off = widget.rows.where((r) => !r.normal).toList();
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  context.tr('latest_readings'),
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                ),
              ),
              Text(timeAgo(context, widget.time), style: const TextStyle(color: C.muted, fontSize: 13.5)),
            ],
          ),
          gap12,
          LayoutBuilder(
            builder: (context, c) {
              final w = (c.maxWidth - 16) / 3;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final r in widget.rows)
                    SizedBox(
                      width: w,
                      child: _ReadingTile(row: r),
                    ),
                ],
              );
            },
          ),
          if (off.isNotEmpty) ...[
            gap12,
            for (final r in off)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '${context.tr(r.spec.labelKey)}: ',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      TextSpan(text: context.tr(r.spec.meaningKey(r.band))),
                    ],
                  ),
                  style: const TextStyle(fontSize: 14.5, height: 1.35),
                ),
              ),
          ],
          TextButton.icon(
            onPressed: () => setState(() => _table = !_table),
            icon: Icon(_table ? Icons.expand_less : Icons.expand_more),
            label: Text(context.tr(_table ? 'hide_ranges' : 'show_ranges')),
          ),
          if (_table) ReferenceTable(widget.rows, showMeanings: false),
        ],
      ),
    );
  }
}

class _ReadingTile extends StatelessWidget {
  const _ReadingTile({required this.row});
  final RefRow row;
  @override
  Widget build(BuildContext context) {
    final tone = row.normal ? Tone.good : (row.band == Band.low ? Tone.bad : Tone.warn);
    final v = row.value;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(color: tone.bg, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('short_${row.spec.feature}'),
            style: const TextStyle(fontSize: 13.5, color: C.muted),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            '${v >= 20 || v % 1 == 0 ? v.round() : v.toStringAsFixed(1)}${row.spec.subUnit == null ? row.spec.unit.trim() : ''}',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: tone.fg),
          ),
          Text(
            context.tr('cond_${row.band.name}'),
            style: TextStyle(fontSize: 12.5, color: tone.fg, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
