import 'dart:async';

import 'package:flutter/material.dart';

import 'splash_style.dart';
import 'widgets/splash_backdrop.dart';
import 'widgets/splash_lockup.dart';

/// The animated splash: the road, and the name spelling itself out under it.
///
/// It is a wrapper rather than a screen. [child] is built and laid out from the
/// first frame and the splash is drawn *over* it, which is the whole design:
///
/// * lyaideu.com starts loading the moment the WebView is built, so the network
///   round trip, the TLS handshake and the first paint of the page all happen
///   while the letters are still arriving. The splash therefore costs no loading
///   time at all — by the time it leaves, the page underneath it is usually
///   already there. Blocking on it instead would add most of a second of startup
///   to an app that is nothing but a wrapper around one website.
/// * Nothing is awaited against the page. The splash leaves on its own clock,
///   because a splash that waits for a slow network is a splash that lies about
///   what the app is doing: it would sit there looking finished, holding a user
///   who has already decided the app is hung.
///
/// The background is the same orange the native launch window was painted in, so
/// the frame the splash takes over from is a frame that does not change.
/// [SplashStyle.background].
///
/// One controller runs the whole 1500 ms: the letters are intervals of it and so
/// is the exit fade. There used to be four controllers here — an entrance, an
/// exit, a looping idle drift and a floor timer dressed up as an animation — and
/// a `ShaderMask` sheen on top. It looked richer and it ran worse: every one of
/// those ticked, repainted, or re-shaded every frame of a first second the
/// WebView is itself spending starting up. What is left is seven cheap
/// fade-and-rise letters and one fade-out, which is everything a quick splash
/// needs and nothing a low-end phone will drop frames on.
///
/// When it has finished, this widget takes [child] back out of the [Stack] and
/// builds nothing at all. That matters more than it looks: a splash left in the
/// tree as a transparent layer over the WebView is a layer the platform has to
/// keep compositing for the life of the app, over content that animates at the
/// display's refresh rate.
class SplashScreen extends StatefulWidget {
  const SplashScreen({required this.child, super.key});

  /// What the app actually is. Built immediately and never gated on the splash.
  final Widget child;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  /// Runs everything: the letters, then the exit fade. See [SplashStyle].
  late final AnimationController _controller;

  /// 1 while the splash is up, 0 once it has dissolved. Flat 1 until
  /// [SplashStyle.exitStart], then a straight fade — linear on purpose, so the
  /// website comes through as an even dissolve rather than a cut.
  late final Animation<double> _exit;

  late final List<Animation<double>> _letters;

  /// Whether the splash has finished and stopped being in the tree.
  bool _finished = false;

  /// `MediaQuery.disableAnimationsOf` at the time this run started.
  bool _reducedMotion = false;

  /// Whether the first `didChangeDependencies` has happened.
  bool _started = false;

  /// Counts runs of [_settle], so a run that is overtaken by a new one knows it
  /// has been and does nothing. See [_settle].
  int _run = 0;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: SplashStyle.duration,
    );

    _exit = Tween<double>(begin: 1, end: 0).animate(
      CurvedAnimation(
        parent: _controller,
        // No curve: the fade is the one part of the screen that is linear, so
        // the page underneath arrives evenly. And starting at 1 matters for
        // another reason — see the `IgnorePointer` comment in [build].
        curve: Interval(SplashStyle.exitStart, 1),
      ),
    );

    // One interval per letter, all reading the one controller. The list is built
    // here rather than in build so that the widgets below can index into it
    // without recomputing a set of curves 120 times a second.
    //
    // Grapheme clusters, matching `SplashWordmark` exactly — the count here is
    // what decides each letter's phase, so it has to be the same count that
    // widget draws.
    final count = SplashStyle.wordmarkText.characters.length;
    _letters = <Animation<double>>[
      for (var i = 0; i < count; i++)
        CurvedAnimation(
          parent: _controller,
          curve: SplashStyle.letterPhase(i, count),
        ),
    ];
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    // Reduced motion can change while the splash is up — the accessibility
    // setting is toggled from a system screen, which is not this app — so this
    // is checked every time rather than once in initState. Changing it restarts
    // the run, which is why _run exists.
    final reduced = MediaQuery.disableAnimationsOf(context);
    if (_started && reduced == _reducedMotion) return;

    _started = true;
    _reducedMotion = reduced;
    unawaited(_settle(++_run));
  }

  @override
  void dispose() {
    // Bumping the run retires anything still awaiting in [_settle]. Disposing
    // the controller cancels its ticker, which stops the animation, but does
    // not unstick a continuation that has already resumed.
    _run++;

    _controller.dispose();
    super.dispose();
  }

  /// The splash's whole life: play the 1500 ms, then get out of the tree.
  ///
  /// [run] is the id of this run. It is checked before touching state, so a run
  /// that a new one has replaced — or one that outlived the widget — does
  /// nothing at all rather than half-finishing an animation nobody is watching.
  Future<void> _settle(int run) async {
    // Fire-and-forget on purpose: the letters must never wait on it. Starting
    // the decode now — a frame before the lockup needs it — means the mark is
    // already in the image cache when the first letter arrives, instead of
    // popping in halfway through the spelling on a slow device.
    unawaited(_precacheMark());

    if (_reducedMotion) {
      // There is nothing to animate, so nothing is played: the controller is
      // parked where the entrance is over and the exit has not started, which
      // puts the finished lockup on the first frame. See
      // [SplashStyle.reducedMinimum] for why the hold is still there at all.
      _controller.value = SplashStyle.exitStart;
      await Future<void>.delayed(SplashStyle.reducedMinimum);
      _finish(run);
      return;
    }

    // The one and only wait in the animated path, and it is the controller
    // itself — no `Stopwatch`, no `Future.delayed`, nothing wall-clock. When
    // this completes, the exit fade has played and the screen is dissolved.
    try {
      await _controller.forward().orCancel;
    } on TickerCanceled {
      // Superseded, or the screen went away. Nothing to do: whoever cancelled
      // it is already doing the work.
      return;
    }
    _finish(run);
  }

  void _finish(int run) {
    if (run != _run || _finished || !mounted) return;
    setState(() => _finished = true);
  }

  /// Starts decoding the road into the image cache.
  ///
  /// Never awaited and never allowed to fail: the `_Mark` below loads the same
  /// file through the same cache, so the worst case is the one that already
  /// exists — the image arrives a frame later and `gaplessPlayback` covers it.
  /// A decode that threw out of here would take the whole splash down with it,
  /// which is a spectacularly bad trade for a warm-up.
  Future<void> _precacheMark() async {
    if (!mounted) return;
    try {
      await precacheImage(AssetImage(SplashStyle.markAsset), context);
    } on Object catch (error) {
      debugPrint('Splash mark could not be precached: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_finished) return widget.child;

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        widget.child,
        // The splash is not a surface anyone can press: it sits over a screen
        // that is loading, and a tap landing on the WebView behind it would go
        // to a page that is not there yet.
        //
        // `ignoringSemantics` is deliberately not set. It defaults to `ignoring`
        // on older Flutter and is deprecated; since 3.8 an `IgnorePointer` with
        // `ignoring: true` only blocks semantics *actions* and leaves the
        // subtree itself readable, which is what a splash wants — not pressable,
        // still announced.
        IgnorePointer(
          child: FadeTransition(
            // Reads as opacity 1 at the *start*, which is what keeps the lockup
            // in the semantics tree for exactly as long as it is visible. A fade
            // wired the other way round sits at 0 while the splash is on screen,
            // and `RenderAnimatedOpacity` drops everything under it while it is
            // there — the splash would be invisible to a screen reader for as
            // long as it was up, and audible only while fading away.
            opacity: _exit,
            child: SplashBackdrop(
              // A `Material` with no fill, and it is here for the text, not the
              // look. The splash overlay sits outside any `Material`, so without
              // this the wordmark inherits `MaterialApp`'s fallback text style
              // — whose yellow double underline (`debugLabel: 'fallback style;
              // consider putting your text in a Material'`) shipped on every
              // device. The letters also set `decoration: none` explicitly, so
              // either half alone would do; both are here so neither can ever
              // silently go missing again.
              child: Material(
                type: MaterialType.transparency,
                child: SplashLockup(letters: _letters),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
