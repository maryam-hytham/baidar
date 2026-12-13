import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../logic/analysis.dart';
import '../logic/ml.dart';
import '../models/models.dart';
import '../services/db.dart';
import '../services/place.dart';
import '../services/thingspeak.dart';
import '../services/weather.dart';
import '../state/app_state.dart';
import '../screens/alerts_screen.dart' show BellButton;
import '../theme.dart';

// ---------------------------------------------------------------------------
// Formatting helpers
// ---------------------------------------------------------------------------

String timeAgo(BuildContext context, DateTime? t) {
  if (t == null) return context.tr('never');
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return context.tr('just_now');
  if (d.inMinutes < 60) return context.tr('min_ago', {'x': d.inMinutes});
  if (d.inHours < 48) return context.tr('hours_ago', {'x': d.inHours});
  return context.tr('days_ago', {'x': d.inDays});
}

String fmtDate(BuildContext context, DateTime t) => DateFormat('d MMM, HH:mm', context.isAr ? 'ar' : 'en').format(t);

String trMsg(BuildContext context, Msg m) => context.tr(m.key, m.args);

void toast(BuildContext context, String text) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text)));

// ---------------------------------------------------------------------------
// Header pieces
// ---------------------------------------------------------------------------

/// Header logo: leaf mark + the brand name in Poppins (in both languages).
class Logo extends StatelessWidget {
  const Logo({super.key, this.height = 30});
  final double height;
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Baidar',
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset('assets/logo_mark.png', height: height, excludeFromSemantics: true),
          SizedBox(width: height * 0.25),
          Text(
            'BAIDAR',
            style: GoogleFonts.poppins(
              fontSize: height * 0.62,
              fontWeight: FontWeight.w600,
              letterSpacing: height * 0.12,
              color: C.olive,
              height: 1,
            ),
          ),
        ],
      ),
    ),
  );
}

/// Full logo with the tagline "From deep roots to smart futures" (splash, onboarding, sign-in).
class LogoFull extends StatelessWidget {
  const LogoFull({super.key, this.height = 160});
  final double height;
  @override
  Widget build(BuildContext context) => Image.asset('assets/logo_full.png', height: height, semanticLabel: 'Baidar');
}

class LangButton extends StatelessWidget {
  const LangButton({super.key});
  @override
  Widget build(BuildContext context) => OutlinedButton(
    onPressed: () => context.read<AppState>().toggleLocale(),
    style: OutlinedButton.styleFrom(
      minimumSize: const Size(48, 34),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      side: const BorderSide(color: C.text, width: 1.2),
      foregroundColor: C.text,
    ),
    child: Text(context.tr('lang_label'), style: const TextStyle(fontWeight: FontWeight.w700)),
  );
}

/// [EN]  ………  [menu?] BAIDAR
class TopBar extends StatelessWidget {
  const TopBar({super.key, this.onMenu, this.leading});
  final VoidCallback? onMenu;
  final Widget? leading;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.fromSTEB(20, 8, 16, 4),
    child: onMenu != null
        // Main tabs: logo · language · notifications · settings
        ? Row(
            children: [
              const Logo(height: 28),
              const Spacer(),
              const LangButton(),
              const SizedBox(width: 12),
              const BellButton(),
              const SizedBox(width: 12),
              IconButton(
                onPressed: onMenu,
                icon: const Icon(Icons.settings_outlined, color: C.olive),
                tooltip: context.tr('menu'),
                style: topIconStyle,
              ),
            ],
          )
        : Row(children: [if (leading != null) leading! else const LangButton(), const Spacer(), const Logo()]),
  );
}

/// Two-line display title: first line brown, second olive (e.g. "Soil / Health").
class DisplayTitle extends StatelessWidget {
  const DisplayTitle(this.first, [this.second, this.size = 40]) : super(key: null);
  final String first;
  final String? second;
  final double size;
  @override
  Widget build(BuildContext context) {
    final ar = context.isAr;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          first,
          style: displayStyle(ar, color: second == null ? C.olive : C.brown, size: size),
        ),
        if (second != null) Text(second!, style: displayStyle(ar, size: size)),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Cards, chips, bars
// ---------------------------------------------------------------------------

class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.color, this.dashed = false, this.padding, this.onTap});
  final Widget child;
  final Color? color;
  final bool dashed;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(dashed ? 10 : 18);
    final body = Material(
      elevation: (dashed || color != null) ? 0 : 2,
      shadowColor: const Color(0x33000000),
      surfaceTintColor: Colors.transparent,
      color: color ?? (dashed ? Colors.transparent : C.card),
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: dashed || color != null ? BorderSide.none : const BorderSide(color: C.line),
      ),
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Padding(padding: padding ?? const EdgeInsets.all(16), child: child),
      ),
    );
    return dashed ? CustomPaint(foregroundPainter: _DashedBorder(radius.topLeft.x), child: body) : body;
  }
}

/// Compact 36px icon buttons in the top bar, so the 12px gaps between them are the real gaps.
final topIconStyle = IconButton.styleFrom(
  minimumSize: const Size(36, 36),
  fixedSize: const Size(36, 36),
  padding: EdgeInsets.zero,
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
);
/// Dashed grey outline used by the small notes in the final design.
class _DashedBorder extends CustomPainter {
  _DashedBorder(this.radius);
  final double radius;
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)));
    final paint = Paint()
      ..color = const Color(0xFF9A9A9A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    for (final m in path.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, d + 4), paint);
        d += 7;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) => old.radius != radius;
}

/// Rounded selectable pill (field switcher, filters).
class Pill extends StatelessWidget {
  const Pill({
    super.key,
    required this.label,
    required this.onTap,
    this.selected = false,
    this.icon,
    this.dashed = false,
  });
  final String label;
  final VoidCallback onTap;
  final bool selected, dashed;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.white : C.olive;
    return Material(
      color: selected ? C.olive : (dashed ? Colors.transparent : Colors.white),
      shape: StadiumBorder(side: BorderSide(color: selected ? C.olive : (dashed ? C.oliveSoft : C.line))),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[Icon(icon, size: 17, color: fg), const SizedBox(width: 6)],
              Text(
                label,
                style: TextStyle(color: selected ? Colors.white : C.text, fontWeight: FontWeight.w700, fontSize: 14),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class StatusChip extends StatelessWidget {
  const StatusChip(this.label, this.tone, {super.key});
  final String label;
  final Tone tone;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    decoration: BoxDecoration(color: tone.bg, borderRadius: BorderRadius.circular(16)),
    child: Text(
      label,
      style: TextStyle(color: tone.fg, fontWeight: FontWeight.w700, fontSize: 14.5),
    ),
  );
}

class Bar extends StatelessWidget {
  const Bar(this.value, this.color, {super.key, this.height = 7});
  final double value;
  final Color color;
  final double height;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(height),
    child: LinearProgressIndicator(
      value: value.clamp(0, 1),
      minHeight: height,
      color: color,
      backgroundColor: const Color(0xFFEDE8D4),
    ),
  );
}

/// Segmented scale, e.g. Healthy · Stressed · Needs nutrients · Critical.
class ScaleBar extends StatelessWidget {
  const ScaleBar({super.key, required this.tones, required this.active, this.width = 22});
  final List<Tone> tones;
  final int active;
  final double width;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 0; i < tones.length; i++)
        Container(
          margin: const EdgeInsetsDirectional.only(start: 4),
          width: width,
          height: 9,
          decoration: BoxDecoration(
            color: i == active ? tones[i].fg : tones[i].bg,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
    ],
  );
}

class Ring extends StatelessWidget {
  const Ring(this.value, this.color, {super.key, this.size = 38});
  final double value;
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: CircularProgressIndicator(
      value: value,
      strokeWidth: 5,
      color: color,
      backgroundColor: const Color(0xFFE6E6E1),
      strokeCap: StrokeCap.round,
    ),
  );
}

class Dots extends StatelessWidget {
  const Dots({super.key, required this.filled, this.total = 5, this.color = C.cropFg});
  final int filled, total;
  final Color color;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 0; i < total; i++)
        Container(
          margin: const EdgeInsetsDirectional.only(start: 6),
          width: 9,
          height: 9,
          decoration: BoxDecoration(shape: BoxShape.circle, color: i < filled ? color : const Color(0xFFD6D6D0)),
        ),
    ],
  );
}

class SectionCard extends StatelessWidget {
  const SectionCard({super.key, required this.title, required this.child, this.trailing});
  final String title;
  final Widget child;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(title, style: headStyle(context.isAr, size: 22)),
            ),
            ?trailing,
          ],
        ),
        const SizedBox(height: 8),
        child,
      ],
    ),
  );
}

class InfoBanner extends StatelessWidget {
  const InfoBanner(this.text, {super.key, this.tone = Tone.good, this.icon});
  final String text;
  final Tone tone;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: tone.bg, borderRadius: BorderRadius.circular(12)),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (icon != null) ...[Icon(icon, size: 18, color: tone.fg), const SizedBox(width: 8)],
        Expanded(
          child: Text(
            text,
            style: TextStyle(fontWeight: FontWeight.w700, color: tone.fg),
          ),
        ),
      ],
    ),
  );
}

/// Two-column list of label / value readings.
class ReadingsGrid extends StatelessWidget {
  const ReadingsGrid(this.items, {super.key});
  final List<(String, String)> items;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final w = (c.maxWidth - 12) / 2;
      return Wrap(
        spacing: 12,
        runSpacing: 8,
        children: [
          for (final (label, value) in items)
            SizedBox(
              width: w,
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '$label  ',
                      style: const TextStyle(color: C.muted),
                    ),
                    TextSpan(
                      text: value,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );
}

// ---------------------------------------------------------------------------
// Photos (free Unsplash photos in assets/photos, credits in README)
// ---------------------------------------------------------------------------

/// A photo for each trained crop (similar crops share one).
String cropPhoto(String crop) => switch (crop) {
  'wheat' || 'barley' || 'millets' => 'assets/photos/wheat.jpg',
  'maize' || 'sugarcane' => 'assets/photos/maize.jpg',
  'rice' => 'assets/photos/rice.jpg',
  'cotton' => 'assets/photos/cotton.jpg',
  _ => 'assets/photos/greens.jpg',
};

/// The crop's photo in a circle: the crop "icon" on cards and lists.
class CropAvatar extends StatelessWidget {
  const CropAvatar(this.crop, {super.key, this.size = 48, this.ring = Colors.white});
  final String crop;
  final double size;
  final Color ring;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    padding: const EdgeInsets.all(2),
    decoration: BoxDecoration(color: ring, shape: BoxShape.circle),
    child: ClipOval(
      child: Image.asset(
        cropPhoto(crop),
        fit: BoxFit.cover,
        cacheWidth: (size * 3).round(),
        excludeFromSemantics: true,
        errorBuilder: (_, _, _) => Container(
          color: C.cropBg,
          child: const Icon(Icons.grass, color: C.cropFg),
        ),
      ),
    ),
  );
}

/// The field's town and region ("Sohar, Oman"); the coordinates until it is known or when offline.
class PlaceText extends StatefulWidget {
  const PlaceText(this.field, {super.key, this.style, this.maxLines = 1});
  final Field field;
  final TextStyle? style;
  final int maxLines;
  @override
  State<PlaceText> createState() => _PlaceTextState();
}

class _PlaceTextState extends State<PlaceText> {
  Future<String?>? _name;
  String? _key;

  @override
  Widget build(BuildContext context) {
    final f = widget.field;
    final key = '${f.lat},${f.lng},${context.isAr}';
    if (key != _key) {
      _key = key;
      _name = PlaceService.name(f.lat, f.lng, ar: context.isAr);
    }
    return FutureBuilder<String?>(
      future: _name,
      builder: (context, snap) =>
          Text(snap.data ?? f.place, maxLines: widget.maxLines, overflow: TextOverflow.ellipsis, style: widget.style),
    );
  }
}

/// Rounded photo strip with a soft fade at the bottom.
class PhotoBanner extends StatelessWidget {
  const PhotoBanner(this.asset, {super.key, this.height = 130, this.alignment = Alignment.center});
  final String asset;
  final double height;
  final Alignment alignment;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(20),
    child: Container(
      height: height,
      color: const Color(0xFFE6E2C8),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            asset,
            fit: BoxFit.cover,
            alignment: alignment,
            excludeFromSemantics: true,
            // Fade in once loaded, over a soft placeholder colour.
            frameBuilder: (context, child, frame, sync) => sync
                ? child
                : AnimatedOpacity(
                    opacity: frame == null ? 0 : 1,
                    duration: const Duration(milliseconds: 350),
                    child: child,
                  ),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x00000000), Color(0x33000000)],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.body, this.action, this.photo});
  final IconData icon;
  final String title;
  final String? body;
  final Widget? action;

  /// Optional photo above the text (instead of the icon).
  final String? photo;
  @override
  Widget build(BuildContext context) => AppCard(
    dashed: photo == null,
    padding: photo == null ? const EdgeInsets.all(20) : const EdgeInsets.fromLTRB(12, 12, 12, 20),
    child: Column(
      children: [
        if (photo != null) ...[
          PhotoBanner(photo!, height: 150),
          const SizedBox(height: 6),
        ] else
          Icon(icon, size: 36, color: C.oliveSoft),
        const SizedBox(height: 10),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
        ),
        if (body != null) ...[
          const SizedBox(height: 6),
          Text(
            body!,
            textAlign: TextAlign.center,
            style: const TextStyle(color: C.muted),
          ),
        ],
        if (action != null) ...[const SizedBox(height: 14), action!],
      ],
    ),
  );
}

class Loading extends StatelessWidget {
  const Loading({super.key});
  @override
  Widget build(BuildContext context) => const Center(
    child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()),
  );
}

/// Standard page body: header + padded scrolling column.
class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.children, this.onMenu, this.showBack = false, this.onRefresh});
  final List<Widget> children;
  final VoidCallback? onMenu;
  final bool showBack;

  /// Pull down to refresh, when given.
  final Future<void> Function()? onRefresh;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFE9F3DA), C.bg],
        stops: [0, 0.35],
      ),
    ),
    child: SafeArea(
    bottom: false,
    child: Column(
      children: [
        TopBar(
          onMenu: onMenu,
          leading: showBack
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const BackButtonIcon(),
                      visualDensity: VisualDensity.compact,
                    ),
                    const LangButton(),
                  ],
                )
              : null,
        ),
        Expanded(
          child: onRefresh == null
              ? ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 28), children: children)
              : RefreshIndicator(
                  onRefresh: onRefresh!,
                  color: C.olive,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                    children: children,
                  ),
                ),
        ),
      ],
    ),
    ),
  );
}

const gap8 = SizedBox(height: 8);
const gap12 = SizedBox(height: 12);
const gap16 = SizedBox(height: 16);

// ---------------------------------------------------------------------------
// Live field data (field doc + latest reading + weather)
// ---------------------------------------------------------------------------

typedef FieldDataBuilder = Widget Function(BuildContext context, Field field, Reading? reading, Weather? weather);

class FieldScope extends StatefulWidget {
  const FieldScope({super.key, required this.fieldId, required this.builder});
  final String fieldId;
  final FieldDataBuilder builder;
  @override
  State<FieldScope> createState() => _FieldScopeState();
}

class _FieldScopeState extends State<FieldScope> {
  StreamSubscription<Field?>? _fs;
  StreamSubscription<Reading?>? _rs;
  Field? _field;
  Reading? _reading;
  Weather? _weather;
  bool _gotField = false, _gotReading = false, _gotModels = Models.loaded;
  String? _wKey;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _subscribe();
    if (!_gotModels) {
      Models.load().then((_) {
        if (mounted) setState(() => _gotModels = true);
      });
    }
    // Every minute: re-render so "x min ago" and online/offline stay current, and pull ThingSpeak.
    _tick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (!mounted) return;
      setState(() {});
      _syncThingSpeak();
    });
  }

  String? _syncedDeviceId;
  Device? _tsDevice;

  /// If the field's device sends its readings through the cloud, saves any new ones.
  Future<void> _syncThingSpeak() async {
    final f = _field;
    if (f == null || f.deviceId == null) return;
    try {
      if (_syncedDeviceId != f.deviceId) {
        _tsDevice = await Db.getDevice(f.deviceId!);
        _syncedDeviceId = f.deviceId;
      }
      if (_tsDevice?.isThingSpeak ?? false) await ThingSpeak.sync(f, _tsDevice!);
    } catch (_) {
      // Offline or channel unavailable: keep showing the last saved reading.
    }
  }

  @override
  void didUpdateWidget(FieldScope old) {
    super.didUpdateWidget(old);
    if (old.fieldId != widget.fieldId) _subscribe();
  }

  void _subscribe() {
    _fs?.cancel();
    _rs?.cancel();
    _gotField = _gotReading = false;
    _field = null;
    _reading = null;
    _fs = Db.field(widget.fieldId).listen((f) {
      setState(() {
        _field = f;
        _gotField = true;
      });
      if (f != null) {
        _loadWeather(f);
        if (f.deviceId != _syncedDeviceId) _syncThingSpeak();
      }
    });
    _rs = Db.latestReading(widget.fieldId).listen(
      (r) => setState(() {
        _reading = r;
        _gotReading = true;
      }),
    );
  }

  void _loadWeather(Field f) {
    final key = '${f.lat},${f.lng}';
    if (key == _wKey) return;
    _wKey = key;
    WeatherService.get(f.lat, f.lng).then((w) {
      if (mounted) setState(() => _weather = w);
    });
  }

  @override
  void dispose() {
    _fs?.cancel();
    _rs?.cancel();
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_gotField || !_gotReading || !_gotModels) return const Loading();
    if (_field == null) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: EmptyState(icon: Icons.landscape_outlined, title: context.tr('no_fields_list')),
      );
    }
    return widget.builder(context, _field!, _reading, _weather);
  }
}

/// "Source: live device reading · date · x min ago" line on detail pages.
class SourceLine extends StatelessWidget {
  const SourceLine(this.reading, {super.key});
  final Reading reading;
  @override
  Widget build(BuildContext context) {
    final args = {'d': fmtDate(context, reading.ts), 't': timeAgo(context, reading.ts)};
    return Column(
      children: [
        AppCard(
          dashed: true,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  context.tr(reading.manual ? 'source_manual' : 'source_live', args),
                  style: const TextStyle(color: C.muted, fontSize: 14.5),
                ),
              ),
            ],
          ),
        ),
        if (!reading.fresh && !reading.manual) ...[
          gap8,
          InfoBanner(context.tr('source_old'), tone: Tone.warn, icon: Icons.schedule),
        ],
      ],
    );
  }
}

/// The drawing of a recommended crop (assets/crops/<crop>.png). [cropKey] is the model's key, e.g. 'rc_date_palm'.
class CropPicture extends StatelessWidget {
  const CropPicture(this.cropKey, {super.key, this.size = 64});
  final String cropKey;
  final double size;
  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/crops/${cropKey.replaceFirst('rc_', '')}.png',
    width: size,
    height: size,
    errorBuilder: (context, error, stack) => Icon(Icons.eco_outlined, size: size * 0.6, color: C.cropFg),
  );
}
