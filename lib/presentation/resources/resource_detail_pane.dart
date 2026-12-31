import 'package:pve_manager/app/l10n.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../app/app_controller.dart';
import '../../core/errors/pve_exception.dart';
import '../widgets/adaptive_master_detail.dart';
import '../widgets/workbench_controls.dart';

import '../theme/pve_theme.dart';
import '../view_models.dart';
import '../widgets/feedback_views.dart';
import '../widgets/inventory_widgets.dart';
import '../widgets/pve_icon.dart';
import '../widgets/status_badge.dart';

part 'workbench.dart';

class ResourceDetailPane extends StatelessWidget {
  const ResourceDetailPane({
    super.key,
    required this.resource,
    this.controller,
    this.onBack,
    this.onStart,
    this.onShutdown,
    this.onReboot,
    this.onOpenConsole,
  });

  final ResourceViewModel? resource;
  final AppController? controller;
  final VoidCallback? onBack;
  final ResourceAction? onStart;
  final ResourceAction? onShutdown;
  final ResourceAction? onReboot;
  final ResourceAction? onOpenConsole;

  @override
  Widget build(BuildContext context) {
    final current = resource;
    if (current == null) {
      return const PaneStateView(
        state: PaneStateViewModel.empty(
          title: '选择资源',
          message: '从列表中选择一台虚拟机或容器查看详情。',
        ),
      );
    }
    return _Workbench(
      key: ValueKey((current.id, current.nodeName)),
      controller: controller,
      resource: current,
      pane: this,
    );
  }
}

class _ResourceMetrics extends StatelessWidget {
  const _ResourceMetrics({required this.resource});
  final ResourceViewModel resource;
  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: InventoryMetric(
            label: 'CPU',
            value: normalizedProgress(resource.cpuUsage) == null
                ? '—'
                : '${(normalizedProgress(resource.cpuUsage)! * 100).toStringAsFixed(1)}%',
            description: (resource.cores ?? 0) > 0
                ? '${resource.cores} 核 · 实时使用率'
                : '实时使用率',
            progress: resource.cpuUsage,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: InventoryMetric(
            label: '内存',
            value: formatPercent(
              memoryFraction(
                resource.memoryUsedBytes,
                resource.memoryTotalBytes,
              ),
            ),
            description:
                resource.memoryTotalBytes == null ||
                    resource.memoryTotalBytes! <= 0
                ? '总容量未知'
                : '共 ${formatMemoryCapacity(resource.memoryTotalBytes!)}',
            progress: memoryFraction(
              resource.memoryUsedBytes,
              resource.memoryTotalBytes,
            ),
            secondary: true,
          ),
        ),
      ],
    ),
  );
}

class _ActionBar extends StatelessWidget {
  const _ActionBar({
    required this.resource,
    required this.onStart,
    required this.onShutdown,
    required this.onReboot,
    required this.onOpenConsole,
  });
  final ResourceViewModel resource;
  final ResourceAction? onStart;
  final ResourceAction? onShutdown;
  final ResourceAction? onReboot;
  final ResourceAction? onOpenConsole;
  @override
  Widget build(BuildContext context) {
    final canPower = resource.capabilities.canPower && !resource.isBusy;
    final canStop = canPower && resource.isRunning;
    final canConsole =
        resource.capabilities.canConsole &&
        resource.isRunning &&
        !resource.isBusy;
    final start = resource.status == ResourceStatus.stopped;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          style: inventoryPrimaryButtonStyle().copyWith(
            minimumSize: const WidgetStatePropertyAll(Size(0, 46)),
          ),
          onPressed: start
              ? (canPower && onStart != null ? () => onStart!(resource) : null)
              : (canConsole && onOpenConsole != null
                    ? () => onOpenConsole!(resource)
                    : null),
          icon: resource.activeAction == ResourcePowerAction.start
              ? const _ButtonSpinner()
              : PveIcon(
                  start ? PveIconName.power : PveIconName.terminal,
                  size: 19,
                ),
          label: Text(
            tr(
              start
                  ? '开机'
                  : resource.kind == ResourceKind.qemu
                  ? '打开控制台'
                  : '打开终端',
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                style: inventorySecondaryButtonStyle().copyWith(
                  minimumSize: const WidgetStatePropertyAll(Size(0, 42)),
                  padding: const WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: 6),
                  ),
                ),
                onPressed: canStop && onShutdown != null
                    ? () => _confirmPowerAction(
                        context,
                        title: '关闭 ${resource.name}？',
                        message:
                            '所属主机：${resource.connectionName} · 节点 ${resource.nodeName} · ${resource.kind == ResourceKind.qemu ? 'VM' : 'CT'} ${resource.guestId} · ${resource.name}\n将向客户机发送正常关机请求。',
                        confirmLabel: '正常关机',
                        icon: PveIconName.power,
                        action: () => onShutdown!(resource),
                      )
                    : null,
                child: InventoryButtonContent(
                  icon: resource.activeAction == ResourcePowerAction.shutdown
                      ? const _ButtonSpinner()
                      : const PveIcon(PveIconName.power, size: 17),
                  label: '正常关机',
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton(
                style: inventorySecondaryButtonStyle().copyWith(
                  minimumSize: const WidgetStatePropertyAll(Size(0, 42)),
                  padding: const WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: 6),
                  ),
                ),
                onPressed: canStop && onReboot != null
                    ? () => _confirmPowerAction(
                        context,
                        title: '重启 ${resource.name}？',
                        message:
                            '所属主机：${resource.connectionName} · 节点 ${resource.nodeName} · ${resource.kind == ResourceKind.qemu ? 'VM' : 'CT'} ${resource.guestId} · ${resource.name}\n将向客户机发送正常重启请求。',
                        confirmLabel: '重启',
                        icon: PveIconName.rotateCw,
                        action: () => onReboot!(resource),
                      )
                    : null,
                child: InventoryButtonContent(
                  icon: resource.activeAction == ResourcePowerAction.reboot
                      ? const _ButtonSpinner()
                      : const PveIcon(PveIconName.rotateCw, size: 17),
                  label: '重启',
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ButtonSpinner extends StatelessWidget {
  const _ButtonSpinner();

  @override
  Widget build(BuildContext context) {
    return const SizedBox.square(
      dimension: 18,
      child: CircularProgressIndicator(strokeWidth: 2),
    );
  }
}

Future<void> _confirmPowerAction(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  required PveIconName icon,
  required UiAction action,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(tr(title)),
      content: Text(tr(message)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(tr('取消')),
        ),
        FilledButton.icon(
          onPressed: () => Navigator.pop(context, true),
          icon: PveIcon(icon, size: 17),
          label: Text(tr(confirmLabel)),
        ),
      ],
    ),
  );
  if (confirmed == true) await action();
}
