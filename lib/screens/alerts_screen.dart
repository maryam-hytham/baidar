import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../logic/alerts.dart';
import '../logic/analysis.dart';
import '../models/models.dart';
import '../state/alerts_hub.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'edit_field_screen.dart';
import 'fertilizer_screen.dart';
import 'irrigation_screen.dart';
import 'pair_device_screen.dart';

void openNotifications(BuildContext context) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen()));

/// Bell in the top bar with the number of new warnings.
class BellButton extends StatelessWidget {
  const BellButton({super.key});
  @override
  Widget build(BuildContext context) {
    final hub = context.watch<AlertsHub?>();
    if (hub == null) return const SizedBox.shrink();
    final n = hub.unread;
    return IconButton(
      onPressed: () => openNotifications(context),
      tooltip: context.tr('notifications'),
      style: topIconStyle,
      icon: Badge(
        isLabelVisible: n > 0,
        backgroundColor: Tone.bad.fg,
        label: Text(n > 9 ? '9+' : '$n'),
        child: Icon(n > 0 ? Icons.notifications_active_outlined : Icons.notifications_none_rounded, color: C.olive),
      ),
    );
  }
}

enum _Filter { all, action, advice }

/// All alerts for all fields: warnings first, then today's advice.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  var _filter = _Filter.all;
  Set<String>? _newOnOpen; // what was new when the page opened keeps its dot during this visit

  @override
  Widget build(BuildContext context) {
    final hub = context.watch<AlertsHub>();
    if (hub.ready && _newOnOpen == null) {
      _newOnOpen = hub.items.where(hub.isNew).map((a) => a.id).toSet();
      WidgetsBinding.instance.addPostFrameCallback((_) => hub.markAllSeen());
    }
    final action = hub.items.where((a) => a.alert.warning).toList();
    final advice = hub.items.where((a) => !a.alert.warning).toList();
    final shown = switch (_filter) {
      _Filter.all => hub.items,
      _Filter.action => action,
      _Filter.advice => advice,
    };
    final fieldIds = {for (final a in hub.items) a.field.id};
    final grouped = fieldIds.length > 1;

    return Scaffold(
      body: PageBody(
        showBack: true,
        children: [
          DisplayTitle(context.tr('notifications'), null, 34),
          const SizedBox(height: 4),
          Text(
            context.tr('updated_ago', {'t': timeAgo(context, hub.updatedAt)}),
            style: const TextStyle(color: C.muted, fontSize: 14.5),
          ),
          gap16,
          if (!hub.ready)
            const Loading()
          else ...[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final (f, key, n) in [
                    (_Filter.all, 'notif_all', hub.items.length),
                    (_Filter.action, 'notif_action', action.length),
                    (_Filter.advice, 'notif_advice', advice.length),
                  ]) ...[
                    Pill(
                      label: '${context.tr(key)}  $n',
                      selected: _filter == f,
                      onTap: () => setState(() => _filter = f),
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
            gap16,
            if (shown.isEmpty)
              _AllGood(filter: _filter)
            else if (!grouped)
              for (final a in shown) ...[AlertCard(item: a, isNew: _newOnOpen?.contains(a.id) ?? false), gap8]
            else
              for (final id in fieldIds)
                if (shown.any((a) => a.field.id == id)) ...[
                  _FieldHeading(field: shown.firstWhere((a) => a.field.id == id).field),
                  for (final a in shown.where((a) => a.field.id == id)) ...[
                    AlertCard(item: a, isNew: _newOnOpen?.contains(a.id) ?? false),
                    gap8,
                  ],
                  gap12,
                ],
          ],
        ],
      ),
    );
  }
}

class _FieldHeading extends StatelessWidget {
  const _FieldHeading({required this.field});
  final Field field;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8, top: 4),
    child: Row(
      children: [
        const Icon(Icons.landscape_outlined, size: 18, color: C.olive),
        const SizedBox(width: 6),
        Text(field.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        const SizedBox(width: 6),
        Text('· ${context.tr(cropById(field.crop).key)}', style: const TextStyle(color: C.muted)),
      ],
    ),
  );
}

class _AllGood extends StatelessWidget {
  const _AllGood({required this.filter});
  final _Filter filter;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 32),
    child: Column(
      children: [
        Container(
          width: 84,
          height: 84,
          decoration: BoxDecoration(color: Tone.good.bg, shape: BoxShape.circle),
          child: Icon(Icons.check_rounded, size: 44, color: Tone.good.fg),
        ),
        gap16,
        Text(
          context.tr(filter == _Filter.advice ? 'notif_no_advice' : 'notif_empty_t'),
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
          textAlign: TextAlign.center,
        ),
        gap8,
        Text(
          context.tr('notif_empty_b'),
          style: const TextStyle(color: C.muted),
          textAlign: TextAlign.center,
        ),
      ],
    ),
  );
}

/// One alert: coloured icon, title, explanation, field and time; tap opens the related page.
class AlertCard extends StatelessWidget {
  const AlertCard({super.key, required this.item, this.isNew = false, this.showField = false});
  final FieldAlert item;
  final bool isNew, showField;

  Map<String, Object?> _args(BuildContext context) => {
    for (final e in item.alert.args.entries)
      e.key: switch (e.value) {
        final DateTime t => timeAgo(context, t),
        final String s when e.key == 'f' => context.tr(s),
        final v => v,
      },
  };

  Widget? _page() {
    final field = item.field;
    return switch (item.alert.target) {
      AlertTarget.irrigation => IrrigationScreen(fieldId: field.id),
      AlertTarget.fertilizer => FertilizerScreen(fieldId: field.id),
      AlertTarget.pair => PairDeviceScreen(fieldId: field.id),
      AlertTarget.editField => EditFieldScreen(field: field),
      AlertTarget.none => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    final alert = item.alert;
    final args = _args(context);
    final page = _page();
    final tone = alert.tone;
    final icon = switch (tone) {
      Tone.bad => Icons.priority_high_rounded,
      Tone.warn => Icons.warning_amber_rounded,
      Tone.good => Icons.check_rounded,
      _ => Icons.lightbulb_outline_rounded,
    };
    final meta = [
      if (showField) item.field.name,
      if (item.readingTime != null) timeAgo(context, item.readingTime),
    ].join(' · ');
    return AppCard(
      onTap: page == null ? null : () => Navigator.push(context, MaterialPageRoute(builder: (_) => page)),
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: tone.bg, borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: tone.fg, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        context.tr(alert.titleKey, args),
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                      ),
                    ),
                    if (isNew)
                      Container(
                        margin: const EdgeInsetsDirectional.only(start: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(color: Tone.bad.fg, borderRadius: BorderRadius.circular(20)),
                        child: Text(
                          context.tr('new_word'),
                          style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(context.tr(alert.bodyKey, args), style: const TextStyle(height: 1.35)),
                if (meta.isNotEmpty || page != null) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Text(meta, style: const TextStyle(color: C.muted, fontSize: 13.5)),
                      ),
                      if (page != null)
                        Text(
                          context.tr('details'),
                          style: TextStyle(
                            color: tone == Tone.neutral ? C.olive : tone.fg,
                            fontWeight: FontWeight.w700,
                            fontSize: 14.5,
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
