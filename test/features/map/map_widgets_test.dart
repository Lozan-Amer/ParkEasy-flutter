import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parkeasy_app/features/map/widgets/available_count_chip.dart';
import 'package:parkeasy_app/features/map/widgets/report_marker.dart';
import 'package:parkeasy_app/models/parking_report.dart';

import '../../helpers/test_data.dart';

void main() {
  group('AvailableCountChip.label', () {
    test('zero, one and many', () {
      expect(
        AvailableCountChip.label(0, '2 ק״מ'),
        'אין כרגע חניות פנויות ברדיוס 2 ק״מ',
      );
      expect(AvailableCountChip.label(1, '2 ק״מ'), 'חניה פנויה אחת');
      expect(AvailableCountChip.label(4, '2 ק״מ'), '4 חניות פנויות');
    });
  });

  group('ReportMarker (FR-7)', () {
    for (final type in PaymentType.values) {
      testWidgets('shows the type "${type.label}" as text and color', (
        tester,
      ) async {
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.rtl,
            child: Center(
              child: ReportMarker(report: makeReport(paymentType: type)),
            ),
          ),
        );

        // Text label (NFR-9: not only color).
        expect(find.text(type.label), findsOneWidget);
        // The pin head uses the type's color.
        final pin = tester.widget<Container>(
          find.ancestor(of: find.text('P'), matching: find.byType(Container)),
        );
        expect((pin.decoration! as BoxDecoration).color, type.color);
        // Screen readers hear the type too.
        expect(
          find.bySemanticsLabel('חניה פנויה, ${type.label}'),
          findsOneWidget,
        );
      });
    }
  });

  testWidgets('several reports at one point: number, neutral color, label', (
    tester,
  ) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.rtl,
        child: Center(child: ReportMarker(report: makeReport(), count: 2)),
      ),
    );
    expect(find.text('2 חניות'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('P'), findsNothing);
    expect(find.bySemanticsLabel('2 חניות פנויות באותה נקודה'), findsOneWidget);
  });
}
