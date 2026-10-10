import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyaideu/src/app_theme.dart';
import 'package:lyaideu/src/web/widgets/close_confirm_dialog.dart';
import 'package:lyaideu/src/web/widgets/unavailable_view.dart';

Widget wrap(Widget child) => MaterialApp(
  theme: AppTheme.light(),
  home: Scaffold(body: child),
);

/// Pumps a button that asks for confirmation, so the dialog can be exercised
/// through the same call the back handler makes.
Widget askLauncher(void Function(String answer) onAnswer) => MaterialApp(
  theme: AppTheme.light(),
  home: Scaffold(
    body: Builder(
      builder: (context) => TextButton(
        onPressed: () async =>
            onAnswer(await CloseConfirmDialog.ask(context) ? 'yes' : 'no'),
        child: const Text('ask'),
      ),
    ),
  ),
);

void main() {
  group('CloseConfirmDialog', () {
    testWidgets('asks the question and offers exactly No and Yes', (tester) async {
      await tester.pumpWidget(wrap(const CloseConfirmDialog()));

      expect(find.text(CloseConfirmDialog.question), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'No'), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Yes'), findsOneWidget);
      // No title band: the sentence is the whole message, which is most of
      // where the height went.
      expect(find.byType(Text), findsExactly(3));
    });

    testWidgets('is compact, so it reads as a question and not a slab',
        (tester) async {
      // Measured through showDialog, because the size a dialog reports depends on
      // the constraints it is given: dropped straight into a Scaffold body it
      // stretches to fill the whole screen, which says nothing about its real
      // height.
      await tester.pumpWidget(askLauncher((_) {}));
      await tester.tap(find.text('ask'));
      await tester.pumpAndSettle();

      // Measured on the dialog's own surface, not on the AlertDialog widget:
      // that one fills the screen it is given and reports the full height, which
      // says nothing about the box the user actually sees.
      final surface = find
          .ancestor(
            of: find.text(CloseConfirmDialog.question),
            matching: find.byType(Material),
          )
          .first;

      // The Material default stacks a title, the sentence and a 48 px action
      // band, which came out around 180 px tall for one short question.
      expect(tester.getSize(surface).height, lessThan(140));
      // One line of text, not a wrapped paragraph.
      expect(
        tester.getSize(find.text(CloseConfirmDialog.question)).height,
        lessThan(40),
      );
    });

    testWidgets('keeps its tap targets usable', (tester) async {
      // Compact must not mean hard to press: 40 px is the Material minimum for a
      // comfortable button and is deliberately not shrunk further.
      await tester.pumpWidget(wrap(const CloseConfirmDialog()));
      await tester.pumpAndSettle();

      for (final label in ['No', 'Yes']) {
        expect(
          tester.getSize(find.widgetWithText(TextButton, label)).height,
          greaterThanOrEqualTo(40),
          reason: '$label should stay a comfortable tap target',
        );
      }
    });

    testWidgets('Yes means close the app', (tester) async {
      String? answer;
      await tester.pumpWidget(askLauncher((a) => answer = a));

      await tester.tap(find.text('ask'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Yes'));
      await tester.pumpAndSettle();

      expect(answer, 'yes');
    });

    testWidgets('No keeps the app open', (tester) async {
      String? answer;
      await tester.pumpWidget(askLauncher((a) => answer = a));

      await tester.tap(find.text('ask'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('No'));
      await tester.pumpAndSettle();

      expect(answer, 'no');
    });

    testWidgets('dismissing it counts as No', (tester) async {
      // The barrier and the system back button both leave the answer null. That
      // has to read as No, or a stray back press would close the app — which is
      // the one thing this dialog exists to prevent.
      String? answer;
      await tester.pumpWidget(askLauncher((a) => answer = a));

      await tester.tap(find.text('ask'));
      await tester.pumpAndSettle();
      // Tap the barrier, well away from either button.
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(answer, 'no');
    });
  });

  group('UnavailableView', () {
    testWidgets('explains the problem and offers a retry', (tester) async {
      var retried = false;
      await tester.pumpWidget(
        wrap(UnavailableView(onRetry: () => retried = true)),
      );

      expect(find.text('No connection'), findsOneWidget);
      expect(find.byIcon(Icons.wifi_off_rounded), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Retry'), findsOneWidget);

      await tester.tap(find.text('Retry'));
      expect(retried, isTrue);
    });
  });
}
