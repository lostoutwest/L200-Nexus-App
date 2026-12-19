import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:l200_app/main.dart';

void main() {
  testWidgets(
    'original logo animation finishes before dashboard setup mounts',
    (tester) async {
      const dashboard = SizedBox(key: Key('dashboard-ready'));
      await tester.pumpWidget(const L200App(dashboard: dashboard));
      await tester.runAsync(
        () => precacheImage(
          const ResizeImage(
            AssetImage('assets/Logos/l200 sport.png'),
            width: 1600,
          ),
          tester.element(find.byType(L200App)),
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('dashboard-ready')), findsNothing);
      expect(find.bySemanticsLabel('L200 Sport'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byKey(const Key('dashboard-ready')), findsNothing);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dashboard-ready')), findsOneWidget);
      expect(find.bySemanticsLabel('L200 Sport'), findsNothing);
    },
  );
}
