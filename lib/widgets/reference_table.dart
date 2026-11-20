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
    const head = TextStyle(color: C.muted, fontSize: 12, fontWeight: FontWeight.w700);
    const cell = TextStyle(fontSize: 13);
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
                          Text(context.tr('unit_mgkg'), style: const TextStyle(color: C.muted, fontSize: 11)),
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
