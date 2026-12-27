import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show Supabase, UserAttributes;

import '../core/theme/app_motion.dart';
import '../core/theme/app_palette.dart';
import '../services/auth_service.dart';

/// Keep a separate record for each account, including local guest mode.
abstract final class TourHistory {
  // Leave completions intact while guided tours are paused across the app.
  static bool enabled = false;

  static Future<String?> owner() async {
    final auth = AuthService.instance;
    final id = auth.currentUser?.id;
    if (id != null) return id;
    return await auth.isGuest() ? 'guest' : null;
  }

  static String key(String owner, String page) => 'walkthrough.$owner.$page';

  // Use the profile already fetched at sign-in on a new device.
  static const _field = 'walkthrough_pages';
  static Set<String> _accountPages(String owner) {
    final user = AuthService.instance.currentUser;
    if (user == null || user.id != owner) return {};
    final saved = user.userMetadata?[_field];
    return saved is List ? saved.whereType<String>().toSet() : {};
  }

  static Future<void> _pending = Future.value();
  static void remember(SharedPreferences prefs, String owner, String page) {
    unawaited(prefs.setBool(key(owner, page), true));
    if (owner == 'guest') return;
    _pending = _pending.then((_) async {
      if (AuthService.instance.currentUser?.id != owner) return;
      final pages = _accountPages(owner);
      final prefix = key(owner, '');
      final local = prefs.getKeys().where(
        (k) => k.startsWith(prefix) && prefs.getBool(k) == true,
      );
      final merged = {
        ...pages,
        ...local.map((k) => k.substring(prefix.length)),
      };
      if (merged.length == pages.length) return;
      try {
        await Supabase.instance.client.auth.updateUser(
          UserAttributes(data: {_field: merged.toList()}),
        );
      } catch (_) {
        // Keep offline progress. A later visit can include these pages.
      }
    });
  }

  static Future<void> replay(BuildContext context) async {
    final id = await owner();
    if (id == null || !context.mounted) return;
    final reset = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('Replay walkthroughs?'),
            content: const Text(
              'Each page and tab will show its tips again the next time you visit it on this device.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Replay'),
              ),
            ],
          ),
    );
    if (reset != true) return;
    await resetFor(id);
    if (context.mounted) Navigator.maybePop(context);
  }

  static Future<void> resetFor(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final prefix = key(id, '');
    for (final k in {
      ...prefs.getKeys().where((k) => k.startsWith(prefix)),
      ..._accountPages(id).map((page) => key(id, page)),
    }) {
      await prefs.setBool(k, false);
    }
  }
}

/// IndexedStack keeps hidden tabs mounted. Only the visible one can start.
class TourGate extends InheritedWidget {
  const TourGate({super.key, required this.enabled, required super.child});
  final bool enabled;
  static bool open(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TourGate>()?.enabled ?? true;
  @override
  bool updateShouldNotify(TourGate oldWidget) => enabled != oldWidget.enabled;
}

class Walkthrough extends StatefulWidget {
  const Walkthrough(this.page, {super.key, required this.child, this.owner});
  final String? page;
  final String? owner;
  final Widget child;
  @override
  State<Walkthrough> createState() => _WalkthroughState();
}

class _WalkthroughState extends State<Walkthrough> {
  final targets = <_TipState>{};
  Timer? timer;
  bool eligible = false;
  bool checked = false;
  int generation = 0;

  void schedule() {
    if (!eligible || checked || timer != null) return;
    timer = Timer(const Duration(milliseconds: 360), () {
      timer = null;
      start(generation);
    });
  }

  Future<void> start(int token) async {
    final page = widget.page;
    if (page == null || !mounted || token != generation || checked) return;
    final owner = widget.owner ?? await TourHistory.owner();
    if (owner == null || !mounted || token != generation) return;
    final prefs = await SharedPreferences.getInstance();
    if (!mounted ||
        token != generation ||
        checked ||
        !eligible ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    final key = TourHistory.key(owner, page);
    bool seen(String id) =>
        prefs.getBool(TourHistory.key(owner, id)) ??
        TourHistory._accountPages(owner).contains(id);
    // Keep old completions unless Replay explicitly reset this device.
    final migrated = page == 'entries.add' && !prefs.containsKey(key) &&
        (seen('entries.expense') || seen('entries.income'));
    if (seen(page) || migrated) {
      if (migrated) TourHistory.remember(prefs, owner, page);
      checked = true;
      return;
    }
    final steps =
        targets.where((s) => s.widget.enabled && s.bounds != null).toList()
          ..sort((a, b) => a.widget.order.compareTo(b.widget.order));
    if (steps.isEmpty) return;
    checked = true;
    // Record at presentation, including dismissal via Back or Skip.
    TourHistory.remember(prefs, owner, page);
    await showGeneralDialog<void>(
      context: context,
      useRootNavigator: false,
      barrierColor: Colors.transparent,
      transitionDuration: AppMotion.duration(context),
      pageBuilder: (_, __, ___) => _TourOverlay(steps),
    );
  }

  @override
  void didUpdateWidget(Walkthrough oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.page != widget.page || oldWidget.owner != widget.owner) {
      reset();
    }
  }

  void reset() {
    generation++;
    timer?.cancel();
    timer = null;
    checked = false;
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final visible =
        TourHistory.enabled &&
        ModalRoute.isCurrentOf(context) == true &&
        TourGate.open(context) &&
        widget.page != null;
    if (eligible != visible) reset();
    eligible = visible;
    schedule();
    return widget.child;
  }
}

class TourTip extends StatefulWidget {
  const TourTip(
    this.order,
    this.title,
    this.description, {
    super.key,
    required this.child,
    this.circle = false,
    this.enabled = true,
  });
  final int order;
  final String title, description;
  final Widget child;
  final bool circle, enabled;
  @override
  State<TourTip> createState() => _TipState();
}

class _TipState extends State<TourTip> {
  _WalkthroughState? host;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    host = context.findAncestorStateOfType<_WalkthroughState>();
    host?.targets.add(this);
    host?.schedule();
  }

  @override
  void deactivate() {
    host?.targets.remove(this);
    super.deactivate();
  }

  Rect? get bounds {
    if (!mounted) return null;
    final box = context.findRenderObject();
    if (box is! RenderBox ||
        !box.attached ||
        !box.hasSize ||
        box.size.isEmpty) {
      return null;
    }
    final rect = box.localToGlobal(Offset.zero) & box.size;
    return rect.isFinite ? rect : null;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _TourOverlay extends StatefulWidget {
  const _TourOverlay(this.steps);
  final List<_TipState> steps;
  @override
  State<_TourOverlay> createState() => _TourOverlayState();
}

class _TourOverlayState extends State<_TourOverlay> {
  int index = 0;
  Rect? rect;
  late TourTip tip;
  bool moving = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    MediaQuery.sizeOf(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) move(index);
    });
  }

  Future<void> move(int next) async {
    if (moving) return;
    final step = widget.steps[next];
    final target = step.bounds;
    if (target == null) {
      Navigator.pop(context);
      return;
    }
    setState(() => moving = true);
    final size = MediaQuery.sizeOf(context);
    if (target.top < 100 || target.bottom > size.height - 100) {
      await Scrollable.ensureVisible(
        step.context,
        alignment: .25,
        duration: AppMotion.duration(context),
        curve: AppMotion.curve,
      );
      await WidgetsBinding.instance.endOfFrame;
    }
    if (!mounted) return;
    final bounds = step.bounds;
    if (bounds == null || !bounds.overlaps(Offset.zero & size)) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      tip = step.widget;
      rect = bounds.inflate(4).intersect(Offset.zero & size);
      index = next;
      moving = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final focus = rect;
    if (focus == null) return const SizedBox.expand();
    final palette = AppPalette.of(context);
    final media = MediaQuery.of(context);
    final size = media.size;
    final width = math.min(360.0, size.width - 32);
    final left = (focus.center.dx - width / 2).clamp(
      16.0,
      size.width - width - 16,
    );
    final above = focus.center.dy > size.height / 2;
    final space =
        above
            ? focus.top - media.padding.top
            : size.height - focus.bottom - media.padding.bottom;
    final fallback = space < 192;
    final bottom = above ? size.height - focus.top + 15 : null;
    final last = index == widget.steps.length - 1;
    final duration = AppMotion.duration(context);
    void close() => Navigator.pop(context);
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          Positioned.fill(
            child: TweenAnimationBuilder<Rect?>(
              duration: duration,
              curve: AppMotion.curve,
              tween: RectTween(end: focus),
              builder:
                  (_, value, __) => CustomPaint(
                    painter: _Spotlight(value ?? focus, tip.circle),
                  ),
            ),
          ),
          if (!fallback)
            Positioned(
              left: left + (focus.center.dx - left).clamp(26.0, width - 26) - 8,
              top: above ? focus.top - 23 : focus.bottom + 7,
              child: Transform.rotate(
                angle: math.pi / 4,
                child: ColoredBox(
                  color: palette.elevated,
                  child: const SizedBox.square(dimension: 16),
                ),
              ),
            ),
          Positioned(
            left: left,
            width: width,
            top: fallback || above ? null : focus.bottom + 15,
            bottom: fallback ? media.padding.bottom + 12 : bottom,
            child: AnimatedSwitcher(
              duration: duration,
              child: Material(
                key: ValueKey(index),
                color: palette.elevated,
                borderRadius: BorderRadius.circular(20),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: math.max(
                      80,
                      (fallback
                              ? size.height - media.padding.vertical
                              : space) -
                          26,
                    ),
                  ),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(18, 8, 12, 12),
                    child: Semantics(
                      container: true,
                      liveRegion: true,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  tip.title,
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: palette.textPrimary,
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: 'Close walkthrough',
                                onPressed: close,
                                icon: const Icon(Icons.close, size: 20),
                              ),
                            ],
                          ),
                          Text(
                            tip.description,
                            style: TextStyle(
                              fontSize: 14,
                              height: 1.4,
                              color: palette.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Text(
                                '${index + 1} of ${widget.steps.length}',
                                style: TextStyle(
                                  color: palette.textSecondary,
                                  fontSize: 13,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Wrap(
                                  alignment: WrapAlignment.end,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 4,
                                  children: [
                                    if (index > 0)
                                      IconButton(
                                        tooltip: 'Previous',
                                        onPressed:
                                            moving
                                                ? null
                                                : () => move(index - 1),
                                        icon: const Icon(
                                          Icons.arrow_back_rounded,
                                          size: 20,
                                        ),
                                      )
                                    else if (!last)
                                      TextButton(
                                        onPressed: close,
                                        child: const Text('Skip tour'),
                                      ),
                                    FilledButton(
                                      style: FilledButton.styleFrom(
                                        shape: const StadiumBorder(),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 18,
                                        ),
                                        backgroundColor: palette.accent,
                                        foregroundColor:
                                            palette.isDark
                                                ? Colors.black
                                                : Colors.white,
                                      ),
                                      onPressed:
                                          moving
                                              ? null
                                              : last
                                              ? close
                                              : () => move(index + 1),
                                      child: Text(last ? 'Done' : 'Next →'),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Spotlight extends CustomPainter {
  _Spotlight(this.focus, this.circle);
  final Rect focus;
  final bool circle;
  @override
  void paint(Canvas canvas, Size size) {
    final shape = RRect.fromRectAndRadius(
      focus,
      Radius.circular(circle ? focus.shortestSide / 2 : 16),
    );
    final path =
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(Offset.zero & size)
          ..addRRect(shape);
    canvas.drawPath(path, Paint()..color = const Color(0xAD0D1009));
    canvas.drawRRect(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = const Color(0xAACBDE85)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawRRect(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xFFE1F1A6),
    );
  }

  @override
  bool shouldRepaint(_Spotlight old) =>
      old.focus != focus || old.circle != circle;
}

/// Listen to both taps and swipes while leaving TabBarView state intact.
class TabWalkthrough extends StatelessWidget {
  const TabWalkthrough(
    this.name, {
    super.key,
    required this.controller,
    required this.tips,
    required this.child,
  });
  final String name;
  final TabController controller;
  final List<(String, String)> tips;
  final Widget child;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    child: child,
    builder: (_, child) {
      final tip = tips[controller.index];
      return Walkthrough(
        '$name.${controller.index}',
        child: TourTip(1, tip.$1, tip.$2, child: child!),
      );
    },
  );
}
