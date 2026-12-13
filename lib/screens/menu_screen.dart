import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../logic/analysis.dart';
import '../logic/extra_analysis.dart';
import '../logic/ml.dart';
import '../logic/phone.dart';
import '../services/db.dart';
import '../services/sms.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/farm_dashboard.dart' show DashC;
import 'admin_tester_screen.dart';
import 'demo_screen.dart';
import 'history_screen.dart';
import 'fields_screen.dart' show confirm;

class MenuScreen extends StatefulWidget {
  const MenuScreen({super.key});
  @override
  State<MenuScreen> createState() => _MenuScreenState();
}

class _MenuScreenState extends State<MenuScreen> {
  final _profile = Db.profile();
  final _admin = Db.isAdmin();
  final _feedback = TextEditingController();
  bool _sending = false;

  Future<void> _logout() => leaveAccount(context);

  Future<void> _deleteAccount() async {
    if (Db.demo != null) return leaveAccount(context);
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

  /// A titled group: icon and heading, then its content.
  Widget _section(String key, IconData icon, Widget child) => Padding(
    padding: const EdgeInsets.only(top: 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(icon, color: C.olive, size: 24),
            const SizedBox(width: 8),
            Text(context.tr(key), style: headStyle(context.isAr, size: 24)),
          ],
        ),
        const SizedBox(height: 10),
        child,
      ],
    ),
  );

  Future<void> _exportAll() async {
    try {
      final all = await Db.history().first;
      if (mounted) await exportHistoryCsv(context, all);
    } catch (_) {
      if (mounted) toast(context, context.tr('err_generic'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final user = FirebaseAuth.instance.currentUser;
    return Scaffold(
      body: PageBody(
        showBack: true,
        children: [
          DisplayTitle(context.tr('menu')),
          gap12,
          StreamBuilder<Map<String, dynamic>>(
            stream: _profile,
            builder: (context, snap) {
              final name = snap.data?['name'] as String? ?? user?.displayName ?? '';
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 28,
                              backgroundColor: C.soilBg,
                              child: Text(
                                name.isEmpty ? '?' : name.characters.first.toUpperCase(),
                                style: headStyle(context.isAr, size: 28, color: C.soilFg),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(name.isEmpty ? '—' : name, style: headStyle(context.isAr, size: 24)),
                                  Text(Db.email ?? '', style: const TextStyle(color: C.muted)),
                                ],
                              ),
                            ),
                          ],
                        ),
                        gap12,
                        OutlinedButton.icon(
                          onPressed: _logout,
                          icon: const Icon(Icons.logout),
                          label: Text(context.tr(Db.demo != null ? 'demo_exit' : 'log_out')),
                        ),
                      ],
                    ),
                  ),
                  _section(
                    'language',
                    Icons.language_outlined,
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'en', label: Text('EN')),
                        ButtonSegment(value: 'ar', label: Text('عربي')),
                      ],
                      selected: {app.locale},
                      showSelectedIcon: false,
                      onSelectionChanged: (s) => app.setLocale(s.first),
                    ),
                  ),
                  _section('notifications', Icons.notifications_none, _NotifyCard(profile: snap.data ?? const {})),
                ],
              );
            },
          ),
          _section(
            'demo_title',
            Icons.play_circle_outline,
            AppCard(
              padding: EdgeInsets.zero,
              child: ListTile(
                leading: const Icon(Icons.groups_2_outlined, color: C.olive),
                title: Text(context.tr('demo_btn'), style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(context.tr('demo_sub')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DemoScreen())),
              ),
            ),
          ),
          _section(
            'nav_history',
            Icons.history,
            AppCard(
              padding: EdgeInsets.zero,
              child: ListTile(
                leading: const Icon(Icons.history, color: C.olive),
                title: Text(context.tr('nav_history'), style: const TextStyle(fontWeight: FontWeight.w600)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HistoryScreen())),
              ),
            ),
          ),
          _section(
            'data_privacy',
            Icons.shield_outlined,
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(context.tr('privacy_text'), style: const TextStyle(color: C.muted)),
                    ),
                  ),
                  ListTile(
                    leading: const Icon(Icons.download_outlined, color: C.olive),
                    title: Text(context.tr('export_all_t'), style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(context.tr('export_all_s')),
                    onTap: _exportAll,
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: Icon(Icons.delete_forever_outlined, color: Tone.bad.fg),
                    title: Text(
                      context.tr('delete_account'),
                      style: TextStyle(color: Tone.bad.fg, fontWeight: FontWeight.w600),
                    ),
                    onTap: _deleteAccount,
                  ),
                ],
              ),
            ),
          ),
          _section(
            'help',
            Icons.help_outline,
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (final k in ['pair', 'colors', 'locked', 'manual', 'sms', 'csv'])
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
          ),
          _section(
            'send_feedback',
            Icons.chat_bubble_outline,
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _feedback,
                  minLines: 3,
                  maxLines: 6,
                  decoration: InputDecoration(
                    hintText: context.tr('feedback_hint'),
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.all(14),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: C.line),
                    ),
                  ),
                ),
                gap12,
                FilledButton(onPressed: _sending ? null : _send, child: Text(context.tr('submit'))),
              ],
            ),
          ),
          _section(
            'about',
            Icons.info_outline,
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppCard(child: Text(context.tr('about_text'))),
                gap8,
                AppCard(
                  padding: EdgeInsets.zero,
                  child: ExpansionTile(
                    shape: const Border(),
                    title: Text(context.tr('about_models'), style: const TextStyle(fontWeight: FontWeight.w600)),
                    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                    expandedAlignment: AlignmentDirectional.centerStart,
                    expandedCrossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final (key, acc) in [
                        ('fertilizer_model', fertAccuracy),
                        ('irrigation_model', irrAccuracy),
                      ]) ...[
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
                      for (final (key, m) in [('soil_model', Models.soilHealth), ('crop_model', Models.crop)])
                        if (extraAccuracy(m) case final acc?) ...[
                          Text(context.tr(key), style: const TextStyle(fontWeight: FontWeight.w800)),
                          const SizedBox(height: 2),
                          Text(
                            context.tr('model_acc_short', {
                              'a': acc.accuracy.toStringAsFixed(1),
                              'f': acc.f1.toStringAsFixed(3),
                            }),
                          ),
                          gap12,
                        ],
                      Text(context.tr('model_limits'), style: const TextStyle(color: C.muted, fontSize: 14.5)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          FutureBuilder<bool>(
            future: _admin,
            builder: (context, snap) => snap.data != true
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: AppCard(
                      onTap: () =>
                          Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminTesterScreen())),
                      child: Row(
                        children: [
                          const Icon(Icons.science_outlined, color: C.soilFg),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(context.tr('admin_open'), style: const TextStyle(fontWeight: FontWeight.w800)),
                                Text(
                                  context.tr('admin_open_sub'),
                                  style: const TextStyle(color: C.muted, fontSize: 14.5),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// Notification choices and the phone number for urgent SMS alerts.
class _NotifyCard extends StatefulWidget {
  const _NotifyCard({required this.profile});
  final Map<String, dynamic> profile;
  @override
  State<_NotifyCard> createState() => _NotifyCardState();
}

class _NotifyCardState extends State<_NotifyCard> {
  late final _phone = TextEditingController(text: widget.profile['phone'] as String? ?? '');
  late bool _sms = widget.profile['smsAlerts'] == true;
  bool _busy = false;

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final raw = _phone.text.trim();
    final phone = raw.isEmpty ? null : normalizePhone(raw);
    if (raw.isNotEmpty && phone == null) {
      toast(context, context.tr('err_phone'));
      return;
    }
    if (_sms && phone == null) {
      toast(context, context.tr('sms_needs_phone'));
      return;
    }
    setState(() => _busy = true);
    try {
      await Db.saveSmsSettings(phone: phone, smsAlerts: _sms, lang: context.read<AppState>().locale);
      _phone.text = phone ?? '';
      if (mounted) toast(context, context.tr('phone_saved'));
    } catch (_) {
      if (mounted) toast(context, context.tr('err_generic'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _test() async {
    setState(() => _busy = true);
    try {
      final ok = await SmsAlerts.sendTest();
      if (mounted) toast(context, context.tr(ok ? 'sms_test_queued' : 'sms_needs_phone'));
    } catch (_) {
      if (mounted) toast(context, context.tr('err_generic'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.profile;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: _IconChip(Icons.notification_important_rounded, bg: DashC.badSoft, fg: DashC.bad),
            value: p['urgentAlerts'] != false,
            onChanged: (v) => Db.updateProfile({'urgentAlerts': v}),
            title: Text(context.tr('urgent_alerts'), style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: _IconChip(Icons.tips_and_updates_rounded, bg: C.cropBg, fg: C.olive),
            value: p['dailyRecs'] != false,
            onChanged: (v) => Db.updateProfile({'dailyRecs': v}),
            title: Text(context.tr('daily_recs'), style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
          const Divider(height: 24),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(
              labelText: context.tr('phone_number'),
              hintText: '+968 9XXX XXXX',
              prefixIcon: const Icon(Icons.phone_iphone_rounded),
            ),
          ),
          const SizedBox(height: 6),
          Text(context.tr('phone_help'), style: const TextStyle(color: C.muted, fontSize: 14.5)),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: const _IconChip(Icons.sms_rounded, bg: Color(0xFFE3EEF3), fg: C.irrFg),
            title: Text(context.tr('sms_alerts_toggle'), style: const TextStyle(fontWeight: FontWeight.w600)),
            value: _sms,
            onChanged: (v) => setState(() => _sms = v),
          ),
          Text(context.tr('sms_note'), style: const TextStyle(color: C.muted, fontSize: 14.5)),
          gap12,
          FilledButton(onPressed: _busy ? null : _save, child: Text(context.tr('save'))),
          gap8,
          OutlinedButton(onPressed: _busy ? null : _test, child: Text(context.tr('sms_test'))),
        ],
      ),
    );
  }
}


/// A soft rounded square with an icon, used to lead settings rows.
class _IconChip extends StatelessWidget {
  const _IconChip(this.icon, {required this.bg, required this.fg});
  final IconData icon;
  final Color bg, fg;
  @override
  Widget build(BuildContext context) => Container(
    width: 40,
    height: 40,
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
    child: Icon(icon, color: fg, size: 22),
  );
}
