part of 'app_controller.dart';

class BackupRetention {
  BackupRetention(
    this.last, {
    this.daily = 0,
    this.weekly = 0,
    this.monthly = 0,
  }) {
    if (last < 1 || last > 30 || [daily, weekly, monthly].any((n) => n < 0)) {
      throw const FormatException('留存份数无效');
    }
  }
  final int last, daily, weekly, monthly;
  String get rule => [
    'keep-last=$last',
    if (daily > 0) 'keep-daily=$daily',
    if (weekly > 0) 'keep-weekly=$weekly',
    if (monthly > 0) 'keep-monthly=$monthly',
  ].join(',');
}

typedef PveRow = Map<String, dynamic>;
List<PveRow> _rows(Object? data) =>
    data is List ? data.whereType<PveRow>().toList() : [];
int epoch(Object? v) => int.tryParse('$v') ?? 0;
List<PveRow> _sorted(Object? data, String field) =>
    _rows(data)..sort((a, b) => epoch(b[field]).compareTo(epoch(a[field])));
String safeTaskText(Object? value) {
  final t = value?.toString() ?? '';
  return RegExp(
        r'pass(w(or)?d)?|secret|token|ticket|csrf|cookie|authorization|pve:|://[^/ ]+@|密码|口令',
        caseSensitive: false,
      ).hasMatch(t)
      ? '敏感信息已隐藏'
      : t;
}

bool validSnapshot(String name) =>
    RegExp(r'^[A-Za-z][A-Za-z0-9_-]{0,39}$').hasMatch(name) &&
    name != 'current';

List<String> guestAddresses(Object? data) {
  final primary = <String>{}, bridges = <String>{}, ipv6 = <String>{};
  final virtual = RegExp(r'^(docker|br-|veth)', caseSensitive: false);
  for (final row in _rows(data is Map ? data['result'] : data)) {
    if (row['name'] == 'lo') continue;
    final bridge = virtual.hasMatch(row['name']?.toString() ?? '');
    for (final raw in [
      row['inet'],
      row['inet6'],
      for (final entry in _rows(row['ip-addresses'])) entry['ip-address'],
    ]) {
      if (raw is! String) continue;
      final ip = raw.split('/').first.trim();
      final parsed = InternetAddress.tryParse(ip);
      if (parsed == null ||
          parsed.isLoopback ||
          parsed.isLinkLocal ||
          parsed.isMulticast ||
          parsed.rawAddress.every((b) => b == 0)) {
        continue;
      }
      if (parsed.type == InternetAddressType.IPv6) {
        ipv6.add(ip);
      } else if (bridge ||
          (parsed.rawAddress[0] == 172 && parsed.rawAddress[1] == 17)) {
        bridges.add(ip);
      } else {
        primary.add(ip);
      }
    }
  }
  return {...primary, ...bridges, ...ipv6}.toList();
}

class RecentJob {
  RecentJob(
    this.connection,
    this.physical,
    this.node,
    this.host,
    this.upid,
    this.action,
    this.guest,
    this.started,
    this.exit,
  );
  final String connection, physical, node, host, upid, action, guest;
  final int started;
  final String? exit;
  bool get running => exit == null;
  bool get failed => !running && exit != 'OK';
  String get label => switch (action) {
    'vzdump' => '立即备份',
    'qmsnapshot' || 'vzsnapshot' => '创建快照',
    'qmrollback' || 'vzrollback' => '回滚快照',
    'qmdelsnapshot' || 'vzdelsnapshot' => '删除快照',
    'qmstart' || 'vzstart' => '开机',
    'qmshutdown' || 'vzshutdown' => '正常关机',
    'qmreboot' || 'vzreboot' => '重启',
    'qmpause' || 'qmsuspend' => '暂停虚拟机',
    'qmresume' => '恢复运行',
    'qmstop' || 'vzstop' => '停止',
    'startall' => '批量启动',
    'stopall' => '批量关机',
    'aptupdate' => '更新软件源',
    'vncshell' || 'vncproxy' || 'termproxy' => '控制台',
    'qmmigrate' || 'qmigrate' || 'vzmigrate' => '迁移资源',
    _ => '节点任务',
  };
  String get key => '$physical/$upid';
  RecentJob stopped(String result) => RecentJob(
    connection,
    physical,
    node,
    host,
    upid,
    action,
    guest,
    started,
    result,
  );
}

extension Protection on AppController {
  String jobTarget(RecentJob job) {
    if (job.guest.isEmpty) return job.host;
    final vmid = int.tryParse(job.guest);
    final kind = _resources[job.connection]
        ?.where((r) => r.node == job.node && r.vmId == vmid)
        .firstOrNull
        ?.type;
    final container = kind == null
        ? job.action.startsWith('vz')
        : kind == PveResourceType.lxc;
    return '${job.host} / ${container ? 'CT' : 'VM'} ${job.guest}';
  }

  Future<T> _readNode<T>(
    String id,
    Future<T> Function(PveApiClient, PveSession) read,
  ) async {
    final peers = _peers(id);
    Object? last;
    for (final p in [
      ...peers.where((e) => e.id == id),
      ...peers.where((e) => e.id != id),
    ]) {
      final client = _clients[p.id];
      if (client == null) continue;
      try {
        final session = await _freshSession(p.id);
        if (session == null || client != _clients[p.id] || _disposed) continue;
        return await read(client, session);
      } on PveException catch (e) {
        if (e is! PveAuthenticationException &&
            e is! PvePermissionException &&
            e is! PveNetworkException &&
            e is! PveTimeoutException &&
            (e.statusCode ?? 0) < 502) {
          rethrow;
        }
        last = e;
      }
    }
    throw last ?? const PveAuthenticationException('请重新连接');
  }

  Future<Object?> _fetch(
    ResourceViewModel r,
    List<String> path, [
    Map<String, String>? query,
  ]) => _readNode(
    r.connectionId,
    (c, s) => c.nodeRequest(s, r.nodeName, path, query: query),
  );
  List<String> _guest(ResourceViewModel r) => [r.kind.name, r.guestId];
  Future<List<String>> addresses(ResourceViewModel r) async {
    if (!r.isRunning) return [];
    try {
      return guestAddresses(
        await _fetch(r, [
          ..._guest(r),
          if (r.kind == ResourceKind.qemu) ...[
            'agent',
            'network-get-interfaces',
          ] else
            'interfaces',
        ]).timeout(const Duration(seconds: 8)),
      );
    } on Object {
      return [];
    }
  }

  Future<List<PveRow>> snapshots(ResourceViewModel r) async =>
      _sorted(await _fetch(r, [..._guest(r), 'snapshot']), 'snaptime')
        ..removeWhere((e) => e['name'] == 'current' || e['name'] is! String);
  Future<List<String>> backupStores(ResourceViewModel r) async => [
    for (final e in _rows(await _fetch(r, ['storage'], {'enabled': '1'})))
      if (e['storage'] is String &&
          e['active'] != 0 &&
          e['enabled'] != 0 &&
          '${e['content']}'.split(',').map((s) => s.trim()).contains('backup'))
        e['storage'] as String,
  ];
  Future<List<PveRow>> backups(ResourceViewModel r, String storage) async => [
    for (final e in _sorted(
      await _fetch(
        r,
        ['storage', storage, 'content'],
        {'content': 'backup', 'vmid': r.guestId},
      ),
      'ctime',
    ))
      if ('${e['vmid'] ?? RegExp(r'vzdump-(?:qemu|lxc)-(\d+)-').firstMatch('${e['volid']}')?.group(1)}' ==
          r.guestId)
        {...e, 'storage': storage},
  ];

  Future<void> snapshotAction(
    ResourceViewModel r,
    String operation,
    String name, {
    String description = '',
    bool memory = false,
  }) {
    if (!validSnapshot(name) ||
        !['snapshot', 'rollback', 'delsnapshot'].contains(operation)) {
      throw const FormatException(
        '快照名称须以字母开头，仅限字母、数字、_ 和 -，最多 40 字符，不能为 current',
      );
    }
    final create = operation == 'snapshot';
    return _submit(
      r,
      '${r.kind == ResourceKind.qemu ? 'qm' : 'vz'}$operation',
      [
        ..._guest(r),
        'snapshot',
        if (!create) name,
        if (operation == 'rollback') 'rollback',
      ],
      {
        if (create) ...{
          'snapname': name,
          if (description.trim().isNotEmpty) 'description': description.trim(),
          if (memory && r.kind == ResourceKind.qemu && r.isRunning)
            'vmstate': '1',
        },
      },
      delete: operation == 'delsnapshot',
    );
  }

  // Only GET the PVE dry run. The backup job itself handles any rotation.
  Future<Map<String, bool>> previewRetention(
    ResourceViewModel r,
    String storage,
    BackupRetention retention,
  ) async {
    final type = r.kind == ResourceKind.qemu ? 'qemu' : 'lxc';
    final data = await _fetch(
      r,
      ['storage', storage, 'prunebackups'],
      {'vmid': r.guestId, 'type': type, 'prune-backups': retention.rule},
    );
    if (data is! List) throw const FormatException('无法读取试算结果');
    final marks = <String, bool>{};
    for (final row in _rows(data)) {
      final id = row['volid'];
      if (id is! String ||
          !id.startsWith('$storage:') ||
          (row['vmid'] != null && '${row['vmid']}' != r.guestId) ||
          (row['type'] != null && row['type'] != type)) {
        continue;
      }
      if (const [
        'keep',
        'remove',
        'protected',
        'renamed',
      ].contains(row['mark'])) {
        marks[id] = row['mark'] == 'remove';
      }
    }
    return marks;
  }

  Future<void> backupNow(
    ResourceViewModel r,
    String storage, {
    String mode = 'snapshot',
    String compress = 'zstd',
    BackupRetention? retention,
  }) {
    if (storage.isEmpty ||
        !['snapshot', 'suspend', 'stop'].contains(mode) ||
        !['zstd', 'gzip', '0'].contains(compress)) {
      throw const FormatException('备份参数无效');
    }
    return _submit(
      r,
      'vzdump',
      ['vzdump'],
      {
        'storage': storage,
        'vmid': r.guestId,
        'mode': mode,
        'compress': compress,
        'remove': retention == null ? '0' : '1',
        'prune-backups': retention?.rule ?? 'keep-all=1',
      },
    );
  }

  String wakeKey(NodeViewModel node) =>
      '${_scope(node.connectionId)}/${node.name}';

  List<NodeViewModel> migrationNodes(ResourceViewModel r) {
    final cluster = _identities[r.connectionId];
    if (cluster == null ||
        !cluster.members.contains(r.nodeName) ||
        !(_permissions[r.connectionId]?.allows(
              'VM.Migrate',
              '/vms/${r.guestId}',
            ) ??
            false)) {
      return [];
    }
    return nodeViewModels
        .where(
          (n) =>
              n.connectionId == r.connectionId &&
              cluster.members.contains(n.name),
        )
        .toList();
  }

  bool canMoveTo(ResourceViewModel r, NodeViewModel n) =>
      n.name != r.nodeName &&
      n.status == NodeStatus.online &&
      !_nodeIsBusy(n.connectionId, n.name) &&
      (r.status == ResourceStatus.running ||
          r.status == ResourceStatus.stopped) &&
      !r.isBusy;

  ResourceStatus _displayPower(PveResource resource) {
    final live = _livePower[resource.stableId];
    return live != null && live.node == resource.node
        ? live.status
        : AppController._resourceStatus(resource.status);
  }

  Future<ResourceStatus?> _readPower(PveResource resource) async {
    final key = resource.stableId;
    final id = resource.connectionId;
    final client = _clients[id];
    final token = _powerReads[key] = Object();
    try {
      final data = await _readNode(
        id,
        (c, s) => c.nodeRequest(s, resource.node, [
          resource.type.name,
          resource.vmId.toString(),
          'status',
          'current',
        ]),
      );
      if (_disposed ||
          client != _clients[id] ||
          _powerReads[key] != token ||
          _findResource(key)?.node != resource.node ||
          data is! Map) {
        return null;
      }
      final status = switch ((data['status'], data['qmpstatus'])) {
        ('stopped', _) => ResourceStatus.stopped,
        ('paused' || 'suspended', _) || (_, 'paused') => ResourceStatus.paused,
        ('running', _) || (_, 'running') => ResourceStatus.running,
        _ => null,
      };
      if (status != null) {
        _livePower[key] = (
          node: resource.node,
          status: status,
          until: _now().add(const Duration(seconds: 6)),
        );
        _notify();
      }
      return status;
    } on Object {
      // The inventory remains usable when VM.Audit is unavailable.
      return null;
    } finally {
      if (_powerReads[key] == token) _powerReads.remove(key);
    }
  }

  Future<ResourceStatus> currentPowerState(ResourceViewModel r) async {
    final resource = _findResource(r.id);
    if (resource == null || resource.node != r.nodeName) return r.status;
    return await _readPower(resource) ??
        _displayPower(_findResource(r.id) ?? resource);
  }

  bool allowsExtra(ResourceViewModel r, String op, {ResourceStatus? state}) {
    if (!r.capabilities.canPower || r.isBusy) return false;
    final vm = r.kind == ResourceKind.qemu;
    final current = state ?? r.status;
    return switch (op) {
      'stop' =>
        current == ResourceStatus.running || current == ResourceStatus.paused,
      'suspend' => vm && current == ResourceStatus.running,
      'resume' => vm && current == ResourceStatus.paused,
      _ => false,
    };
  }

  Future<void> extraPower(ResourceViewModel r, String op) async {
    final state = await currentPowerState(r);
    if (!allowsExtra(r, op, state: state)) {
      throw const PvePermissionException('操作不可用');
    }
    await _submit(
      r,
      "${r.kind == ResourceKind.qemu ? 'qm' : 'vz'}$op",
      [..._guest(r), 'status', op],
      {},
      expectedStatus: state,
      validate: (live) => allowsExtra(live, op),
    );
  }

  Future<void> migrateGuest(ResourceViewModel r, String target) async {
    final identity = _identities[r.connectionId]?.key;
    bool allowed(ResourceViewModel live) =>
        identity != null &&
        _identities[live.connectionId]?.key == identity &&
        migrationNodes(live).any((n) => n.name == target && canMoveTo(live, n));
    if (!allowed(r)) throw const PvePermissionException('无法迁移到该节点');
    final vm = r.kind == ResourceKind.qemu;
    await _submit(
      r,
      vm ? 'qmigrate' : 'vzmigrate',
      [..._guest(r), 'migrate'],
      {'target': target, if (r.isRunning) (vm ? 'online' : 'restart'): '1'},
      validate: allowed,
    );
  }

  Future<void> _submit(
    ResourceViewModel r,
    String action,
    List<String> path,
    Map<String, String> form, {
    bool delete = false,
    ResourceStatus? expectedStatus,
    bool Function(ResourceViewModel)? validate,
  }) async {
    final id = r.connectionId;
    final key = '${r.groupId}/${r.guestId}';
    if (!_submitting.add(key)) throw const PveApiException('正在提交');
    try {
      final c = _clients[id];
      final session = await _freshSession(id);
      final resource = _findResource(r.id);
      if (c == null ||
          session == null ||
          _clients[id] != c ||
          _disposed ||
          !_canOperateConnection(id) ||
          !_preferredSource(id) ||
          resource == null ||
          resource.node != r.nodeName ||
          resource.lock != null ||
          resource.isTemplate ||
          _resourceSampleIsStale(resource) ||
          _nodeIsBusy(id, r.nodeName) ||
          _resourceActions.containsKey(r.id) ||
          (form.containsKey('vmstate') && !resource.isRunning)) {
        throw const PveApiException('资源状态已变化，请刷新');
      }
      if (validate != null) {
        final live = resourceViewModels
            .where((item) => item.id == r.id)
            .firstOrNull;
        if (live == null ||
            live.status != (expectedStatus ?? r.status) ||
            live.kind != r.kind ||
            !validate(live)) {
          throw const PveApiException('资源状态已变化，请刷新');
        }
      }
      final result = await c.nodeRequest(
        session,
        r.nodeName,
        path,
        form: delete ? null : form,
        delete: delete,
      );
      if (result is String && result.startsWith('UPID:') && _clients[id] == c) {
        rememberJob(r, result, action);
      }
    } finally {
      _submitting.remove(key);
    }
  }

  RecentJob rememberJob(ResourceViewModel r, String upid, String action) {
    final job = RecentJob(
      r.connectionId,
      r.groupId,
      r.nodeName,
      r.hostLabel,
      upid,
      action,
      r.guestId,
      _now().millisecondsSinceEpoch ~/ 1000,
      null,
    );
    _sessionJobs.add(job.key);
    _recent[job.key] = job;
    _notify();
    return job;
  }

  List<RecentJob> jobs([ResourceViewModel? r]) =>
      _recent.values
          .where(
            (j) => r == null || j.physical == r.groupId && j.guest == r.guestId,
          )
          .toList()
        ..sort((a, b) => b.started.compareTo(a.started));
  Future<void> loadJobs([
    ResourceViewModel? resource,
    ValueChanged<Timer>? onRetry,
  ]) async {
    final targets = <String, ({String id, String node, String host})>{};
    if (resource != null) {
      targets[resource.groupId] = (
        id: resource.connectionId,
        node: resource.nodeName,
        host: resource.hostLabel,
      );
    } else {
      for (final n in nodeViewModels) {
        targets[_physicalId(n.connectionId, n.name)] = (
          id: n.connectionId,
          node: n.name,
          host: n.connectionName.isEmpty
              ? n.name
              : '${n.connectionName} · ${n.name}',
        );
      }
    }
    await Future.wait(
      targets.entries.map((entry) async {
        final n = entry.value;
        final data = await _readNode(
          n.id,
          (c, s) => c.nodeRequest(s, n.node, ['tasks'], query: {'limit': '30'}),
        );
        if (_disposed || profileById(n.id) == null) return;
        final rows = _rows(data);
        final visible = rows.map((row) => row['upid']).toSet();
        _recent.removeWhere(
          (key, j) =>
              j.physical == entry.key &&
              !_sessionJobs.contains(key) &&
              !visible.contains(j.upid),
        );
        for (final row in rows) {
          final upid = row['upid'];
          if (upid is! String || !upid.startsWith('UPID:')) continue;
          final old = _recent['${entry.key}/$upid'];
          if (old != null && !old.running && old.host == n.host) continue;
          final status = row['status'];
          final exit =
              old?.exit ??
              row['exitstatus'] ??
              (status == 'stopped'
                  ? '结果未知'
                  : status == 'running'
                  ? null
                  : status);
          final rawId = '${row['id']}';
          final job = RecentJob(
            n.id,
            entry.key,
            n.node,
            n.host,
            upid,
            '${row['type'] ?? old?.action}',
            old?.guest ?? (int.tryParse(rawId) == null ? '' : rawId),
            epoch(row['starttime'] ?? old?.started),
            exit == null ? null : safeTaskText(exit),
          );
          _recent[job.key] = job;
          if (old != null && old.running && !job.running) {
            await _refreshPowerJob(job, onRetry: onRetry);
          }
        }
      }),
    );
  }

  Future<void> pollJob(RecentJob j, {ValueChanged<Timer>? onRetry}) async {
    if (_recent[j.key]?.running != true) return;
    final result = await _readNode(
      j.connection,
      (c, s) => c.getTaskStatus(
        s,
        PveTask.pending(connectionId: c.profile.id, node: j.node, upid: j.upid),
      ),
    );
    if (result.isComplete && _recent[j.key]?.running == true) {
      _recent[j.key] = j.stopped(safeTaskText(result.exitStatus ?? '结果未知'));
      if (const {'qmigrate', 'qmmigrate', 'vzmigrate'}.contains(j.action)) {
        await refreshAll();
      } else {
        await _refreshPowerJob(j, onRetry: onRetry);
      }
    }
  }

  Future<void> _refreshPowerJob(
    RecentJob job, {
    int attempt = 0,
    ValueChanged<Timer>? onRetry,
  }) async {
    final expected = switch (job.action) {
      'qmpause' || 'qmsuspend' => ResourceStatus.paused,
      'qmresume' ||
      'qmstart' ||
      'qmreboot' ||
      'vzstart' ||
      'vzreboot' => ResourceStatus.running,
      'qmstop' ||
      'qmshutdown' ||
      'vzstop' ||
      'vzshutdown' => ResourceStatus.stopped,
      _ => null,
    };
    if (_disposed || expected == null) return;
    final id = job.connection;
    final profile = profileById(id);
    final client = _clients[id];
    final session = _sessions[id];
    if (profile == null || client == null || session == null) return;
    final generation = _clientGenerations[id] ?? 0;
    final type = job.action.startsWith('vz') ? 'lxc' : 'qemu';
    final key = '$id:$type:${job.guest}';
    _powerRetries.remove(key)?.cancel();
    final resource = _findResource(key);
    final current = resource != null && resource.node == job.node
        ? _readPower(resource)
        : null;
    try {
      await _sampleResources(profile, client, generation, session);
    } on Object {
      // An inventory failure must not suppress a successful current read.
    }
    final status = await current;
    if (!_isActiveClient(profile, client, generation)) return;
    _notify();
    final latest = _findResource(key);
    if (_powerRetries[key]?.isActive == true ||
        latest == null ||
        latest.node != job.node ||
        _displayPower(latest) == expected ||
        attempt >= (status == null ? 1 : 2)) {
      return;
    }
    final timer = _powerRetries[key] = Timer(
      Duration(milliseconds: attempt == 0 ? 1500 : 2500),
      () {
        _powerRetries.remove(key);
        if (_isActiveClient(profile, client, generation)) {
          unawaited(
            _refreshPowerJob(job, attempt: attempt + 1, onRetry: onRetry),
          );
        }
      },
    );
    onRetry?.call(timer);
  }

  Future<String> logTail(RecentJob j) => _readNode(j.connection, (c, s) async {
    var total = 0;
    Future<List<PveRow>> page(int start) async => _rows(
      await c.nodeRequest(
        s,
        j.node,
        ['tasks', j.upid, 'log'],
        query: {'start': '$start', 'limit': '20'},
        total: (n) => total = n,
      ),
    );
    var lines = await page(0);
    if (total > 20) {
      lines = await page(total - 20);
    } else if (total == 0 && lines.length == 20) {
      // Older proxies can omit the total. Locate the last page by log line number.
      var offset = 0;
      while (lines.length == 20) {
        final next = await page(offset + 20);
        if (next.isEmpty || epoch(next.first['n']) <= epoch(lines.last['n'])) {
          break;
        }
        offset += 20;
        if (next.length < 20) {
          lines = [...lines, ...next];
          break;
        }
        lines = next;
      }
    }
    return lines
        .skip(lines.length > 20 ? lines.length - 20 : 0)
        .map((e) => safeTaskText(e['t']))
        .join('\n');
  });
}
