import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_theme.dart';
import 'onboarding_slide.dart';
import 'onboarding_style.dart';
import 'widgets/onboarding_action_button.dart';
import 'widgets/onboarding_pagination.dart';
import 'widgets/onboarding_slide_view.dart';

/// The three screens a first-time user sees before lyaideu.com.
///
/// Shown once, by the app's entry gate, and never again once [onFinished] has
/// been called. The page knows nothing about the WebView, and nothing here may
/// be loaded in the background: the site must not be fetched, and no cookie jar
/// must be touched, while this is on screen.
class OnboardingPage extends StatefulWidget {
  const OnboardingPage({required this.onFinished, super.key});

  /// Called by Skip and by Get Started alike.
  ///
  /// Returning a [Future] because the flag is written before the WebView is
  /// built: if the app is killed between the two, the next launch has to go
  /// straight to the site rather than putting the user through these three
  /// screens a second time.
  final Future<void> Function() onFinished;

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage>
    with TickerProviderStateMixin {
  static int get _last => onboardingSlides.length - 1;

  late final PageController _pages;

  /// One entrance per slide, all owned here.
  ///
  /// A single shared controller would be wrong: each page's content has to fade
  /// in on its own arrival while the page being left keeps its opacity and
  /// simply travels sideways, and one controller cannot be part-way through two
  /// pages at once.
  late final List<AnimationController> _entrances;

  /// Which slides have already had their entrance.
  ///
  /// Tracked separately from the controllers, because a slide that has not been
  /// seen yet is deliberately *not* sitting at zero — it starts settled, so that
  /// a page being swiped in is never a blank rectangle at the edge of the screen
  /// — and "has it played" therefore cannot be read off its value.
  late final List<bool> _entered;

  bool _playedFirstEntrance = false;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _pages = PageController();
    _entrances = <AnimationController>[
      for (var page = 0; page < onboardingSlides.length; page++)
        AnimationController(
          vsync: this,
          duration: OnboardingStyle.entrance,
          // Only the first slide is on screen at launch, so only that one has
          // to arrive from nothing. The other two start settled: a page that is
          // being swiped in must not be blank while it is still off the edge.
          value: page == 0 ? 0 : 1,
        ),
    ];
    _entered = List<bool>.filled(onboardingSlides.length, false);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The first entrance needs `context` for the reduced-motion check, and
    // `initState` is too early to read an inherited widget from.
    if (_playedFirstEntrance) return;
    _playedFirstEntrance = true;
    _play(0);
  }

  @override
  void dispose() {
    _pages.dispose();
    for (final entrance in _entrances) {
      entrance.dispose();
    }
    super.dispose();
  }

  /// Runs a slide's entrance, unless the user has asked for less motion.
  ///
  /// Idempotent: only the first time a page arrives does anything. Coming back
  /// to a slide the user has already seen shows it immediately, rather than
  /// replaying an entrance they have watched once already.
  void _play(int page) {
    if (_entered[page]) return;
    _entered[page] = true;

    final entrance = _entrances[page];
    if (MediaQuery.disableAnimationsOf(context)) {
      entrance.value = 1;
      return;
    }
    entrance.forward(from: 0);
  }

  /// Starts the entrance of whichever page the user is moving toward, for a
  /// swipe under their finger.
  ///
  /// [PageView.onPageChanged] only fires once a page has settled, which is too
  /// late: the incoming content would then fade in after the swipe, on a page
  /// the user has already been looking at for a moment. Reacting to the scroll
  /// instead starts it while the incoming page is still a sliver at the edge of
  /// the screen, so by the time it arrives the artwork and the words are simply
  /// there.
  ///
  /// Only [ScrollUpdateNotification] is listened for, because that is the one
  /// the framework dispatches for a drag — a page moved by the Next button or by
  /// a pagination dot is a driven scroll, which reports a start and an end and
  /// nothing in between, and those callers already know which page they are
  /// going to and start it themselves.
  void _handleScroll() {
    final page = _pages.page;
    if (page == null) return;
    final offset = page - _index;
    if (offset.abs() < 0.001) return;

    _play((offset > 0 ? _index + 1 : _index - 1).clamp(0, _last));
  }

  void _handlePageChanged(int page) {
    if (page == _index) return;
    setState(() => _index = page);
  }

  void _next() {
    if (_index >= _last) {
      unawaited(widget.onFinished());
      return;
    }
    _play(_index + 1);
    unawaited(
      _pages.nextPage(
        duration: OnboardingStyle.pageTransition,
        curve: OnboardingStyle.curve,
      ),
    );
  }

  void _selectPage(int page) {
    if (page == _index) return;
    _play(page);
    unawaited(
      _pages.animateToPage(
        page,
        duration: OnboardingStyle.pageTransition,
        curve: OnboardingStyle.curve,
      ),
    );
  }

  void _skip() => unawaited(widget.onFinished());

  /// The back button.
  ///
  /// Back on the second and third slides goes to the one before, which is what
  /// every Android app does and what a user pressing back halfway through a
  /// walkthrough expects. Back on the first slide leaves the app.
  ///
  /// [SystemNavigator.pop] rather than `Navigator.pop` for the same reason the
  /// WebView does it: this is the only route in the app, so popping it would
  /// leave the [Navigator] with nothing to draw and the window up showing a
  /// blank screen. [canPop] is false so the framework never does that on its own.
  void _handleBackPressed() {
    if (_index > 0) {
      _play(_index - 1);
      unawaited(
        _pages.previousPage(
          duration: OnboardingStyle.pageTransition,
          curve: OnboardingStyle.curve,
        ),
      );
      return;
    }
    SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final isLast = _index == _last;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (!didPop) _handleBackPressed();
      },
      child: Scaffold(
        // White, like the WebView that replaces this. The handover from the last
        // onboarding screen to the loading site is then not a colour change.
        backgroundColor: AppTheme.surface,
        body: SafeArea(
          child: Column(
            children: <Widget>[
              _SkipRow(visible: !isLast, onSkip: _skip),
              Expanded(
                child: NotificationListener<ScrollNotification>(
                  onNotification: (ScrollNotification notification) {
                    if (notification is ScrollUpdateNotification) {
                      _handleScroll();
                    }
                    return false;
                  },
                  child: PageView.builder(
                    controller: _pages,
                    itemCount: onboardingSlides.length,
                    onPageChanged: _handlePageChanged,
                    itemBuilder: (BuildContext context, int page) =>
                        OnboardingSlideView(
                          slide: onboardingSlides[page],
                          entrance: _entrances[page],
                        ),
                  ),
                ),
              ),
              _Footer(index: _index, onSelected: _selectPage, onNext: _next),
            ],
          ),
        ),
      ),
    );
  }
}

/// The Skip, on the first two slides.
///
/// It is always in the tree and only fades, so that the row keeps its height and
/// nothing below it shifts when the last slide arrives — and so that the same
/// widget is measured on every page rather than one of them laying out without
/// it. [ExcludeSemantics] takes it out of the accessibility tree while it is
/// invisible, and [IgnorePointer] makes sure a stray tap cannot land on it.
class _SkipRow extends StatelessWidget {
  const _SkipRow({required this.visible, required this.onSkip});

  final bool visible;
  final VoidCallback onSkip;

  static const double height = 44;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: Align(
        alignment: Alignment.centerRight,
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: OnboardingStyle.press,
          curve: OnboardingStyle.curve,
          child: IgnorePointer(
            ignoring: !visible,
            child: ExcludeSemantics(
              excluding: !visible,
              child: TextButton(
                onPressed: onSkip,
                style: TextButton.styleFrom(
                  foregroundColor: OnboardingStyle.body,
                  // Comfortable without becoming the thing the eye lands on
                  // first, which is the artwork.
                  textStyle: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                child: const Text('Skip'),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The pagination and the primary button, pinned below every slide.
class _Footer extends StatelessWidget {
  const _Footer({
    required this.index,
    required this.onSelected,
    required this.onNext,
  });

  final int index;
  final ValueChanged<int> onSelected;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        OnboardingPagination(
          count: onboardingSlides.length,
          index: index,
          onSelected: onSelected,
        ),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: OnboardingStyle.horizontalPadding,
          ),
          child: OnboardingActionButton(
            label: onboardingSlides[index].actionLabel,
            onPressed: onNext,
          ),
        ),
        const SizedBox(height: 12),
      ],
    );
  }
}
