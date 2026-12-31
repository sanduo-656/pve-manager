import 'package:shared_preferences/shared_preferences.dart';
import 'package:pve_manager/app/preferences.dart';
import 'package:pve_manager/app/l10n.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pve_manager/app/app_controller.dart';
import 'package:pve_manager/app/pve_manager_app.dart';
import 'package:pve_manager/core/network/pve_api_client.dart';
import 'package:pve_manager/features/connections/data/connection_store.dart';
import 'package:pve_manager/features/connections/domain/connection_profile.dart';
import 'package:pve_manager/features/nodes/domain/cluster_identity.dart';
import 'package:pve_manager/presentation/view_models.dart';
import 'package:pve_manager/presentation/widgets/workbench_controls.dart';
import 'package:pve_manager/presentation/widgets/inventory_widgets.dart';
import 'package:pve_manager/presentation/widgets/status_badge.dart';

import '../support/rt2w7_acceptance.dart' show loadRt2w7Fonts, captureRt2w7Png;

part 'protection_cases.dart';
part 'phase_two.dart';

class _LoopbackOverrides extends HttpOverrides {}

class _Lab {
  _Lab({this.status = 200, this.standalone = false, this.mixed = false});
  final int status;
  final bool standalone, mixed;
  static const mib = 1024 * 1024;
  bool moved = false, offlineSecond = false, paused = false, power = true;
  int writes = 0;
  http.Response Function(int, http.Request)? protection;
  bool lxc = false;
  bool secondContainer = false;
  int guestCount = 2;
  int? monitoringDown;
  int memory = 100;
  Completer<void>? secondArrived;
  final reads = <int>[];
  final ports = <int>[];
  late AppController controller;

  List<Map<String, Object>> members(int index) => [
    if (!standalone)
      {'type': 'cluster', 'name': 'demo', 'nodes': mixed ? 3 : 2},
    for (var i = 1; i <= (mixed ? 3 : 2); i++)
      {
        'type': 'node',
        'name': 'pve$i',
        'ip': '192.0.2.${i * 10}',
        'nodeid': i,
        'local': i == index ? 1 : 0,
      },
  ];

  http.Response respond(int index, Uri uri) {
    final path = uri.path;
    final single = standalone || index == 3;
    if (path.endsWith('/ticket')) {
      final issued = (DateTime.now().millisecondsSinceEpoch ~/ 1000)
          .toRadixString(16);
      return _json({
        'username': 'ops@pam',
        'ticket': 'PVE:ops@pam:$issued::sig',
        'CSRFPreventionToken': 'csrf',
      });
    }
    if (path.endsWith('/permissions')) {
      return _json({
        '/': {
          'VM.Audit': 1,
          'VM.Console': 1,
          'VM.PowerMgmt': power ? 1 : 0,
          'VM.Migrate': 1,
          'Sys.Audit': 1,
        },
      });
    }
    if (path.endsWith('/cluster/status')) {
      return status == 200
          ? _json(index == 3 ? [] : members(index))
          : http.Response('{}', status);
    }
    if (path.endsWith('/resources')) {
      reads.add(index);
      if (uri.queryParameters['type'] == 'node') {
        return _json([
          for (
            var i = 1;
            i <=
                (single
                    ? 1
                    : mixed
                    ? 3
                    : 2);
            i++
          )
            {
              'type': 'node',
              'node': standalone ? 'pve' : 'pve$i',
              'status': offlineSecond && i == 2 ? 'offline' : 'online',
              'cpu': 0.01,
              'maxcpu': 24,
              'mem': (i == 1 ? 320 : 70) * 32 * mib,
              'maxmem': 1000 * 32 * mib,
              'uptime': 3600,
            },
        ]);
      }
      return _json([
        for (var i = 0; i < guestCount; i++)
          {
            'type': lxc || secondContainer && i == 1 ? 'lxc' : 'qemu',
            'maxcpu': 4,
            'maxdisk': 65536 * mib,
            'vmid': 100 + i,
            'name': i == 0 ? 'WindowsServer2019' : 'debian13',
            'node': standalone
                ? 'pve'
                : moved && i == 0
                ? 'pve2'
                : 'pve1',
            'status': 'running',
            if (paused) 'qmpstatus': 'paused',
            'cpu': i == 0 ? 0.05 : 0.04,
            'mem': (i == 0 ? memory : 34) * 64 * mib,
            'maxmem': 100 * 64 * mib,
          },
      ]);
    }
    if (path.contains('/status/')) {
      writes++;
      throw TimeoutException('test');
    }
    if (index == monitoringDown && path.contains('/nodes/')) {
      throw const SocketException('offline');
    }
    if (path.endsWith('/status')) {
      return _json({
        'cpu': 0.01,
        'cpuinfo': {'cpus': 24},
        'memory': {'used': 320 * 32 * mib, 'total': 1000 * 32 * mib},
        'rootfs': {'used': 1024 * mib, 'total': 102400 * mib},
        'uptime': 3600,
        'loadavg': ['0', '0', '0'],
      });
    }
    return _json([]);
  }

  Future<void> init() async {
    final store = ConnectionStore(
      metadataStore: _MemMeta(),
      secretStore: _MemSecret(),
    );
    for (var i = 1; i <= (mixed ? 3 : 2); i++) {
      final p = ConnectionProfile(
        id: '$i',
        name: i == 3
            ? '独立主机 C'
            : i == 1
            ? '主控主机 A (机房)'
            : '备用主机 B (总控室)',
        host: '192.0.2.${i * 10}',
        username: 'ops',
        rememberPassword: true,
      );
      await store.saveProfile(p);
      await store.writePassword(p, 'fixture');
    }
    controller = AppController(
      store: store,
      operationDelay: (_) async {},
      clientFactory: (p, pin) => PveApiClient(
        profile: p,
        client: MockClient((request) async {
          final i = int.parse(p.id);
          if (protection != null && request.url.path.contains('/nodes/')) {
            return protection!(i, request);
          }
          final gate = secondArrived;
          if (gate != null &&
              request.url.path.endsWith('/resources') &&
              request.url.queryParameters['type'] != 'node') {
            if (i == 1) await gate.future;
            if (i == 2 && !gate.isCompleted) gate.complete();
          }
          if (ports.isEmpty) return respond(i, request.url);
          return HttpOverrides.runWithHttpOverrides(
            () => http.get(
              request.url.replace(
                scheme: 'http',
                host: InternetAddress.loopbackIPv4.address,
                port: ports[i - 1],
              ),
            ),
            _LoopbackOverrides(),
          );
        }),
      ),
    );
    await controller.initialize();
  }
}

void main() {
  phaseTwo();
  _protectionCases();
  test('identity requires a matching complete multi-member signature', () {
    final lab = _Lab();
    final rows = lab.members(1);
    final a = ClusterIdentity.parse(rows, '')!;
    expect(a.localNode, 'pve1');
    expect(
      ClusterIdentity.parse(lab.members(2).reversed.toList(), '')!.key,
      a.key,
    );
    rows.last['ip'] = '198.51.100.10';
    expect(ClusterIdentity.parse(rows, '')!.key, isNot(a.key));
    rows.removeLast();
    expect(ClusterIdentity.parse(rows, ''), isNull);
  });
  for (final status in [200, 401, 403, 404]) {
    test('independent pve nodes stay separate with status $status', () async {
      final lab = _Lab(status: status, standalone: true);
      await lab.init();
      final c = lab.controller;
      addTearDown(c.dispose);
      expect(c.nodeViewModels.map((n) => n.name), ['pve', 'pve']);
      expect(c.physicalHosts.map((h) => h.id).toSet(), hasLength(2));
      expect(c.resourceViewModels, hasLength(4));
      expect(c.partialErrors, isEmpty);
    });
  }
  test(
    'monitoring follows the same node through an endpoint failure',
    () async {
      final lab = _Lab();
      await lab.init();
      final c = lab.controller;
      addTearDown(c.dispose);
      c.setSection(AppSection.nodes);
      c.selectNode(c.nodeViewModels.first);
      final ready = Completer<void>();
      void check() {
        if (!ready.isCompleted &&
            c.selectedNodeMonitoring?.snapshot != null &&
            !c.selectedNodeMonitoring!.isLoadingSnapshot) {
          ready.complete();
        }
      }

      c.addListener(check);
      check();
      await ready.future.timeout(const Duration(seconds: 3));
      c.removeListener(check);
      lab.monitoringDown = int.parse(c.selectedNode!.connectionId);
      await c.refreshNodeMonitoring(forceHistory: true);
      expect(c.selectedNode!.name, 'pve1');
      expect(c.selectedNode!.connectionId, '${3 - lab.monitoringDown!}');
      expect(c.selectedNodeMonitoring!.snapshot, isNotNull);
    },
  );
  test(
    'a third member without an alias and an independent pve1 coexist',
    () async {
      final lab = _Lab(mixed: true);
      await lab.init();
      final c = lab.controller;
      addTearDown(c.dispose);
      expect(c.nodeViewModels.where((n) => n.name == 'pve1'), hasLength(2));
      expect(
        c.nodeViewModels.singleWhere((n) => n.name == 'pve3').connectionName,
        isEmpty,
      );
      expect(c.physicalHosts.map((h) => h.id).toSet(), hasLength(4));
      expect(c.resourceViewModels, hasLength(4));
    },
  );
  testWidgets(
    'picker searches aliases and member names, unlinked node is shown once',
    (tester) async {
      final lab = _Lab(mixed: true);
      await lab.init();
      final c = lab.controller;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appControllerProvider.overrideWith((ref) => c)],
          child: const PveManagerApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        c.physicalHosts.singleWhere((h) => h.alias == 'pve3').endpoint,
        isEmpty,
      );
      await tester.tap(find.byKey(const ValueKey('host-picker-trigger')));
      await tester.pumpAndSettle();
      for (final query in ['备用主机', 'pve2']) {
        await tester.enterText(find.byType(SearchBar).last, query);
        await tester.pumpAndSettle();
        expect(find.text('备用主机 B (总控室)').hitTestable(), findsOneWidget);
      }
      await tester.tap(find.text('备用主机 B (总控室)').hitTestable());
      await tester.pumpAndSettle();
      expect(
        c.resourceFilter.connectionId,
        c.physicalHosts.singleWhere((h) => h.endpoint == 'pve2').id,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
  test(
    'a shutdown confirmed before migration cannot target the new node',
    () async {
      final lab = _Lab();
      await lab.init();
      final c = lab.controller;
      addTearDown(c.dispose);
      final vm = c.resourceViewModels.firstWhere((r) => r.guestId == '100');
      lab.moved = true;
      await c.runResourceAction(vm, ResourcePowerAction.shutdown);
      expect(lab.writes, 0);
    },
  );
  test('one snapshot, migration and no replay on power timeout', () async {
    final lab = _Lab();
    await lab.init();
    final c = lab.controller;
    addTearDown(c.dispose);
    expect(c.nodeViewModels, hasLength(2));
    expect(c.resourceViewModels, hasLength(2));
    expect(c.hostViewModels.single.live!.memoryBytes, 390 * 32 * _Lab.mib);
    expect(c.hostViewModels.single.live!.cpuUsage, closeTo(.01, .0001));
    expect(c.nodeViewModels.map((n) => n.guestCount), unorderedEquals([2, 0]));
    expect(
      c.connectionViewModels.map((e) => e.localNode),
      unorderedEquals(['pve1', 'pve2']),
    );
    lab.reads.clear();
    lab.moved = true;
    await c.refreshAll();
    expect(lab.reads.toSet(), hasLength(1));
    expect(c.nodeViewModels.map((n) => n.guestCount), [1, 1]);
    final vm = c.resourceViewModels.singleWhere((r) => r.guestId == '100');
    expect(vm.nodeName, 'pve2');
    expect(vm.connectionName, '备用主机 B (总控室)');
    await c.runResourceAction(vm, ResourcePowerAction.shutdown);
    expect(lab.writes, 1);
  });
  test(
    'closing the primary loopback port switches inventory to the other server',
    () async {
      final lab = _Lab();
      final servers = <HttpServer>[];
      for (var i = 1; i <= 2; i++) {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        servers.add(server);
        lab.ports.add(server.port);
        server.listen((req) async {
          req.response.headers.contentType = ContentType.json;
          req.response.add(lab.respond(i, req.uri).bodyBytes);
          await req.response.close();
        });
        addTearDown(() => server.close(force: true));
      }
      await lab.init();
      final c = lab.controller;
      addTearDown(c.dispose);
      final primary = int.parse(c.hostViewModels.single.id);
      await servers[primary - 1].close(force: true);
      lab.reads.clear();
      lab.moved = true;
      await c.refreshAll();
      expect(lab.reads, [3 - primary, 3 - primary]);
      expect(c.hostViewModels.single.id, '${3 - primary}');
      expect(c.nodeViewModels.map((n) => n.guestCount), [1, 1]);
      expect(c.resourceViewModels, hasLength(2));
      expect(c.partialErrors, isEmpty);
    },
  );
  for (final size in [
    const Size(390, 915),
    const Size(1280, 960),
    const Size(320, 800),
  ]) {
    testWidgets('physical inventory and guest navigation at $size', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      tester.view.display.devicePixelRatio = 1;
      tester.view.display.size = size;
      addTearDown(tester.view.display.resetSize);
      addTearDown(tester.view.display.resetDevicePixelRatio);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      if (size.width == 320) {
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      }
      await tester.runAsync(loadRt2w7Fonts);
      final lab = _Lab();
      await lab.init();
      final c = lab.controller;
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: ProviderScope(
            overrides: [appControllerProvider.overrideWith((ref) => c)],
            child: const PveManagerApp(),
          ),
        ),
      );
      Future<void> capture(String page) async {
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final dir = Platform.environment['PVE_CLUSTER_SHOTS'];
        if (dir == null) return;
        final bytes = await captureRt2w7Png(tester, key);
        await tester.runAsync(
          () =>
              File('$dir/${size.width.toInt()}-$page.png').writeAsBytes(bytes),
        );
      }

      if (size.width > 1000) {
        c.selectResource(
          c.resourceViewModels.firstWhere((r) => r.guestId == '100'),
        );
      }
      await capture('resources');
      expect(find.text('v0.7.1'), findsOneWidget);
      expect(find.textContaining('+20'), findsNothing);
      expect(find.textContaining('build 18'), findsNothing);
      if (size.width != 320) {
        expect(find.text('pve1 · 2 台资源'), findsOneWidget);
      }
      expect(find.text('主控主机 A (机房) · 2'), findsOneWidget);
      expect(find.text('备用主机 B (总控室) · 0'), findsOneWidget);
      if (size.width == 320) {
        await tester.drag(
          find.byType(CustomScrollView).first,
          const Offset(0, -530),
        );
        await tester.pumpAndSettle();
      }
      expect(find.text('暂无虚拟机或容器 · 当前空闲'), findsOneWidget);
      if (size.width == 390) {
        await tester.tap(find.text('备用主机 B (总控室) · 0'));
        await tester.pumpAndSettle();
        expect(find.text('WindowsServer2019'), findsNothing);
        expect(find.text('显示 0 / 0 台资源'), findsOneWidget);
        await tester.tap(find.text('全部 · 2'));
        await tester.pumpAndSettle();
      }
      c.setSection(AppSection.nodes);
      await capture('nodes');
      if (size.width == 320) {
        await tester.drag(
          find.byType(CustomScrollView).first,
          const Offset(0, -390),
        );
        await tester.pumpAndSettle();
      }
      expect(find.text('空闲 · 0 台'), findsOneWidget);
      await tester.ensureVisible(find.text('主控主机 A (机房)').first);
      await tester.tap(find.text('主控主机 A (机房)').first);
      await capture('node-detail');
      expect(find.text('pve1'), findsWidgets);
      expect(find.text('主控主机 A (机房)'), findsWidgets);
      expect(find.text('本机上的虚拟机 / 容器（2）'), findsOneWidget);
      final row = find.text('WindowsServer2019');
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      await tester.tap(row);
      await capture('resource-detail');
      expect(find.text('主控主机 A (机房) · pve1 / VM 100'), findsOneWidget);
      expect(c.selectedResource?.guestId, '100');
      void checkMetrics(int percent) {
        final cards = find.byType(InventoryMetric);
        expect(cards, findsNWidgets(2));
        expect(
          tester.getSize(cards.first).height,
          tester.getSize(cards.last).height,
        );
        expect(
          find.descendant(of: cards.last, matching: find.text('$percent%')),
          findsOneWidget,
        );
        expect(find.text('接近满载'), findsNothing);
        final tracks = tester
            .widgetList<InventoryTrack>(find.byType(InventoryTrack))
            .where((bar) => bar.secondary && bar.progress == percent / 100);
        expect(tracks, isNotEmpty);
        for (final track in tracks) {
          final boxes = tester.widgetList<DecoratedBox>(
            find.descendant(
              of: find.byWidget(track),
              matching: find.byType(DecoratedBox),
            ),
          );
          expect(
            boxes.any(
              (box) =>
                  (box.decoration as BoxDecoration).color ==
                  const Color(0xFF0D9488),
            ),
            isTrue,
          );
        }
      }

      checkMetrics(100);
      if (size.width == 390) {
        for (final percent in [95, 94]) {
          lab.memory = percent;
          await c.refreshAll();
          await tester.pumpAndSettle();
          checkMetrics(percent);
        }
      }
      c.setSection(AppSection.connections);
      await capture('connections');
      expect(find.text('主入口 · 已去重'), findsOneWidget);
      expect(find.text('备用入口 · 已去重'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  }
}

http.Response _json(Object data) => http.Response(
  jsonEncode({'data': data}),
  200,
  headers: const {'content-type': 'application/json'},
);

class _MemMeta implements ProfileMetadataStore {
  final map = <String, String>{};
  @override
  Future<void> delete(String key) async => map.remove(key);
  @override
  Future<String?> read(String key) async => map[key];
  @override
  Future<void> write(String key, String value) async => map[key] = value;
}

class _MemSecret implements SecretStore {
  final map = <String, String>{};
  @override
  Future<void> delete(String key) async => map.remove(key);
  @override
  Future<String?> read(String key) async => map[key];
  @override
  Future<void> write(String key, String value) async => map[key] = value;
}
