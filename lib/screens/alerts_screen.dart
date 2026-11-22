import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../logic/alerts.dart';
import '../models/models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'fertilizer_screen.dart';
import 'irrigation_screen.dart';
import 'edit_field_screen.dart';
import 'pair_device_screen.dart';

/// Warnings first, then today's advice, for one field (shown on Home).
class FieldAlerts extends StatelessWidget {
  const FieldAlerts({super.key, required this.field, required this.alerts, this.showName = false});
  final Field field;
  final List<AppAlert> alerts;
  final bool showName;

  @override
  Widget build(BuildContext context) {
    final warnings = alerts.where((a) => a.warning).toList();
    final advice = alerts.where((a) => !a.warning).toList();
    Widget heading(String key, [int? n]) => Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      child: Row(
        children: [
          Text(context.tr(key), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
          if (n != null && n > 0) ...[const SizedBox(width: 8), StatusChip('$n', Tone.bad)],
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showName) ...[Text(field.name, style: displayStyle(context.isAr, size: 22, color: C.olive)), gap8],
          heading('needs_attention', warnings.length),
          if (warnings.isEmpty)
            AppCard(
              color: Tone.good.bg,
              child: Row(
                children: [
                  Icon(Icons.check_circle_outline, color: Tone.good.fg),
                  const SizedBox(width: 10),
                  Expanded(child: Text(context.tr('no_warnings'))),
                ],
              ),
            )
          else
            for (final a in warnings) ...[_AlertCard(field: field, alert: a), gap8],
          if (advice.isNotEmpty) ...[
            gap8,
            heading('today_advice'),
            for (final a in advice) ...[_AlertCard(field: field, alert: a), gap8],
          ],
        ],
      ),
    );
  }
}

class _AlertCard extends StatelessWidget {
  const _AlertCard({required this.field, required this.alert});
  final Field field;
  final AppAlert alert;

  Map<String, Object?> _args(BuildContext context) => {
    for (final e in alert.args.entries)
      e.key: switch (e.value) {
        final DateTime t => timeAgo(context, t),
        final String s when e.key == 'f' => context.tr(s),
        final v => v,
      },
  };

  Widget? _page() => switch (alert.target) {
    AlertTarget.irrigation => IrrigationScreen(fieldId: field.id),
    AlertTarget.fertilizer => FertilizerScreen(fieldId: field.id),
    AlertTarget.pair => PairDeviceScreen(fieldId: field.id),
    AlertTarget.editField => EditFieldScreen(field: field),
    AlertTarget.none => null,
  };

  @override
  Widget build(BuildContext context) {
    final args = _args(context);
    final page = _page();
    final icon = switch (alert.tone) {
      Tone.bad => Icons.error_outline,
      Tone.warn => Icons.warning_amber_rounded,
      _ => Icons.lightbulb_outline,
    };
    return AppCard(
      color: alert.tone.bg,
      onTap: page == null ? null : () => Navigator.push(context, MaterialPageRoute(builder: (_) => page)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: alert.tone.fg),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr(alert.titleKey, args),
                  style: TextStyle(fontWeight: FontWeight.w800, color: alert.tone.fg),
                ),
                const SizedBox(height: 2),
                Text(context.tr(alert.bodyKey, args)),
              ],
            ),
          ),
          if (page != null)
            Icon(
              Directionality.of(context) == TextDirection.rtl ? Icons.chevron_left : Icons.chevron_right,
              color: C.muted,
            ),
        ],
      ),
    );
  }
}
