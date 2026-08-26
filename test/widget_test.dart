import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:parashara_analyzer/app/app.dart';
import 'package:parashara_analyzer/core/constants/app_strings.dart';
import 'package:parashara_analyzer/core/responsive/layout_size.dart';

void main() {
  testWidgets('shows Parashara Analyzer dashboard shell', (tester) async {
    await tester.pumpWidget(const ParasharaAnalyzerApp());

    expect(find.text(AppStrings.appName), findsWidgets);
    expect(find.text(AppStrings.dashboard), findsWidgets);
    expect(
      find.text(AppStrings.calculationEngineNotImplemented),
      findsOneWidget,
    );
    expect(
      find.text('You have pushed the button this many times:'),
      findsNothing,
    );
  });

  testWidgets(
    'Kundali screen states that the calculation engine is not implemented',
    (tester) async {
      await tester.pumpWidget(const ParasharaAnalyzerApp());
      await _openDestination(tester, AppStrings.kundali);

      expect(find.text(AppStrings.kundali), findsWidgets);
      expect(
        find.text(AppStrings.calculationEngineNotImplemented),
        findsWidgets,
      );
      expect(find.text(AppStrings.noFakeData), findsOneWidget);
    },
  );

  testWidgets(
    'Analysis screen states that the calculation engine is not implemented',
    (tester) async {
      await tester.pumpWidget(const ParasharaAnalyzerApp());
      await _openDestination(tester, AppStrings.analysis);

      expect(
        find.text(AppStrings.calculationEngineNotImplemented),
        findsWidgets,
      );
      expect(find.text(AppStrings.noFakeData), findsOneWidget);
    },
  );

  testWidgets('Import Report does not invent astrology values', (tester) async {
    await tester.pumpWidget(const ParasharaAnalyzerApp());
    await _openDestination(tester, AppStrings.importReport);

    expect(find.text(AppStrings.ingestionNotImplemented), findsOneWidget);
    expect(find.textContaining('Sun'), findsNothing);
    expect(find.textContaining('Moon'), findsNothing);
  });

  testWidgets('phone layout uses a navigation drawer', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const ParasharaAnalyzerApp());
    await tester.pumpAndSettle();

    expect(find.byType(NavigationDrawer), findsNothing);
    expect(find.byType(NavigationRail), findsNothing);
    expect(find.byIcon(Icons.menu), findsOneWidget);

    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();

    expect(find.byType(NavigationDrawer), findsOneWidget);
    expect(find.text(AppStrings.settings), findsWidgets);
  });

  testWidgets('desktop layout uses an extended navigation rail', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const ParasharaAnalyzerApp());
    await tester.pumpAndSettle();

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationDrawer), findsNothing);
  });

  test('layout breakpoints match phone, tablet, and desktop', () {
    expect(layoutSizeForWidth(390), LayoutSize.phone);
    expect(layoutSizeForWidth(800), LayoutSize.tablet);
    expect(layoutSizeForWidth(1400), LayoutSize.desktop);
  });
}

Future<void> _openDestination(WidgetTester tester, String label) async {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpAndSettle();

  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}
