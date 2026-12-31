import 'package:pve_manager/app/l10n.dart';
import 'package:flutter/material.dart';

import '../theme/pve_theme.dart';
import '../view_models.dart';
import '../widgets/feedback_views.dart';
import '../widgets/inventory_widgets.dart';
import '../widgets/pve_icon.dart';
import '../widgets/status_badge.dart';

enum _HostStatusFilter { all, online, attention }

class ConnectionsPane extends StatefulWidget {
  const ConnectionsPane({
    super.key,
    required this.connections,
    required this.onAdd,
    this.state = const PaneStateViewModel(),
    this.partialErrors = const [],
    this.onStateAction,
    this.onRetryPartialErrors,
    this.onEdit,
    this.onDelete,
    this.onTest,
    this.onRelogin,
    this.onRename,
    this.versionText,
    this.preferences,
  });

  final List<ConnectionViewModel> connections;
  final UiAction onAdd;
  final PaneStateViewModel state;
  final List<ScopedErrorViewModel> partialErrors;
  final UiAction? onStateAction;
  final UiAction? onRetryPartialErrors;
  final ConnectionAction? onEdit;
  final ConnectionAction? onDelete;
  final ConnectionAction? onTest;
  final ConnectionAction? onRelogin;
  final ConnectionAction? onRename;
  final String? versionText;
  final Widget? preferences;

  @override
  State<ConnectionsPane> createState() => _ConnectionsPaneState();
}

class _ConnectionsPaneState extends State<ConnectionsPane> {
  _HostStatusFilter _filter = _HostStatusFilter.all;

  @override
  Widget build(BuildContext context) {
    final connections = widget.connections;
    final onlineCount = connections
        .where((item) => item.status == ConnectionStatus.connected)
        .length;
    final reconnectingCount = connections
        .where(
          (item) =>
              item.status == ConnectionStatus.reconnecting ||
              item.status == ConnectionStatus.checking,
        )
        .length;
    final attentionCount = connections
        .where((item) => item.status != ConnectionStatus.connected)
        .length;
    final visible = connections.where((item) {
      return switch (_filter) {
        _HostStatusFilter.all => true,
        _HostStatusFilter.online => item.status == ConnectionStatus.connected,
        _HostStatusFilter.attention =>
          item.status != ConnectionStatus.connected,
      };
    }).toList();

    final summaryParts = <String>[
      if (onlineCount > 0) '$onlineCount 台已连接',
      if (reconnectingCount > 0) '$reconnectingCount 台重连中',
      if (attentionCount - reconnectingCount > 0)
        '${attentionCount - reconnectingCount} 台待处理',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final heading = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr(
                      connections.isEmpty
                          ? '尚未添加主机'
                          : '${connections.length} 条连接入口',
                    ),
                    style: inventoryText(
                      14,
                      weight: FontWeight.w700,
                      color: PveTheme.textColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    tr(
                      summaryParts.isEmpty
                          ? '添加 Proxmox VE 服务器后即可统一管理'
                          : summaryParts.join(' · '),
                    ),
                    style: inventoryText(11.5, color: PveTheme.secondaryText),
                  ),
                ],
              );
              final addButton = FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: PveTheme.solid,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  textStyle: inventoryText(12.5, weight: FontWeight.w600),
                ),
                onPressed: () => widget.onAdd(),
                icon: const PveIcon(
                  PveIconName.plus,
                  size: 16,
                  color: Colors.white,
                ),
                label: Text(tr('新增主机')),
              );
              if (constraints.maxWidth < 300 ||
                  MediaQuery.textScalerOf(context).scale(1) > 1.3) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [heading, const SizedBox(height: 12), addButton],
                );
              }
              return Row(
                children: [
                  Expanded(child: heading),
                  const SizedBox(width: 12),
                  addButton,
                ],
              );
            },
          ),
        ),
        if (connections.length >= 4)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _FilterChip(
                    label: '全部 · ${connections.length}',
                    selected: _filter == _HostStatusFilter.all,
                    onTap: () =>
                        setState(() => _filter = _HostStatusFilter.all),
                  ),
                  const SizedBox(width: 8),
                  _FilterChip(
                    label: '在线 · $onlineCount',
                    selected: _filter == _HostStatusFilter.online,
                    onTap: () =>
                        setState(() => _filter = _HostStatusFilter.online),
                  ),
                  const SizedBox(width: 8),
                  _FilterChip(
                    label: '异常 · $attentionCount',
                    selected: _filter == _HostStatusFilter.attention,
                    onTap: () =>
                        setState(() => _filter = _HostStatusFilter.attention),
                  ),
                ],
              ),
            ),
          ),
        if (widget.partialErrors.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: PartialErrorBanner(
              errors: widget.partialErrors,
              onRetry: widget.onRetryPartialErrors,
            ),
          ),
        Expanded(
          child: !widget.state.showsContent
              ? PaneStateView(
                  state: widget.state,
                  onAction: widget.onStateAction,
                )
              : connections.isEmpty
              ? ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  children: [
                    PaneStateView(
                      state: const PaneStateViewModel(
                        status: PaneStatus.empty,
                        title: '还没有 PVE 连接',
                        message: '添加第一个服务器连接后即可查看和管理资源。',
                        actionLabel: '新增连接',
                      ),
                      onAction: widget.onAdd,
                    ),
                    ?widget.preferences,
                  ],
                )
              : Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 2, 20, 28),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final item in visible) ...[
                            _ConnectionCard(
                              connection: item,
                              onEdit: widget.onEdit,
                              onDelete: widget.onDelete,
                              onTest: widget.onTest,
                              onRelogin: widget.onRelogin,
                              onRename: widget.onRename,
                            ),
                            const SizedBox(height: 12),
                          ],
                          ?widget.preferences,
                          for (final key
                              in connections
                                  .map((c) => c.groupKey)
                                  .whereType<String>()
                                  .toSet())
                            InventorySurface(
                              child: Text(
                                tr(
                                  '已自动识别为同一组机器（${connections.where((c) => c.groupKey == key).map((c) => c.localNode).whereType<String>().toSet().join('、')}）。主入口断网时会自动改走备用入口，节点页和资源页只显示一份。',
                                ),
                                style: inventoryText(
                                  13,
                                  color: PveTheme.primaryBlue,
                                ),
                              ),
                            ),
                          if (visible.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 28),
                              child: Text(
                                tr('当前筛选下没有主机'),
                                textAlign: TextAlign.center,
                                style: inventoryText(
                                  13,
                                  color: PveTheme.secondaryText,
                                ),
                              ),
                            ),
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.all(13),
                            decoration: BoxDecoration(
                              color: PveTheme.subtleSurface,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Text(
                              tr('点击卡片右侧「更多」可随时重命名（离线也能直接改名，不影响已保存的密码与证书指纹）。'),
                              style: inventoryText(
                                11.5,
                                color: PveTheme.secondaryText,
                              ),
                            ),
                          ),
                          if (widget.versionText != null &&
                              widget.versionText!.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            _AboutCard(versionText: widget.versionText!),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: selected ? PveTheme.darkButton : PveTheme.card,
    borderRadius: BorderRadius.circular(999),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        constraints: const BoxConstraints(minHeight: 32),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? PveTheme.textColor : PveTheme.cardBorder,
          ),
        ),
        child: Text(
          tr(label),
          style: inventoryText(
            12,
            color: selected ? Colors.white : PveTheme.bodyText,
            weight: selected ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
      ),
    ),
  );
}

class _AboutCard extends StatelessWidget {
  const _AboutCard({required this.versionText});
  final String versionText;

  @override
  Widget build(BuildContext context) => InventorySurface(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    radius: 14,
    child: Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(9),
          child: Image.asset(
            'assets/branding/pve-manager-icon-mark.png',
            width: 34,
            height: 34,
            fit: BoxFit.cover,
            excludeFromSemantics: true,
          ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr(versionText),
                key: const ValueKey('about-version-text'),
                style: inventoryText(
                  12.5,
                  weight: FontWeight.w600,
                  color: PveTheme.textColor,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                tr('HTTPS 证书指纹固定 · 密码仅存于本机安全存储'),
                style: inventoryText(11, color: PveTheme.secondaryText),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

enum _ConnectionMenuAction { test, relogin, edit, rename, delete }

class _ConnectionCard extends StatelessWidget {
  const _ConnectionCard({
    required this.connection,
    required this.onEdit,
    required this.onDelete,
    required this.onTest,
    required this.onRelogin,
    required this.onRename,
  });

  final ConnectionViewModel connection;
  final ConnectionAction? onEdit;
  final ConnectionAction? onDelete;
  final ConnectionAction? onTest;
  final ConnectionAction? onRelogin;
  final ConnectionAction? onRename;

  @override
  Widget build(BuildContext context) {
    final (iconBg, iconFg, noticeBg, noticeFg) = switch (connection.status) {
      ConnectionStatus.connected => (
        PveTheme.onlineSoft,
        PveTheme.onlineText,
        PveTheme.onlineSoft,
        PveTheme.onlineText,
      ),
      ConnectionStatus.reconnecting || ConnectionStatus.checking => (
        PveTheme.infoSoft,
        PveTheme.infoText,
        PveTheme.infoSoft,
        PveTheme.infoText,
      ),
      ConnectionStatus.authenticationRequired ||
      ConnectionStatus.certificateRequired => (
        PveTheme.warnSoft,
        PveTheme.warnText,
        PveTheme.warnSoft,
        PveTheme.warnText,
      ),
      ConnectionStatus.networkUnavailable || ConnectionStatus.error => (
        PveTheme.offlineSoft,
        PveTheme.offlineText,
        PveTheme.offlineSoft,
        PveTheme.offlineText,
      ),
      ConnectionStatus.unknown => (
        PveTheme.subtleSurface,
        PveTheme.secondaryText,
        PveTheme.subtleSurface,
        PveTheme.secondaryText,
      ),
    };
    final showNotice =
        connection.status != ConnectionStatus.connected &&
        ((connection.detail != null && connection.detail!.isNotEmpty) ||
            onRelogin != null);
    final certLabel = switch (connection.certificateStatus) {
      CertificateStatus.systemTrusted => '系统信任',
      CertificateStatus.pinned => '已固定指纹',
      _ => null,
    };

    return InventorySurface(
      padding: const EdgeInsets.all(15),
      radius: 16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Center(
                  child: PveIcon(PveIconName.server, size: 20, color: iconFg),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      connection.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: inventoryText(
                        15,
                        weight: FontWeight.w700,
                        color: PveTheme.textColor,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      connection.endpoint,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: inventoryText(
                        11.5,
                        numeric: true,
                        color: PveTheme.secondaryText,
                      ),
                    ),
                    const SizedBox(height: 1),
                    if (connection.entryRole != null &&
                        connection.localNode != null)
                      Text(
                        tr('对应物理机：${connection.localNode}'),
                        style: inventoryText(12),
                      ),
                    Text(
                      tr(connection.account),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: inventoryText(
                        11,
                        numeric: true,
                        color: PveTheme.hintText,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<_ConnectionMenuAction>(
                enabled:
                    onEdit != null ||
                    onDelete != null ||
                    onTest != null ||
                    onRelogin != null ||
                    onRename != null,
                tooltip: tr('连接操作'),
                icon: Icon(
                  Icons.more_vert,
                  size: 20,
                  color: PveTheme.secondaryText,
                ),
                onSelected: (action) {
                  switch (action) {
                    case _ConnectionMenuAction.test:
                      onTest?.call(connection);
                    case _ConnectionMenuAction.relogin:
                      onRelogin?.call(connection);
                    case _ConnectionMenuAction.edit:
                      onEdit?.call(connection);
                    case _ConnectionMenuAction.rename:
                      onRename?.call(connection);
                    case _ConnectionMenuAction.delete:
                      onDelete?.call(connection);
                  }
                },
                itemBuilder: (context) => [
                  if (onTest != null)
                    PopupMenuItem(
                      value: _ConnectionMenuAction.test,
                      child: ListTile(
                        leading: Icon(Icons.network_check),
                        title: Text(tr('测试连接')),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  if (onRelogin != null)
                    PopupMenuItem(
                      value: _ConnectionMenuAction.relogin,
                      child: ListTile(
                        leading: Icon(Icons.refresh),
                        title: Text(tr('重新连接')),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  if (onRename != null)
                    PopupMenuItem(
                      value: _ConnectionMenuAction.rename,
                      child: ListTile(
                        leading: Icon(Icons.drive_file_rename_outline),
                        title: Text(tr('重命名')),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  if (onEdit != null)
                    PopupMenuItem(
                      value: _ConnectionMenuAction.edit,
                      child: ListTile(
                        leading: Icon(Icons.edit_outlined),
                        title: Text(tr('编辑')),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  if (onDelete != null)
                    PopupMenuItem(
                      value: _ConnectionMenuAction.delete,
                      child: ListTile(
                        leading: Icon(
                          Icons.delete_outline,
                          color: PveTheme.offlineText,
                        ),
                        title: Text(
                          tr('删除'),
                          style: TextStyle(color: PveTheme.offlineText),
                        ),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 11),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ConnectionStatusBadge(connection.status),
              if (connection.entryRole != null)
                Text(
                  tr(connection.entryRole!),
                  style: inventoryText(12, color: PveTheme.primaryBlue),
                ),
              if (connection.certificateStatus == CertificateStatus.untrusted ||
                  connection.certificateStatus == CertificateStatus.changed)
                CertificateStatusBadge(connection.certificateStatus)
              else if (certLabel != null)
                _MetaPill(icon: PveIconName.shieldCheck, label: certLabel),
              if (connection.rememberPassword)
                _MetaPill(icon: PveIconName.lockKeyhole, label: '已记密码'),
            ],
          ),
          if (showNotice) ...[
            const SizedBox(height: 11),
            Container(
              padding: const EdgeInsets.fromLTRB(11, 8, 8, 8),
              decoration: BoxDecoration(
                color: noticeBg,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      tr(
                        (connection.detail != null &&
                                connection.detail!.isNotEmpty &&
                                connection.detail != '已连接')
                            ? connection.detail!
                            : '点击右侧按钮尝试重新连接',
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: inventoryText(11, color: noticeFg),
                    ),
                  ),
                  if (onRelogin != null) ...[
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 32),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        backgroundColor: PveTheme.card,
                        foregroundColor: PveTheme.primaryBlue,
                        side: BorderSide(color: PveTheme.cardBorder),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(9),
                        ),
                      ),
                      onPressed: () => onRelogin!(connection),
                      icon: PveIcon(
                        PveIconName.refreshCw,
                        size: 13,
                        color: PveTheme.primaryBlue,
                      ),
                      label: Text(
                        tr('重连'),
                        style: inventoryText(
                          11.5,
                          weight: FontWeight.w600,
                          color: PveTheme.primaryBlue,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({required this.icon, required this.label});
  final PveIconName icon;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
    decoration: BoxDecoration(
      color: PveTheme.subtleSurface,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        PveIcon(icon, size: 12, color: PveTheme.secondaryText),
        const SizedBox(width: 4),
        Text(
          tr(label),
          style: inventoryText(
            10.5,
            weight: FontWeight.w500,
            color: PveTheme.secondaryText,
          ),
        ),
      ],
    ),
  );
}
