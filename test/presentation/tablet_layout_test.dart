import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/core/platform/device_layout.dart';
import 'package:pve_manager/presentation/presentation.dart';

import '../support/rt2w7_acceptance.dart';

void main() {
  void setViewport(
    WidgetTester tester,
    Size window, {
    Size display = const Size(1200, 800),
  }) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = window;
    tester.view.display.devicePixelRatio = 1;
    tester.view.display.size = display;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.display.resetDevicePixelRatio);
    addTearDown(tester.view.display.resetSize);
  }

  Future<void> selectHomeAssistant(WidgetTester tester) async {
    final item = find.descendant(
      of: find.byType(ResourceListPane),
      matching: find.text('Home Assistant'),
    );
    await tester.ensureVisible(item);
    await tester.tap(item);
    await tester.pumpAndSettle();
  }

  testWidgets('landscape Pad shows rail, resource list and detail together', (
    tester,
  ) async {
    setViewport(tester, const Size(1200, 800));
    await tester.pumpWidget(const _ResourceLayoutHarness());
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('app-navigation-rail')), findsOneWidget);
    expect(find.byKey(const ValueKey('app-navigation-bar')), findsNothing);
    expect(find.byKey(const ValueKey('adaptive-dual-pane')), findsOneWidget);
    expect(find.byType(ResourceListPane), findsOneWidget);
    expect(find.byType(ResourceDetailPane), findsOneWidget);
    expect(find.text('选择资源'), findsOneWidget);

    final master = tester.getRect(
      find.byKey(const ValueKey('adaptive-master-pane')),
    );
    final detail = tester.getRect(
      find.byKey(const ValueKey('adaptive-detail-pane')),
    );
    expect(master.width, greaterThan(0));
    expect(detail.width, greaterThan(0));
    expect(master.right, lessThanOrEqualTo(detail.left));
    expect(tester.takeException(), isNull);
  });

  testWidgets('selecting a Pad resource updates detail and keeps the list', (
    tester,
  ) async {
    setViewport(tester, const Size(1200, 800));
    await tester.pumpWidget(const _ResourceLayoutHarness());
    await tester.pumpAndSettle();
    await selectHomeAssistant(tester);

    expect(find.byType(ResourceListPane), findsOneWidget);
    expect(find.byType(ResourceDetailPane), findsOneWidget);
    expect(
      tester
          .widget<ResourceListPane>(find.byType(ResourceListPane))
          .selectedResourceId,
      rt2w7Resources[1].id,
    );
    expect(
      tester
          .widget<ResourceDetailPane>(find.byType(ResourceDetailPane))
          .resource
          ?.id,
      rt2w7Resources[1].id,
    );
    expect(find.byKey(const ValueKey('adaptive-dual-pane')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Pad split screen preserves selection and resource filter', (
    tester,
  ) async {
    setViewport(tester, const Size(1200, 800));
    await tester.pumpWidget(const _ResourceLayoutHarness());
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Home');
    await tester.pumpAndSettle();
    await selectHomeAssistant(tester);

    tester.view.physicalSize = const Size(700, 800);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('app-navigation-rail')), findsOneWidget);
    expect(find.byKey(const ValueKey('app-navigation-bar')), findsNothing);
    expect(find.byKey(const ValueKey('adaptive-dual-pane')), findsNothing);
    expect(find.byType(ResourceListPane), findsNothing);
    expect(
      tester
          .widget<ResourceDetailPane>(find.byType(ResourceDetailPane))
          .resource
          ?.id,
      rt2w7Resources[1].id,
    );

    tester.view.physicalSize = const Size(1200, 800);
    await tester.pumpAndSettle();

    final list = tester.widget<ResourceListPane>(find.byType(ResourceListPane));
    expect(list.selectedResourceId, rt2w7Resources[1].id);
    expect(list.filter.query, 'Home');
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
      'Home',
    );
    expect(
      tester
          .widget<ResourceDetailPane>(find.byType(ResourceDetailPane))
          .resource
          ?.id,
      rt2w7Resources[1].id,
    );
    expect(find.byKey(const ValueKey('adaptive-dual-pane')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('hidden Pad search releases focus until the list is visible', (
    tester,
  ) async {
    setViewport(tester, const Size(1200, 800));
    await tester.pumpWidget(const _ResourceLayoutHarness());
    await tester.pumpAndSettle();
    await selectHomeAssistant(tester);
    await tester.showKeyboard(find.byType(TextField));
    await tester.pumpAndSettle();

    final searchFocus = tester
        .widget<EditableText>(find.byType(EditableText))
        .focusNode;
    expect(searchFocus.hasFocus, isTrue);

    tester.view.physicalSize = const Size(700, 800);
    await tester.pumpAndSettle();

    expect(find.byType(ResourceListPane), findsNothing);
    expect(find.byType(ResourceDetailPane), findsOneWidget);
    expect(searchFocus.hasFocus, isFalse);
    searchFocus.requestFocus();
    await tester.pumpAndSettle();
    expect(searchFocus.hasFocus, isFalse);

    tester.view.physicalSize = const Size(1200, 800);
    await tester.pumpAndSettle();

    expect(
      tester.widget<EditableText>(find.byType(EditableText)).focusNode,
      same(searchFocus),
    );
    searchFocus.requestFocus();
    await tester.pumpAndSettle();
    expect(searchFocus.hasFocus, isTrue);
    searchFocus.unfocus();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('phone keeps the single-pane resource and back workflow', (
    tester,
  ) async {
    setViewport(tester, const Size(390, 844), display: const Size(390, 844));
    await tester.pumpWidget(const _ResourceLayoutHarness());
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('app-navigation-bar')), findsOneWidget);
    expect(find.byKey(const ValueKey('app-navigation-rail')), findsNothing);
    expect(find.byType(ResourceListPane), findsOneWidget);
    expect(find.byType(ResourceDetailPane), findsNothing);
    await selectHomeAssistant(tester);

    expect(find.byType(ResourceListPane), findsNothing);
    expect(find.byType(ResourceDetailPane), findsOneWidget);
    expect(find.byKey(const ValueKey('adaptive-dual-pane')), findsNothing);
    await tester.tap(find.byTooltip('返回资源列表'));
    await tester.pumpAndSettle();

    expect(find.byType(ResourceListPane), findsOneWidget);
    expect(find.byType(ResourceDetailPane), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final width in [839.0, 840.0]) {
    testWidgets('Pad double-pane boundary follows ${width.toInt()}dp window', (
      tester,
    ) async {
      setViewport(tester, Size(width, 800));
      await tester.pumpWidget(const _PaneProbe());
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('adaptive-dual-pane')),
        width >= 840 ? findsOneWidget : findsNothing,
      );
      expect(find.text('列表探针'), findsOneWidget);
      expect(find.text('详情探针'), width >= 840 ? findsOneWidget : findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('large text falls back to one readable Pad pane', (tester) async {
    setViewport(tester, const Size(1200, 800));
    await tester.pumpWidget(const _PaneProbe(textScale: 2));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('adaptive-dual-pane')), findsNothing);
    expect(find.text('列表探针'), findsOneWidget);
    expect(find.text('详情探针'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

class _ResourceLayoutHarness extends StatefulWidget {
  const _ResourceLayoutHarness();

  @override
  State<_ResourceLayoutHarness> createState() => _ResourceLayoutHarnessState();
}

class _ResourceLayoutHarnessState extends State<_ResourceLayoutHarness> {
  ResourceViewModel? selected;
  ResourceFilterViewModel filter = const ResourceFilterViewModel();

  @override
  Widget build(BuildContext context) => MaterialApp(
    theme: PveTheme.light(),
    builder: (context, child) => DeviceLayoutScope(child: child!),
    home: Builder(
      builder: (context) => AppShell(
        selectedSection: AppSection.resources,
        onSectionSelected: (_) {},
        showAppBar:
            AdaptiveMasterDetail.isDualPane(context) || selected == null,
        body: AdaptiveMasterDetail(
          showDetailOnCompact: selected != null,
          master: ResourceListPane(
            resources: rt2w7Resources,
            connections: rt2w7ConnectionOptions,
            filter: filter,
            onFilterChanged: (value) => setState(() => filter = value),
            onResourceSelected: (value) => setState(() => selected = value),
            selectedResourceId: selected?.id,
            onRefresh: () {},
          ),
          detail: ResourceDetailPane(
            resource: selected,
            onBack: () => setState(() => selected = null),
            onOpenConsole: (_) {},
            onStart: (_) {},
            onShutdown: (_) {},
            onReboot: (_) {},
          ),
        ),
      ),
    ),
  );
}

class _PaneProbe extends StatelessWidget {
  const _PaneProbe({this.textScale = 1});

  final double textScale;

  @override
  Widget build(BuildContext context) => MaterialApp(
    builder: (context, child) => DeviceLayoutScope(
      child: MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
    ),
    home: const Scaffold(
      body: AdaptiveMasterDetail(
        showDetailOnCompact: false,
        master: Text('列表探针'),
        detail: Text('详情探针'),
      ),
    ),
  );
}
