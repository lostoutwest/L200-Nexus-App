import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:l200_app/main.dart';

void main() {
  testWidgets(
    'original logo animation finishes before connection setup starts',
    (tester) async {
      const dashboard = SizedBox(key: Key('dashboard-ready'));
      final starts = <bool>[];
      await tester.pumpWidget(
        L200App(
          dashboardBuilder: (start) {
            starts.add(start);
            return dashboard;
          },
        ),
      );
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
      expect(starts.last, isFalse);
      expect(find.bySemanticsLabel('L200 Sport'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 500));
      expect(starts.last, isFalse);
      await tester.pumpAndSettle();
      expect(starts.last, isTrue);
      expect(find.byKey(const Key('dashboard-ready')), findsOneWidget);
      expect(find.bySemanticsLabel('L200 Sport'), findsNothing);
    },
  );
}
