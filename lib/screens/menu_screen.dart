import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../logic/analysis.dart';
import '../services/db.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'fields_screen.dart' show confirm;

class MenuScreen extends StatefulWidget {
  const MenuScreen({super.key});
  @override
  State<MenuScreen> createState() => _MenuScreenState();
}

class _MenuScreenState extends State<MenuScreen> {
  final _profile = Db.profile();
  final _feedback = TextEditingController();
  bool _sending = false;

  Future<void> _logout() async {
    final nav = Navigator.of(context);
    context.read<AppState>()
      ..selectField(null)
      ..setTab(0);
    await FirebaseAuth.instance.signOut();
    nav.popUntil((r) => r.isFirst);
  }

  Future<void> _deleteAccount() async {
    if (!await confirm(context, context.tr('delete_account_q'), context.tr('delete'))) return;
    if (!mounted) return;
    final nav = Navigator.of(context);
    final app = context.read<AppState>();
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      // Check first that Firebase still lets us delete the sign-in (needs a recent login),
      // so data is not wiped while the account stays.
      await user.getIdToken(true);
      if (DateTime.now().difference(user.metadata.lastSignInTime ?? DateTime(2000)) > const Duration(minutes: 5)) {
        throw FirebaseAuthException(code: 'requires-recent-login');
      }
      await Db.deleteAllMyData();
      await user.delete();
      app
        ..selectField(null)
        ..setTab(0);
      nav.popUntil((r) => r.isFirst);
    } on FirebaseAuthException catch (e) {
      if (mounted) {
        toast(context, context.tr(e.code == 'requires-recent-login' ? 'err_recent_login' : 'err_generic'));
      }
    } catch (_) {
      if (mounted) toast(context, context.tr('err_generic'));
    }
  }

  Future<void> _send() async {
    final text = _feedback.text.trim();
    if (text.isEmpty) return;
    setState(() => _sending = true);
    try {
      await Db.sendFeedback(text, context.read<AppState>().locale);
      _feedback.clear();
      if (mounted) toast(context, context.tr('thanks_feedback'));
    } catch (_) {
      if (mounted) toast(context, context.tr('err_generic'));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget _heading(String key) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 8),
    child: Text(context.tr(key), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
  );

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final user = FirebaseAuth.instance.currentUser;
    return Scaffold(
      body: PageBody(
        showBack: true,
        children: [
          DisplayTitle(context.tr('menu')),
          _heading('language'),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'en', label: Text('EN')),
              ButtonSegment(value: 'ar', label: Text('عربي')),
            ],
            selected: {app.locale},
            showSelectedIcon: false,
            onSelectionChanged: (s) => app.setLocale(s.first),
          ),
          _heading('account'),
          StreamBuilder<Map<String, dynamic>>(
            stream: _profile,
            builder: (context, snap) {
              final name = snap.data?['name'] as String? ?? user?.displayName ?? '';
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppCard(
                    child: Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: C.soilBg,
                          child: Text(
                            name.isEmpty ? '?' : name.characters.first.toUpperCase(),
                            style: const TextStyle(color: C.soilFg, fontWeight: FontWeight.w800),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            '$name · ${user?.email ?? ''}',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
                  gap8,
                  OutlinedButton.icon(
                    onPressed: _logout,
                    icon: const Icon(Icons.logout),
                    label: Text(context.tr('log_out')),
                  ),
                ],
              );
            },
          ),
          _heading('about'),
          AppCard(child: Text(context.tr('about_text'))),
          _heading('about_models'),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (key, acc) in [('fertilizer_model', fertAccuracy), ('irrigation_model', irrAccuracy)]) ...[
                  Text(context.tr(key), style: const TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text(
                    context.tr('model_acc', {
                      'a': acc.accuracy.toStringAsFixed(1),
                      'f': acc.f1.toStringAsFixed(3),
                      'cv': acc.cv.toStringAsFixed(1),
                    }),
                  ),
                  gap12,
                ],
                Text(context.tr('model_limits'), style: const TextStyle(color: C.muted, fontSize: 13)),
              ],
            ),
          ),
          _heading('privacy'),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(context.tr('privacy_text')),
                gap12,
                OutlinedButton.icon(
                  onPressed: _deleteAccount,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Tone.bad.fg,
                    side: BorderSide(color: Tone.bad.fg),
                  ),
                  icon: const Icon(Icons.delete_forever_outlined),
                  label: Text(context.tr('delete_account')),
                ),
              ],
            ),
          ),
          _heading('help'),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final k in ['pair', 'colors', 'locked'])
                  ExpansionTile(
                    shape: const Border(),
                    title: Text(context.tr('faq_${k}_q'), style: const TextStyle(fontWeight: FontWeight.w600)),
                    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                    expandedAlignment: AlignmentDirectional.centerStart,
                    children: [Text(context.tr('faq_${k}_a'))],
                  ),
              ],
            ),
          ),
          _heading('send_feedback'),
          TextField(
            controller: _feedback,
            minLines: 3,
            maxLines: 6,
            decoration: InputDecoration(
              hintText: context.tr('feedback_hint'),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: C.line),
              ),
            ),
          ),
          gap12,
          FilledButton(onPressed: _sending ? null : _send, child: Text(context.tr('submit'))),
        ],
      ),
    );
  }
}
