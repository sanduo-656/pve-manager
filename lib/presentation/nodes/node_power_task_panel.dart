import 'package:pve_manager/app/l10n.dart';
import 'package:flutter/material.dart';

import '../theme/pve_theme.dart';
import '../view_models.dart';
import 'node_power_task.dart';

String nodePowerStageLabel(NodePowerTaskViewModel task) => switch (task.stage) {
  NodePowerStage.preparing => '正在检查状态',
  NodePowerStage.stoppingGuests => '正在关闭虚拟机 / 容器',
  NodePowerStage.sendingCommand =>
    task.action == NodePowerAction.shutdown ? '正在提交物理机关机命令' : '正在提交物理机重启命令',
  NodePowerStage.waitingOffline => '正在等待物理机离线',
  NodePowerStage.waitingOnline => '正在等待物理机重新上线',
  NodePowerStage.completed =>
    task.action == NodePowerAction.shutdown ? '已确认节点离线' : '已确认节点重新上线',
  NodePowerStage.failed => '任务失败',
  NodePowerStage.unconfirmed => '结果待确认',
};

Color _taskColor(BuildContext context, NodePowerTaskViewModel task) =>
    switch (task.stage) {
      NodePowerStage.completed => PveTheme.onlineText,
      NodePowerStage.failed => Theme.of(context).colorScheme.error,
      NodePowerStage.unconfirmed => PveTheme.warnText,
      _ => PveTheme.primaryBlue,
    };

IconData _taskIcon(NodePowerTaskViewModel task) => switch (task.stage) {
  NodePowerStage.completed => Icons.check_circle_outline,
  NodePowerStage.failed => Icons.error_outline,
  NodePowerStage.unconfirmed => Icons.help_outline,
  _ =>
    task.action == NodePowerAction.shutdown
        ? Icons.power_settings_new
        : Icons.restart_alt,
};

/// A persistent entry into current and recent host power tasks.
class NodePowerTaskBar extends StatelessWidget {
  const NodePowerTaskBar({
    required this.tasks,
    required this.onOpen,
    super.key,
  });

  final List<NodePowerTaskViewModel> tasks;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    if (tasks.isEmpty) return const SizedBox.shrink();
    final task =
        tasks.where((task) => task.isActive).firstOrNull ?? tasks.first;
    final activeCount = tasks.where((task) => task.isActive).length;
    final color = _taskColor(context, task);
    return Material(
      key: const ValueKey('node-power-task-bar'),
      color: Theme.of(context).colorScheme.surface,
      child: InkWell(
        onTap: () => onOpen(task.id),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              if (task.isActive)
                SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: color,
                  ),
                )
              else
                Icon(_taskIcon(task), color: color, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      tr(
                        '${task.connectionName} · ${task.nodeName} · ${task.action == NodePowerAction.shutdown ? '关机任务' : '重启任务'}',
                      ),
                      style: PveTheme.text(13, 19, weight: FontWeight.w600),
                    ),
                    Text(
                      tr(
                        '${nodePowerStageLabel(task)}${activeCount > 1 ? ' · $activeCount 项进行中' : ''}',
                      ),
                      style: PveTheme.text(11, 16, color: color),
                    ),
                  ],
                ),
              ),
              if (tasks.length > 1)
                PopupMenuButton<String>(
                  tooltip: tr('其他宿主机任务'),
                  onSelected: onOpen,
                  itemBuilder: (context) => [
                    for (final item in tasks)
                      PopupMenuItem(
                        value: item.id,
                        child: Text(
                          tr(
                            '${item.connectionName} · ${item.nodeName} · ${nodePowerStageLabel(item)}',
                          ),
                        ),
                      ),
                  ],
                  icon: const Icon(Icons.history),
                )
              else
                const Padding(
                  padding: EdgeInsets.only(left: 8),
                  child: Icon(Icons.expand_less),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Task content is independent of the controller, allowing its evidence to be
/// rendered equally in a live sheet and in widget tests.
class NodePowerTaskPanel extends StatelessWidget {
  const NodePowerTaskPanel({
    required this.task,
    required this.onCollapse,
    super.key,
  });

  final NodePowerTaskViewModel task;
  final VoidCallback onCollapse;

  @override
  Widget build(BuildContext context) {
    final color = _taskColor(context, task);
    return Material(
      key: ValueKey('node-power-task-panel-${task.id}'),
      color: Theme.of(context).colorScheme.surface,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 12, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr(
                            task.action == NodePowerAction.shutdown
                                ? '宿主机关机任务'
                                : '宿主机重启任务',
                          ),
                          style: PveTheme.text(20, 29, weight: FontWeight.w700),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          tr('${task.nodeName} · ${task.connectionName}'),
                          style: PveTheme.text(
                            12,
                            18,
                            color: PveTheme.secondaryText,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: tr('收起任务，继续在后台执行'),
                    onPressed: onCollapse,
                    icon: const Icon(Icons.keyboard_arrow_down),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: SingleChildScrollView(
                key: const ValueKey('node-power-task-scroll'),
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: .07),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(_taskIcon(task), size: 22, color: color),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Semantics(
                                  liveRegion: true,
                                  child: Text(
                                    tr(nodePowerStageLabel(task)),
                                    style: PveTheme.text(
                                      14,
                                      21,
                                      weight: FontWeight.w600,
                                      color: color,
                                    ),
                                  ),
                                ),
                                if (task.message case final message?) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    tr(message),
                                    style: PveTheme.text(12, 18),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    _TaskStages(task: task),
                    const SizedBox(height: 20),
                    Text(
                      tr(
                        '虚拟机 / 容器 · 已确认停止 ${task.stoppedGuestCount} / ${task.guests.length}',
                      ),
                      style: PveTheme.text(14, 21, weight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    if (task.guests.isEmpty)
                      Text(
                        tr(
                          task.stage == NodePowerStage.preparing
                              ? '正在读取此节点上的虚拟机和容器。'
                              : task.stage == NodePowerStage.failed ||
                                    task.stage == NodePowerStage.unconfirmed
                              ? '未能确认此节点上的虚拟机和容器清单。'
                              : '没有需要关闭的虚拟机或容器。',
                        ),
                        style: PveTheme.text(
                          12,
                          18,
                          color: PveTheme.secondaryText,
                        ),
                      )
                    else
                      for (final guest in task.guests) _GuestRow(guest: guest),
                    if (task.logs.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        childrenPadding: const EdgeInsets.only(bottom: 8),
                        title: Text(
                          tr('任务日志（${task.logs.length}）'),
                          style: PveTheme.text(13, 20, weight: FontWeight.w600),
                        ),
                        children: [
                          Align(
                            alignment: Alignment.centerLeft,
                            child: SelectableText(
                              task.logs.join('\n'),
                              style: PveTheme.text(
                                11,
                                17,
                                color: PveTheme.secondaryText,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (task.stage == NodePowerStage.unconfirmed) ...[
                      const SizedBox(height: 14),
                      Text(
                        tr(
                          task.action == NodePowerAction.shutdown
                              ? '连接中断不能证明物理机已关机。已保留最后进度，请恢复连接后确认结果。'
                              : '连接中断无法确认物理机已完成重启。已保留最后进度，请恢复连接后确认结果。',
                        ),
                        style: PveTheme.text(12, 18, color: PveTheme.warnText),
                      ),
                    ],
                    const SizedBox(height: 14),
                    Text(
                      tr('收起面板不会取消已提交的任务。'),
                      style: PveTheme.text(
                        11,
                        17,
                        color: PveTheme.secondaryText,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TaskStages extends StatelessWidget {
  const _TaskStages({required this.task});
  final NodePowerTaskViewModel task;

  @override
  Widget build(BuildContext context) {
    final attention =
        task.stage == NodePowerStage.failed ||
        task.stage == NodePowerStage.unconfirmed;
    final currentStep = switch (attention ? task.lastActiveStage : task.stage) {
      NodePowerStage.preparing => 0,
      NodePowerStage.stoppingGuests => 1,
      NodePowerStage.sendingCommand || NodePowerStage.waitingOffline => 2,
      NodePowerStage.waitingOnline => 3,
      NodePowerStage.completed => 4,
      NodePowerStage.failed || NodePowerStage.unconfirmed => -1,
      null => -1,
    };
    final labels = [
      '检查节点状态和权限',
      '关闭虚拟机和容器',
      task.action == NodePowerAction.shutdown ? '关闭物理机，等待离线' : '提交物理机重启命令',
      if (task.action == NodePowerAction.reboot) '等待物理机重新上线',
    ];
    return Column(
      children: [
        for (var index = 0; index < labels.length; index++)
          Padding(
            padding: EdgeInsets.only(
              bottom: index == labels.length - 1 ? 0 : 12,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox.square(
                  dimension: 22,
                  child: currentStep > index
                      ? Icon(
                          Icons.check_circle,
                          color: PveTheme.onlineText,
                          size: 22,
                        )
                      : currentStep == index && attention
                      ? Icon(
                          task.stage == NodePowerStage.failed
                              ? Icons.error_outline
                              : Icons.help_outline,
                          color: _taskColor(context, task),
                          size: 22,
                        )
                      : currentStep == index
                      ? const Padding(
                          padding: EdgeInsets.all(2),
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(
                          Icons.radio_button_unchecked,
                          size: 22,
                          color: Theme.of(context).colorScheme.outline,
                        ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    tr(labels[index]),
                    style: PveTheme.text(
                      12,
                      20,
                      weight: currentStep == index
                          ? FontWeight.w600
                          : FontWeight.w400,
                      color: currentStep >= index
                          ? PveTheme.textColor
                          : PveTheme.secondaryText,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _GuestRow extends StatelessWidget {
  const _GuestRow({required this.guest});
  final NodePowerGuestViewModel guest;

  @override
  Widget build(BuildContext context) {
    final label = switch (guest.status) {
      GuestShutdownStatus.waiting => '等待关闭',
      GuestShutdownStatus.shuttingDown => '正在关闭',
      GuestShutdownStatus.stopped => '已停止',
      GuestShutdownStatus.unknown => '状态待确认',
      GuestShutdownStatus.failed => '关闭失败',
    };
    final color = switch (guest.status) {
      GuestShutdownStatus.stopped => PveTheme.onlineText,
      GuestShutdownStatus.shuttingDown => PveTheme.primaryBlue,
      GuestShutdownStatus.failed => Theme.of(context).colorScheme.error,
      GuestShutdownStatus.unknown => PveTheme.warnText,
      _ => PveTheme.secondaryText,
    };
    return Container(
      key: ValueKey('node-power-guest-${guest.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            guest.kind == ResourceKind.qemu
                ? Icons.computer
                : Icons.inventory_2_outlined,
            size: 20,
            color: PveTheme.secondaryText,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  guest.name,
                  style: PveTheme.text(13, 19, weight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(
                  tr(
                    '${guest.kind == ResourceKind.qemu ? 'VM' : 'CT'} ${guest.guestId} · $label',
                  ),
                  style: PveTheme.text(11, 17, color: color),
                ),
                if (guest.detail case final detail?) ...[
                  const SizedBox(height: 2),
                  Text(
                    tr(detail),
                    style: PveTheme.text(11, 17, color: PveTheme.secondaryText),
                  ),
                ],
              ],
            ),
          ),
          if (guest.status == GuestShutdownStatus.shuttingDown)
            const Padding(
              padding: EdgeInsets.only(left: 8, top: 2),
              child: SizedBox.square(
                dimension: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else if (guest.status == GuestShutdownStatus.stopped)
            Icon(
              Icons.check_circle_outline,
              size: 18,
              color: PveTheme.onlineText,
            ),
        ],
      ),
    );
  }
}
