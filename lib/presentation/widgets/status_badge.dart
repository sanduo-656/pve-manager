import 'package:flutter/material.dart';

import '../theme/pve_theme.dart';
import '../view_models.dart';
import 'inventory_widgets.dart';

class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.compact = false,
    this.backgroundColor,
    this.dotColor,
    this.spinning = false,
  });
  final String label;
  final Color color;
  final IconData? icon;
  final bool compact;
  final Color? backgroundColor;
  final Color? dotColor;
  final bool spinning;

  @override
  Widget build(BuildContext context) {
    final indicator = spinning
        ? SizedBox.square(
            dimension: 8,
            child: CircularProgressIndicator(
              strokeWidth: 1.5,
              valueColor: AlwaysStoppedAnimation<Color>(dotColor ?? color),
            ),
          )
        : Container(
            width: compact ? 5.5 : 6,
            height: compact ? 5.5 : 6,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: dotColor ?? color,
            ),
          );
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        indicator,
        const SizedBox(width: 5),
        Text(
          label,
          style: inventoryText(
            compact ? 11 : 11,
            color: color,
            weight: FontWeight.w600,
          ),
        ),
      ],
    );
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 9,
        vertical: compact ? 3 : 4,
      ),
      decoration: BoxDecoration(
        color: backgroundColor ?? color.withValues(alpha: .1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: content,
    );
  }
}

class ResourceStatusBadge extends StatelessWidget {
  const ResourceStatusBadge(this.status, {super.key, this.compact = false});
  final ResourceStatus status;
  final bool compact;
  @override
  Widget build(BuildContext context) => switch (status) {
    ResourceStatus.running => StatusBadge(
      label: '运行中',
      color: PveTheme.onlineText,
      dotColor: PveTheme.onlineDot,
      backgroundColor: PveTheme.onlineSoft,
      compact: compact,
    ),
    ResourceStatus.stopped => StatusBadge(
      label: '已关机',
      color: PveTheme.bodyText,
      dotColor: PveTheme.hintText,
      backgroundColor: PveTheme.subtleSurface,
      compact: compact,
    ),
    ResourceStatus.paused => StatusBadge(
      label: '已暂停',
      color: PveTheme.warnText,
      dotColor: PveTheme.warnDot,
      backgroundColor: PveTheme.warnSoft,
      compact: compact,
    ),
    ResourceStatus.unknown => StatusBadge(
      label: '待确认',
      color: PveTheme.warnText,
      dotColor: PveTheme.warnDot,
      backgroundColor: PveTheme.warnSoft,
      compact: compact,
    ),
  };
}

class NodeStatusBadge extends StatelessWidget {
  const NodeStatusBadge(this.status, {super.key, this.compact = false});
  final NodeStatus status;
  final bool compact;
  @override
  Widget build(BuildContext context) => switch (status) {
    NodeStatus.online => StatusBadge(
      label: '在线',
      color: PveTheme.onlineText,
      dotColor: PveTheme.onlineDot,
      backgroundColor: PveTheme.onlineSoft,
      compact: compact,
    ),
    NodeStatus.offline => StatusBadge(
      label: '离线',
      color: PveTheme.offlineText,
      dotColor: PveTheme.offlineDot,
      backgroundColor: PveTheme.offlineSoft,
      compact: compact,
    ),
    NodeStatus.unknown => StatusBadge(
      label: '待确认',
      color: PveTheme.warnText,
      dotColor: PveTheme.warnDot,
      backgroundColor: PveTheme.warnSoft,
      compact: compact,
    ),
  };
}

class ConnectionStatusBadge extends StatelessWidget {
  const ConnectionStatusBadge(this.status, {super.key});
  final ConnectionStatus status;
  @override
  Widget build(BuildContext context) => switch (status) {
    ConnectionStatus.connected => const StatusBadge(
      label: '已连接',
      color: PveTheme.onlineText,
      dotColor: PveTheme.onlineDot,
      backgroundColor: PveTheme.onlineSoft,
    ),
    ConnectionStatus.checking => const StatusBadge(
      label: '检测中',
      color: PveTheme.infoText,
      dotColor: PveTheme.infoDot,
      backgroundColor: PveTheme.infoSoft,
      spinning: true,
    ),
    ConnectionStatus.reconnecting => const StatusBadge(
      label: '重连中',
      color: PveTheme.infoText,
      dotColor: PveTheme.infoDot,
      backgroundColor: PveTheme.infoSoft,
      spinning: true,
    ),
    ConnectionStatus.authenticationRequired => const StatusBadge(
      label: '需登录',
      color: PveTheme.warnText,
      dotColor: PveTheme.warnDot,
      backgroundColor: PveTheme.warnSoft,
    ),
    ConnectionStatus.networkUnavailable => const StatusBadge(
      label: '离线',
      color: PveTheme.offlineText,
      dotColor: PveTheme.offlineDot,
      backgroundColor: PveTheme.offlineSoft,
    ),
    ConnectionStatus.certificateRequired => const StatusBadge(
      label: '证书待确认',
      color: PveTheme.warnText,
      dotColor: PveTheme.warnDot,
      backgroundColor: PveTheme.warnSoft,
    ),
    ConnectionStatus.error => const StatusBadge(
      label: '异常',
      color: PveTheme.offlineText,
      dotColor: PveTheme.offlineDot,
      backgroundColor: PveTheme.offlineSoft,
    ),
    ConnectionStatus.unknown => const StatusBadge(
      label: '未检测',
      color: PveTheme.secondaryText,
      dotColor: PveTheme.hintText,
      backgroundColor: PveTheme.subtleSurface,
    ),
  };
}

class CertificateStatusBadge extends StatelessWidget {
  const CertificateStatusBadge(this.status, {super.key});
  final CertificateStatus status;
  @override
  Widget build(BuildContext context) => switch (status) {
    CertificateStatus.systemTrusted => const StatusBadge(
      label: '系统信任',
      color: PveTheme.onlineText,
      dotColor: PveTheme.onlineDot,
      backgroundColor: PveTheme.onlineSoft,
    ),
    CertificateStatus.pinned => const StatusBadge(
      label: '指纹已固定',
      color: PveTheme.infoText,
      dotColor: PveTheme.infoDot,
      backgroundColor: PveTheme.infoSoft,
    ),
    CertificateStatus.untrusted => const StatusBadge(
      label: '未信任',
      color: PveTheme.warnText,
      dotColor: PveTheme.warnDot,
      backgroundColor: PveTheme.warnSoft,
    ),
    CertificateStatus.changed => const StatusBadge(
      label: '证书已变化',
      color: PveTheme.offlineText,
      dotColor: PveTheme.offlineDot,
      backgroundColor: PveTheme.offlineSoft,
    ),
    CertificateStatus.unknown => const StatusBadge(
      label: '未检测',
      color: PveTheme.secondaryText,
      dotColor: PveTheme.hintText,
      backgroundColor: PveTheme.subtleSurface,
    ),
  };
}
