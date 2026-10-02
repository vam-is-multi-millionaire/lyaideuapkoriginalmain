import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyaideu/src/app_theme.dart';
import 'package:lyaideu/src/web/widgets/loading_bar.dart';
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

  group('LoadingBar', () {
    testWidgets('is transparent once loading finished', (tester) async {
      Future<double> opacityOf({required bool visible}) async {
        await tester.pumpWidget(
          wrap(LoadingBar(progress: 0, visible: visible)),
        );
        await tester.pumpAndSettle();
        return tester
            .widget<AnimatedOpacity>(find.byType(AnimatedOpacity))
            .opacity;
      }

      expect(await opacityOf(visible: true), 1);
      expect(await opacityOf(visible: false), 0);
    });

    testWidgets('reflects the reported progress', (tester) async {
      await tester.pumpWidget(wrap(LoadingBar(progress: 40, visible: true)));

      final indicator = tester.widget<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator),
      );
      expect(indicator.value, closeTo(0.4, 0.001));
    });
  });
}
