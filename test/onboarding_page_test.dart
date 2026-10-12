import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyaideu/src/app_theme.dart';
import 'package:lyaideu/src/onboarding/onboarding_page.dart';
import 'package:lyaideu/src/onboarding/onboarding_slide.dart';
import 'package:lyaideu/src/onboarding/onboarding_style.dart';
import 'package:lyaideu/src/onboarding/widgets/onboarding_pagination.dart';

const String deliveryAsset =
    'assets/images/onboarding/onboarding_delivery.webp';
const String varietyAsset = 'assets/images/onboarding/onboarding_variety.webp';
const String trackingAsset =
    'assets/images/onboarding/onboarding_tracking.webp';

/// The three onboarding screens: what they say, and how they move.
///
/// The illustrations are the real files from the bundle, so these also fail if
/// one is renamed or dropped out of `pubspec.yaml` without the copy being
/// changed to match.
void main() {
  /// Puts the onboarding on screen and settles every animation.
  Future<void> pumpOnboarding(
    WidgetTester tester, {
    void Function()? onFinished,
    Size surface = const Size(360, 800),
    TextScaler textScaler = TextScaler.noScaling,
    bool disableAnimations = false,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = surface;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(
          textScaler: textScaler,
          disableAnimations: disableAnimations,
        ),
        child: MaterialApp(
          theme: AppTheme.light(),
          home: OnboardingPage(onFinished: () async => onFinished?.call()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Drags the page most of the way to the next slide.
  Future<void> swipeForward(WidgetTester tester) async {
    await tester.drag(find.byType(PageView), const Offset(-320, 0));
    await tester.pumpAndSettle();
  }

  group('slides', () {
    testWidgets('there are three, in the documented order', (tester) async {
      expect(onboardingSlides, hasLength(3));
      expect(
        onboardingSlides.map((OnboardingSlide slide) => slide.heading),
        <String>[
          'Your City, Delivered.',
          'Everything You Need, One App.',
          'Order Easy. Track Every Step.',
        ],
      );
      // Two "Next", then the button that finishes.
      expect(
        onboardingSlides.map((OnboardingSlide slide) => slide.actionLabel),
        <String>['Next →', 'Next →', 'Get Started'],
      );
    });

    testWidgets('the first slide introduces delivery', (tester) async {
      await pumpOnboarding(tester);

      expect(find.text('Your City, Delivered.'), findsOneWidget);
      expect(
        find.text(
          'Your favorite meals, drinks, groceries, and everyday essentials — '
          'delivered right to your doorstep.',
        ),
        findsOneWidget,
      );
      expect(find.widgetWithText(FilledButton, 'Next →'), findsOneWidget);
      expect(_illustration(tester, deliveryAsset), findsOneWidget);
    });

    testWidgets('the second shows the range, not just food', (tester) async {
      await pumpOnboarding(tester);
      await swipeForward(tester);

      expect(find.text('Everything You Need, One App.'), findsOneWidget);
      expect(_illustration(tester, varietyAsset), findsOneWidget);
    });

    testWidgets('the third is about ordering and tracking', (tester) async {
      await pumpOnboarding(tester);
      await swipeForward(tester);
      await swipeForward(tester);

      expect(find.text('Order Easy. Track Every Step.'), findsOneWidget);
      expect(_illustration(tester, trackingAsset), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Get Started'), findsOneWidget);
    });

    testWidgets('every illustration carries a label for a screen reader', (
      tester,
    ) async {
      for (final OnboardingSlide slide in onboardingSlides) {
        expect(slide.imageLabel, isNotEmpty, reason: slide.heading);
      }
    });

    testWidgets('no slide promises a time, a guarantee or an area', (
      tester,
    ) async {
      // The onboarding may only claim what the service actually does. Anything
      // of the shape "guaranteed", "within X minutes" or "all of Nepal" is a
      // claim this app cannot make on lyaideu.com's behalf.
      const List<String> forbidden = <String>[
        'guarantee',
        'within ',
        'minutes',
        'safe',
        'everywhere',
        'nationwide',
      ];
      for (final OnboardingSlide slide in onboardingSlides) {
        final copy = '${slide.heading} ${slide.body}'.toLowerCase();
        for (final String word in forbidden) {
          expect(
            copy.contains(word.toLowerCase()),
            isFalse,
            reason: '"$word" is not a claim ${slide.heading} can make',
          );
        }
      }
    });
  });

  group('navigation', () {
    testWidgets('Next advances, and the button follows the slide', (
      tester,
    ) async {
      await pumpOnboarding(tester);

      await tester.tap(find.widgetWithText(FilledButton, 'Next →'));
      await tester.pumpAndSettle();

      expect(find.text('Everything You Need, One App.'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Next →'));
      await tester.pumpAndSettle();

      expect(find.text('Order Easy. Track Every Step.'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Get Started'), findsOneWidget);
    });

    testWidgets('Next on the last slide finishes rather than looping', (
      tester,
    ) async {
      var finished = 0;
      await pumpOnboarding(tester, onFinished: () => finished++);
      await swipeForward(tester);
      await swipeForward(tester);

      await tester.tap(find.widgetWithText(FilledButton, 'Get Started'));
      await tester.pumpAndSettle();

      expect(finished, 1);
    });

    testWidgets('swiping back returns to the previous slide', (tester) async {
      await pumpOnboarding(tester);
      await swipeForward(tester);

      await tester.drag(find.byType(PageView), const Offset(320, 0));
      await tester.pumpAndSettle();

      expect(find.text('Your City, Delivered.'), findsOneWidget);
    });

    testWidgets('the dots follow the slide and can be tapped', (tester) async {
      await pumpOnboarding(tester);

      expect(_dots(tester), <Color>[
        OnboardingStyle.primary,
        OnboardingStyle.inactive,
        OnboardingStyle.inactive,
      ]);

      await tester.tap(_dot(3, 3));
      await tester.pumpAndSettle();

      expect(find.text('Order Easy. Track Every Step.'), findsOneWidget);
      expect(_dots(tester), <Color>[
        OnboardingStyle.inactive,
        OnboardingStyle.inactive,
        OnboardingStyle.primary,
      ]);
    });

    testWidgets('the dots are big enough to hit', (tester) async {
      await pumpOnboarding(tester);

      // 44 x 44 around an 8 px dot. Anything smaller would make the control
      // meant to replace three swipes the hardest one on the screen.
      expect(tester.getSize(_dot(1, 3)).shortestSide, greaterThanOrEqualTo(44));
    });

    testWidgets('back goes to the previous slide rather than out of the app', (
      tester,
    ) async {
      final pops = _recordPopRoute();
      await pumpOnboarding(tester);
      await swipeForward(tester);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(
        pops,
        isEmpty,
        reason: 'back must not leave the app halfway through the flow',
      );
      expect(find.text('Your City, Delivered.'), findsOneWidget);
    });

    testWidgets('back on the first slide leaves the app', (tester) async {
      final pops = _recordPopRoute();
      await pumpOnboarding(tester);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(pops, hasLength(1));
    });
  });

  group('skip', () {
    testWidgets('is offered on the first two slides', (tester) async {
      await pumpOnboarding(tester);

      expect(find.widgetWithText(TextButton, 'Skip'), findsOneWidget);
      expect(_skipOpacity(tester), 1);

      await swipeForward(tester);

      expect(find.widgetWithText(TextButton, 'Skip'), findsOneWidget);
      expect(_skipOpacity(tester), 1);
    });

    testWidgets('fades out on the last slide, and leaves the a11y tree', (
      tester,
    ) async {
      await pumpOnboarding(tester);
      await swipeForward(tester);
      await swipeForward(tester);

      // Faded rather than removed, so the row keeps its height and nothing
      // below it moves as a result. While it is invisible it must be neither
      // tappable nor announced.
      expect(_skipOpacity(tester), 0);
      expect(
        tester.widget<IgnorePointer>(_skipDescendant<IgnorePointer>()).ignoring,
        isTrue,
      );
      expect(
        tester
            .widget<ExcludeSemantics>(_skipDescendant<ExcludeSemantics>())
            .excluding,
        isTrue,
      );
    });

    testWidgets('finishes the onboarding from the first slide', (tester) async {
      var finished = 0;
      await pumpOnboarding(tester, onFinished: () => finished++);

      await tester.tap(find.widgetWithText(TextButton, 'Skip'));
      await tester.pumpAndSettle();

      expect(finished, 1);
    });
  });

  group('layout', () {
    testWidgets('fits a short screen with the button still on it', (
      tester,
    ) async {
      // 360 x 560 is about the smallest portrait this has to survive.
      await pumpOnboarding(tester, surface: const Size(360, 560));

      expect(tester.takeException(), isNull);
      expect(find.widgetWithText(FilledButton, 'Next →'), findsOneWidget);
      expect(
        tester.getBottomLeft(find.widgetWithText(FilledButton, 'Next →')).dy,
        lessThanOrEqualTo(560),
      );
    });

    testWidgets('survives a small screen and a large font together', (
      tester,
    ) async {
      await pumpOnboarding(
        tester,
        surface: const Size(320, 480),
        // The largest size the Android display setting will produce.
        textScaler: const TextScaler.linear(1.8),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Your City, Delivered.'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Next →'), findsOneWidget);
    });

    testWidgets('the illustration keeps its shape on a wide screen', (
      tester,
    ) async {
      await pumpOnboarding(tester, surface: const Size(800, 480));

      expect(tester.takeException(), isNull);

      final Size drawn = tester.getSize(_illustration(tester, deliveryAsset));
      // The slot is 1122 : 1402. A different ratio would mean `contain` was not
      // honoured and part of the artwork is off the screen.
      expect(drawn.width / drawn.height, closeTo(1122 / 1402, 0.02));
    });

    testWidgets('all three illustrations are drawn at the same scale', (
      tester,
    ) async {
      await pumpOnboarding(tester);
      final Size first = tester.getSize(_illustration(tester, deliveryAsset));

      await swipeForward(tester);
      final Size second = tester.getSize(_illustration(tester, varietyAsset));

      await swipeForward(tester);
      final Size third = tester.getSize(_illustration(tester, trackingAsset));

      expect(second, first);
      expect(third, first);
    });

    testWidgets('the copy is capped rather than run edge to edge', (
      tester,
    ) async {
      await pumpOnboarding(tester, surface: const Size(1024, 700));

      expect(
        tester.getSize(find.text('Your City, Delivered.')).width,
        lessThanOrEqualTo(OnboardingStyle.maxContentWidth),
      );
    });

    testWidgets('the CTA is a comfortable target', (tester) async {
      await pumpOnboarding(tester);

      expect(
        tester.getSize(find.widgetWithText(FilledButton, 'Next →')).height,
        greaterThanOrEqualTo(48),
      );
    });
  });

  group('motion', () {
    testWidgets('the first slide arrives rather than appearing finished', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 800);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: OnboardingPage(onFinished: () async {}),
        ),
      );

      // The first frame is the start of the entrance, so the copy has not
      // reached full opacity yet.
      expect(_copyOpacity(tester, 0), lessThan(1));

      await tester.pumpAndSettle();
      expect(_copyOpacity(tester, 0), 1);
    });

    testWidgets(
      'the content of a page being swiped in is ready when it lands',
      (tester) async {
        await pumpOnboarding(tester);

        await tester.tap(find.widgetWithText(FilledButton, 'Next →'));
        // The first frame starts the transition; the second is part way into
        // it, with the incoming page on screen and still arriving.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        // The entrance is already running while the page is still travelling,
        // rather than starting only once it has settled.
        expect(_copyOpacity(tester, 1), lessThan(1));

        await tester.pumpAndSettle();
        expect(_copyOpacity(tester, 1), 1);
        expect(find.text('Everything You Need, One App.'), findsOneWidget);
      },
    );

    testWidgets('reduced motion is honoured', (tester) async {
      await pumpOnboarding(tester, disableAnimations: true);

      expect(_copyOpacity(tester, 0), 1);
    });
  });
}

/// The image widget for one illustration, by the asset it was asked for.
///
/// Matched on the resolved provider rather than through `find.byImage`, which
/// does not exist. [ResizeImage] has to be unwrapped: the illustration is
/// decoded at the size it is drawn, so the widget never holds a bare
/// [AssetImage].
Finder _illustration(WidgetTester tester, String asset) =>
    find.byWidgetPredicate((Widget widget) {
      if (widget is! Image) return false;
      ImageProvider<Object> provider = widget.image;
      if (provider is ResizeImage) provider = provider.imageProvider;
      return provider is AssetImage && provider.assetName == asset;
    }, description: asset);

/// One of the pagination dots, found by the label a screen reader announces.
Finder _dot(int position, int count) => find.byWidgetPredicate(
  (Widget widget) =>
      widget is Semantics &&
      widget.properties.label == 'Page $position of $count',
  description: 'pagination dot $position',
);

/// The fill of each pagination dot, in order.
List<Color> _dots(WidgetTester tester) => <Color>[
  for (final AnimatedContainer dot in tester.widgetList<AnimatedContainer>(
    find.descendant(
      of: find.byType(OnboardingPagination),
      matching: find.byType(AnimatedContainer),
    ),
  ))
    (dot.decoration! as BoxDecoration).color!,
];

/// How opaque Skip currently is.
double _skipOpacity(WidgetTester tester) =>
    tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity;

/// A widget wrapping Skip. Scoped to it, because the framework's own machinery
/// scatters [IgnorePointer] and [ExcludeSemantics] through a `PageView`.
Finder _skipDescendant<T extends Widget>() => find
    .ancestor(
      of: find.widgetWithText(TextButton, 'Skip'),
      matching: find.byType(T),
    )
    .first;

/// The opacity the named slide's copy is being drawn at.
///
/// Found through the heading rather than by position in the tree: the [PageView]
/// keeps the neighbouring slides built, and only the slide that is on screen is
/// the one whose entrance matters.
double _copyOpacity(WidgetTester tester, int slide) {
  final FadeTransition copy = tester.widget<FadeTransition>(
    find
        .ancestor(
          of: find.text(onboardingSlides[slide].heading),
          matching: find.byType(FadeTransition),
        )
        .first,
  );
  return copy.opacity.value;
}

/// Records what the app asks the platform to do about closing, which is how
/// `SystemNavigator.pop` reaches Android.
List<MethodCall> _recordPopRoute() {
  final List<MethodCall> calls = <MethodCall>[];
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(SystemChannels.platform, (
        MethodCall call,
      ) async {
        if (call.method == 'SystemNavigator.pop') calls.add(call);
        return null;
      });
  addTearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null),
  );
  return calls;
}
