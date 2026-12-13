import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'quick_check_screen.dart';
import 'shell.dart';

/// The Manual check tab: ask any of the four models by typing your own measurements. No field or device needed.
class ManualCheckScreen extends StatelessWidget {
  const ManualCheckScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    body: PageBody(
      onMenu: () => openMenu(context),
      children: [
        DisplayTitle(context.tr('manual_t1'), context.tr('manual_t2')),
        gap8,
        Text(context.tr('qc_sub'), style: const TextStyle(color: C.muted)),
        gap12,
        InfoBanner(context.tr('manual_how'), tone: Tone.ok, icon: Icons.info_outline),
        gap16,
        for (final t in QuickTool.values) ...[_ToolCard(tool: t), gap12],
        const SizedBox(height: 12),
      ],
    ),
  );
}

class _ToolCard extends StatelessWidget {
  const _ToolCard({required this.tool});
  final QuickTool tool;

  @override
  Widget build(BuildContext context) => AppCard(
    color: tool.bg,
    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => QuickCheckScreen(tool: tool))),
    child: Row(
      children: [
        Container(
          width: 54,
          height: 54,
          decoration: BoxDecoration(color: tool.accent, shape: BoxShape.circle),
          child: Icon(tool.icon, color: Colors.white, size: 28),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.tr(tool.titleKey), style: headStyle(context.isAr, size: 24)),
              const SizedBox(height: 2),
              Text(context.tr('qc_desc_${tool.name}'), style: const TextStyle(color: C.muted, fontSize: 14.5)),
            ],
          ),
        ),
        const Icon(Icons.chevron_right, color: C.olive),
      ],
    ),
  );
}
