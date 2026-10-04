import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyaideu/src/app_theme.dart';
import 'package:lyaideu/src/web/widgets/unavailable_view.dart';

Widget wrap(Widget child) => MaterialApp(
  theme: AppTheme.light(),
  home: Scaffold(body: child),
);

void main() {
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
