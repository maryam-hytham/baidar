import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../l10n/strings.dart';
import '../logic/analysis.dart';
import '../logic/ml.dart';
import '../services/admin_data.dart';
import '../services/db.dart';
import '../theme.dart';
import '../widgets/anim.dart';
import '../widgets/common.dart';
import '../widgets/farm_dashboard.dart' show DashCard, DashC;
import 'admin_tester_screen.dart';
import 'demo_screen.dart' show leaveAccount;
import 'fields_screen.dart' show confirm;

/// The admin's app: every farmer and station, not one farm.
/// Tabs: Overview · Farmers · Stations.
class AdminShell extends StatefulWidget {
  const AdminShell({super.key});
  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  final _src = AdminSource.current;
  AdminSnapshot? _snap;
  Object? _error;
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      await Models.load();
      final s = await _src.load();
      if (mounted) setState(() => (_snap = s, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void goTab(int i) => setState(() => _tab = i);

  /// Runs an admin action, then reloads and says what happened.
  Future<void> act(Future<void> Function() action, String done) async {
    try {
      await action();
      if (mounted) toast(context, context.tr(done));
    } catch (_) {
      if (mounted) toast(context, context.tr('mg_failed'));
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final s = _snap;
    final Widget body;
    if (s == null) {
      body = _error == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                EmptyState(
                  icon: Icons.lock_outline,
                  title: context.tr('mg_no_access'),
                  body: context.tr('mg_no_access_sub'),
                  action: OutlinedButton.icon(
                    onPressed: _load,
                    icon: const Icon(Icons.refresh),
                    label: Text(context.tr('try_again')),
                  ),
                ),
              ],
            );
    } else {
      body = IndexedStack(
        index: _tab,
        children: [
          _Overview(snap: s, shell: this),
          _FarmersTab(snap: s, shell: this),
          _StationsTab(snap: s, shell: this),
        ],
      );
    }
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            if (_src.isDemo) const DemoStrip(),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 8, 12, 4),
              child: Row(
                children: [
                  const Logo(height: 28),
                  const SizedBox(width: 10),
                  StatusChip(context.tr('mg_admin'), Tone.ok),
                  const Spacer(),
                  const LangButton(),
                  const SizedBox(width: 4),
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.more_vert, color: C.olive),
                    onSelected: (v) {
                      if (v == 'lab') {
                        Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminTesterScreen()));
                      } else if (v == 'out') {
                        leaveAccount(context);
                      }
                    },
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        value: 'lab',
                        child: ListTile(leading: const Icon(Icons.science_outlined), title: Text(context.tr('mg_lab'))),
                      ),
                      PopupMenuItem(
                        value: 'out',
                        child: ListTile(
                          leading: const Icon(Icons.logout),
                          title: Text(context.tr(_src.isDemo ? 'demo_exit' : 'log_out')),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(child: body),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 10),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Material(
            color: Colors.white,
            elevation: 6,
            shadowColor: const Color(0x40475835),
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: MediaQuery.removePadding(
              context: context,
              removeBottom: true,
              child: NavigationBar(
                selectedIndex: _tab,
                onDestinationSelected: (i) => setState(() => _tab = i),
                destinations: [
                  NavigationDestination(
                    icon: const Icon(Icons.space_dashboard_outlined),
                    selectedIcon: const Icon(Icons.space_dashboard),
                    label: context.tr('mg_overview'),
                  ),
                  NavigationDestination(
                    icon: Badge(
                      isLabelVisible: false,
                      backgroundColor: DashC.bad,
                      label: Text('${s?.users.where((u) => u.severity >= 2).length ?? 0}'),
                      child: const Icon(Icons.groups_outlined),
                    ),
                    selectedIcon: const Icon(Icons.groups),
                    label: context.tr('mg_farmers'),
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.router_outlined),
                    selectedIcon: const Icon(Icons.router),
                    label: context.tr('mg_stations'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The thin "you are in a demo" strip with a way out.
class DemoStrip extends StatelessWidget {
  const DemoStrip({super.key});
  @override
  Widget build(BuildContext context) => Material(
    color: C.olive,
    child: Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 6, 4),
      child: Row(
        children: [
          const Icon(Icons.play_circle_outline, color: Colors.white, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              context.tr(Db.demo?.role == 'admin' ? 'demo_strip_admin' : 'demo_strip_farmer'),
              style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
          TextButton(
            onPressed: () => leaveAccount(context),
            style: TextButton.styleFrom(foregroundColor: Colors.white, minimumSize: const Size(0, 32)),
            child: Text(context.tr('demo_exit')),
          ),
        ],
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Problems of a farm, in plain words
// ---------------------------------------------------------------------------

Widget _initials(String name, {double r = 22, Color? bg}) => CircleAvatar(
  radius: r,
  backgroundColor: bg ?? C.cropBg,
  child: Text(
    name.trim().isEmpty ? '?' : name.trim().characters.first,
    style: TextStyle(fontWeight: FontWeight.w800, color: C.olive, fontSize: r * 0.8),
  ),
);

// ---------------------------------------------------------------------------
// Overview
// ---------------------------------------------------------------------------

class _Overview extends StatelessWidget {
  const _Overview({required this.snap, required this.shell});
  final AdminSnapshot snap;
  final _AdminShellState shell;

  @override
  Widget build(BuildContext context) {
    final farmers = snap.farmers;
    final active = farmers.where((u) => !u.disabled).length;
    final farms = snap.farms.toList();
    final area = farms.fold(0.0, (s, f) => s + f.field.area);
    final online = snap.stations.where((s) => s.online).length;
    final suspended = farmers.where((u) => u.disabled).length;
    final noField = farmers.where((u) => u.farms.isEmpty && !u.disabled).length;
    final unpaired = snap.stations.where((s) => !s.paired).length;
    final offline = snap.stations.where((s) => s.paired && !s.online).toList();
    final newThisMonth = farmers
        .where((u) => u.joined != null && DateTime.now().difference(u.joined!).inDays <= 30)
        .length;
    final crops = <String, double>{};
    for (final f in farms) {
      crops[f.field.crop] = (crops[f.field.crop] ?? 0) + f.field.area;
    }
    final cropList = crops.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    var step = 0;
    Widget enter(Widget w) => FadeSlideIn(
      delay: Duration(milliseconds: 70 * step++),
      child: w,
    );

    return RefreshIndicator(
      onRefresh: shell._load,
      color: C.olive,
      child: ListView(
        padding: _pagePad(context),
        children: [
          enter(DisplayTitle(context.tr('mg_overview_t1'), context.tr('mg_overview_t2'), 34)),
          const SizedBox(height: 4),
          Text(
            context.tr('mg_updated', {'t': timeAgo(context, snap.at)}),
            style: const TextStyle(color: C.muted, fontSize: 13),
          ),
          const SizedBox(height: 14),
          enter(
            LayoutBuilder(
              builder: (context, box) {
                final cols = box.maxWidth >= 700 ? 4 : 2;
                final w = (box.maxWidth - 12 * (cols - 1)) / cols;
                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final k in [
                      _Kpi(
                        Icons.groups_rounded,
                        '$active',
                        context.tr('mg_k_farmers'),
                        context.tr('mg_k_new', {'n': newThisMonth}),
                        C.olive,
                      ),
                      _Kpi(
                        Icons.landscape_rounded,
                        '${farms.length}',
                        context.tr('mg_k_fields'),
                        context.tr('dunum_x', {'x': f0(area)}),
                        C.brown,
                      ),
                      _Kpi(
                        Icons.router_rounded,
                        '$online/${snap.stations.length}',
                        context.tr('mg_k_online'),
                        context.tr('mg_k_offline', {'n': offline.length}),
                        C.irrFg,
                      ),
                      _Kpi(
                        Icons.block_rounded,
                        '$suspended',
                        context.tr('mg_k_suspended'),
                        context.tr('mg_k_nofield', {'n': noField}),
                        suspended > 0 ? DashC.warn : C.muted,
                      ),
                    ])
                      SizedBox(width: w, child: k),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 16),
          enter(
            DashCard(
              title: context.tr('mg_jobs'),
              icon: Icons.checklist_rounded,
              child: Column(
                children: [
                  for (final (icon, text, n, tab) in [
                    (Icons.cloud_off_outlined, context.tr('mg_job_offline', {'n': offline.length}), offline.length, 2),
                    (Icons.person_outline, context.tr('mg_job_nofield', {'n': noField}), noField, 1),
                    (Icons.inventory_2_outlined, context.tr('mg_job_unpaired', {'n': unpaired}), unpaired, 2),
                    (Icons.block_rounded, context.tr('mg_job_suspended', {'n': suspended}), suspended, 1),
                  ])
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(icon, color: n > 0 ? DashC.warn : DashC.green),
                      title: Text(text, style: TextStyle(fontWeight: n > 0 ? FontWeight.w700 : FontWeight.w400)),
                      trailing: n > 0
                          ? const Icon(Icons.chevron_right)
                          : const Icon(Icons.check_rounded, color: DashC.green),
                      onTap: n > 0 ? () => shell.goTab(tab) : null,
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          InfoBanner(context.tr('mg_privacy'), tone: Tone.neutral, icon: Icons.lock_outline),
          if (offline.isNotEmpty) ...[
            const SizedBox(height: 14),
            enter(
              DashCard(
                title: context.tr('mg_offline_title'),
                icon: Icons.cloud_off_outlined,
                sev: 1,
                problem: context.tr('mg_offline_band', {'n': offline.length}),
                child: Column(
                  children: [
                    for (final s in offline)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.router_outlined, color: DashC.warn),
                        title: Text(s.id, style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(
                          '${_ownerName(snap, s.ownerId)} · ${context.tr('mg_last_seen', {'t': timeAgo(context, s.lastSeen)})}',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _openStation(context, shell, s),
                      ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          enter(
            DashCard(
              title: context.tr('mg_crops'),
              icon: Icons.grass,
              child: Column(
                children: [
                  for (final e in cropList.take(6))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        children: [
                          CropAvatar(e.key, size: 34),
                          const SizedBox(width: 10),
                          SizedBox(
                            width: 92,
                            child: Text(
                              context.tr('crop_${e.key}'),
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                          Expanded(
                            child: TweenAnimationBuilder<double>(
                              tween: Tween(begin: 0, end: area == 0 ? 0 : e.value / area),
                              duration: const Duration(milliseconds: 900),
                              curve: Curves.easeOutCubic,
                              builder: (context, v, _) => ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: LinearProgressIndicator(
                                  value: v,
                                  minHeight: 10,
                                  color: C.olive,
                                  backgroundColor: DashC.greenSoft,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            context.tr('dunum_x', {'x': f0(e.value)}),
                            style: const TextStyle(color: C.muted, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          enter(
            DashCard(
              title: context.tr('mg_newest'),
              icon: Icons.person_add_alt,
              child: Column(
                children: [
                  for (final u
                      in farmers.where((u) => u.joined != null).toList()
                        ..sort((a, b) => b.joined!.compareTo(a.joined!)))
                    if (farmers.indexOf(u) < 99)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: _initials(u.name),
                        title: Text(u.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(context.tr('mg_joined', {'t': timeAgo(context, u.joined)})),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _openFarmer(context, shell, u.id),
                      ),
                ].take(4).toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _ownerName(AdminSnapshot s, String? uid) =>
    uid == null ? '—' : (s.users.where((u) => u.id == uid).firstOrNull?.name ?? uid);

class _Kpi extends StatelessWidget {
  const _Kpi(this.icon, this.value, this.label, this.sub, this.color);
  final IconData icon;
  final String value, label, sub;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      boxShadow: const [BoxShadow(color: Color(0x12000000), blurRadius: 16, offset: Offset(0, 6))],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
          child: Icon(icon, color: color, size: 22),
        ),
        const SizedBox(height: 10),
        Text(
          value,
          style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: color),
        ),
        Text(
          label,
          style: const TextStyle(fontWeight: FontWeight.w700, color: C.text),
        ),
        Text(sub, style: const TextStyle(color: C.muted, fontSize: 12.5)),
      ],
    ),
  );
}

class _FarmersTab extends StatefulWidget {
  const _FarmersTab({required this.snap, required this.shell});
  final AdminSnapshot snap;
  final _AdminShellState shell;
  @override
  State<_FarmersTab> createState() => _FarmersTabState();
}

class _FarmersTabState extends State<_FarmersTab> {
  String _q = '';
  String _filter = 'all';

  @override
  Widget build(BuildContext context) {
    final all = widget.snap.users;
    bool keep(AdminUser u) => switch (_filter) {
      'suspended' => u.disabled,
      'admins' => u.admin,
      'nofield' => u.farms.isEmpty && !u.admin,
      _ => true,
    };
    final q = _q.trim().toLowerCase();
    final list =
        all
            .where(keep)
            .where((u) => q.isEmpty || u.name.toLowerCase().contains(q) || u.email.toLowerCase().contains(q))
            .toList()
          ..sort((a, b) {
            final c = (a.disabled ? 1 : 0).compareTo(b.disabled ? 1 : 0);
            return c != 0 ? c : a.name.compareTo(b.name);
          });
    final filters = [
      ('all', context.tr('mg_f_all'), all.length),
      ('suspended', context.tr('mg_f_suspended'), all.where((u) => u.disabled).length),
      ('admins', context.tr('mg_f_admins'), all.where((u) => u.admin).length),
      ('nofield', context.tr('mg_f_nofield'), all.where((u) => u.farms.isEmpty && !u.admin).length),
    ];
    return RefreshIndicator(
      onRefresh: widget.shell._load,
      color: C.olive,
      child: ListView(
        padding: _pagePad(context),
        children: [
          Row(
            children: [
              Expanded(child: DisplayTitle(context.tr('mg_farmers'), null, 34)),
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                onPressed: () => newAdmin(context, widget.shell),
                icon: const Icon(Icons.admin_panel_settings_outlined),
                label: Text(context.tr('mg_new_admin')),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: context.tr('mg_search')),
            onChanged: (v) => setState(() => _q = v),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final (k, label, n) in filters)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: ChoiceChip(
                      label: Text('$label · $n'),
                      selected: _filter == k,
                      onSelected: (_) => setState(() => _filter = k),
                      selectedColor: DashC.greenSoft,
                      showCheckmark: false,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (list.isEmpty) EmptyState(icon: Icons.person_search_outlined, title: context.tr('mg_none')),
          for (final (i, u) in list.indexed)
            FadeSlideIn(
              delay: Duration(milliseconds: 40 * i.clamp(0, 10)),
              child: _UserCard(user: u, onTap: () => _openFarmer(context, widget.shell, u.id)),
            ),
        ],
      ),
    );
  }
}

class _UserCard extends StatelessWidget {
  const _UserCard({required this.user, required this.onTap});
  final AdminUser user;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final u = user;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Pressable(
        onTap: onTap,
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          elevation: 1.5,
          shadowColor: const Color(0x22475835),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Stack(children: [_initials(u.name, bg: u.disabled ? const Color(0xFFE6E2D6) : null)]),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          u.name.isEmpty ? u.email : u.name,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: u.disabled ? C.muted : C.text,
                            decoration: u.disabled ? TextDecoration.lineThrough : null,
                          ),
                        ),
                        Text(u.email, style: const TextStyle(color: C.muted, fontSize: 12.5)),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            if (u.admin) StatusChip(context.tr('mg_admin'), Tone.ok),
                            if (u.disabled) StatusChip(context.tr('mg_suspended'), Tone.bad),
                            if (!u.admin)
                              StatusChip(
                                context.tr('mg_n_fields', {'n': u.farms.length, 'a': f0(u.area)}),
                                Tone.neutral,
                              ),
                            if (u.stations > 0)
                              StatusChip(context.tr('mg_n_stations', {'n': u.stations}), Tone.neutral),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, color: C.muted),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

void _openFarmer(BuildContext context, _AdminShellState shell, String uid) => Navigator.push(
  context,
  MaterialPageRoute(
    builder: (_) => _FarmerPage(shell: shell, uid: uid),
  ),
);

/// One farmer: contact, status, every field with its numbers and problems, and what the admin can do.
class _FarmerPage extends StatefulWidget {
  const _FarmerPage({required this.shell, required this.uid});
  final _AdminShellState shell;
  final String uid;
  @override
  State<_FarmerPage> createState() => _FarmerPageState();
}

class _FarmerPageState extends State<_FarmerPage> {
  Future<void> _do(Future<void> Function() a, String done) async {
    await widget.shell.act(a, done);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final snap = widget.shell._snap!;
    final u = snap.users.where((x) => x.id == widget.uid).firstOrNull;
    final src = widget.shell._src;
    if (u == null) return const Scaffold(body: PageBody(showBack: true, children: []));
    return Scaffold(
      body: PageBody(
        showBack: true,
        children: [
          FadeSlideIn(
            child: Row(
              children: [
                _initials(u.name, r: 32),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(u.name.isEmpty ? '—' : u.name, style: headStyle(context.isAr, size: 26)),
                      Text(u.email, style: const TextStyle(color: C.muted)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              StatusChip(context.tr(u.disabled ? 'mg_suspended' : 'mg_active'), u.disabled ? Tone.bad : Tone.good),
              if (u.admin) StatusChip(context.tr('mg_admin'), Tone.ok),
              if (u.joined != null)
                StatusChip(
                  context.tr('mg_since', {'d': DateFormat.yMMMd(context.isAr ? 'ar' : 'en').format(u.joined!)}),
                  Tone.neutral,
                ),
            ],
          ),
          const SizedBox(height: 16),
          DashCard(
            title: context.tr('mg_actions'),
            icon: Icons.manage_accounts_outlined,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OutlinedButton.icon(
                  onPressed: () async {
                    if (!u.disabled &&
                        !await confirm(context, context.tr('mg_suspend_q', {'n': u.name}), context.tr('mg_suspend'))) {
                      return;
                    }
                    await _do(
                      () => src.setDisabled(u, !u.disabled),
                      u.disabled ? 'mg_done_restored' : 'mg_done_suspended',
                    );
                  },
                  style: u.disabled
                      ? null
                      : OutlinedButton.styleFrom(
                          foregroundColor: DashC.bad,
                          side: const BorderSide(color: DashC.bad, width: 1.4),
                        ),
                  icon: Icon(u.disabled ? Icons.lock_open_rounded : Icons.block_rounded),
                  label: Text(context.tr(u.disabled ? 'mg_restore' : 'mg_suspend')),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: u.email == Db.email
                      ? null
                      : () async {
                          if (!await confirm(
                            context,
                            context.tr(u.admin ? 'mg_unadmin_q' : 'mg_admin_q', {'n': u.name}),
                            context.tr(u.admin ? 'mg_unadmin' : 'mg_make_admin'),
                          )) {
                            return;
                          }
                          await _do(() => src.setAdmin(u, !u.admin), 'mg_done_role');
                        },
                  icon: Icon(u.admin ? Icons.person_remove_outlined : Icons.admin_panel_settings_outlined),
                  label: Text(context.tr(u.admin ? 'mg_unadmin' : 'mg_make_admin')),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: u.email.isEmpty
                      ? null
                      : () async {
                          if (!await confirm(
                            context,
                            context.tr('mg_reset_q', {'e': u.email}),
                            context.tr('mg_reset'),
                          )) {
                            return;
                          }
                          await _do(() => src.resetPassword(u), src.isDemo ? 'mg_done_demo' : 'mg_done_reset');
                        },
                  icon: const Icon(Icons.key_outlined),
                  label: Text(context.tr('mg_reset')),
                ),
                if (src.isDemo) ...[
                  const SizedBox(height: 8),
                  Text(context.tr('mg_demo_note'), style: const TextStyle(color: C.muted, fontSize: 12.5)),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(context.tr('mg_their_fields', {'n': u.farms.length}), style: headStyle(context.isAr, size: 22)),
          const SizedBox(height: 4),
          Text(context.tr('mg_privacy_farmer'), style: const TextStyle(color: C.muted, fontSize: 13)),
          const SizedBox(height: 8),
          if (u.farms.isEmpty)
            EmptyState(
              icon: Icons.landscape_outlined,
              title: context.tr('mg_no_fields'),
              body: context.tr('mg_no_fields_sub'),
            ),
          for (final f in u.farms) ...[
            _FarmCard(
              farm: f,
              station: snap.stations.where((s) => s.id == f.field.deviceId).firstOrNull,
              onUnpair: f.field.deviceId == null
                  ? null
                  : () async {
                      final s =
                          snap.stations.where((s) => s.id == f.field.deviceId).firstOrNull ??
                          StationRow(id: f.field.deviceId!, ownerId: u.id, fieldId: f.field.id);
                      if (!await confirm(context, context.tr('mg_unpair_q', {'d': s.id}), context.tr('mg_unpair')))
                        return;
                      await _do(() => src.unpair(s), 'mg_done_unpaired');
                    },
            ),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

/// A farmer's field as the admin sees it: what it is and whether its station works.
/// The farm's readings and advice stay private to the farmer.
class _FarmCard extends StatelessWidget {
  const _FarmCard({required this.farm, this.station, this.onUnpair});
  final AdminFarm farm;
  final StationRow? station;
  final VoidCallback? onUnpair;
  @override
  Widget build(BuildContext context) {
    final f = farm.field;
    final st = station;
    final quiet = f.deviceId != null && st?.online != true;
    return DashCard(
      title: f.name,
      icon: Icons.landscape_outlined,
      sev: quiet ? 1 : 0,
      problem: quiet ? context.tr('demo_station_quiet', {'t': timeAgo(context, st?.lastSeen)}) : null,
      trailing: CropAvatar(f.crop, size: 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${context.tr('crop_${f.crop}')} · ${context.tr('dunum_x', {'x': f0(f.area)})}',
            style: const TextStyle(color: C.muted),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(Icons.router_outlined, size: 18, color: st?.online == true ? DashC.green : C.muted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  f.deviceId == null
                      ? context.tr('mg_no_station')
                      : '${f.deviceId} · ${context.tr(st?.online == true ? 'mg_online' : 'mg_offline')}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              if (onUnpair != null)
                TextButton(
                  onPressed: onUnpair,
                  style: TextButton.styleFrom(foregroundColor: DashC.bad, minimumSize: const Size(0, 32)),
                  child: Text(context.tr('mg_unpair')),
                ),
            ],
          ),
          if (st?.lastSeen != null)
            Text(
              context.tr('mg_last_seen', {'t': timeAgo(context, st!.lastSeen)}),
              style: const TextStyle(color: C.muted, fontSize: 12.5),
            ),
        ],
      ),
    );
  }
}

class _StationsTab extends StatelessWidget {
  const _StationsTab({required this.snap, required this.shell});
  final AdminSnapshot snap;
  final _AdminShellState shell;

  Future<void> _add(BuildContext context) async {
    final id = TextEditingController(text: 'BDR-');
    final ch = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(context.tr('mg_add_station')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: id,
              decoration: InputDecoration(labelText: context.tr('demo_device')),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: ch,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: context.tr('mg_channel_id')),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(context.tr('cancel'))),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.pop(d, true),
            child: Text(context.tr('mg_add')),
          ),
        ],
      ),
    );
    final v = id.text.trim().toUpperCase();
    if (ok != true) return;
    if (!RegExp(r'^BDR-\d{4}$').hasMatch(v)) {
      if (context.mounted) toast(context, context.tr('mg_bad_id'));
      return;
    }
    await shell.act(() => shell._src.addStation(v, ch.text.trim().isEmpty ? null : ch.text.trim()), 'mg_done_added');
  }

  @override
  Widget build(BuildContext context) {
    final online = snap.stations.where((s) => s.online).length;
    final offline = snap.stations.where((s) => s.paired && !s.online).length;
    final free = snap.stations.where((s) => !s.paired).length;
    final list = snap.stations.toList()
      ..sort((a, b) {
        int rank(StationRow s) => s.paired && !s.online ? 0 : (s.online ? 1 : 2);
        final c = rank(a).compareTo(rank(b));
        return c != 0 ? c : a.id.compareTo(b.id);
      });
    return RefreshIndicator(
      onRefresh: shell._load,
      color: C.olive,
      child: ListView(
        padding: _pagePad(context),
        children: [
          Row(
            children: [
              Expanded(child: DisplayTitle(context.tr('mg_stations'), null, 34)),
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                onPressed: () => _add(context),
                icon: const Icon(Icons.add),
                label: Text(context.tr('mg_add')),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _Count(online, context.tr('mg_online'), DashC.green)),
              const SizedBox(width: 8),
              Expanded(child: _Count(offline, context.tr('mg_offline'), offline > 0 ? DashC.warn : C.muted)),
              const SizedBox(width: 8),
              Expanded(child: _Count(free, context.tr('mg_unpaired'), C.muted)),
            ],
          ),
          const SizedBox(height: 14),
          for (final (i, s) in list.indexed)
            FadeSlideIn(
              delay: Duration(milliseconds: 40 * i.clamp(0, 10)),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: AppCard(
                  onTap: () => _openStation(context, shell, s),
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: s.online ? DashC.greenSoft : (s.paired ? DashC.warnSoft : const Color(0xFFF1EEE3)),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(
                          Icons.router_outlined,
                          color: s.online ? DashC.green : (s.paired ? DashC.warn : C.muted),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(s.id, style: const TextStyle(fontWeight: FontWeight.w800)),
                            Text(
                              s.paired ? _ownerName(snap, s.ownerId) : context.tr('mg_unpaired'),
                              style: const TextStyle(color: C.muted, fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          StatusChip(
                            context.tr(s.online ? 'mg_online' : (s.paired ? 'mg_offline' : 'mg_unpaired')),
                            s.online ? Tone.good : (s.paired ? Tone.warn : Tone.neutral),
                          ),
                          if (s.lastSeen != null)
                            Text(timeAgo(context, s.lastSeen), style: const TextStyle(color: C.muted, fontSize: 12)),
                        ],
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

class _Count extends StatelessWidget {
  const _Count(this.n, this.label, this.color);
  final int n;
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 12),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
    child: Column(
      children: [
        Text(
          '$n',
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: color),
        ),
        Text(label, style: const TextStyle(color: C.muted, fontSize: 12.5)),
      ],
    ),
  );
}

void _openStation(BuildContext context, _AdminShellState shell, StationRow s) => Navigator.push(
  context,
  MaterialPageRoute(
    builder: (_) => _StationPage(shell: shell, station: s),
  ),
);

/// One station: who has it, its channel, and its newest readings straight from ThingSpeak.
class _StationPage extends StatefulWidget {
  const _StationPage({required this.shell, required this.station});
  final _AdminShellState shell;
  final StationRow station;
  @override
  State<_StationPage> createState() => _StationPageState();
}

class _StationPageState extends State<_StationPage> {
  @override
  Widget build(BuildContext context) {
    final snap = widget.shell._snap!;
    final s = snap.stations.where((x) => x.id == widget.station.id).firstOrNull ?? widget.station;
    final owner = snap.users.where((u) => u.id == s.ownerId).firstOrNull;
    final farm = owner?.farms.where((f) => f.field.id == s.fieldId).firstOrNull;
    Widget kv(String k, String v, {Color? color}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(k, style: const TextStyle(color: C.muted)),
          ),
          Flexible(
            child: Text(
              v,
              textAlign: TextAlign.end,
              style: TextStyle(fontWeight: FontWeight.w700, color: color ?? C.text),
            ),
          ),
        ],
      ),
    );
    return Scaffold(
      body: PageBody(
        showBack: true,
        children: [
          DisplayTitle(s.id, null, 34),
          const SizedBox(height: 12),
          DashCard(
            title: context.tr('demo_station'),
            icon: Icons.router_outlined,
            sev: s.paired && !s.online ? 1 : 0,
            problem: context.tr('demo_station_quiet', {'t': timeAgo(context, s.lastSeen)}),
            child: Column(
              children: [
                kv(
                  context.tr('demo_status'),
                  context.tr(s.online ? 'device_online' : (s.paired ? 'device_offline' : 'mg_unpaired')),
                  color: s.online ? DashC.green : (s.paired ? DashC.warn : C.muted),
                ),
                kv(context.tr('demo_channel'), s.channel == null ? '—' : 'ThingSpeak ${s.channel}'),
                kv(context.tr('mg_owner'), owner?.name ?? '—'),
                kv(context.tr('mg_field'), farm?.field.name ?? '—'),
                kv(
                  context.tr('demo_last'),
                  s.lastSeen == null ? '—' : '${fmtDate(context, s.lastSeen!)} · ${timeAgo(context, s.lastSeen)}',
                ),
                if (s.paired) ...[
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: DashC.bad,
                      side: const BorderSide(color: DashC.bad, width: 1.4),
                    ),
                    onPressed: () async {
                      if (!await confirm(context, context.tr('mg_unpair_q', {'d': s.id}), context.tr('mg_unpair')))
                        return;
                      await widget.shell.act(() => widget.shell._src.unpair(s), 'mg_done_unpaired');
                      if (mounted) setState(() {});
                    },
                    icon: const Icon(Icons.link_off),
                    label: Text(context.tr('mg_unpair')),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
      ),
    );
  }
}

/// Opens the "new admin account" form; on success the list reloads.
Future<void> newAdmin(BuildContext context, _AdminShellState shell) async {
  final made = await showDialog<bool>(
    context: context,
    builder: (_) => _NewAdminDialog(src: shell._src),
  );
  if (made == true) {
    if (context.mounted) toast(context, context.tr('mg_admin_made'));
    await shell._load();
  }
}

class _NewAdminDialog extends StatefulWidget {
  const _NewAdminDialog({required this.src});
  final AdminSource src;
  @override
  State<_NewAdminDialog> createState() => _NewAdminDialogState();
}

class _NewAdminDialogState extends State<_NewAdminDialog> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController(), _email = TextEditingController(), _pw = TextEditingController();
  bool _busy = false, _hide = true;
  String? _err;

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      await widget.src.createAdmin(_name.text, _email.text, _pw.text);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      final code = e is FirebaseAuthException ? e.code : (e is StateError ? 'email-already-in-use' : '');
      setState(() {
        _busy = false;
        _err = context.tr(switch (code) {
          'email-already-in-use' => 'mg_err_exists',
          'invalid-email' => 'mg_err_email',
          'weak-password' => 'mg_err_weak',
          _ => 'mg_failed',
        });
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    icon: const CircleAvatar(
      radius: 26,
      backgroundColor: C.cropBg,
      child: Icon(Icons.admin_panel_settings_rounded, color: C.olive, size: 28),
    ),
    title: Text(context.tr('mg_new_admin_t')),
    content: Form(
      key: _form,
      child: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(context.tr('mg_new_admin_sub'), style: const TextStyle(color: C.muted, fontSize: 13)),
            const SizedBox(height: 14),
            TextFormField(
              controller: _name,
              decoration: InputDecoration(
                labelText: context.tr('full_name'),
                prefixIcon: const Icon(Icons.person_outline),
              ),
              validator: (v) => (v ?? '').trim().isEmpty ? context.tr('err_required') : null,
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(labelText: context.tr('email'), prefixIcon: const Icon(Icons.mail_outline)),
              validator: (v) =>
                  RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch((v ?? '').trim()) ? null : context.tr('mg_err_email'),
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _pw,
              obscureText: _hide,
              decoration: InputDecoration(
                labelText: context.tr('password'),
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  icon: Icon(_hide ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                  onPressed: () => setState(() => _hide = !_hide),
                ),
              ),
              validator: (v) => (v ?? '').length < 6 ? context.tr('mg_err_weak') : null,
            ),
            if (_err != null) ...[
              const SizedBox(height: 10),
              Text(
                _err!,
                style: const TextStyle(color: DashC.bad, fontWeight: FontWeight.w600),
              ),
            ],
          ],
        ),
      ),
    ),
    actions: [
      TextButton(onPressed: _busy ? null : () => Navigator.pop(context, false), child: Text(context.tr('cancel'))),
      FilledButton.icon(
        style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
        onPressed: _busy ? null : _save,
        icon: _busy
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
              )
            : const Icon(Icons.check_rounded),
        label: Text(context.tr('mg_create')),
      ),
    ],
  );
}

/// Page padding that keeps admin pages at a readable width on wide screens.
EdgeInsets _pagePad(BuildContext context) {
  final w = MediaQuery.sizeOf(context).width;
  final side = w > 1280 ? (w - 1240) / 2 : 20.0;
  return EdgeInsets.fromLTRB(side, 8, side, 28);
}
