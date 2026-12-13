import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';

class OnboardingScreen extends StatelessWidget {
  const OnboardingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    void done() => app.finishOnboarding(FirebaseAuth.instance.currentUser!.uid);
    final items = [
      (Icons.layers_outlined, 'soil_health', 'ob_soil', C.soilBg, C.soilFg),
      (Icons.eco_outlined, 'crop_rec', 'ob_crop', C.cropBg, C.cropFg),
      (Icons.spa_outlined, 'fertilizer', 'ob_fert', C.fertBg, C.fertFg),
      (Icons.water_drop_outlined, 'irrigation', 'ob_irr', C.irrBg, C.irrFg),
      (Icons.edit_note_outlined, 'qc_title', 'ob_manual', C.cropBg, C.cropFg),
    ];
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: Row(
                children: [
                  const LangButton(),
                  const Spacer(),
                  OutlinedButton(
                    onPressed: done,
                    style: OutlinedButton.styleFrom(minimumSize: const Size(64, 34), foregroundColor: C.text),
                    child: Text(context.tr('skip')),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
                children: [
                  const Center(child: LogoFull(height: 110)),
                  const SizedBox(height: 24),
                  DisplayTitle(context.tr('what_app_does'), null, 34),
                  gap16,
                  for (final (icon, title, body, bg, fg) in items) ...[
                    AppCard(
                      color: bg,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CircleAvatar(
                            radius: 20,
                            backgroundColor: fg,
                            child: Icon(icon, color: Colors.white, size: 20),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  context.tr(title),
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                                ),
                                const SizedBox(height: 2),
                                Text(context.tr(body), style: const TextStyle(color: C.text)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    gap12,
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: FilledButton(onPressed: done, child: Text(context.tr('get_started'))),
            ),
          ],
        ),
      ),
    );
  }
}
