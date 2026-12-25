import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/presentation/app_shell.dart';
import 'package:pve_manager/presentation/connections/connections_pane.dart';
import 'package:pve_manager/presentation/resources/resource_list_pane.dart';
import 'package:pve_manager/presentation/theme/pve_theme.dart';
import 'package:pve_manager/presentation/view_models.dart';

Widget _app(Widget child) => MaterialApp(
  theme: PveTheme.light(),
  home: Scaffold(body: child),
);

List<ConnectionOptionViewModel> _manyHosts() => const [
  ConnectionOptionViewModel(
    id: 'h1',
    name: '家里 NAS',
    status: ConnectionStatus.connected,
  ),
  ConnectionOptionViewModel(
    id: 'h2',
    name: '公司研发',
    status: ConnectionStatus.connected,
  ),
  ConnectionOptionViewModel(
    id: 'h3',
    name: '家庭软路由',
    status: ConnectionStatus.reconnecting,
  ),
  ConnectionOptionViewModel(
    id: 'h4',
    name: '灾备机房',
    status: ConnectionStatus.networkUnavailable,
  ),
];

void main() {
  testWidgets('AppShell renders visible version badge next to title', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: PveTheme.light(),
        home: AppShell(
          title: 'PVE 管家',
          versionLabel: 'v0.5.2',
          selectedSection: AppSection.resources,
          onSectionSelected: (_) {},
          body: const SizedBox.shrink(),
        ),
      ),
    );
    expect(find.text('PVE 管家'), findsOneWidget);
    expect(find.text('v0.5.2'), findsOneWidget);
    expect(find.byKey(const ValueKey('app-version-badge')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('4+ hosts collapse into searchable picker and collapsible groups', (
    tester,
  ) async {
    var filter = const ResourceFilterViewModel();
    final now = DateTime.now();
    await tester.pumpWidget(
      _app(
        StatefulBuilder(
          builder: (context, setState) => ResourceListPane(
            connections: _manyHosts(),
            hosts: [
              HostViewModel(
                id: 'h1',
                alias: '家里 NAS',
                endpoint: 'https://192.168.100.10:8006',
                status: ConnectionStatus.connected,
                isStale: false,
                lastSuccess: HostSnapshot(
                  updatedAt: now,
                  nodeCount: 1,
                  onlineNodeCount: 1,
                  resourceCount: 1,
                  cpuUsage: 0.25,
                  memoryBytes: 4 * 1024 * 1024 * 1024,
                  maxMemoryBytes: 8 * 1024 * 1024 * 1024,
                ),
              ),
              HostViewModel(
                id: 'h2',
                alias: '公司研发',
                endpoint: 'https://10.10.6.11:8006',
                status: ConnectionStatus.connected,
                isStale: false,
                lastSuccess: HostSnapshot(
                  updatedAt: now,
                  nodeCount: 1,
                  onlineNodeCount: 1,
                  resourceCount: 1,
                  cpuUsage: 0.55,
                  memoryBytes: 4 * 1024 * 1024 * 1024,
                  maxMemoryBytes: 8 * 1024 * 1024 * 1024,
                ),
              ),
            ],
            resources: const [
              ResourceViewModel(
                id: 'h1:qemu:101',
                connectionId: 'h1',
                connectionName: '家里 NAS',
                nodeName: 'pve',
                guestId: '101',
                name: 'Home Assistant',
                kind: ResourceKind.qemu,
                status: ResourceStatus.running,
                cpuUsage: 0.2,
                memoryUsedBytes: 2 * 1024 * 1024 * 1024,
                memoryTotalBytes: 4 * 1024 * 1024 * 1024,
              ),
            ],
            filter: filter,
            onFilterChanged: (next) => setState(() => filter = next),
            onResourceSelected: (_) {},
            lastUpdatedAt: now,
            connectionOnline: false,
          ),
        ),
      ),
    );

    // Searchable host picker appears instead of inline overflow chips.
    expect(find.byKey(const ValueKey('host-picker-trigger')), findsOneWidget);
    expect(find.text('全部折叠'), findsOneWidget);
    // Weighted CPU/Mem from live host snapshots appear on hero banner.
    expect(find.text('40%'), findsOneWidget);
    expect(find.text('50%'), findsWidgets);

    // Open searchable host picker and select 灾备机房.
    await tester.tap(find.byKey(const ValueKey('host-picker-trigger')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('切换主机（4）'), findsOneWidget);
    await tester.enterText(find.byType(SearchBar).last, '灾备');
    await tester.pump();
    await tester.tap(find.text('灾备机房').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(filter.connectionId, 'h4');
    expect(find.text('主机离线'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ConnectionsPane shows status filters, reconnect, and version', (
    tester,
  ) async {
    String? reconnectedId;
    await tester.pumpWidget(
      _app(
        ConnectionsPane(
          connections: const [
            ConnectionViewModel(
              id: 'h1',
              name: '家里 NAS',
              host: '192.168.100.10',
              port: 8006,
              username: 'root',
              realm: 'pam',
              status: ConnectionStatus.connected,
              certificateStatus: CertificateStatus.pinned,
              rememberPassword: true,
            ),
            ConnectionViewModel(
              id: 'h2',
              name: '公司测试机',
              host: '10.10.6.20',
              port: 8006,
              username: 'root',
              realm: 'pam',
              status: ConnectionStatus.reconnecting,
              certificateStatus: CertificateStatus.pinned,
              detail: '正在自动重新登录…',
            ),
            ConnectionViewModel(
              id: 'h3',
              name: '家庭软路由',
              host: '192.168.100.2',
              port: 8006,
              username: 'root',
              realm: 'pam',
              status: ConnectionStatus.connected,
              certificateStatus: CertificateStatus.systemTrusted,
            ),
            ConnectionViewModel(
              id: 'h4',
              name: '灾备机房',
              host: '10.20.1.99',
              port: 8006,
              username: 'ops',
              realm: 'pve',
              status: ConnectionStatus.authenticationRequired,
              certificateStatus: CertificateStatus.systemTrusted,
              detail: '需重新验证',
            ),
          ],
          onAdd: () {},
          onRelogin: (c) => reconnectedId = c.id,
          versionText: 'PVE 管家 v0.5.2 (build 10)',
        ),
      ),
    );

    expect(find.text('全部 · 4'), findsOneWidget);
    expect(find.text('异常 · 2'), findsOneWidget);
    await tester.tap(find.text('异常 · 2'));
    await tester.pump();
    expect(find.text('家里 NAS'), findsNothing);
    expect(find.text('公司测试机'), findsOneWidget);
    expect(find.text('灾备机房'), findsOneWidget);

    await tester.tap(find.text('重连').first);
    await tester.pump();
    expect(reconnectedId, 'h2');

    expect(find.byKey(const ValueKey('about-version-text')), findsOneWidget);
    expect(find.text('PVE 管家 v0.5.2 (build 10)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
