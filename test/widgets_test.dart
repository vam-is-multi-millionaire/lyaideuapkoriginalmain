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

      expect(find.text('Close app?'), findsOneWidget);
      expect(find.text('Are you sure you want to close application?'),
          findsOneWidget);
      expect(find.widgetWithText(TextButton, 'No'), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Yes'), findsOneWidget);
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
