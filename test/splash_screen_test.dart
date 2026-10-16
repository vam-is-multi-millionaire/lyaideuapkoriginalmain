import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyaideu/src/app_theme.dart';
import 'package:lyaideu/src/splash/splash_screen.dart';
import 'package:lyaideu/src/splash/splash_style.dart';
import 'package:lyaideu/src/splash/widgets/splash_backdrop.dart';
import 'package:lyaideu/src/splash/widgets/splash_lockup.dart';
import 'package:lyaideu/src/splash/widgets/splash_wordmark.dart';

/// The animated splash.
///
/// This is a launch screen for a WebView wrapper, so almost everything worth
/// asserting here is about what it must *not* do: hold the app back, touch
/// anything the user can interact with, drop frames on a cheap phone, lie about
/// how long it is there for, or keep a layer alive over the WebView after it
/// has gone.
void main() {
  /// The app under test, with a stand-in for the screen behind the splash.
  Widget app({bool disableAnimations = false}) => MaterialApp(
    theme: AppTheme.light(),
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: disableAnimations),
      child: SplashScreen(child: const Scaffold(body: Text('website'))),
    ),
  );

  group('the lockup', () {
    testWidgets('is on screen from the first frame', (tester) async {
      await tester.pumpWidget(app());

      // The native launch window is already showing the road on the same orange
      // by this point. If the Flutter splash had to fade in, that would be the
      // one moment in the whole launch with a visible seam in it.
      expect(find.byType(SplashLockup), findsOneWidget);
      expect(find.byType(SplashBackdrop), findsOneWidget);
    });

    testWidgets('draws the road and the name', (tester) async {
      await tester.pumpWidget(app());

      expect(find.byType(Image), findsOneWidget);
      expect(find.byType(SplashWordmark), findsOneWidget);

      final image = tester.widget<Image>(find.byType(Image));
      expect(image.image, isA<AssetImage>());
      expect(
        (image.image as AssetImage).assetName,
        SplashStyle.markAsset,
        reason: 'the mark has to be the one generate_icons.py writes',
      );
    });

    testWidgets('the road is static — it never animates at all', (
      tester,
    ) async {
      await tester.pumpWidget(app());

      // Android has already drawn this road, on this orange, at this size, by
      // the time Flutter takes over. Fading it would blink every launch at the
      // hand-off; scaling it would re-raster it every frame for an effect nobody
      // asked for. So every fade inside the lockup belongs to a letter, and no
      // scale exists at all: the entrance belongs to the name underneath it.
      final lockup = find.byType(SplashLockup);
      expect(
        find.descendant(of: lockup, matching: find.byType(FadeTransition)),
        findsExactly(SplashStyle.wordmarkText.characters.length),
      );
      expect(
        find.descendant(of: lockup, matching: find.byType(ScaleTransition)),
        findsNothing,
      );
    });

    testWidgets('sets the name in the wordmark face, with no decoration', (
      tester,
    ) async {
      await tester.pumpWidget(app());

      // Poppins ExtraBold, the splash's own face — and explicitly undecorated.
      // The `decoration: none` is load-bearing rather than defensive: a `Text`
      // inherits whatever it does not set, and without it the letters pick up
      // `MaterialApp`'s fallback style, whose yellow double underline shipped
      // on every device.
      final letters = tester.widgetList<Text>(
        find.descendant(
          of: find.byType(SplashWordmark),
          matching: find.byType(Text),
        ),
      );
      expect(letters, hasLength(SplashStyle.wordmarkText.characters.length));
      for (final letter in letters) {
        expect(letter.style?.fontFamily, SplashStyle.wordmarkFamily);
        expect(letter.style?.fontWeight, SplashStyle.wordmarkWeight);
        expect(letter.style?.decoration, TextDecoration.none);
      }
    });

    testWidgets('gives the wordmark a Material to inherit from', (
      tester,
    ) async {
      await tester.pumpWidget(app());

      // The splash overlay sits outside any `Scaffold`, so without a `Material`
      // of its own the ambient text style is the fallback with the yellow
      // double underline. The letters set `decoration: none` themselves, so
      // this half is the backstop — and this test is what notices if it goes
      // missing.
      final element = find
          .descendant(
            of: find.byType(SplashWordmark),
            matching: find.byType(Text),
          )
          .evaluate()
          .first;
      expect(
        DefaultTextStyle.of(element).style.decoration,
        TextDecoration.none,
      );
    });

    testWidgets('spells the name out one letter at a time', (tester) async {
      await tester.pumpWidget(app());

      // Seven `Text`s, not one. The whole effect is that the letters move
      // independently, and a single `Text` would be one node that cannot.
      final letters = tester
          .widgetList<Text>(
            find.descendant(
              of: find.byType(SplashWordmark),
              matching: find.byType(Text),
            ),
          )
          .toList();

      expect(
        letters.map((letter) => letter.data).join(),
        SplashStyle.wordmarkText,
      );
      expect(letters.length, SplashStyle.wordmarkText.length);
    });

    testWidgets(
      'every letter has its own animation, and all land before the exit',
      (tester) async {
        final count = SplashStyle.wordmarkText.characters.length;
        final phases = <Interval>[
          for (var i = 0; i < count; i++) SplashStyle.letterPhase(i, count),
        ];

        // Staggered, so the word is spelled rather than faded in.
        for (var i = 1; i < phases.length; i++) {
          expect(
            phases[i].begin,
            greaterThan(phases[i - 1].begin),
            reason: 'letter $i must start after letter ${i - 1}',
          );
        }

        // And every one of them lands before the exit fade starts, so the
        // screen leaves a finished lockup rather than cutting the last letter
        // off halfway.
        for (var i = 0; i < phases.length; i++) {
          expect(
            phases[i].end,
            lessThanOrEqualTo(SplashStyle.exitStart),
            reason: 'letter $i must land before the fade starts',
          );
        }
      },
    );

    testWidgets('does no per-frame shading or scaling anywhere', (
      tester,
    ) async {
      await tester.pumpWidget(app());

      // This is the lag test. There used to be a `ShaderMask` sheen over the
      // word (a saveLayer rebuilt every frame), a looping drift scaling the
      // whole lockup, and an exit scale — all of it ticking through the exact
      // second a WebView starts up underneath. All gone: the only transitions
      // left are the seven letter fade-and-rises and the one exit fade.
      final lockup = find.byType(SplashLockup);
      expect(
        find.descendant(of: lockup, matching: find.byType(ShaderMask)),
        findsNothing,
      );
      expect(
        find.descendant(of: lockup, matching: find.byType(ScaleTransition)),
        findsNothing,
      );
      expect(
        find.descendant(of: lockup, matching: find.byType(AnimatedBuilder)),
        findsNothing,
      );
    });

    testWidgets('is on the brand orange', (tester) async {
      await tester.pumpWidget(app());

      // The native launch window is `brand_primary` and the mark is drawn on top
      // of both, so anything else here is a flash on every launch.
      final background = tester.widget<ColoredBox>(
        find
            .descendant(
              of: find.byType(SplashBackdrop),
              matching: find.byType(ColoredBox),
            )
            .first,
      );
      expect(background.color, AppTheme.primary);
      expect(background.color, SplashStyle.background);
    });

    testWidgets('is one thing to a screen reader, not seven letters', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(app());

      // Seven separately animating `Text` widgets would be announced one at a
      // time, which on a screen this short is worse than saying nothing.
      expect(
        tester.getSemantics(find.byType(SplashLockup)).label,
        SplashStyle.wordmarkText,
      );

      handle.dispose();
    });
  });

  group('timing', () {
    testWidgets('is brief and holds nothing back', (tester) async {
      await tester.pumpWidget(app());

      // The splash is up on the first frame and gone once its one controller
      // has run — to the millisecond, because nothing waits on the network.
      expect(find.byType(SplashBackdrop), findsOneWidget);

      await tester.pumpAndSettle();

      expect(find.byType(SplashBackdrop), findsNothing);
      expect(find.text('website'), findsOneWidget);
    });

    testWidgets('the whole show is a couple of seconds at most', (
      tester,
    ) async {
      // Stated as a property rather than as a number: a launch screen for a
      // website wrapper must be unmissable, but it must never keep anyone
      // waiting.
      expect(
        SplashStyle.duration,
        lessThanOrEqualTo(const Duration(seconds: 2)),
      );
    });

    testWidgets('settles the lockup before it leaves', (tester) async {
      await tester.pumpWidget(app());

      // Just past the exit mark the letters have all landed and the fade has
      // barely started: the screen leaves a finished lockup, all but opaque.
      await tester.pump(
        SplashStyle.duration * SplashStyle.exitStart +
            const Duration(milliseconds: 20),
      );
      for (final letter in _letterOpacities(tester)) {
        expect(letter, 1, reason: 'no letter may still be arriving');
      }
      expect(find.byType(SplashBackdrop), findsOneWidget);

      await tester.pumpAndSettle();
      expect(find.byType(SplashBackdrop), findsNothing);
    });

    testWidgets('takes itself out of the tree rather than lingering', (
      tester,
    ) async {
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();

      // A transparent splash left over the WebView is a layer the platform keeps
      // compositing over content that animates at the display's refresh rate.
      expect(find.byType(SplashScreen), findsOneWidget);
      expect(find.byType(SplashBackdrop), findsNothing);
      expect(find.byType(SplashLockup), findsNothing);
    });
  });

  group('the page behind it', () {
    testWidgets('is built from the first frame, not after the splash', (
      tester,
    ) async {
      var built = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(),
            child: SplashScreen(
              child: Builder(
                builder: (BuildContext context) {
                  built++;
                  return const Text('website');
                },
              ),
            ),
          ),
        ),
      );

      // This is the whole reason the splash is a wrapper. If the WebView were
      // built after it, the site would not start loading until the lockup had
      // finished, and a splash would cost the app most of a second of startup
      // for nothing.
      expect(built, 1);
      expect(find.byType(SplashBackdrop), findsOneWidget);
    });

    testWidgets('cannot be tapped through', (tester) async {
      await tester.pumpWidget(app());
      await tester.tapAt(Offset(200, 400));

      // Nothing to assert on a `Text`, so this is about the plumbing: the splash
      // has to be ignoring pointers, because a tap that fell through would land
      // on a WebView that has not loaded a page yet.
      expect(
        find.ancestor(
          of: find.byType(SplashBackdrop),
          matching: find.byWidgetPredicate(
            (Widget widget) => widget is IgnorePointer && widget.ignoring,
          ),
        ),
        findsOneWidget,
      );
    });
  });

  group('reduced motion', () {
    testWidgets('has the whole lockup on the first frame', (tester) async {
      await tester.pumpWidget(app(disableAnimations: true));
      await tester.pump();

      // Nothing to animate, so nothing is animated: no half-drawn letters.
      expect(
        _letterOpacities(tester),
        hasLength(SplashStyle.wordmarkText.characters.length),
      );
      for (final letter in _letterOpacities(tester)) {
        expect(letter, 1);
      }

      // Pumps past the reduced-motion hold so the test does not end with its
      // timer still pending. `pumpAndSettle` alone would return at once: the
      // hold schedules no frames by itself, so there is nothing for it to wait
      // on.
      await tester.pump(
        SplashStyle.reducedMinimum + const Duration(milliseconds: 20),
      );
      await tester.pumpAndSettle();
    });

    testWidgets('goes away almost at once', (tester) async {
      await tester.pumpWidget(app(disableAnimations: true));

      // One frame past the hold, and nowhere near the animated screen. A static
      // splash that sits there is worse than no splash at all, which is why
      // this is a fraction of the real one.
      await tester.pump(
        SplashStyle.reducedMinimum + const Duration(milliseconds: 20),
      );
      await tester.pumpAndSettle();

      expect(find.byType(SplashBackdrop), findsNothing);
      expect(find.text('website'), findsOneWidget);
      expect(SplashStyle.reducedMinimum, lessThan(SplashStyle.duration));
    });
  });
}

/// The current opacity of every letter, in the order they are drawn.
List<double> _letterOpacities(WidgetTester tester) => tester
    .widgetList<FadeTransition>(
      find.descendant(
        of: find.byType(SplashWordmark),
        matching: find.byType(FadeTransition),
      ),
    )
    .map((fade) => fade.opacity.value)
    .toList();
