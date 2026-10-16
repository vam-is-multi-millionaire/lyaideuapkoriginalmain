import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyaideu/src/app_theme.dart';
import 'package:lyaideu/src/web/loading/loading_style.dart';
import 'package:lyaideu/src/web/loading/widgets/loading_overlay.dart';
import 'package:lyaideu/src/web/loading/widgets/page_skeleton.dart';
import 'package:lyaideu/src/web/loading/widgets/skeleton_shimmer.dart';

/// The skeleton that covers the first page load.
///
/// Like the splash, this is mostly about what it must *not* do: pretend to be
/// content a screen reader should announce, animate when motion is reduced,
/// reappear on later navigations, or linger as a layer over the WebView after
/// the page is there.
void main() {
  /// The skeleton on its own, the way `WebViewPage` mounts it.
  Widget skeleton({bool disableAnimations = false}) => MaterialApp(
    theme: AppTheme.light(),
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: disableAnimations),
      child: const Scaffold(body: PageSkeleton()),
    ),
  );

  /// The current colour of every block, in paint order.
  List<Color?> blockColors(WidgetTester tester) => tester
      .widgetList<DecoratedBox>(
        find.descendant(
          of: find.byType(PageSkeleton),
          matching: find.byType(DecoratedBox),
        ),
      )
      .map((box) => (box.decoration as BoxDecoration).color)
      .toList();

  /// The resting grey, within one 8-bit step.
  ///
  /// The literal rounds the true float midpoint, and `Color.lerp` keeps float
  /// precision, so the two disagree by half a channel — invisible, but not
  /// `==`.
  void expectResting(Color? color) {
    expect(color, isNotNull);
    final actual = color!;
    final expected = LoadingStyle.resting;
    for (final channel in <double>[
      (actual.r - expected.r).abs(),
      (actual.g - expected.g).abs(),
      (actual.b - expected.b).abs(),
    ]) {
      expect(channel, lessThan(1 / 255));
    }
  }

  group('the skeleton', () {
    testWidgets('mimics a full page, not a spinner', (tester) async {
      await tester.pumpWidget(skeleton());

      // Header, hero, chips, two section heads, two three-card rails and five
      // nav items: dozens of blocks. A count in the dozens is the point — a
      // lone spinner would pass a lesser test and read as "the app is busy"
      // rather than as "the homepage is arriving".
      expect(find.byType(SkeletonBlock), findsWidgets);
      expect(
        tester.widgetList(find.byType(SkeletonBlock)).length,
        greaterThan(30),
      );
    });

    testWidgets('says nothing to a screen reader', (tester) async {
      await tester.pumpWidget(skeleton());

      // No text, no images, no controls: every block is a bare box, so there
      // is nothing to announce and no node to announce it from. A skeleton
      // that read out "image, image, image" would be worse than silence.
      expect(
        find.descendant(
          of: find.byType(PageSkeleton),
          matching: find.byType(Text),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(PageSkeleton),
          matching: find.byType(Image),
        ),
        findsNothing,
      );
    });

    testWidgets('breathes rather than sitting still', (tester) async {
      await tester.pumpWidget(skeleton());

      final before = blockColors(tester);
      expect(before, isNotEmpty);

      // Half a sweep in, every block has travelled from base grey to the
      // shimmer peak.
      await tester.pump(LoadingStyle.sweep ~/ 2);
      final after = blockColors(tester);

      expect(after, hasLength(before.length));
      for (var i = 0; i < before.length; i++) {
        expect(after[i], isNot(before[i]), reason: 'block $i never moved');
      }
    });

    testWidgets('rests at the pulse midpoint with reduced motion', (
      tester,
    ) async {
      await tester.pumpWidget(skeleton(disableAnimations: true));

      // Parked, not playing: pumping time changes nothing.
      final before = blockColors(tester);
      await tester.pump(const Duration(seconds: 5));
      expect(blockColors(tester), before);

      // And the colour it rests at is the midpoint of the pulse, the same
      // screen at rest rather than a flatter design.
      for (final color in before) {
        expectResting(color);
      }
    });
  });

  group('the overlay', () {
    /// The overlay the way `WebViewPage` mounts it, with a visible flag the
    /// test can flip by pumping a new widget.
    Widget overlay({required bool visible, VoidCallback? onFinished}) =>
        MaterialApp(
          theme: AppTheme.light(),
          home: MediaQuery(
            data: const MediaQueryData(),
            child: LoadingOverlay(
              visible: visible,
              onFinished: onFinished ?? () {},
              child: const Text('skeleton'),
            ),
          ),
        );

    testWidgets('shows the skeleton while the page loads', (tester) async {
      await tester.pumpWidget(overlay(visible: true));

      expect(find.text('skeleton'), findsOneWidget);
    });

    testWidgets('dissolves and leaves once the page is there', (tester) async {
      var finished = false;
      await tester.pumpWidget(
        overlay(visible: true, onFinished: () => finished = true),
      );
      await tester.pumpWidget(
        overlay(visible: false, onFinished: () => finished = true),
      );

      // Halfway through the fade it is still there, going transparent.
      await tester.pump(LoadingStyle.fade ~/ 2);
      expect(find.text('skeleton'), findsOneWidget);

      // Past it, it is gone and the owner has been told so it can drop the
      // layer entirely rather than compositing emptiness over the WebView.
      await tester.pump(LoadingStyle.fade);
      await tester.pump();
      expect(find.text('skeleton'), findsNothing);
      expect(finished, isTrue);
    });

    testWidgets('goes away at once with reduced motion', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: LoadingOverlay(
              visible: true,
              onFinished: () {},
              child: const Text('skeleton'),
            ),
          ),
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: LoadingOverlay(
              visible: false,
              onFinished: () {},
              child: const Text('skeleton'),
            ),
          ),
        ),
      );
      await tester.pump();

      // No fade: a cross-fade *is* motion, and honouring the preference
      // halfway is not honouring it.
      expect(find.text('skeleton'), findsNothing);
    });
  });

  group('tokens', () {
    test('the pulse rests at both ends and peaks halfway', () {
      expect(LoadingStyle.pulse(0), 0);
      expect(LoadingStyle.pulse(0.5), moreOrLessEquals(1));
      expect(LoadingStyle.pulse(1), moreOrLessEquals(0));
    });

    test('the resting colour is the pulse midpoint', () {
      Color at(double progress) =>
          Color.lerp(LoadingStyle.block, LoadingStyle.shimmer, progress)!;
      expectResting(at(LoadingStyle.pulse(0.25)));
    });
  });
}
