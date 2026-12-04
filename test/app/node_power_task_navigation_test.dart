import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/app/app_controller.dart';
import 'package:pve_manager/app/pve_manager_app.dart';
import 'package:pve_manager/features/connections/data/connection_store.dart';
import 'package:pve_manager/features/connections/domain/connection_profile.dart';
import 'package:pve_manager/presentation/nodes/node_power_task.dart';
import 'package:pve_manager/presentation/nodes/node_power_task_panel.dart';
import 'package:pve_manager/presentation/presentation.dart';

NodePowerTaskViewModel _task(
  String id, {
  NodePowerAction action = NodePowerAction.reboot,
}) => NodePowerTaskViewModel(
  id: id,
  nodeId: 'demo:pve-lab',
  connectionId: 'demo',
  connectionName: '测试集群',
  nodeName: 'pve-lab',
  action: action,
  stage: NodePowerStage.preparing,
  startedAt: DateTime(2026, 12, 3, 17),
  updatedAt: DateTime(2026, 12, 3, 17),
);

Future<void> _animate(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump();
}

void main() {
  Future<_TaskNavigationController> mount(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(430, 932);
    tester.view.display.devicePixelRatio = 1;
    tester.view.display.size = const Size(430, 932);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.display.resetDevicePixelRatio);
    addTearDown(tester.view.display.resetSize);
    final controller = _TaskNavigationController();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appControllerProvider.overrideWith((ref) => controller)],
        child: const PveManagerApp(),
      ),
    );
    await _animate(tester);
    return controller;
  }

  testWidgets(
    'new task IDs auto-open once while updates refresh the existing sheet',
    (tester) async {
      final controller = await mount(tester);
      expect(find.byType(NodePowerTaskPanel), findsNothing);

      final first = _task('task-first');
      controller.publish(first);
      await _animate(tester);
      expect(find.byType(NodePowerTaskPanel), findsOneWidget);
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(
        tester
            .widget<NodePowerTaskPanel>(find.byType(NodePowerTaskPanel))
            .task
            .id,
        first.id,
      );

      controller.publish(first.copyWith(stage: NodePowerStage.waitingOnline));
      await _animate(tester);
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(
        tester
            .widget<NodePowerTaskPanel>(find.byType(NodePowerTaskPanel))
            .task
            .stage,
        NodePowerStage.waitingOnline,
      );

      await tester.tap(find.byTooltip('收起任务，继续在后台执行'));
      await _animate(tester);
      expect(find.byType(NodePowerTaskPanel), findsNothing);
      controller.publish(first.copyWith(stage: NodePowerStage.unconfirmed));
      await _animate(tester);
      expect(find.byType(NodePowerTaskPanel), findsNothing);

      controller.publish(_task('task-second'));
      await _animate(tester);
      expect(find.byType(NodePowerTaskPanel), findsOneWidget);
      expect(
        tester
            .widget<NodePowerTaskPanel>(find.byType(NodePowerTaskPanel))
            .task
            .id,
        'task-second',
      );
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'collapsed task remains reopenable after switching resources and nodes',
    (tester) async {
      final controller = await mount(tester);
      final task = _task('task-navigation');
      controller.publish(task);
      await _animate(tester);
      await tester.tap(find.byTooltip('收起任务，继续在后台执行'));
      await _animate(tester);

      await tester.tap(find.byKey(const ValueKey('navigation-nodes')));
      await _animate(tester);
      expect(controller.section, AppSection.nodes);
      expect(find.byType(NodeListPane), findsOneWidget);
      expect(find.byKey(const ValueKey('node-power-task-bar')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('node-power-task-bar')));
      await _animate(tester);
      expect(
        tester
            .widget<NodePowerTaskPanel>(find.byType(NodePowerTaskPanel))
            .task
            .id,
        task.id,
      );
      await tester.tap(find.byTooltip('收起任务，继续在后台执行'));
      await _animate(tester);

      await tester.tap(find.byKey(const ValueKey('navigation-resources')));
      await _animate(tester);
      expect(controller.section, AppSection.resources);
      expect(find.byType(ResourceListPane), findsOneWidget);
      expect(find.byKey(const ValueKey('node-power-task-bar')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('node-power-task-bar')));
      await _animate(tester);
      expect(
        tester
            .widget<NodePowerTaskPanel>(find.byType(NodePowerTaskPanel))
            .task
            .id,
        task.id,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'completed automatic shutdown collapses and history stays open when reopened',
    (tester) async {
      final controller = await mount(tester);
      final task = _task('shutdown-done', action: NodePowerAction.shutdown);
      controller.publish(task);
      await _animate(tester);
      expect(find.byType(NodePowerTaskPanel), findsOneWidget);

      controller.publish(task.copyWith(stage: NodePowerStage.completed));
      await _animate(tester);
      expect(find.text('已确认节点离线'), findsNWidgets(2));
      expect(find.byType(NodePowerTaskPanel), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      await _animate(tester);
      expect(find.byType(NodePowerTaskPanel), findsNothing);
      final bar = find.byKey(const ValueKey('node-power-task-bar'));
      expect(bar, findsOneWidget);
      expect(
        find.descendant(
          of: bar,
          matching: find.byType(CircularProgressIndicator),
        ),
        findsNothing,
      );

      await tester.tap(bar);
      await _animate(tester);
      expect(find.byType(NodePowerTaskPanel), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await _animate(tester);
      expect(find.byType(NodePowerTaskPanel), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a dismissed shutdown completion timer never collapses a new task',
    (tester) async {
      final controller = await mount(tester);
      final oldTask = _task('old-shutdown', action: NodePowerAction.shutdown);
      controller.publish(oldTask);
      await _animate(tester);
      controller.publish(oldTask.copyWith(stage: NodePowerStage.completed));
      await _animate(tester);
      await tester.tap(find.byTooltip('收起任务，继续在后台执行'));
      await _animate(tester);

      controller.publish(
        _task('new-shutdown', action: NodePowerAction.shutdown),
      );
      await _animate(tester);
      await tester.pump(const Duration(seconds: 2));
      await _animate(tester);
      expect(find.byType(NodePowerTaskPanel), findsOneWidget);
      expect(
        tester
            .widget<NodePowerTaskPanel>(find.byType(NodePowerTaskPanel))
            .task
            .id,
        'new-shutdown',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'shutdown completion does not dismiss another route above its sheet',
    (tester) async {
      final controller = await mount(tester);
      final task = _task('shutdown-covered', action: NodePowerAction.shutdown);
      controller.publish(task);
      await _animate(tester);
      controller.publish(task.copyWith(stage: NodePowerStage.completed));
      await _animate(tester);
      final context = tester.element(find.byType(NodePowerTaskPanel));
      showDialog<void>(
        context: context,
        builder: (context) => const AlertDialog(title: Text('保留此对话框')),
      );
      await _animate(tester);
      await tester.pump(const Duration(seconds: 2));
      await _animate(tester);
      expect(find.text('保留此对话框'), findsOneWidget);
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final (action, stage) in [
    (NodePowerAction.reboot, NodePowerStage.completed),
    (NodePowerAction.shutdown, NodePowerStage.failed),
    (NodePowerAction.shutdown, NodePowerStage.unconfirmed),
  ]) {
    testWidgets('${action.name} ${stage.name} keeps its task sheet open', (
      tester,
    ) async {
      final controller = await mount(tester);
      final task = _task('keep-open', action: action);
      controller.publish(task);
      await _animate(tester);
      controller.publish(task.copyWith(stage: stage));
      await _animate(tester);
      await tester.pump(const Duration(seconds: 2));
      await _animate(tester);
      expect(find.byType(NodePowerTaskPanel), findsOneWidget);
      expect(
        tester
            .widget<NodePowerTaskPanel>(find.byType(NodePowerTaskPanel))
            .task
            .stage,
        stage,
      );
      expect(tester.takeException(), isNull);
    });
  }
}

class _TaskNavigationController extends AppController {
  _TaskNavigationController()
    : super(
        store: ConnectionStore(
          metadataStore: _MemoryStore(),
          secretStore: _MemoryStore(),
        ),
      );

  final List<NodePowerTaskViewModel> _tasks = [];
  final _profile = ConnectionProfile(
    id: 'demo',
    name: '测试集群',
    host: 'pve.example.test',
    username: 'tester',
    realm: 'pve',
  );

  void publish(NodePowerTaskViewModel task) {
    _tasks.removeWhere((item) => item.id == task.id);
    _tasks.insert(0, task);
    notifyListeners();
  }

  @override
  List<NodePowerTaskViewModel> get nodePowerTasks => List.unmodifiable(_tasks);

  @override
  String? get latestNodePowerTaskId => _tasks.firstOrNull?.id;

  @override
  NodePowerTaskViewModel? nodePowerTaskById(String id) =>
      _tasks.where((task) => task.id == id).firstOrNull;

  @override
  List<ConnectionProfile> get profiles => [_profile];

  @override
  bool get isInitializing => false;

  @override
  PaneStateViewModel get resourcesPaneState => const PaneStateViewModel();

  @override
  PaneStateViewModel get nodesPaneState => const PaneStateViewModel();
}

class _MemoryStore implements ProfileMetadataStore, SecretStore {
  @override
  Future<String?> read(String key) async => null;
  @override
  Future<void> write(String key, String value) async {}
  @override
  Future<void> delete(String key) async {}
}
