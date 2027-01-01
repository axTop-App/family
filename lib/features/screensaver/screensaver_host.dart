import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/look/clock.dart';
import '../../core/lock/app_lock.dart';
import '../../core/providers.dart';
import '../../core/screensaver/screensaver.dart';
import '../../core/time/clock.dart';
import '../../core/time/household_time.dart';
import '../../core/today/wall_mode.dart';
import '../../core/today/wall_timer.dart';
import '../../core/widgets/common.dart';

/// How long a photo stays, as the web app's `SLIDE_MS`.
const screensaverSlide = Duration(seconds: 20);

/// How many photos are shown before others are asked for, always in full
/// rounds: for an album one request can be many to Immich. The web app's
/// `SLIDES_PER_BATCH`.
const screensaverBatch = 30;

/// Lets the wall start the screensaver at once; the host answers whether
/// it opened.
class ScreensaverControl {
  Future<bool> Function()? _preview;

  void attach(Future<bool> Function()? preview) => _preview = preview;

  Future<bool> preview() => _preview?.call() ?? Future.value(false);
}

/// Decodes a photo before it shows and says whether that worked. A
/// provider so that a test, where no picture is ever decoded, can answer
/// for it.
final screensaverDecoderProvider =
    Provider<Future<bool> Function(BuildContext context, Uint8List bytes)>(
      (ref) => (context, bytes) async {
        var broken = false;
        await precacheImage(
          MemoryImage(bytes),
          context,
          onError: (_, _) => broken = true,
        );
        return !broken;
      },
    );

final screensaverControlProvider = Provider<ScreensaverControl>(
  (ref) => ScreensaverControl(),
);

/// Lies around the whole app. Every touch puts the wait back; after the
/// wait of this device without one it lays the photos over whatever page
/// shows. A touch on them ends them and reaches nothing underneath.
class ScreensaverHost extends ConsumerStatefulWidget {
  const ScreensaverHost({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<ScreensaverHost> createState() => _ScreensaverHostState();
}

class _Showing {
  _Showing(this.photos, this.next, {required this.byHand, required this.night});

  List<ScreensaverPhoto> photos;

  /// Started on the wall, at any hour; not by the wait.
  final bool byHand;

  /// Whether the last photo came in the night hours.
  bool night;

  /// How many of [photos] were shown since they were asked for, and whether
  /// others are on their way.
  int ofBatch = 0;
  bool asking = false;

  /// The index of the photo to show next.
  int next;

  /// How many photos were shown, to tell one from the next.
  int shown = 0;

  /// The corner of the caption, as the web app: the photo's place in the
  /// row after it, so a random start starts in any corner.
  int position = 0;
  ScreensaverPhoto? photo;
  Uint8List? bytes;
}

class _ScreensaverHostState extends ConsumerState<ScreensaverHost> {
  Timer? _idle;
  Timer? _slide;
  _Showing? _showing;
  // Retires a start still waiting for its photos, as `run` in the web app.
  int _run = 0;
  bool _front = true;
  DateTime _lastMove = DateTime.fromMillisecondsSinceEpoch(0);
  late final AppLifecycleListener _life;
  late final ScreensaverControl _control;

  @override
  void initState() {
    super.initState();
    _life = AppLifecycleListener(
      onHide: () {
        _front = false;
        _stop();
        _idle?.cancel();
      },
      onShow: () {
        _front = true;
        _reset();
      },
    );
    _control = ref.read(screensaverControlProvider)..attach(_preview);
    _reset();
  }

  @override
  void dispose() {
    _run++;
    _control.attach(null);
    _life.dispose();
    _idle?.cancel();
    _slide?.cancel();
    super.dispose();
  }

  bool get _armed =>
      _front &&
      ref.read(authProvider).value != null &&
      !ref.read(appLockProvider).locked &&
      (ref.read(screensaverEnabledProvider).value ?? false);

  /// A touch, or a change of what decides: the wait starts again.
  void _reset() {
    _stop();
    _idle?.cancel();
    if (_armed) _arm();
  }

  /// Waits for the screensaver, [atLeast] so long; not at all where it is
  /// set to never.
  void _arm({Duration atLeast = Duration.zero}) {
    // Reading the wait may build it and call back here: read it first, so
    // that only one wait is ever left running.
    final wait = Duration(
      seconds: ref.read(screensaverLookProvider).idleSeconds,
    );
    _idle?.cancel();
    if (wait == Duration.zero) return;
    _idle = Timer(wait > atLeast ? wait : atLeast, _startUnattended);
  }

  bool get _night => isNightHour(
    wallClockAt(
      ref.read(clockProvider),
      zone: ref.read(householdZoneProvider).value,
    ),
    ref.read(nightHoursProvider),
  );

  /// What the wait may do without a hand on the screen: nothing where it is
  /// set to never, and with "only in the night hours" nothing by day.
  bool get _mayRunUnattended {
    final look = ref.read(screensaverLookProvider);
    return look.idleSeconds > 0 && (!look.nightOnly || _night);
  }

  /// Outside its hours it knocks again after the next wait, so that the
  /// night needs no touch to begin.
  void _startUnattended() {
    if (_mayRunUnattended) {
      unawaited(_start());
    } else {
      _arm();
    }
  }

  /// Whether what shows ends at this change of the photo: the night is over,
  /// or the device was set otherwise meanwhile. One started by hand ends only
  /// with a night it has seen; by day it was asked for.
  bool _ends(_Showing showing) => showing.byHand
      ? ref.read(screensaverLookProvider).nightOnly && showing.night && !_night
      : !_mayRunUnattended;

  void _stop() {
    _run++;
    _slide?.cancel();
    _slide = null;
    if (_showing != null && mounted) setState(() => _showing = null);
    _showing = null;
  }

  void _moved() {
    // Moves count once a second, as in the web app.
    final now = DateTime.now();
    if (now.difference(_lastMove) < const Duration(seconds: 1)) return;
    _lastMove = now;
    _reset();
  }

  Future<bool> _preview() async {
    _stop();
    _idle?.cancel();
    final opened = await _start(byHand: true);
    if (!opened) _reset();
    return opened;
  }

  Future<bool> _start({bool byHand = false}) async {
    if (!mounted) return false;
    // A running kitchen timer keeps the photos away: a countdown behind a
    // photo is no timer. It only puts them off.
    // The timer may not have been read since the start of the app.
    final run = ++_run;
    DateTime? ends;
    try {
      ends = await ref.read(wallTimerProvider.future);
    } on Object {
      ends = null;
    }
    if (!mounted || run != _run) return false;
    if (wallTimerState(ends, ref.read(timerNowProvider)()) is TimerRunning) {
      _arm();
      return false;
    }
    final api = ref.read(apiClientProvider);
    if (api == null) return false;
    final photos = await readScreensaverPhotos(api);
    if (!mounted || run != _run) return false;
    if (photos == null || photos.isEmpty) {
      // Offline or refused: knock again after another wait. No photos: a
      // later request may find some, in an album of mostly videos for one,
      // but each can be many to Immich.
      if (_armed) {
        _arm(
          atLeast: photos == null
              ? Duration.zero
              : screensaverSlide * screensaverBatch,
        );
      }
      return false;
    }
    final showing = _Showing(
      photos,
      ref.read(pickStartProvider)(photos.length),
      byHand: byHand,
      night: _night,
    );
    setState(() => _showing = showing);
    await _next(showing, run);
    if (mounted && run == _run) {
      _slide = Timer.periodic(screensaverSlide, (_) {
        if (_ends(showing)) {
          _stop();
          if (_armed) _arm();
          return;
        }
        showing.night = _night;
        unawaited(_next(showing, run));
      });
    }
    return run == _run;
  }

  /// Others once these were shown. Until the answer they go on, however slow
  /// Immich is: a photo that stands still is what burns in. Without an
  /// answer, or with an empty one, they go on for another round.
  Future<void> _nextBatch(_Showing showing, int run) async {
    final api = ref.read(apiClientProvider);
    if (api == null) return;
    showing.asking = true;
    final photos = await readScreensaverPhotos(api);
    if (!mounted || run != _run) return;
    if (photos != null && photos.isNotEmpty) showing.photos = photos;
    showing
      ..ofBatch = 0
      ..asking = false;
  }

  /// The next photo. One that cannot be had takes the screensaver down,
  /// instead of leaving a black screen; it knocks again after a wait.
  Future<void> _next(_Showing showing, int run) async {
    final api = ref.read(apiClientProvider);
    final count = showing.photos.length;
    final photo = showing.photos[showing.next % count];
    showing.next++;
    showing.ofBatch++;
    final rounds = (screensaverBatch / count).ceil();
    if (!showing.asking && showing.ofBatch >= rounds * count) {
      unawaited(_nextBatch(showing, run));
    }
    Uint8List? bytes;
    try {
      bytes = await api?.getBytes(
        '/screensaver/photos/${Uri.encodeComponent(photo.id)}',
      );
    } on Object {
      bytes = null;
    }
    if (!mounted || run != _run) return;
    if (bytes == null || bytes.isEmpty) {
      _failed();
      return;
    }
    // Decoded before it shows: the caption would stand on black until the
    // picture is there, and for good under one that cannot be decoded.
    final decoded = await ref.read(screensaverDecoderProvider)(context, bytes);
    if (!mounted || run != _run) return;
    if (!decoded) {
      _failed();
      return;
    }
    setState(() {
      showing
        ..photo = photo
        ..bytes = bytes
        ..shown += 1
        ..position = showing.next;
    });
  }

  void _failed() {
    _stop();
    if (_armed) _arm();
  }

  @override
  Widget build(BuildContext context) {
    // What decides whether there is anything to wait for.
    ref.listen(authProvider.select((s) => s.value != null), (_, _) => _reset());
    ref.listen(appLockProvider.select((s) => s.locked), (_, _) => _reset());
    ref.listen(screensaverEnabledProvider, (_, _) => _reset());
    ref.listen(screensaverLookProvider.select((l) => l.idleSeconds), (_, _) {
      // A new wait applies at once, unless photos show.
      if (_showing == null) _reset();
    });
    // Read when a wait is over and with every photo: held ready until then.
    ref.listen(householdZoneProvider, (_, _) {});
    ref.listen(nightHoursProvider, (_, _) {});
    final showing = _showing;
    return Stack(
      fit: StackFit.expand,
      children: [
        Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) => _reset(),
          onPointerMove: (_) => _moved(),
          onPointerSignal: (_) => _reset(),
          child: widget.child,
        ),
        if (showing != null)
          Positioned.fill(
            child: Listener(
              key: const Key('screensaver'),
              behavior: HitTestBehavior.opaque,
              onPointerDown: (_) => _reset(),
              child: _ScreensaverView(showing: showing, onBroken: _failed),
            ),
          ),
      ],
    );
  }
}

/// Where a text stands: bottom left, bottom right, top right, top left.
Alignment _corner(int position) => switch (position % 4) {
  0 => Alignment.bottomLeft,
  1 => Alignment.bottomRight,
  2 => Alignment.topRight,
  _ => Alignment.topLeft,
};

/// The date the photo was taken in the household's way and where: the day at
/// its place, or the day it was in the household's [zone] at that moment.
String screensaverCaption(
  ScreensaverPhoto photo,
  HouseholdFormats formats, {
  String? zone,
}) {
  final place = [?photo.city, ?photo.country].join(', ');
  final taken = switch (photo) {
    ScreensaverPhoto(:final takenOn?) => DateTime.parse(takenOn),
    ScreensaverPhoto(:final takenAt?) => wallClockAt(takenAt, zone: zone),
    _ => null,
  };
  return [
    if (taken != null) numericDate(taken, formats),
    if (place.isNotEmpty) place,
  ].join(' · ');
}

class _ScreensaverView extends ConsumerWidget {
  const _ScreensaverView({required this.showing, required this.onBroken});

  final _Showing showing;
  final VoidCallback onBroken;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final look = ref.watch(screensaverLookProvider);
    final now = ref.watch(clockProvider);
    final formats = FormatsScope.of(context);
    final locale = context.l10n.localeName;
    final zone = ref.watch(householdZoneProvider).value;
    // Dimmed at night, by the hours the wall goes dark by.
    final night = isNightHour(
      wallClockAt(now, zone: zone),
      ref.watch(nightHoursProvider),
    );
    final photo = showing.photo;
    final bytes = showing.bytes;
    final caption = photo == null
        ? ''
        : screensaverCaption(photo, formats, zone: zone);
    const white = TextStyle(
      color: Colors.white,
      shadows: [Shadow(blurRadius: 2, offset: Offset(0, 1))],
    );
    // Clear of the system's bars and the camera.
    Widget plate(Widget child, int position, Key key) => SafeArea(
      child: Align(
        key: key,
        alignment: _corner(position),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: child,
            ),
          ),
        ),
      ),
    );
    final size = MediaQuery.sizeOf(context);
    final clockSize = (size.shortestSide * 0.09).clamp(30.0, 60.0);
    // Above the pages there is no Material to give the text its style.
    return ExcludeSemantics(
      child: Material(
        color: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 1200),
              child: bytes == null
                  ? const SizedBox.expand()
                  : Image.memory(
                      bytes,
                      key: ValueKey(showing.shown),
                      fit: look.cover ? BoxFit.cover : BoxFit.contain,
                      width: double.infinity,
                      height: double.infinity,
                      gaplessPlayback: true,
                      errorBuilder: (context, error, stack) {
                        WidgetsBinding.instance.addPostFrameCallback(
                          (_) => onBroken(),
                        );
                        return const SizedBox.expand();
                      },
                    ),
            ),
            // Only text that moves: no bright pixels stay in one place.
            if (caption.isNotEmpty)
              plate(
                Text(
                  caption,
                  key: const Key('screensaver caption'),
                  style: white.copyWith(fontSize: 16),
                ),
                showing.position,
                const Key('screensaver caption plate'),
              ),
            if (look.clock)
              plate(
                Text(
                  clockText(now, locale, formats),
                  key: const Key('screensaver clock'),
                  style: white.copyWith(
                    fontSize: clockSize,
                    fontWeight: FontWeight.w600,
                    height: 1,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                showing.position + 2,
                const Key('screensaver clock plate'),
              ),
            // Half the brightness at night, sliding over two seconds.
            IgnorePointer(
              child: AnimatedOpacity(
                key: const Key('screensaver night'),
                opacity: night ? 0.5 : 0,
                duration: const Duration(seconds: 2),
                child: const ColoredBox(color: Colors.black),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
