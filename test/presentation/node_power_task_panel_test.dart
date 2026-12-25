import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/presentation/nodes/node_power_task.dart';
import 'package:pve_manager/presentation/nodes/node_power_task_panel.dart';
import 'package:pve_manager/presentation/theme/pve_theme.dart';
import 'package:pve_manager/presentation/view_models.dart';

NodePowerTaskViewModel _task({
  NodePowerStage stage = NodePowerStage.stoppingGuests,
  NodePowerAction action = NodePowerAction.shutdown,
  List<NodePowerGuestViewModel>? guests,
}) => NodePowerTaskViewModel(
  id: 'task-a',
  nodeId: 'connection-a:node:pve-a',
  connectionId: 'connection-a',
  connectionName: '测试集群',
  nodeName: 'pve-a',
  action: action,
  stage: stage,
  startedAt: DateTime(2026, 12, 3, 17),
  updatedAt: DateTime(2026, 12, 3, 17, 1),
  guests:
      guests ??
      [
        const NodePowerGuestViewModel(
          id: 'qemu:100',
          name: '虚拟机一',
          guestId: '100',
          kind: ResourceKind.qemu,
          status: GuestShutdownStatus.stopped,
        ),
        const NodePowerGuestViewModel(
          id: 'lxc:200',
          name: '数据库容器',
          guestId: '200',
          kind: ResourceKind.lxc,
          status: GuestShutdownStatus.shuttingDown,
          detail: '关机请求已提交，等待停止。',
        ),
      ],
  message: stage == NodePowerStage.unconfirmed ? '命令已发送，连接中断，等待确认节点状态。' : null,
  logs: const ['已读取节点上的来宾清单。', '已提交正常关机任务。'],
);

Widget _app(Widget child, {double textScale = 1}) => MaterialApp(
  theme: PveTheme.light(),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: TextScaler.linear(textScale)),
    child: child!,
  ),
  home: Scaffold(body: child),
);

void main() {
  testWidgets('shows each guest and actual progress without a percentage', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(NodePowerTaskPanel(task: _task(), onCollapse: () {})),
    );

    expect(find.textContaining('关机任务'), findsOneWidget);
    expect(find.text('虚拟机一'), findsOneWidget);
    expect(find.text('VM 100 · 已停止'), findsOneWidget);
    expect(find.text('CT 200 · 正在关闭'), findsOneWidget);
    expect(find.text('虚拟机 / 容器 · 已确认停止 1 / 2'), findsOneWidget);
    expect(find.textContaining('%'), findsNothing);
    expect(find.text('关闭物理机，等待离线'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('retains unconfirmed results and does not claim completion', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        NodePowerTaskPanel(
          task: _task(stage: NodePowerStage.unconfirmed),
          onCollapse: () {},
        ),
      ),
    );

    expect(find.text('结果待确认'), findsOneWidget);
    expect(find.textContaining('不能证明物理机已关机'), findsOneWidget);
    expect(find.text('已确认节点离线'), findsNothing);
    expect(find.text('VM 100 · 已停止'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'reboot panel waits for reconnection and updates to confirmed completion',
    (tester) async {
      final task = _task(
        stage: NodePowerStage.waitingOnline,
        action: NodePowerAction.reboot,
      );
      await tester.pumpWidget(
        _app(NodePowerTaskPanel(task: task, onCollapse: () {})),
      );
      expect(find.textContaining('重启任务'), findsOneWidget);
      expect(find.text('正在等待物理机重新上线'), findsOneWidget);
      expect(find.text('提交物理机重启命令'), findsOneWidget);
      expect(find.text('重启物理机，等待离线'), findsNothing);
      expect(find.text('已确认节点重新上线'), findsNothing);

      await tester.pumpWidget(
        _app(
          NodePowerTaskPanel(
            task: task.copyWith(stage: NodePowerStage.completed),
            onCollapse: () {},
          ),
        ),
      );
      expect(find.text('已确认节点重新上线'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('collapse leaves the task available through the persistent bar', (
    tester,
  ) async {
    var collapses = 0;
    String? opened;
    final task = _task();
    await tester.pumpWidget(
      _app(
        Column(
          children: [
            Expanded(
              child: NodePowerTaskPanel(
                task: task,
                onCollapse: () => collapses++,
              ),
            ),
            NodePowerTaskBar(tasks: [task], onOpen: (id) => opened = id),
          ],
        ),
      ),
    );

    await tester.tap(find.byTooltip('收起任务，继续在后台执行'));
    expect(collapses, 1);
    await tester.tap(find.byKey(const ValueKey('node-power-task-bar')));
    expect(opened, 'task-a');
    expect(task.isActive, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'large text and a long guest list scroll in a narrow phone window',
    (tester) async {
      tester.view.physicalSize = const Size(320, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final guests = List.generate(
        25,
        (index) => NodePowerGuestViewModel(
          id: 'qemu:$index',
          name: '业务虚拟机名称很长 $index',
          guestId: '$index',
          kind: ResourceKind.qemu,
          status: index == 24
              ? GuestShutdownStatus.failed
              : GuestShutdownStatus.stopped,
        ),
      );
      await tester.pumpWidget(
        _app(
          NodePowerTaskPanel(
            task: _task(guests: guests),
            onCollapse: () {},
          ),
          textScale: 2,
        ),
      );
      expect(tester.takeException(), isNull);
      await tester.drag(
        find.byKey(const ValueKey('node-power-task-scroll')),
        const Offset(0, -10000),
      );
      await tester.pump();
      expect(find.text('VM 24 · 关闭失败').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('multiple host tasks can be reopened from history', (
    tester,
  ) async {
    String? opened;
    final current = _task();
    final oldTask = NodePowerTaskViewModel(
      id: 'task-b',
      nodeId: 'node-b',
      connectionId: 'connection-a',
      connectionName: '测试集群',
      nodeName: 'pve-b',
      action: NodePowerAction.reboot,
      stage: NodePowerStage.completed,
      startedAt: current.startedAt,
      updatedAt: current.updatedAt,
    );
    await tester.pumpWidget(
      _app(
        Align(
          alignment: Alignment.bottomCenter,
          child: NodePowerTaskBar(
            tasks: [current, oldTask],
            onOpen: (id) => opened = id,
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('其他宿主机任务'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.textContaining('测试集群 · pve-b'));
    await tester.pump();
    expect(opened, 'task-b');
    expect(tester.takeException(), isNull);
  });
}
