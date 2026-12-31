part of 'cluster_inventory_test.dart';

class _ProtectionLab extends _Lab {
  _ProtectionLab() {
    protection = handle;
  }
  bool multi = false, denyPreview = false;
  final calls = <(int, http.Request)>[];
  bool failWrite = false, finished = false, denyLogs = false;
  int? firstError, agentError;
  int get submissions => calls.where((e) => e.$2.method != 'GET').length;
  http.Response handle(int index, http.Request request) {
    calls.add((index, request));
    final path = request.url.path;
    final q = request.url.queryParameters;
    if (request.method != 'GET') {
      if (failWrite) throw TimeoutException('offline');
      return _json('UPID:pve1:$submissions:guest:');
    }
    if (index == 1 && firstError != null) {
      return http.Response('{}', firstError!);
    }
    if (path.endsWith('interfaces')) {
      if (agentError != null) return http.Response('{}', agentError!);
      return _json(
        lxc
            ? [
                {'inet': '198.51.100.9/24', 'inet6': '2001:db8::1/64'},
              ]
            : {
                'result': [
                  if (multi) ...[
                    {
                      'name': 'docker0',
                      'ip-addresses': [
                        {'ip-address': '192.0.2.201'},
                      ],
                    },
                    {
                      'name': 'eth1',
                      'ip-addresses': [
                        {'ip-address': '2001:db8::12'},
                        {'ip-address': 'fe80::1'},
                      ],
                    },
                  ],
                  {
                    'ip-addresses': [
                      {'ip-address': '192.0.2.101'},
                      {'ip-address': '::1'},
                    ],
                  },
                ],
              },
      );
    }
    if (path.endsWith('/snapshot')) {
      return _json([
        {
          'name': 'clean-init',
          'snaptime': 1798500000,
          'description': '基础环境配置完成',
        },
        if (multi)
          {
            'name': 'before-driver',
            'snaptime': 1798434000,
            'description': '更新驱动前',
          },
        {'name': 'current'},
        {
          'name': 'pre-win-update',
          'vmstate': 1,
          'snaptime': 1798590000,
          'description': '更新前保存系统状态',
        },
      ]);
    }
    if (path.endsWith('/storage')) {
      return _json([
        {'storage': 'images', 'content': 'images'},
        {'storage': 'local', 'content': 'iso,backup'},
      ]);
    }
    if (path.endsWith('/prunebackups')) {
      if (denyPreview) return http.Response('{}', 403);
      return _json([
        for (final d in [0, 7, 14, 21])
          {
            'volid': 'local:backup/file$d',
            'vmid': 100,
            'mark': d == 0
                ? 'protected'
                : d == 21
                ? 'remove'
                : 'keep',
          },
      ]);
    }
    if (path.endsWith('/content')) {
      if (q['vmid'] == '101') return _json([]);
      return _json([
        if (multi)
          for (final days in [7, 14, 21])
            {
              'vmid': 100,
              'volid': 'local:backup/file$days',
              'ctime': 1798570800 - 86400 * days,
              'size': 8589934592,
              'format': 'vma',
              'mode': '快照',
            },
        for (final id in [101, 100])
          {
            'vmid': id,
            'volid': 'local:backup/file0',
            'ctime': 1798570800,
            'size': 8589934592,
            'format': 'vma',
            'notes': '系统更新前备份',
          },
      ]);
    }
    if (path.endsWith('/tasks')) {
      return _json([
        if (path.contains('/pve1/')) ...[
          if (secondContainer)
            {
              'upid': 'UPID:pve1:reboot:',
              'type': 'vzreboot',
              'id': '101',
              'starttime': 1798590001,
              'status': 'OK',
            },
          {
            'upid': 'UPID:pve1:snap:',
            'type': 'qmsnapshot',
            'id': '100',
            'starttime': 1798590000,
            'status': 'OK',
          },
          {
            'upid': 'UPID:pve1:backup:',
            'type': 'vzdump',
            'id': '100',
            'starttime': 1798570800,
            'status': '存储空间不足',
          },
          {
            'upid': 'UPID:pve1:start:',
            'type': 'qmstart',
            'id': '100',
            'starttime': 1798560000,
            'status': 'OK',
          },
        ],
      ]);
    }
    if (path.endsWith('/status')) {
      return _json(
        finished
            ? {'status': 'stopped', 'exitstatus': 'OK'}
            : {'status': 'running'},
      );
    }
    if (path.endsWith('/log')) {
      return denyLogs
          ? http.Response('{}', 403)
          : http.Response(
              jsonEncode({
                'total': 80,
                'data': [
                  {'t': q['start'] == '60' ? 'last' : 'first'},
                ],
              }),
              200,
            );
    }
    return _json([]);
  }
}

void _protectionCases() {
  Future<(_ProtectionLab, AppController, ResourceViewModel)> setup({
    bool lxc = false,
  }) async {
    final lab = _ProtectionLab()..lxc = lxc;
    await lab.init();
    final c = lab.controller;
    addTearDown(c.dispose);
    return (lab, c, c.resourceViewModels.firstWhere((e) => e.guestId == '100'));
  }

  test('loopback and invalid addresses omitted, duplicates collapsed', () {
    expect(
      guestAddresses([
        {'inet': '127.0.0.2/8', 'inet6': '::1'},
        {'inet': 'bad'},
        {'inet': '192.0.2.4/24'},
        {'inet': '192.0.2.4'},
      ]),
      ['192.0.2.4'],
    );
  });
  test('primary IPv4 before bridges and IPv6, link local excluded', () {
    expect(
      guestAddresses([
        {'name': 'br-test', 'inet': '192.0.2.5', 'inet6': '2001:db8::9'},
        {'name': 'veth0', 'inet': '192.0.2.6'},
        {'name': 'eth0', 'inet': '192.0.2.1/24', 'inet6': 'fe80::1'},
        {
          'inet': InternetAddress.fromRawAddress(
            Uint8List.fromList([169, 254, 1, 1]),
          ).address,
        },
      ]),
      ['192.0.2.1', '192.0.2.5', '192.0.2.6', '2001:db8::9'],
    );
    expect(
      guestAddresses([
        {'name': 'docker0', 'inet': '192.0.2.8'},
      ]),
      ['192.0.2.8'],
    );
  });
  test(
    'task targets prefer inventory over prefix and leave nodes unlabelled',
    () async {
      final (_, c, r) = await setup(lxc: true);
      String target(String id, String action) => c.jobTarget(
        RecentJob(
          r.connectionId,
          r.groupId,
          r.nodeName,
          r.hostLabel,
          'UPID:test:',
          action,
          id,
          0,
          'OK',
        ),
      );
      expect(target('100', 'qmreboot'), endsWith(' / CT 100'));
      expect(target('102', 'vzreboot'), endsWith(' / CT 102'));
      expect(target('103', 'qmstart'), endsWith(' / VM 103'));
      expect(target('', 'stopall'), r.hostLabel);
    },
  );
  test('snapshot names enforce syntax and length', () {
    for (final bad in ['current', '0bad', 'a/b', 'a b', 'a' * 41, '', '快照']) {
      expect(validSnapshot(bad), isFalse);
    }
    expect(validSnapshot('s-1_${'a' * 36}'), isTrue);
  });
  test('stopped guest skips agent and never submits vmstate', () async {
    final (lab, c, r) = await setup();
    final stopped = ResourceViewModel(
      id: r.id,
      connectionId: r.connectionId,
      connectionName: r.connectionName,
      nodeName: r.nodeName,
      physicalId: r.groupId,
      guestId: r.guestId,
      name: r.name,
      kind: r.kind,
      status: ResourceStatus.stopped,
    );
    expect(await c.addresses(stopped), isEmpty);
    expect(lab.calls, isEmpty);
    await c.snapshotAction(stopped, 'snapshot', 'offline', memory: true);
    expect(lab.calls.single.$2.bodyFields, {'snapname': 'offline'});
  });
  test(
    'storage permissions, missing destinations and safe path segments',
    () async {
      final (lab, c, r) = await setup();
      await c.backups(r, 'sample/a b');
      expect(lab.calls.last.$2.url.pathSegments, contains('sample/a b'));
      lab.protection = (_, request) => http.Response('{}', 403);
      await expectLater(c.backupStores(r), throwsA(anything));
      lab.protection = (_, request) => _json([]);
      expect(await c.backupStores(r), isEmpty);
    },
  );
  test(
    'backup modes, compression and safe rejection before submission',
    () async {
      final (lab, c, r) = await setup();
      for (final (mode, compress) in [('suspend', 'gzip'), ('stop', '0')]) {
        await c.backupNow(r, 'local', mode: mode, compress: compress);
        expect(lab.calls.last.$2.bodyFields['mode'], mode);
        expect(lab.calls.last.$2.bodyFields['compress'], compress);
      }
      expect(
        () => c.backupNow(r, 'local', mode: 'other'),
        throwsFormatException,
      );
      expect(
        () => c.snapshotAction(r, 'snapshot', '../bad'),
        throwsFormatException,
      );
      expect(lab.submissions, 2);
    },
  );
  test('agent failures degrade independently from snapshots', () async {
    final (lab, c, r) = await setup();
    for (final code in [403, 500, 501]) {
      lab.agentError = code;
      expect(await c.addresses(r), isEmpty);
    }
    expect((await c.snapshots(r)).map((e) => e['name']), [
      'pre-win-update',
      'clean-init',
    ]);
  });
  for (final lxc in [true, false]) {
    test('interfaces and snapshot operations for lxc=$lxc', () async {
      final (lab, c, r) = await setup(lxc: lxc);
      expect(
        await c.addresses(r),
        lxc ? ['198.51.100.9', '2001:db8::1'] : ['192.0.2.101'],
      );
      await c.snapshotAction(
        r,
        'snapshot',
        'safe',
        description: 'test',
        memory: true,
      );
      final create = lab.calls.last.$2;
      expect(create.bodyFields, {
        'snapname': 'safe',
        'description': 'test',
        if (!lxc) 'vmstate': '1',
      });
      await c.snapshotAction(r, 'rollback', 'safe');
      expect(lab.calls.last.$2.url.path, endsWith('/snapshot/safe/rollback'));
      await c.snapshotAction(r, 'delsnapshot', 'safe');
      expect(lab.calls.last.$2.method, 'DELETE');
      expect(c.jobs(r), hasLength(3));
    });
  }
  test('PVE preview, explicit retention and single submission', () async {
    expect(formatBytes(351981), '343.7 KiB');
    expect(() => BackupRetention(0), throwsFormatException);
    expect(() => BackupRetention(31), throwsFormatException);
    expect(BackupRetention(30).rule, 'keep-last=30');
    final (lab, c, r) = await setup();
    lab.firstError = 403;
    final policy = BackupRetention(3, daily: 2, monthly: 1);
    final marks = await c.previewRetention(r, 'local', policy);
    expect(marks['local:backup/file0'], false);
    expect(marks['local:backup/file21'], true);
    expect(lab.calls.last.$1, 2);
    expect(lab.calls.last.$2.url.queryParameters, {
      'vmid': '100',
      'type': 'qemu',
      'prune-backups': 'keep-last=3,keep-daily=2,keep-monthly=1',
    });
    lab.failWrite = true;
    await expectLater(
      c.backupNow(r, 'local', retention: policy),
      throwsA(anything),
    );
    expect(lab.submissions, 1);
    expect(lab.calls.last.$2.bodyFields['prune-backups'], policy.rule);
    expect(lab.calls.last.$2.bodyFields['remove'], '1');
  });
  test(
    'wide selection is independent of connection completion order',
    () async {
      final lab = _Lab(standalone: true)..secondArrived = Completer<void>();
      await lab.init();
      final c = lab.controller;
      addTearDown(c.dispose);
      expect(lab.secondArrived!.isCompleted, isTrue);
      c.selectFirstVisible();
      expect(c.selectedResource?.groupId, c.physicalHosts.first.id);
      expect(c.selectedResource?.guestId, '100');
    },
  );
  test('automatic selection follows host order until manual choice', () async {
    final (lab, c, r) = await setup();
    lab.moved = true;
    lab.guestCount = 1;
    await c.refreshAll();
    c.selectFirstVisible();
    expect(c.selectedResource?.nodeName, 'pve2');
    lab.guestCount = 2;
    await c.refreshAll();
    c.selectFirstVisible();
    expect(c.selectedResource?.nodeName, 'pve1');
    c.selectResource(
      c.resourceViewModels.firstWhere((e) => e.nodeName == 'pve2'),
    );
    c.selectFirstVisible();
    expect(c.selectedResource?.nodeName, 'pve2');
  });
  test('storage selection, backup filtering and retention', () async {
    final (lab, c, r) = await setup();
    expect(await c.backupStores(r), ['local']);
    expect(lab.calls.last.$2.url.queryParameters, {'enabled': '1'});
    expect(await c.backups(r, 'local'), hasLength(1));
    expect(lab.calls.last.$2.url.queryParameters, {
      'content': 'backup',
      'vmid': '100',
    });
    await c.backupNow(r, 'local');
    expect(lab.calls.last.$2.bodyFields, {
      'storage': 'local',
      'vmid': '100',
      'mode': 'snapshot',
      'compress': 'zstd',
      'remove': '0',
      'prune-backups': 'keep-all=1',
    });
    expect(c.jobs(r).single.running, isTrue);
  });
  test(
    'cluster read switches and ambiguous writes stay on one route',
    () async {
      final (lab, c, r) = await setup();
      for (final code in [401, 403, 503]) {
        lab.firstError = code;
        expect(await c.snapshots(r), hasLength(2));
        expect(lab.calls.last.$1, 2);
      }
      lab.failWrite = true;
      for (final op in ['snapshot', 'rollback', 'delsnapshot']) {
        await expectLater(c.snapshotAction(r, op, 'safe'), throwsA(anything));
      }
      await expectLater(c.backupNow(r, 'local'), throwsA(anything));
      expect(lab.submissions, 4);
      expect(
        lab.calls.where((e) => e.$2.method != 'GET').map((e) => e.$1).toSet(),
        {1},
      );
    },
  );
  test('aggregate once per node, tail logs and stop polling', () async {
    final (lab, c, r) = await setup();
    await c.loadJobs();
    expect(
      lab.calls.where((e) => e.$2.url.queryParameters['limit'] == '30'),
      hasLength(2),
    );
    await c.loadJobs(r);
    expect(c.jobs(), hasLength(3));
    final failed = c.jobs(r).singleWhere((j) => j.failed);
    expect(await c.logTail(failed), 'last');
    lab.denyLogs = true;
    await expectLater(c.logTail(failed), throwsA(anything));
    await c.backupNow(r, 'local');
    final j = c.jobs(r).singleWhere((j) => j.running);
    await c.pollJob(j);
    lab.finished = true;
    await c.pollJob(j);
    final count = lab.calls.length;
    await c.pollJob(j);
    expect(lab.calls, hasLength(count));
    expect(c.jobs(r).where((j) => j.running), isEmpty);
    expect(safeTaskText('password'), '敏感信息已隐藏');
  });
  for (final size in [
    const Size(390, 844),
    const Size(1138, 640),
    const Size(1280, 800),
    const Size(320, 844),
  ]) {
    testWidgets('protection navigation and confirmations $size', (
      tester,
    ) async {
      final tablet = size.width >= 840;
      final narrow = size.width == 320;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      tester.view.display.devicePixelRatio = 1;
      tester.view.display.size = size;
      addTearDown(tester.view.display.resetSize);
      addTearDown(tester.view.display.resetDevicePixelRatio);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      if (narrow) {
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      }
      await tester.runAsync(loadRt2w7Fonts);
      final lab = _ProtectionLab()
        ..multi = true
        ..secondContainer = true;
      await lab.init();
      final c = lab.controller;
      if (!tablet) {
        c.selectResource(
          c.resourceViewModels.firstWhere((r) => r.guestId == '100'),
        );
      }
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
      Future<void> shot(String page) async {
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        if (find.byType(SnackBar).evaluate().isNotEmpty) {
          ScaffoldMessenger.of(
            tester.element(find.byType(SnackBar).first),
          ).clearSnackBars();
          await tester.pumpAndSettle();
        }
        expect(find.byType(SnackBar), findsNothing);
        final dir = Platform.environment['PVE_PHASE_SHOTS'];
        if (dir == null) return;
        final bytes = await captureRt2w7Png(tester, key);
        final prefix = size.width == 1138
            ? 'pad-1138'
            : tablet
            ? 'pad'
            : narrow
            ? '320'
            : 'phone';
        await tester.runAsync(
          () => File('$dir/$prefix-$page.png').writeAsBytes(bytes),
        );
      }

      Future<void> tap(Finder f) async {
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      await tester.pumpAndSettle();
      expect(find.text(tablet ? '备份 · 4' : '4 份'), findsOneWidget);
      await shot(tablet ? 'overview' : 'detail');
      if (!tablet) {
        for (final action in tester.widgetList<SquareAction>(
          find.byType(SquareAction),
        )) {
          expect(tester.getSize(find.byWidget(action)), const Size.square(40));
        }
      }
      void checkFields() {
        if (narrow) return;
        for (final field in tester.widgetList<DeskField>(
          find.byType(DeskField),
        )) {
          final frames = find.descendant(
            of: find.byWidget(field),
            matching: find.byType(Container),
          );
          expect(tester.getSize(frames.last).height, 40);
        }
      }

      expect(find.text('192.0.2.101'), findsOneWidget);
      expect(c.selectedResource?.guestId, '100');
      if (tablet) {
        expect(
          tester.getSize(find.byKey(const ValueKey('segment-track'))).height,
          40,
        );
        expect(
          tester.getSize(find.byKey(const ValueKey('activity-card'))).height,
          tester.getSize(find.byKey(const ValueKey('config-card'))).height,
        );
        final title = tester.getRect(find.byKey(const ValueKey('guest-title')));
        for (final label in ['控制台', '关机', '重启']) {
          expect(
            tester.getSize(find.widgetWithText(DeskButton, label)).height,
            38,
          );
          final button = tester.getRect(find.text(label));
          expect(button.left, greaterThan(title.right));
          expect((button.center.dy - title.center.dy).abs(), lessThan(20));
        }
        expect(
          tester.getBottomLeft(find.text('资源 ID')).dy,
          lessThan(size.height),
        );
      }
      expect(find.text('2001:db8::12'), findsNothing);
      await tap(find.text('+2 个地址'));
      expect(find.text('fe80::1'), findsNothing);
      expect(find.text('192.0.2.201'), findsOneWidget);
      expect(find.text('2001:db8::12'), findsOneWidget);
      String? copied;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied = call.arguments['text'];
        return null;
      });
      try {
        await tap(
          find
              .descendant(
                of: find.byType(AlertDialog),
                matching: find.byTooltip('复制 IP'),
              )
              .last,
        );
        expect(copied, '2001:db8::12');
      } finally {
        messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      }
      await tap(find.text('关闭'));
      for (final i in [1, 2, 3]) {
        await tap(find.byKey(ValueKey('protection-$i')));
        if (i == 2) {
          expect(find.text('4 份'), findsOneWidget);
          expect(find.text('共 32.0 GiB'), findsOneWidget);
          await tap(find.text('按份数保留'));
          await tester.pump(const Duration(milliseconds: 300));
          await tester.pumpAndSettle();
          expect(find.text('保留'), findsNWidgets(3));
          expect(find.text('将被清理'), findsOneWidget);
          for (final view in tester.stateList<ScrollableState>(
            find.byType(Scrollable),
          )) {
            if (view.position.axis == Axis.vertical) view.position.jumpTo(0);
          }
        }
        await shot(['', 'snapshots', 'backups', 'tasks'][i]);
        expect(find.byTooltip('返回'), tablet ? findsNothing : findsOneWidget);
        if (i == 1) {
          expect(find.text('含内存'), findsOneWidget);
          if (tablet) checkFields();
          if (!tablet) {
            expect(find.text('创建新快照'), findsNothing);
            await tap(find.text('创建快照'));
            await shot('snapshots-sheet');
            checkFields();
            expect(find.byType(BottomSheet), findsOneWidget);
            expect(find.byType(DeskField), findsNWidgets(2));
            await tap(find.text('取消'));
          } else {
            expect(
              tester.getSize(find.widgetWithText(DeskButton, '创建快照')).height,
              42,
            );
            expect(
              tester.getSize(find.widgetWithText(DeskButton, '删除').first),
              const Size(82, 36),
            );
          }

          if (tablet) {
            expect(
              tester.getTopLeft(find.text('创建新快照')).dx,
              greaterThan(tester.getTopLeft(find.text('pre-win-update')).dx),
            );
          }
          for (final button in ['回滚到此快照', '删除']) {
            await tap(find.text(button).first);
            expect(find.byType(AlertDialog), findsOneWidget);
            await tap(find.text('取消'));
          }
        } else if (i == 2) {
          await tap(find.text('立即备份并应用留存'));
          expect(find.textContaining('不可撤销'), findsOneWidget);
          await tap(find.text('取消'));
          await tap(find.text('更多规则（每日 / 每周 / 每月）'));
          await tester.enterText(find.byType(TextField).last, '2');
          await tester.pump(const Duration(milliseconds: 300));
          await tester.pumpAndSettle();
          expect(
            lab.calls.last.$2.url.queryParameters['prune-backups'],
            'keep-last=3,keep-monthly=2',
          );
          await tap(find.text('更多规则（每日 / 每周 / 每月）'));
          lab.denyPreview = true;
          await tap(find.widgetWithText(DeskButton, '+'));
          await tester.pump(const Duration(milliseconds: 300));
          await tester.pumpAndSettle();
          expect(find.textContaining('不支持试算'), findsWidgets);
          expect(find.text('将被清理'), findsNothing);
          await tap(find.text('全部保留'));
          expect(find.byType(DeskField), findsNWidgets(2));
          checkFields();
          if (!narrow) {
            expect(
              tester.getSize(find.widgetWithText(DeskButton, '立即备份')).height,
              42,
            );
          }
          await tap(find.widgetWithText(DeskButton, '立即备份'));
          expect(find.byType(AlertDialog), findsOneWidget);
          await tap(find.text('取消'));
        } else {
          expect(find.text('主控主机 A (机房) · pve1 / VM 100'), findsWidgets);
          await tap(find.text('全局任务'));
          expect(find.text('主控主机 A (机房) · pve1 / CT 101'), findsOneWidget);
          expect(find.text('主控主机 A (机房) · pve1 / VM 100'), findsNWidgets(3));
          await shot('global-tasks');
          await tap(find.byTooltip('返回'));
          await tap(find.text('失败 · 1'));
          expect(find.text('成功'), findsNothing);
          await tap(find.textContaining('查看任务日志'));
          expect(find.text('last'), findsOneWidget);
          await tap(find.text('关闭'));
        }
        expect(lab.submissions, 0);
        if (!tablet) await tap(find.byTooltip('返回'));
      }
      if (!tablet) {
        await tap(find.byKey(const ValueKey('protection-1')));
        await tap(find.text('创建快照'));
        await tester.enterText(find.byType(TextField).first, 'before-upgrade');
        await tester.tap(find.text('创建'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(lab.submissions, 1);
        expect(find.byType(BottomSheet), findsNothing);
      }
      if (tablet) {
        await tap(find.byKey(const ValueKey('protection-2')));
        lab.denyPreview = false;
        await tap(find.text('按份数保留'));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pumpAndSettle();
        await tap(find.widgetWithText(DeskButton, '立即备份并应用留存'));
        expect(lab.submissions, 0);
        await tester.tap(find.text('确认执行'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(lab.submissions, 1);
        expect(
          lab.calls
              .singleWhere((e) => e.$2.method == 'POST')
              .$2
              .bodyFields['prune-backups'],
          'keep-last=4,keep-monthly=2',
        );
        expect(find.byType(LinearProgressIndicator), findsOneWidget);
        await tester.tap(find.byType(LinearProgressIndicator));
        await tester.pump();
        expect(find.text('进行中 · 1'), findsOneWidget);
        lab.finished = true;
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        expect(find.text('进行中 · 0'), findsOneWidget);
        final count = lab.calls
            .where((e) => e.$2.url.path.endsWith('/status'))
            .length;
        expect(count, 1);
        await tester.pump(const Duration(seconds: 5));
        expect(
          lab.calls.where((e) => e.$2.url.path.endsWith('/status')),
          hasLength(count),
        );
      }
      if (tablet) {
        c.selectResource(c.resourceViewModels.last);
        await tester.pumpAndSettle();
        expect(find.text('备份 · 0'), findsOneWidget);
        lab.guestCount = 1;
        await c.refreshAll();
        await tester.pumpAndSettle();
        expect(c.selectedResource?.guestId, '100');
        lab.guestCount = 0;
        await c.refreshAll();
        await tester.pumpAndSettle();
        expect(c.selectedResource, isNull);
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox());
    });
  }
}
