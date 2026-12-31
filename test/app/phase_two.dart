part of 'cluster_inventory_test.dart';

void phaseTwo() {
  test('pause task names in both languages', () {
    final previous = preferences.english;
    addTearDown(() => preferences.english = previous);
    for (final action in ['qmpause', 'qmsuspend']) {
      final job = RecentJob(
        '1',
        'a',
        'node',
        'host',
        'id',
        action,
        '100',
        0,
        null,
      );
      preferences.english = false;
      expect(tr(job.label), '暂停虚拟机');
      preferences.english = true;
      expect(tr(job.label), 'Suspend VM');
      expect(tr('暂停虚拟机（当前已暂停）'), 'Suspend VM (paused)');
    }
  });
  testWidgets('stopped power jobs refresh one connection once plus one retry', (
    tester,
  ) async {
    final lab = _ProtectionLab();
    await lab.init();
    final c = lab.controller;
    final r = c.resourceViewModels.first;
    final id = int.parse(r.connectionId);
    lab.reads.clear();
    final job = c.rememberJob(r, 'UPID:pve1:pause:', 'qmpause');
    await c.pollJob(job);
    expect(lab.reads, isEmpty);
    lab.finished = true;
    await c.pollJob(job);
    await c.pollJob(job);
    expect(lab.reads, [id]);
    await tester.pump(const Duration(milliseconds: 1499));
    expect(lab.reads, [id]);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump(const Duration(seconds: 3));
    expect(lab.reads, [id, id]);
    lab.paused = true;
    await c.pollJob(c.rememberJob(r, 'UPID:pve1:suspend:', 'qmsuspend'));
    expect(c.resourceViewModels.first.status, ResourceStatus.paused);
    await tester.pump(const Duration(seconds: 2));
    expect(lab.reads.length, 3);
    await c.pollJob(c.rememberJob(r, 'UPID:pve1:resume:', 'qmresume'));
    c.dispose();
    await tester.pump(const Duration(seconds: 2));
    expect(lab.reads.length, 4);
    expect(lab.submissions, 0);
  });

  testWidgets(
    'current status wins over stale inventory after pause and resume',
    (tester) async {
      final lab = _ProtectionLab()..finished = true;
      await lab.init();
      final c = lab.controller;
      final r = c.resourceViewModels.first;
      c.selectResource(r);
      var paused = true;
      var reads = 0;
      lab.protection = (i, req) {
        if (!req.url.path.endsWith('/status/current')) {
          return lab.handle(i, req);
        }
        expect(req.method, 'GET');
        expect(req.url.path, endsWith('/nodes/pve1/qemu/100/status/current'));
        reads++;
        return _json({'status': 'running', if (paused) 'qmpstatus': 'paused'});
      };
      await c.pollJob(c.rememberJob(r, 'UPID:pve1:pause:', 'qmpause'));
      expect(c.selectedResource?.status, ResourceStatus.paused);
      expect(
        c.resourceViewModels.where((v) => v.status == ResourceStatus.paused),
        hasLength(1),
      );
      await c.refreshAll();
      expect(c.selectedResource?.status, ResourceStatus.paused);
      lab.paused = true;
      paused = false;
      await c.pollJob(c.rememberJob(r, 'UPID:pve1:resume:', 'qmresume'));
      expect(c.selectedResource?.status, ResourceStatus.running);
      await c.refreshAll();
      expect(c.selectedResource?.status, ResourceStatus.running);
      await tester.pump(const Duration(seconds: 5));
      expect(reads, 2);
      expect(lab.submissions, 0);
      c.dispose();
    },
  );

  testWidgets(
    'opposite current status allows only two delayed reads per guest',
    (tester) async {
      final lab = _ProtectionLab()..finished = true;
      await lab.init();
      final c = lab.controller;
      final r = c.resourceViewModels.first;
      var reads = 0;
      lab.protection = (i, req) {
        if (!req.url.path.endsWith('/status/current')) {
          return lab.handle(i, req);
        }
        reads++;
        return _json({'status': 'running'});
      };
      await c.pollJob(c.rememberJob(r, 'UPID:pve1:stop:', 'qmstop'));
      expect(reads, 1);
      await tester.pump(const Duration(milliseconds: 1500));
      expect(reads, 2);
      await tester.pump(const Duration(milliseconds: 2500));
      expect(reads, 3);
      await tester.pump(const Duration(seconds: 5));
      expect(reads, 3);
      await c.pollJob(c.rememberJob(r, 'UPID:pve1:pause:', 'qmpause'));
      c.dispose();
      await tester.pump(const Duration(seconds: 5));
      expect(reads, 4);
      expect(lab.submissions, 0);
    },
  );

  test('phase2 MAC validation packet and isolated preferences', () async {
    SharedPreferences.setMockInitialValues({});
    const mac = '02:00:5E:10:20:30';
    final packet = WakeOnLan.packet(mac);
    expect(packet.length, 102);
    expect(packet.take(6), List.filled(6, 255));
    for (var i = 0; i < 16; i++) {
      expect(packet.sublist(6 + i * 6, 12 + i * 6), [2, 0, 94, 16, 32, 48]);
    }
    for (final bad in [
      '02-00:5e:10:20:30',
      '02:00:5E:10:20',
      'GG:00:5E:10:20:30',
    ]) {
      expect(WakeOnLan.valid(bad), false);
    }
    await WakeOnLan.save('a/pve', mac.replaceAll(':', '-'));
    expect(await WakeOnLan.read('a/pve'), mac);
    expect(await WakeOnLan.read('b/pve'), isNull);
    await Appearance().change(theme: ThemeMode.dark, en: true);
    final loaded = Appearance();
    await loaded.load();
    expect(loaded.mode, ThemeMode.dark);
    expect(loaded.english, true);
  });
  test('phase2 permission and migration checks and single writes', () async {
    final lab = _ProtectionLab();
    await lab.init();
    final c = lab.controller;
    addTearDown(c.dispose);
    final r = c.resourceViewModels.first;
    expect(
      c.migrationNodes(r).where((n) => c.canMoveTo(r, n)).map((n) => n.name),
      ['pve2'],
    );
    for (final invalid in ['pve1', 'other']) {
      await expectLater(c.migrateGuest(r, invalid), throwsA(anything));
    }
    expect(lab.submissions, 0);
    await c.migrateGuest(r, 'pve2');
    expect(lab.calls.last.$2.bodyFields, {'target': 'pve2', 'online': '1'});
    expect(c.jobs(r).single.running, isTrue);
    lab.finished = true;
    lab.moved = true;
    await c.pollJob(c.jobs(r).single);
    expect(
      c.resourceViewModels.firstWhere((v) => v.guestId == r.guestId).nodeName,
      'pve2',
    );
    lab.moved = false;
    lab.offlineSecond = true;
    await c.refreshAll();
    await expectLater(c.migrateGuest(r, 'pve2'), throwsA(anything));
    lab.offlineSecond = false;
    await c.refreshAll();
    lab.failWrite = true;
    await expectLater(c.migrateGuest(r, 'pve2'), throwsA(anything));
    for (final op in ['suspend', 'stop']) {
      await expectLater(c.extraPower(r, op), throwsA(anything));
      expect(lab.calls.last.$2.url.path, endsWith('/status/$op'));
    }
    expect(lab.submissions, 4);
    lab.failWrite = false;
    lab.paused = true;
    await c.refreshAll();
    final paused = c.resourceViewModels.first;
    expect(c.allowsExtra(paused, 'resume'), true);
    await c.extraPower(paused, 'resume');
    expect(lab.calls.last.$2.url.path, endsWith('/status/resume'));
    lab.lxc = true;
    lab.paused = false;
    await c.refreshAll();
    final ct = c.resourceViewModels.first;
    expect(c.allowsExtra(ct, 'suspend'), false);
    await c.migrateGuest(ct, 'pve2');
    expect(lab.calls.last.$2.bodyFields, {'target': 'pve2', 'restart': '1'});
    await c.extraPower(ct, 'stop');
    expect(lab.calls.last.$2.url.path, contains('/lxc/100/status/stop'));
    final denied = _ProtectionLab()..power = false;
    await denied.init();
    addTearDown(denied.controller.dispose);
    await expectLater(
      denied.controller.extraPower(
        denied.controller.resourceViewModels.first,
        'stop',
      ),
      throwsA(anything),
    );
    expect(denied.submissions, 0);
  });
  test('phase2 standalone inventory is not a migration cluster', () async {
    final lab = _Lab(standalone: true);
    await lab.init();
    final c = lab.controller;
    addTearDown(c.dispose);
    expect(c.migrationNodes(c.resourceViewModels.first), isEmpty);
    expect(
      c.wakeKey(c.nodeViewModels.first),
      isNot(c.wakeKey(c.nodeViewModels.last)),
    );
    expect(formatBytes(7 * 1024 * 1024), '7.0 MiB');
    expect(formatBytes(351981), '343.7 KiB');
  });
  test('phase2 QMP pause overrides running cluster inventory', () async {
    final lab = _ProtectionLab();
    await lab.init();
    final c = lab.controller;
    addTearDown(c.dispose);
    final r = c.resourceViewModels.first;
    lab.protection = (i, req) => req.url.path.endsWith('/status/current')
        ? _json({'qmpstatus': 'paused', 'status': 'running'})
        : lab.handle(i, req);
    expect(await c.currentPowerState(r), ResourceStatus.paused);
    await expectLater(c.extraPower(r, 'suspend'), throwsA(anything));
    expect(lab.submissions, 0);
    await c.extraPower(r, 'resume');
    expect(lab.submissions, 1);
  });
  for (final size in const [
    Size(390, 844),
    Size(1280, 800),
    Size(1138, 640),
    Size(320, 844),
  ]) {
    testWidgets('phase2 workspaces $size', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final pad = size.width >= 840, small = size.width == 320;
      final prefix = pad
          ? 'pad'
          : small
          ? '320'
          : 'phone';
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      tester.view.display.devicePixelRatio = 1;
      tester.view.display.size = size;
      addTearDown(tester.view.display.resetSize);
      addTearDown(tester.view.display.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      if (small) {
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      }
      await tester.runAsync(loadRt2w7Fonts);
      final lab = _ProtectionLab()..multi = true;
      await lab.init();
      final c = lab.controller;
      if (!pad) c.selectResource(c.resourceViewModels.first);
      final key = GlobalKey();
      addTearDown(() async {
        await preferences.change(theme: ThemeMode.system, en: false);
      });
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: ProviderScope(
            overrides: [appControllerProvider.overrideWith((ref) => c)],
            child: const PveManagerApp(),
          ),
        ),
      );
      Future<void> shot(String name) async {
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(SnackBar), findsNothing);
        final dir = Platform.environment['PVE_P2_SHOTS'];
        if (dir == null) return;
        final bytes = await captureRt2w7Png(tester, key);
        await tester.runAsync(
          () => File('$dir/$prefix-$name.png').writeAsBytes(bytes),
        );
      }

      Future<void> tap(Finder f) async {
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      await tester.pumpAndSettle();
      if (size.width == 1138) {
        await shot('1138-overview');
        await tester.pumpWidget(const SizedBox());
        return;
      }
      if (pad) await shot('overview-light');
      await tap(find.byTooltip('更多'));
      await shot(small ? 'more-menu' : 'detail-more');
      await tap(find.text('迁移到其他物理机…'));
      await shot('migrate-sheet');
      expect(find.text('确认迁移到 pve2'), findsOneWidget);
      await tap(find.text('取消'));
      await tap(find.byTooltip('更多'));
      bool enabled(String label) => tester
          .widget<ListTile>(
            find.ancestor(
              of: find.text(label),
              matching: find.byType(ListTile),
            ),
          )
          .enabled;
      expect(enabled('恢复运行（当前未暂停）'), isFalse);
      expect(enabled('暂停虚拟机'), isTrue);
      await tap(find.text('暂停虚拟机'));
      expect(find.text('确认暂停虚拟机？'), findsOneWidget);
      await tap(find.text('取消'));
      await tap(find.byTooltip('更多'));
      await tap(find.text('强制停止（硬断电）'));
      expect(find.textContaining('文件系统损坏'), findsOneWidget);
      await tap(find.text('取消'));
      lab.protection = (i, req) => req.url.path.endsWith('/status/current')
          ? _json({'qmpstatus': 'paused', 'status': 'running'})
          : lab.handle(i, req);
      lab.finished = true;
      await c.pollJob(
        c.rememberJob(c.selectedResource!, 'UPID:pve1:pause:', 'qmpause'),
      );
      await tester.pumpAndSettle();
      final pausedBadges = tester
          .widgetList<ResourceStatusBadge>(find.byType(ResourceStatusBadge))
          .where((badge) => badge.status == ResourceStatus.paused);
      expect(pausedBadges.any((badge) => !badge.compact), isTrue);
      if (pad) expect(pausedBadges.any((badge) => badge.compact), isTrue);
      await tap(find.byTooltip('更多'));
      expect(c.selectedResource?.status, ResourceStatus.paused);
      expect(find.text('已暂停', skipOffstage: false), findsWidgets);
      expect(enabled('暂停虚拟机（当前已暂停）'), isFalse);
      expect(enabled('恢复运行'), isTrue);
      await tap(find.text('恢复运行'));
      await tap(find.text('取消'));
      expect(find.text('已暂停'), findsWidgets);
      lab.protection = (i, req) => req.url.path.endsWith('/status/current')
          ? _json({'status': 'running'})
          : lab.handle(i, req);
      await tap(find.byTooltip('更多'));
      expect(enabled('暂停虚拟机'), isTrue);
      expect(c.selectedResource?.status, ResourceStatus.running);
      await tap(find.widgetWithText(ListTile, '暂停虚拟机'));
      await tap(find.text('取消'));
      expect(find.text('已暂停'), findsNothing);
      lab.protection = lab.handle;
      expect(lab.submissions, 0);
      lab.offlineSecond = true;
      await c.refreshAll();
      final node = c.nodeViewModels.firstWhere((n) => n.name == 'pve2');
      await WakeOnLan.save(c.wakeKey(node), '02:00:5E:10:20:30');
      c.setSection(AppSection.nodes);
      c.selectNode(node);
      await shot('nodes-wol');
      expect(find.text('唤醒开机 (WOL)'), findsOneWidget);
      c.setSection(AppSection.connections);
      await tester.pumpAndSettle();
      if (small) await tester.ensureVisible(find.text('外观与语言'));
      if (!pad) await shot('conn-pref');
      await tap(find.text('深色'));
      if (small) await tester.ensureVisible(find.text('外观与语言'));
      await shot('conn-dark');
      expect(
        Theme.of(tester.element(find.text('外观与语言'))).brightness,
        Brightness.dark,
      );
      lab.offlineSecond = false;
      await c.refreshAll();
      c.setSection(AppSection.resources);
      if (!pad) c.selectResource(null);
      await shot(pad ? 'overview-dark' : 'home-dark');
      if (pad) {
        await tap(find.byKey(const ValueKey('protection-2')));
        await tap(find.text('按份数保留'));
        await tester.pump(const Duration(milliseconds: 300));
        await shot('backups-dark');
        expect(find.textContaining('预览：'), findsOneWidget);
        await tap(find.byKey(const ValueKey('protection-0')));
      }
      c.setSection(AppSection.connections);
      await tester.pumpAndSettle();
      await tap(find.text('简体中文').first);
      await tap(find.text('English').last);
      expect(find.text('Language'), findsOneWidget);
      await tap(find.text('Light'));
      c.setSection(AppSection.resources);
      await tester.pumpAndSettle();
      if (pad) {
        await shot('overview-en');
        expect(find.text('Overview'), findsOneWidget);
        for (final i in [1, 2, 3]) {
          await tap(find.byKey(ValueKey('protection-$i')));
          await shot('en-$i');
        }
        c.setSection(AppSection.nodes);
        c.selectNode(c.nodeViewModels.first);
        await shot('nodes-en');
        c.setSection(AppSection.connections);
        await shot('conn-en');
      } else {
        c.selectResource(c.resourceViewModels.first);
        await shot('detail-en');
        await tap(find.byTooltip('More'));
        await shot('more-en');
        await tap(find.textContaining('Move to another host'));
        await shot('migrate-en');
        await tap(find.text('Cancel'));
        for (final i in [1, 2, 3]) {
          await tap(find.byKey(ValueKey('protection-$i')));
          await shot('en-$i');
          await tap(find.byTooltip('Back'));
        }
      }
      await tester.pumpWidget(const SizedBox());
    });
  }
}
