import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/core/platform/device_layout.dart';
import 'package:pve_manager/presentation/app_shell.dart';
import 'package:pve_manager/presentation/theme/pve_theme.dart';
import 'package:pve_manager/presentation/view_models.dart';
import 'package:pve_manager/presentation/widgets/adaptive_master_detail.dart';

void main() {
  Future<void> setViewport(
    WidgetTester tester,
    Size size, {
    required Size displaySize,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    tester.view.display.devicePixelRatio = 1;
    tester.view.display.size = displaySize;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.display.resetDevicePixelRatio);
    addTearDown(tester.view.display.resetSize);
  }

  for (final viewport in [
    const Size(390, 905),
    const Size(905, 390),
    const Size(1200, 390),
  ]) {
    testWidgets('phones keep the capsule at ${viewport.width.toInt()}dp', (
      tester,
    ) async {
      await setViewport(tester, viewport, displaySize: viewport);
      AppSection? selected;
      await tester.pumpWidget(
        MaterialApp(
          theme: PveTheme.light(),
          builder: (context, child) => DeviceLayoutScope(child: child!),
          home: AppShell(
            selectedSection: AppSection.resources,
            onSectionSelected: (value) => selected = value,
            body: const Center(child: Text('内容')),
          ),
        ),
      );
      final capsule = find.byKey(const ValueKey('app-navigation-bar'));
      expect(capsule, findsOneWidget);
      expect(tester.getSize(capsule).height, 66);
      expect(
        tester
            .getSize(find.byKey(const ValueKey('navigation-resources')))
            .height,
        52,
      );
      expect(find.byKey(const ValueKey('app-navigation-rail')), findsNothing);
      expect(find.byType(NavigationBar), findsNothing);
      await tester.tap(find.text('节点'));
      expect(selected, AppSection.nodes);
      expect(tester.takeException(), isNull);
    });
  }

  for (final viewport in [const Size(1200, 800), const Size(700, 800)]) {
    testWidgets('Pad keeps its rail at ${viewport.width.toInt()}dp', (
      tester,
    ) async {
      await setViewport(tester, viewport, displaySize: const Size(1200, 800));
      AppSection? selected;
      await tester.pumpWidget(
        MaterialApp(
          theme: PveTheme.light(),
          builder: (context, child) => DeviceLayoutScope(child: child!),
          home: AppShell(
            selectedSection: AppSection.resources,
            onSectionSelected: (value) => selected = value,
            body: const Center(child: Text('内容')),
          ),
        ),
      );

      expect(find.byKey(const ValueKey('app-navigation-rail')), findsOneWidget);
      expect(find.byKey(const ValueKey('app-navigation-bar')), findsNothing);
      final railRect = tester.getRect(
        find.byKey(const ValueKey('app-navigation-rail')),
      );
      expect(railRect.right, lessThan(tester.getRect(find.text('内容')).left));
      final nodesTarget = tester.getSize(
        find.byKey(const ValueKey('navigation-nodes')),
      );
      expect(nodesTarget.width, greaterThanOrEqualTo(48));
      expect(nodesTarget.height, greaterThanOrEqualTo(48));
      await tester.tap(find.text('节点'));
      expect(selected, AppSection.nodes);
      expect(tester.takeException(), isNull);
    });
  }

  for (final showDetail in [false, true]) {
    testWidgets('wide phones show only ${showDetail ? 'detail' : 'list'}', (
      tester,
    ) async {
      await setViewport(
        tester,
        const Size(1200, 390),
        displaySize: const Size(1200, 390),
      );
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => DeviceLayoutScope(child: child!),
          home: Scaffold(
            body: AdaptiveMasterDetail(
              showDetailOnCompact: showDetail,
              master: const Text('列表'),
              detail: const Text('详情'),
            ),
          ),
        ),
      );
      expect(find.text('列表'), showDetail ? findsNothing : findsOneWidget);
      expect(find.text('详情'), showDetail ? findsOneWidget : findsNothing);
      expect(find.byKey(const ValueKey('adaptive-dual-pane')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
