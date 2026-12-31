import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../core/errors/pve_exception.dart';
import '../core/network/pve_api_client.dart';
import '../features/connections/data/connection_store.dart';
import '../features/connections/domain/connection_profile.dart';
import '../features/connections/domain/pve_session.dart';
import '../features/nodes/domain/pve_node.dart';
import '../features/nodes/domain/cluster_identity.dart';
import '../features/nodes/domain/pve_node_metrics.dart';
import '../features/resources/domain/pve_permissions.dart';
import '../features/resources/domain/pve_resource.dart';
import '../features/resources/domain/pve_task.dart';
import '../presentation/view_models.dart';
import '../presentation/nodes/node_monitoring_state.dart';
import '../presentation/nodes/node_power_task.dart';

part 'protection.dart';

final appControllerProvider = ChangeNotifierProvider<AppController>((ref) {
  return AppController()..initialize();
});

sealed class ConnectionFlowResult {
  const ConnectionFlowResult();
}

final class ConnectionFlowSucceeded extends ConnectionFlowResult {
  const ConnectionFlowSucceeded({required this.saved});

  final bool saved;
}

final class ConnectionFlowNeedsTotp extends ConnectionFlowResult {
  const ConnectionFlowNeedsTotp({required this.availableMethods});

  final Set<String> availableMethods;
}

final class ConnectionFlowNeedsCertificate extends ConnectionFlowResult {
  const ConnectionFlowNeedsCertificate({required this.prompt});

  final CertificatePromptViewModel prompt;
}

final class ConnectionFlowFailed extends ConnectionFlowResult {
  const ConnectionFlowFailed(this.message);

  final String message;
}

class ConsoleLaunch {
  const ConsoleLaunch({
    required this.title,
    required this.origin,
    required this.ticket,
    required this.consoleType,
    required this.node,
    required this.vmid,
    this.pinnedSha256,
  });

  final String title;
  final String origin;
  final String ticket;
  final String consoleType;
  final String node;
  final int vmid;
  final String? pinnedSha256;
}

class AppController extends ChangeNotifier {
  AppController({
    ConnectionStore? store,
    DateTime Function()? now,
    Future<void> Function(Duration)? operationDelay,
    this.guestShutdownTimeout = const Duration(minutes: 30),
    this.guestStatusConfirmationTimeout = const Duration(seconds: 30),
    PveApiClient Function(ConnectionProfile profile, String? pin)?
    clientFactory,
  }) : _store = store ?? ConnectionStore(),
       _now = now ?? DateTime.now,
       _operationDelay = operationDelay ?? Future<void>.delayed,
       _clientFactory = clientFactory ?? _defaultClientFactory;

  final ConnectionStore _store;
  final DateTime Function() _now;
  final Future<void> Function(Duration) _operationDelay;
  final Duration guestShutdownTimeout;
  final Duration guestStatusConfirmationTimeout;
  final _sessionJobs = <String>{};
  final _powerReads = <String, Object>{};
  final _livePower =
      <String, ({String node, ResourceStatus status, DateTime until})>{};
  final _powerRetries = <String, Timer>{};
  final _recent = <String, RecentJob>{};
  final _submitting = <String>{};
  final Map<String, NodePowerTaskViewModel> _nodePowerTasks = {};
  final Set<String> _nodeCommandTasks = {};
  final Set<String> _recoveredPowerTasks = {};
  final Set<String> _unavailableNodes = {};
  final Set<String> _resourceRefreshErrors = {};
  final Set<String> _nodeRefreshErrors = {};
  final Map<String, Object> _resourceSampleTokens = {};
  final Map<String, Object> _nodeSampleTokens = {};
  final Map<String, DateTime> _resourceUpdatedAt = {};
  final Map<String, NodeMonitoringState> _nodeMonitoring = {};
  final Map<String, Object> _monitoringRequests = {};
  final Map<String, DateTime> _monitoringAttempts = {};
  final PveApiClient Function(ConnectionProfile profile, String? pin)
  _clientFactory;

  static PveApiClient _defaultClientFactory(
    ConnectionProfile profile,
    String? pin,
  ) => PveApiClient(profile: profile, pinnedCertificateFingerprint: pin);
  final Map<String, PveApiClient> _clients = <String, PveApiClient>{};
  final Map<String, int> _clientGenerations = <String, int>{};
  final Map<String, PveSession> _sessions = <String, PveSession>{};
  final Map<String, Future<void>> _connectionRuns = <String, Future<void>>{};
  final Map<String, int> _connectionGenerations = <String, int>{};
  final Map<String, List<PveResource>> _resources =
      <String, List<PveResource>>{};
  final Map<String, List<PveNode>> _nodes = <String, List<PveNode>>{};
  final Map<String, PvePermissions> _permissions = <String, PvePermissions>{};
  final Map<String, ConnectionStatus> _connectionStatuses =
      <String, ConnectionStatus>{};
  final Map<String, String> _connectionDetails = <String, String>{};
  final Map<String, String?> _certificatePins = <String, String?>{};
  final Map<String, PveCertificateException> _certificateErrors =
      <String, PveCertificateException>{};
  final Map<String, ResourcePowerAction> _resourceActions =
      <String, ResourcePowerAction>{};
  final Map<String, NodePowerAction> _nodeActions = <String, NodePowerAction>{};
  final Map<String, Object> _operationTokens = <String, Object>{};
  final Map<String, String> _operationMessages = <String, String>{};

  final Uuid _uuid = const Uuid();
  List<ConnectionProfile> _profiles = <ConnectionProfile>[];
  AppSection _section = AppSection.resources;
  ResourceFilterViewModel _resourceFilter = const ResourceFilterViewModel();
  NodeFilterViewModel _nodeFilter = const NodeFilterViewModel();
  String? _selectedResourceId;
  String? _selectedNodeId;
  bool _initializing = true;
  bool _refreshing = false;
  bool _foreground = true;
  DateTime? _backgroundSince;
  bool _disposed = false;
  Timer? _refreshTimer;
  _PendingConnection? _pendingConnection;
  int _pendingGeneration = 0;
  final Map<String, DateTime> _lastUpdatedAt = {};
  Future<void> _connectionWrites = Future<void>.value();
  PveApiClient? _pendingClient;
  String? _pendingClientPin;
  PveCertificateException? _pendingCertificateError;
  String? _pendingTotpChallenge;
  String? _approvedPendingPin;
  String? _notice;
  bool _noticeIsError = false;
  int _noticeSerial = 0;

  List<ConnectionProfile> get profiles => List.unmodifiable(_profiles);
  AppSection get section => _section;
  ResourceFilterViewModel get resourceFilter => _resourceFilter;
  NodeFilterViewModel get nodeFilter => _nodeFilter;
  String? get selectedResourceId => _selectedResourceId;
  String? get selectedNodeId => _selectedNodeId;
  bool get isInitializing => _initializing;
  bool get isRefreshing => _refreshing;
  String? get notice => _notice;
  bool get noticeIsError => _noticeIsError;
  int get noticeSerial => _noticeSerial;

  List<NodePowerTaskViewModel> get nodePowerTasks =>
      List.unmodifiable(_nodePowerTasks.values.toList().reversed);

  String? get latestNodePowerTaskId => _nodePowerTasks.keys.lastOrNull;

  NodePowerTaskViewModel? nodePowerTaskById(String id) => _nodePowerTasks[id];

  NodePowerTaskViewModel? _powerTaskForNode(String nodeId) => _nodePowerTasks
      .values
      .toList()
      .reversed
      .where((task) => task.nodeId == nodeId)
      .firstOrNull;

  bool _nodeIsBusy(String connectionId, String node) => _peers(
    connectionId,
  ).any((p) => _nodeActions.containsKey('${p.id}:$node'));

  bool _resourceSampleIsStale(PveResource resource) =>
      _resourceRefreshErrors.contains(resource.connectionId) ||
      _unavailableNodes.contains('${resource.connectionId}:${resource.node}') ||
      (_nodes[resource.connectionId]?.any(
            (node) =>
                node.name == resource.node &&
                node.status == PveNodeStatus.offline,
          ) ??
          false);

  bool _hasConfirmedGuestStop(PveResource resource) {
    final task = _powerTaskForNode('${resource.connectionId}:${resource.node}');
    if (task == null ||
        task.action != NodePowerAction.shutdown ||
        !_nodeCommandTasks.contains(task.id) ||
        _recoveredPowerTasks.contains(task.id) ||
        task.stage == NodePowerStage.failed ||
        resource.status != PveResourceStatus.stopped) {
      return false;
    }
    final sampledAt = _resourceUpdatedAt[resource.connectionId];
    return (sampledAt == null || !sampledAt.isAfter(task.updatedAt)) &&
        task.guests.any(
          (guest) =>
              guest.id == resource.stableId &&
              guest.status == GuestShutdownStatus.stopped,
        );
  }

  bool _hasConfirmedNodeOffline(PveNode node) {
    final task = _powerTaskForNode(node.stableId);
    return task != null &&
        task.isComplete &&
        task.action == NodePowerAction.shutdown &&
        !_recoveredPowerTasks.contains(task.id);
  }

  DateTime? lastUpdatedAtFor(String? connectionId) {
    final values = _profiles
        .where((p) => connectionId == null || p.id == connectionId)
        .map((p) => _lastUpdatedAt[p.id])
        .whereType<DateTime>()
        .toList();
    if (values.isEmpty) return null;
    return values.reduce((a, b) => a.isAfter(b) ? a : b);
  }

  bool connectionIsOnline(String? connectionId) {
    final profiles = _profiles
        .where((p) => connectionId == null || p.id == connectionId)
        .toList();
    return profiles.isNotEmpty &&
        profiles.any(
          (p) => _connectionStatuses[p.id] == ConnectionStatus.connected,
        );
  }

  List<ConnectionOptionViewModel> get connectionOptions => _profiles
      .map(
        (profile) => ConnectionOptionViewModel(
          id: profile.id,
          name: profile.name,
          status: _connectionStatuses[profile.id] ?? ConnectionStatus.unknown,
        ),
      )
      .toList(growable: false);

  final _identities = <String, ClusterIdentity>{};
  final _preferred = <String, String>{};
  String _scope(String id) => _identities[id]?.key ?? id;
  List<ConnectionProfile> _peers(String id) =>
      _profiles.where((p) => _scope(p.id) == _scope(id)).toList();

  // Keep operations bound to their authenticated route. Only one snapshot
  // per scope can supply inventory, even during a migration.
  Iterable<ConnectionProfile> get _sources sync* {
    final seen = <String>{};
    for (final p in _profiles) {
      final key = _scope(p.id);
      if (!seen.add(key)) continue;
      if (!_identities.containsKey(p.id)) {
        yield p;
        continue;
      }
      final peers = _peers(p.id);
      yield peers.where((e) => e.id == _preferred[key]).firstOrNull ??
          peers.first;
    }
  }

  bool _preferredSource(String id) => _sources.any((p) => p.id == id);
  String _alias(ConnectionProfile p, String node) {
    final owner = _identities.containsKey(p.id)
        ? _peers(
            p.id,
          ).where((e) => _identities[e.id]?.localNode == node).firstOrNull
        : p;
    if (owner == null || owner.name == owner.host || owner.name == node) {
      return '';
    }
    return owner.name;
  }

  String _physicalId(String id, String node) => '${_peers(id).first.id}:$node';

  List<HostViewModel> get physicalHosts {
    final result = <HostViewModel>[];
    for (final host in hostViewModels) {
      final id = host.id;
      final nodes = {
        for (final n in _nodes[id] ?? const <PveNode>[]) n.name: n,
      };
      final guests = _resources[id] ?? const <PveResource>[];
      final names = {...nodes.keys, ...guests.map((r) => r.node)}.toList()
        ..sort();

      for (final name in names) {
        final node = nodes[name];
        final alias = _alias(profileById(id)!, name);
        result.add(
          HostViewModel(
            id: _physicalId(id, name),
            alias: alias.isEmpty ? name : alias,
            endpoint: alias.isEmpty ? '' : name,
            status: node?.status == PveNodeStatus.offline
                ? ConnectionStatus.networkUnavailable
                : host.status,
            isStale: host.isStale || node == null || !node.isOnline,
            lastSuccess: node == null || host.lastSuccess == null
                ? null
                : _summarizeHost(
                    [node],
                    guests.where((r) => r.node == name).toList(),
                    updatedAt: host.lastSuccess!.updatedAt,
                  ),
          ),
        );
      }
    }
    return result;
  }

  String? routeFor(String? filter) {
    if (filter == null) return null;
    return _sources
            .where(
              (p) =>
                  p.id == filter ||
                  filter.startsWith('${_peers(p.id).first.id}:'),
            )
            .firstOrNull
            ?.id ??
        filter;
  }

  List<ConnectionViewModel> get connectionViewModels {
    final sourceIds = _sources.map((p) => p.id).toSet();
    return _profiles
        .map((profile) {
          final status =
              _connectionStatuses[profile.id] ?? ConnectionStatus.unknown;
          final pin = _certificatePins[profile.id];
          final certificateError = _certificateErrors[profile.id];
          final certificateStatus =
              certificateError is PveCertificateMismatchException
              ? CertificateStatus.changed
              : certificateError != null
              ? CertificateStatus.untrusted
              : pin != null
              ? CertificateStatus.pinned
              : status == ConnectionStatus.connected
              ? CertificateStatus.systemTrusted
              : CertificateStatus.unknown;
          return ConnectionViewModel(
            id: profile.id,
            name: profile.name,
            host: profile.host,
            port: profile.port,
            username: profile.username,
            realm: profile.realm,
            status: status,
            certificateStatus: certificateStatus,
            rememberPassword: profile.rememberPassword,
            detail: _connectionDetails[profile.id],
            localNode: _identities[profile.id]?.localNode,
            entryRole: _peers(profile.id).length < 2
                ? null
                : sourceIds.contains(profile.id)
                ? '主入口 · 已去重'
                : '备用入口 · 已去重',
            groupKey: _peers(profile.id).length < 2 ? null : _scope(profile.id),
          );
        })
        .toList(growable: false);
  }

  final Map<String, HostSnapshot> _hostSnapshots = {};

  /// In-memory only. Rename retains the snapshot, removal or authority/account
  /// replacement clears it. Re-read on controller notifications. After three
  /// polling intervals, failed reads or disconnection only lastSuccess remains.
  List<HostViewModel> get hostViewModels => connectionViewModels
      .where((e) => e.groupKey == null || _preferredSource(e.id))
      .map((connection) {
        final id = connection.id;
        final sample = _hostSnapshots[id];
        return HostViewModel(
          id: id,
          alias: connection.name,
          endpoint: connection.endpoint,
          status: connection.status,
          lastSuccess: sample,
          isStale:
              sample == null ||
              connection.status != ConnectionStatus.connected ||
              _nodeRefreshErrors.contains(id) ||
              _resourceRefreshErrors.contains(id) ||
              _now().difference(sample.updatedAt) >=
                  const Duration(seconds: 45),
        );
      })
      .toList(growable: false);

  HostSnapshot _summarizeHost(
    List<PveNode> nodes,
    List<PveResource> resources, {
    DateTime? updatedAt,
  }) {
    var online = 0, cores = 0, used = 0, capacity = 0;
    var busy = 0.0;
    var validCpu = true, validMemory = true;
    for (final node in nodes.where((n) => n.isOnline)) {
      online++;
      validCpu =
          validCpu &&
          node.hasCpuSample &&
          node.maxCpu > 0 &&
          node.cpuUsage >= 0 &&
          node.cpuUsage <= 1;
      validMemory =
          validMemory &&
          node.hasMemorySample &&
          node.maxMemoryBytes > 0 &&
          node.memoryBytes >= 0 &&
          node.memoryBytes <= node.maxMemoryBytes;
      cores += node.maxCpu;
      busy += node.maxCpu * node.cpuUsage;
      used += node.memoryBytes;
      capacity += node.maxMemoryBytes;
    }
    return HostSnapshot(
      updatedAt: updatedAt ?? _now(),
      nodeCount: nodes.length,
      onlineNodeCount: online,
      resourceCount: resources.length,
      cpuUsage: validCpu && cores > 0 ? busy / cores : null,
      memoryBytes: validMemory && online > 0 ? used : null,
      maxMemoryBytes: validMemory && online > 0 ? capacity : null,
    );
  }

  List<ResourceViewModel> get resourceViewModels {
    final result = <ResourceViewModel>[];
    for (final profile in _sources) {
      final permissions = _permissions[profile.id];
      final connected = _canOperateConnection(profile.id);
      for (final resource in _resources[profile.id] ?? const <PveResource>[]) {
        final stale = _resourceSampleIsStale(resource);
        final hostBusy = _nodeIsBusy(profile.id, resource.node);
        result.add(
          ResourceViewModel(
            id: resource.stableId,
            connectionId: resource.connectionId,
            connectionName: _alias(profile, resource.node),
            cores: resource.maxCpu,
            diskBytes: resource.diskBytes,
            physicalId: _physicalId(profile.id, resource.node),
            nodeName: resource.node,
            guestId: resource.vmId.toString(),
            name: resource.displayName,
            kind: resource.type == PveResourceType.qemu
                ? ResourceKind.qemu
                : ResourceKind.lxc,
            status: stale && !_hasConfirmedGuestStop(resource)
                ? ResourceStatus.unknown
                : _displayPower(resource),
            cpuUsage: stale ? null : resource.cpuUsage,
            memoryUsedBytes: stale ? null : resource.memoryBytes,
            memoryTotalBytes: resource.maxMemoryBytes,
            capabilities: ResourceCapabilitiesViewModel(
              canAudit: permissions?.canAuditResource(resource.vmId) ?? true,
              canPower:
                  connected &&
                  !hostBusy &&
                  !resource.isTemplate &&
                  resource.lock == null &&
                  (permissions?.canPowerResource(resource.vmId) ?? false),
              canConsole:
                  connected &&
                  !hostBusy &&
                  !resource.isTemplate &&
                  resource.lock == null &&
                  (permissions?.canOpenConsole(resource.vmId) ?? false),
            ),
            activeAction: _resourceActions[resource.stableId],
            operationMessage: stale
                ? (_hasConfirmedGuestStop(resource)
                      ? '主机关机前已确认停止；当前节点无法连接。'
                      : '当前状态待确认，显示上次资源信息。')
                : _operationMessages[resource.stableId],
          ),
        );
      }
    }
    result.sort((a, b) {
      final connection = a.connectionName.compareTo(b.connectionName);
      if (connection != 0) return connection;
      return a.guestId.compareTo(b.guestId);
    });
    return result;
  }

  List<NodeViewModel> get nodeViewModels {
    final result = <NodeViewModel>[];
    for (final profile in _sources) {
      final permissions = _permissions[profile.id];
      for (final node in _nodes[profile.id] ?? const <PveNode>[]) {
        final stale =
            _nodeRefreshErrors.contains(profile.id) ||
            _unavailableNodes.contains(node.stableId);
        result.add(
          NodeViewModel(
            id: node.stableId,
            rootBytes: node.diskBytes,
            rootCapacity: node.maxDiskBytes,
            connectionId: node.connectionId,
            connectionName: _alias(profile, node.name),
            guestCount:
                _resources[profile.id]
                    ?.where((r) => r.node == node.name)
                    .length ??
                0,
            hasContainers:
                _resources[profile.id]?.any(
                  (r) => r.node == node.name && r.type == PveResourceType.lxc,
                ) ??
                false,
            name: node.name,
            status: _hasConfirmedNodeOffline(node)
                ? NodeStatus.offline
                : stale
                ? NodeStatus.unknown
                : switch (node.status) {
                    PveNodeStatus.online => NodeStatus.online,
                    PveNodeStatus.offline => NodeStatus.offline,
                    PveNodeStatus.unknown => NodeStatus.unknown,
                  },
            cpuUsage: stale || !node.isOnline ? null : node.cpuUsage,
            memoryUsedBytes: stale || !node.isOnline ? null : node.memoryBytes,
            memoryTotalBytes: node.maxMemoryBytes,
            uptime: Duration(seconds: node.uptimeSeconds),
            capabilities: NodeCapabilitiesViewModel(
              canAudit: permissions?.canAuditNode(node.name) ?? true,
              canPower:
                  _canOperateConnection(profile.id) &&
                  !stale &&
                  node.isOnline &&
                  (permissions?.canPowerNode(node.name) ?? false),
            ),
            activeAction: _nodeActions[node.stableId],
            operationMessage: _operationMessages[node.stableId],
          ),
        );
      }
    }
    result.sort((a, b) {
      final name = a.name.compareTo(b.name);
      return name != 0 ? name : a.connectionName.compareTo(b.connectionName);
    });
    return result;
  }

  ResourceViewModel? get selectedResource => _firstWhereOrNull(
    resourceViewModels,
    (item) => item.id == _selectedResourceId,
  );

  NodeViewModel? get selectedNode =>
      _firstWhereOrNull(nodeViewModels, (item) => item.id == _selectedNodeId);

  NodeMonitoringState? get selectedNodeMonitoring {
    final node = selectedNode;
    if (node == null) return null;
    final state = _nodeMonitoring[node.id] ?? const NodeMonitoringState();
    final sampledAt = state.snapshotUpdatedAt;
    return state.copyWith(
      isStale:
          !node.isOnline ||
          !_canOperateConnection(node.connectionId) ||
          (state.snapshot != null && state.snapshotError != null) ||
          (state.points.isNotEmpty && state.historyError != null) ||
          (state.storages.isNotEmpty && state.storageError != null) ||
          (sampledAt != null &&
              _now().difference(sampledAt) > const Duration(seconds: 45)),
    );
  }

  void setNodeMonitoringTimeframe(PveNodeTimeframe value) {
    final node = selectedNode;
    if (node == null) return;
    final state = _nodeMonitoring[node.id] ?? const NodeMonitoringState();
    if (state.timeframe == value) return;
    _monitoringRequests.remove('${node.id}:history');
    _monitoringAttempts.remove('${node.id}:history');
    _nodeMonitoring[node.id] = state.copyWith(
      timeframe: value,
      clearHistory: true,
      clearHistoryError: true,
      isLoadingHistory: false,
    );
    _notify();
    unawaited(refreshNodeMonitoring(forceHistory: true));
  }

  /// Poll the visible node only. Optional endpoint failures stay local to it.
  Future<void> refreshNodeMonitoring({
    bool forceHistory = false,
    bool allowFailover = true,
  }) async {
    if (_disposed || !_foreground || _section != AppSection.nodes) return;
    final node = selectedNode;
    if (node == null ||
        !node.isOnline ||
        !_canOperateConnection(node.connectionId)) {
      return;
    }
    final state = _nodeMonitoring[node.id] ?? const NodeMonitoringState();
    if (!node.capabilities.canAudit) return;
    final profile = profileById(node.connectionId);
    final client = _clients[node.connectionId];
    final generation = _clientGenerations[node.connectionId] ?? 0;
    if (profile == null || client == null) return;
    final sessionFuture = _freshSession(node.connectionId);
    final loads = <Future<void>>[];
    var lostRoute = false;

    void load<T>(
      String part,
      Future<T> Function(PveSession) fetch,
      NodeMonitoringState Function(NodeMonitoringState, T, DateTime) apply,
    ) {
      final key = '${node.id}:$part';
      if (_monitoringRequests.containsKey(key)) return;
      final attemptedAt = _monitoringAttempts[key];
      if (part != 'snapshot' &&
          !forceHistory &&
          attemptedAt != null &&
          _now().difference(attemptedAt) < const Duration(minutes: 1)) {
        return;
      }
      loads.add(
        _loadNodeMonitoringPart<T>(
          node: node,
          profile: profile,
          client: client,
          generation: generation,
          part: part,
          sessionFuture: sessionFuture,
          fetch: (s) async {
            try {
              return await fetch(s);
            } on PveException catch (error) {
              if (error is PveNetworkException ||
                  error is PveTimeoutException) {
                lostRoute = true;
              }
              rethrow;
            }
          },
          apply: apply,
        ),
      );
    }

    load<PveNodeMetricsSnapshot>(
      'snapshot',
      (session) => client.fetchNodeMetrics(session, node: node.name),
      (current, snapshot, at) => current.copyWith(
        snapshot: snapshot,
        snapshotUpdatedAt: at,
        clearSnapshotError: true,
      ),
    );
    load<List<PveNodeRrdPoint>>(
      'history',
      (session) => client.fetchNodeHistory(
        session,
        node: node.name,
        timeframe: state.timeframe,
      ),
      (current, points, at) => current.copyWith(
        points: List.unmodifiable(points),
        historyUpdatedAt: at,
        clearHistoryError: true,
      ),
    );
    load<List<PveStorageStatus>>(
      'storage',
      (session) => client.fetchNodeStorages(session, node: node.name),
      (current, storages, at) => current.copyWith(
        storages: List.unmodifiable(storages),
        storageUpdatedAt: at,
        clearStorageError: true,
      ),
    );
    await Future.wait(loads);
    if (_section == AppSection.nodes &&
        _foreground &&
        lostRoute &&
        _selectedNodeId == node.id &&
        _isActiveClient(profile, client, generation) &&
        allowFailover) {
      for (final peer in _peers(profile.id).where((p) => p.id != profile.id)) {
        await _runConnection(peer, resetClient: false);
        if (_section != AppSection.nodes ||
            !_foreground ||
            _selectedNodeId != node.id ||
            !_isActiveClient(profile, client, generation)) {
          return;
        }
        if (_scope(peer.id) == _scope(profile.id) &&
            _canOperateConnection(peer.id)) {
          _connectionStatuses[profile.id] = ConnectionStatus.networkUnavailable;
          _connectionDetails[profile.id] = '监控请求未响应，已切换入口。';
          _activate(profile.id, peer.id);
          _notify();
          await refreshNodeMonitoring(forceHistory: true, allowFailover: false);
          break;
        }
      }
    }
  }

  Future<void> _loadNodeMonitoringPart<T>({
    required NodeViewModel node,
    required ConnectionProfile profile,
    required PveApiClient client,
    required int generation,
    required String part,
    required Future<PveSession?> sessionFuture,
    required Future<T> Function(PveSession) fetch,
    required NodeMonitoringState Function(NodeMonitoringState, T, DateTime)
    apply,
  }) async {
    final key = '${node.id}:$part';
    final token = Object();
    _monitoringRequests[key] = token;
    _monitoringAttempts[key] = _now();
    _setMonitoringLoading(node.id, part, true);
    _notify();
    bool isCurrent() =>
        identical(_monitoringRequests[key], token) &&
        _isActiveClient(profile, client, generation) &&
        _foreground &&
        _section == AppSection.nodes &&
        _selectedNodeId == node.id;
    try {
      final session = await sessionFuture;
      if (!isCurrent()) return;
      if (session == null) {
        // Session renewal already classified its error. Preserve network/TLS
        // failures instead of relabelling every missing session as a bad login.
        throw PveApiException(_connectionDetails[profile.id] ?? '需要重新登录 PVE。');
      }
      final value = await fetch(session);
      if (!isCurrent()) return;
      _nodeMonitoring[node.id] = apply(
        _nodeMonitoring[node.id] ?? const NodeMonitoringState(),
        value,
        _now(),
      );
    } on Object catch (error) {
      if (!isCurrent()) return;
      var current = _nodeMonitoring[node.id] ?? const NodeMonitoringState();
      final message = error is PvePermissionException
          ? (part == 'storage'
                ? '当前账号没有存储审计权限（Datastore.Audit）。'
                : '当前账号没有节点审计权限（Sys.Audit）。')
          : _friendlyError(error);
      current = switch (part) {
        'snapshot' => current.copyWith(snapshotError: message),
        'history' => current.copyWith(historyError: message),
        _ => current.copyWith(storageError: message),
      };
      _nodeMonitoring[node.id] = current;
      if (error is PveAuthenticationException ||
          error is PveCertificateException) {
        _connectionStatuses[profile.id] = _statusForError(error);
        _connectionDetails[profile.id] = _friendlyError(error);
        if (error is PveAuthenticationException) _sessions.remove(profile.id);
        if (error is PveCertificateException) {
          _certificateErrors[profile.id] = error;
        }
      }
    } finally {
      if (identical(_monitoringRequests[key], token)) {
        _monitoringRequests.remove(key);
        _setMonitoringLoading(node.id, part, false);
        _notify();
      }
    }
  }

  void _setMonitoringLoading(String nodeId, String part, bool loading) {
    final current = _nodeMonitoring[nodeId] ?? const NodeMonitoringState();
    _nodeMonitoring[nodeId] = switch (part) {
      'snapshot' => current.copyWith(isLoadingSnapshot: loading),
      'history' => current.copyWith(isLoadingHistory: loading),
      _ => current.copyWith(isLoadingStorage: loading),
    };
  }

  void _stopMonitoringRequests() {
    for (final key in _monitoringRequests.keys) {
      _monitoringAttempts.remove(key);
    }
    _monitoringRequests.clear();
    _nodeMonitoring.updateAll(
      (_, state) => state.copyWith(
        isLoadingSnapshot: false,
        isLoadingHistory: false,
        isLoadingStorage: false,
      ),
    );
  }

  void _clearConnectionMonitoring(String connectionId) {
    final prefix = '$connectionId:';
    _nodeMonitoring.removeWhere((key, _) => key.startsWith(prefix));
    _monitoringRequests.removeWhere((key, _) => key.startsWith(prefix));
    _monitoringAttempts.removeWhere((key, _) => key.startsWith(prefix));
  }

  void _clearConnectionOperations(String connectionId) {
    _recent.removeWhere((_, j) => j.connection == connectionId);
    _sessionJobs.removeWhere((key) => !_recent.containsKey(key));
    _hostSnapshots.remove(connectionId);
    final prefix = '$connectionId:';
    _livePower.removeWhere((key, _) => key.startsWith(prefix));
    _powerReads.removeWhere((key, _) => key.startsWith(prefix));
    _powerRetries.removeWhere((key, timer) {
      if (!key.startsWith(prefix)) return false;
      timer.cancel();
      return true;
    });
    _resourceActions.removeWhere((key, _) => key.startsWith(prefix));
    _nodeActions.removeWhere((key, _) => key.startsWith(prefix));
    _operationTokens.removeWhere((key, _) => key.startsWith(prefix));
    _operationMessages.removeWhere((key, _) => key.startsWith(prefix));
    final taskIds = _nodePowerTasks.values
        .where((task) => task.connectionId == connectionId)
        .map((task) => task.id)
        .toSet();
    _nodePowerTasks.removeWhere((id, _) => taskIds.contains(id));
    _nodeCommandTasks.removeAll(taskIds);
    _recoveredPowerTasks.removeAll(taskIds);
    _unavailableNodes.removeWhere((id) => id.startsWith(prefix));
    _resourceRefreshErrors.remove(connectionId);
    _nodeRefreshErrors.remove(connectionId);
    _identities.remove(connectionId);
    _preferred.removeWhere((_, id) => id == connectionId);
    _resourceSampleTokens.remove(connectionId);
    _nodeSampleTokens.remove(connectionId);
    _resourceUpdatedAt.remove(connectionId);
  }

  PaneStateViewModel get resourcesPaneState {
    if (_initializing) {
      return const PaneStateViewModel.loading(message: '正在读取连接…');
    }
    if (_profiles.isEmpty) {
      return const PaneStateViewModel.empty(
        title: '还没有 PVE 连接',
        message: '添加第一个连接后即可查看资源。',
        actionLabel: '添加连接',
      );
    }
    if (_sources.every(
      (p) =>
          _connectionStatuses[p.id] == ConnectionStatus.reconnecting ||
          _connectionStatuses[p.id] == ConnectionStatus.checking,
    )) {
      return const PaneStateViewModel.loading(message: '正在重连主机…');
    }
    if (_sessions.isEmpty &&
        _profiles.any(
          (p) =>
              _connectionStatuses[p.id] == ConnectionStatus.networkUnavailable,
        )) {
      return const PaneStateViewModel.error(
        title: '连接主机失败',
        message: '请检查网络后重试。',
      );
    }
    if (_sessions.isEmpty) {
      return const PaneStateViewModel.authenticationRequired(
        message: '请在“连接”中登录至少一台 PVE。',
      );
    }
    return const PaneStateViewModel();
  }

  PaneStateViewModel get nodesPaneState => resourcesPaneState;

  PaneStateViewModel get connectionsPaneState => _initializing
      ? const PaneStateViewModel.loading(message: '正在读取连接…')
      : const PaneStateViewModel();

  List<ScopedErrorViewModel> get partialErrors {
    return _sources
        .where((profile) {
          final status = _connectionStatuses[profile.id];
          return status != null &&
              status != ConnectionStatus.connected &&
              status != ConnectionStatus.checking &&
              status != ConnectionStatus.reconnecting;
        })
        .map((profile) {
          return ScopedErrorViewModel(
            id: profile.id,
            connectionId: profile.id,
            title: profile.name,
            message: _connectionDetails[profile.id] ?? '连接不可用。',
          );
        })
        .toList(growable: false);
  }

  Future<void> initialize() async {
    try {
      final profiles = await _store.loadProfiles();
      if (_disposed) return;
      _profiles = profiles.toList();
      for (final profile in _profiles) {
        await _prepareClient(profile);
        if (_disposed) return;
      }
      _initializing = false;
      _notify();
      await Future.wait(
        _profiles.map((profile) => _runConnection(profile, resetClient: false)),
      );
    } on Object catch (error) {
      _showNotice(_friendlyError(error), isError: true);
    } finally {
      _initializing = false;
      _scheduleRefresh();
      _notify();
    }
  }

  void setSection(AppSection value) {
    if (_section == value) return;
    _section = value;
    _stopMonitoringRequests();
    _notify();
    if (value == AppSection.nodes) {
      unawaited(refreshNodeMonitoring());
    }
  }

  void setResourceFilter(ResourceFilterViewModel value) {
    _resourceFilter = value;
    _nodeFilter = _nodeFilter.copyWith(
      connectionId: value.connectionId,
      clearConnection:
          value.connectionId == null ||
          value.connectionId?.contains(':') == true,
    );
    _clearSelectionOutsideFilter(value.connectionId);
    _notify();
  }

  void setNodeFilter(NodeFilterViewModel value) {
    _nodeFilter = value;
    _resourceFilter = _resourceFilter.copyWith(
      connectionId: value.connectionId,
      clearConnection: value.connectionId == null,
    );
    _clearSelectionOutsideFilter(value.connectionId);
    _notify();
  }

  void _clearSelectionOutsideFilter(String? connectionId) {
    if (connectionId == null) {
      return;
    }
    if (selectedResource?.physicalId != connectionId &&
        selectedResource?.connectionId != connectionId) {
      _selectedResourceId = null;
    }
    if (selectedNode?.connectionId != connectionId) {
      _selectedNodeId = null;
      _stopMonitoringRequests();
    }
  }

  bool _automaticResource = false;
  void selectFirstVisible() {
    if (selectedResource != null && !_automaticResource) return;
    final visible = resourceViewModels.where(resourceFilter.matches).toList();
    for (final host in physicalHosts) {
      final first = visible.where((r) => r.groupId == host.id).firstOrNull;
      if (first == null) continue;
      if (first.id != _selectedResourceId) {
        _automaticResource = true;
        _selectedResourceId = first.id;
        _notify();
      }
      return;
    }
  }

  void selectResource(ResourceViewModel? value) {
    _automaticResource = false;
    _selectedResourceId = value?.id;
    _notify();
  }

  void selectNode(NodeViewModel? value) {
    if (_selectedNodeId != value?.id) _stopMonitoringRequests();
    _selectedNodeId = value?.id;
    _notify();
    unawaited(refreshNodeMonitoring());
  }

  void setForeground(bool value) {
    if (_foreground == value) return;
    _foreground = value;
    if (value) {
      _scheduleRefresh();
      final since = _backgroundSince;
      _backgroundSince = null;
      if (since != null &&
          _now().difference(since) >= const Duration(seconds: 4)) {
        unawaited(refreshAll(resetClients: true));
      }
    } else {
      _backgroundSince = _now();
      _refreshTimer?.cancel();
      _stopMonitoringRequests();
      _notify();
    }
  }

  Future<ConnectionFlowResult> beginConnection(
    ConnectionFormValue value, {
    String? connectionId,
    bool saveOnSuccess = true,
  }) async {
    try {
      final cancellation = cancelPendingConnection();
      final generation = _pendingGeneration;
      await cancellation;
      if (!_isCurrentAttempt(generation)) return _cancelledConnection;
      final existing = connectionId == null ? null : profileById(connectionId);
      final profile = ConnectionProfile(
        id: connectionId ?? _uuid.v4(),
        name: _normalizedAlias(value.name, value.host),
        host: value.host,
        port: value.port,
        username: value.username.trim(),
        realm: value.realm.trim(),
        rememberPassword: value.rememberPassword,
      );
      final duplicate = _profiles.any(
        (item) =>
            item.id != profile.id &&
            item.name.trim().toLowerCase() == profile.name.toLowerCase(),
      );
      if (duplicate) return const ConnectionFlowFailed('已存在同名主机，请使用不同名称区分。');
      if (existing != null &&
          existing.host == profile.host &&
          existing.port == profile.port &&
          existing.userId == profile.userId &&
          existing.rememberPassword == profile.rememberPassword &&
          existing.name != profile.name &&
          value.password.isEmpty) {
        final saved = await _persistConnection(
          profile,
          isCurrent: () => _isCurrentAttempt(generation),
        );
        if (!saved || !_isCurrentAttempt(generation)) {
          return _cancelledConnection;
        }
        _replaceProfile(profile);
        _notify();
        return const ConnectionFlowSucceeded(saved: true);
      }
      final identityUnchanged =
          existing != null &&
          existing.authority == profile.authority &&
          existing.userId == profile.userId;
      var password = value.password;
      if (password.isEmpty && identityUnchanged) {
        password = await _store.readPassword(existing.id) ?? '';
        if (!_isCurrentAttempt(generation)) return _cancelledConnection;
      }
      if (password.isEmpty &&
          identityUnchanged &&
          _sessions[profile.id] != null) {
        if (!saveOnSuccess) {
          final session = await _freshSession(profile.id);
          if (!_isCurrentAttempt(generation)) return _cancelledConnection;
          final client = _clients[profile.id];
          if (session == null || client == null) {
            return const ConnectionFlowFailed('会话已过期，请输入密码重新登录。');
          }
          try {
            await client.fetchVersion(session);
            if (!_isCurrentAttempt(generation)) return _cancelledConnection;
            return const ConnectionFlowSucceeded(saved: false);
          } on Object catch (error) {
            return ConnectionFlowFailed(_friendlyError(error));
          }
        }
        if (profile.rememberPassword && !existing.rememberPassword) {
          return const ConnectionFlowFailed('要启用记住密码，请输入密码。');
        }
        if (saveOnSuccess) {
          final saved = await _persistConnection(
            profile,
            isCurrent: () => _isCurrentAttempt(generation),
          );
          if (!saved || !_isCurrentAttempt(generation)) {
            return _cancelledConnection;
          }
          _replaceProfile(profile);
          _connectionStatuses[profile.id] = ConnectionStatus.connected;
          _notify();
        }
        return ConnectionFlowSucceeded(saved: saveOnSuccess);
      }
      if (password.isEmpty) {
        return const ConnectionFlowFailed('请输入 PVE 账号密码。');
      }

      final pending = _PendingConnection(
        profile: profile,
        password: password,
        saveOnSuccess: saveOnSuccess,
        generation: generation,
      );
      _pendingConnection = pending;
      _pendingTotpChallenge = null;
      _approvedPendingPin = null;
      _pendingCertificateError = null;
      return _attemptPendingPasswordLogin(pending);
    } on Object catch (error) {
      return ConnectionFlowFailed(_friendlyError(error));
    }
  }

  String _normalizedAlias(String value, String host) {
    final clean = value.replaceAll(RegExp(r'[\x00-\x1F\x7F]'), '').trim();
    final name = clean.isEmpty ? host.trim() : clean;
    return name.length <= 32 ? name : name.substring(0, 32);
  }

  Future<ConnectionFlowResult> approvePendingCertificate() async {
    final pending = _pendingConnection;
    final certificate = _pendingCertificateError;
    if (pending == null || certificate == null) {
      return const ConnectionFlowFailed('没有待确认的证书。');
    }
    _approvedPendingPin = certificate.actualFingerprint;
    final client = await _preparePendingClient(
      pending,
      pin: certificate.actualFingerprint,
    );
    if (client == null || !_isCurrentPending(pending, client: client)) {
      return _cancelledConnection;
    }
    return _attemptPendingPasswordLogin(pending);
  }

  Future<ConnectionFlowResult> submitPendingTotp(String code) async {
    final pending = _pendingConnection;
    final challenge = _pendingTotpChallenge;
    if (pending == null || challenge == null) {
      return const ConnectionFlowFailed('TOTP 验证已过期，请重新登录。');
    }
    try {
      final client =
          _pendingClient ??
          await _preparePendingClient(pending, pin: _approvedPendingPin);
      if (client == null || !_isCurrentPending(pending, client: client)) {
        return _cancelledConnection;
      }
      final session = await client.completeTotp(
        challenge: challenge,
        code: code,
      );
      return _completePendingConnection(
        session,
        expectedPending: pending,
        expectedClient: client,
      );
    } on PveAuthenticationException catch (error) {
      if (!_isCurrentPending(pending)) {
        return _cancelledConnection;
      }
      _pendingTotpChallenge = null;
      return ConnectionFlowFailed(_friendlyError(error));
    } on Object catch (error) {
      return ConnectionFlowFailed(_friendlyError(error));
    }
  }

  Future<void> cancelPendingConnection({bool notify = true}) async {
    _pendingGeneration += 1;
    _pendingClient?.close();
    _pendingClient = null;
    _clearPendingConnection();
    if (notify) _notify();
    await _connectionWrites;
  }

  Future<void> deleteConnection(String connectionId) async {
    await _store.deleteProfile(connectionId);
    _clients.remove(connectionId)?.close();
    _clientGenerations[connectionId] =
        (_clientGenerations[connectionId] ?? 0) + 1;
    _sessions.remove(connectionId);
    _clearConnectionMonitoring(connectionId);
    _clearConnectionOperations(connectionId);
    _resources.remove(connectionId);
    _nodes.remove(connectionId);
    _lastUpdatedAt.remove(connectionId);
    _permissions.remove(connectionId);
    _connectionStatuses.remove(connectionId);
    _connectionDetails.remove(connectionId);
    _certificatePins.remove(connectionId);
    _certificateErrors.remove(connectionId);
    _profiles.removeWhere((profile) => profile.id == connectionId);
    if (_resourceFilter.connectionId == connectionId ||
        _resourceFilter.connectionId?.startsWith('$connectionId:') == true) {
      _resourceFilter = _resourceFilter.copyWith(clearConnection: true);
    }
    if (_nodeFilter.connectionId == connectionId) {
      _nodeFilter = _nodeFilter.copyWith(clearConnection: true);
    }
    _showNotice('连接已删除。');
    _notify();
  }

  Future<String?> renameConnection(String connectionId, String value) async {
    final existing = profileById(connectionId);
    if (existing == null) return '连接不存在。';
    final name = _normalizedAlias(value, existing.host);
    if (_profiles.any(
      (p) => p.id != connectionId && p.name.toLowerCase() == name.toLowerCase(),
    )) {
      return '已存在同名主机，请使用不同名称区分。';
    }
    final updated = existing.copyWith(name: name);
    await _store.saveProfile(updated);
    _replaceProfile(updated);
    _notify();
    return null;
  }

  Future<void> refreshAll({
    bool showSpinner = true,
    bool resetClients = false,
  }) async {
    if (_disposed || _profiles.isEmpty) return;
    _refreshing = true;
    if (showSpinner) _notify();
    await Future.wait(
      _sources.toList().map((source) async {
        final key = _scope(source.id);
        final peers = _peers(source.id);
        for (final p in [source, ...peers.where((e) => e.id != source.id)]) {
          if (profileById(p.id) == null || _scope(p.id) != key) continue;
          await _runConnection(
            p,
            resetClient: resetClients && _sessions.containsKey(p.id),
          );
          if (_scope(p.id) != key) continue;
          if (_canOperateConnection(p.id)) {
            if (peers.length > 1) _activate(source.id, p.id);
            break;
          }
          if (_connectionStatuses[p.id] !=
              ConnectionStatus.networkUnavailable) {
            break;
          }
        }
      }),
    );
    _refreshing = false;
    _ensureSelections();
    _notify();
    await refreshNodeMonitoring(forceHistory: showSpinner);
  }

  void _activate(String old, String id) {
    _preferred[_scope(id)] = id;
    if (old == id) return;
    String? transfer(String? selected) =>
        selected != null && selected.startsWith('$old:')
        ? id + selected.substring(old.length)
        : selected;
    _selectedNodeId = transfer(_selectedNodeId);
    _selectedResourceId = transfer(_selectedResourceId);
  }

  Future<void> reconnectConnection(String connectionId) async {
    final profile = profileById(connectionId);
    if (profile != null) await _runConnection(profile, resetClient: true);
  }

  Future<void> _runConnection(
    ConnectionProfile profile, {
    required bool resetClient,
  }) {
    final running = _connectionRuns[profile.id];
    if (running != null) return running;
    final generation = (_connectionGenerations[profile.id] ?? 0) + 1;
    _connectionGenerations[profile.id] = generation;
    final future = _connectOrRefresh(profile, generation, resetClient);
    _connectionRuns[profile.id] = future;
    return future.whenComplete(() {
      if (_connectionGenerations[profile.id] == generation) {
        _connectionRuns.remove(profile.id);
      }
    });
  }

  Future<void> _connectOrRefresh(
    ConnectionProfile profile,
    int generation,
    bool resetClient,
  ) async {
    if (_disposed) return;
    if (_connectionStatuses[profile.id] ==
        ConnectionStatus.certificateRequired) {
      return;
    }
    if (resetClient) _clients[profile.id]?.resetConnections();
    if (!_sessions.containsKey(profile.id) && !profile.rememberPassword) {
      _connectionStatuses[profile.id] = ConnectionStatus.authenticationRequired;
      _connectionDetails[profile.id] = '需要登录';
      _notify();
      return;
    }
    final alreadyConnected =
        _connectionStatuses[profile.id] == ConnectionStatus.connected &&
        _sessions.containsKey(profile.id);
    if (resetClient || !alreadyConnected) {
      _connectionStatuses[profile.id] = ConnectionStatus.reconnecting;
      _connectionDetails[profile.id] = '正在重连 ${profile.name}…';
      _notify();
    }
    try {
      if (!_sessions.containsKey(profile.id)) {
        await _autoLogin(profile);
        if (_connectionGenerations[profile.id] != generation ||
            !_sessions.containsKey(profile.id)) {
          return;
        }
      }
      await _refreshConnection(profile);
    } finally {
      if (!_disposed && _connectionGenerations[profile.id] == generation) {
        _notify();
      }
    }
  }

  Future<T> _withNetworkRetry<T>(
    Future<T> Function() action, {
    PveApiClient? client,
    bool resetOnRetry = true,
  }) async {
    Object? lastError;
    for (var attempt = 0; attempt < 3; attempt++) {
      if (attempt > 0) {
        await _operationDelay(Duration(seconds: 1 << (attempt - 1)));
        if (resetOnRetry) client?.resetConnections();
      }
      try {
        return await action();
      } on PveNetworkException catch (error) {
        lastError = error;
      } on PveTimeoutException catch (error) {
        lastError = error;
      }
    }
    throw lastError!;
  }

  Future<void> runResourceAction(
    ResourceViewModel viewModel,
    ResourcePowerAction action,
  ) async {
    if (_peers(viewModel.connectionId).any(
      (p) => _resourceActions.containsKey(
        p.id + viewModel.id.substring(viewModel.connectionId.length),
      ),
    )) {
      return;
    }
    var resource = _findResource(viewModel.id);
    if (resource == null ||
        !_canOperateConnection(resource.connectionId) ||
        _nodeIsBusy(resource.connectionId, resource.node)) {
      return;
    }
    final profile = profileById(resource.connectionId);
    final client = _clients[resource.connectionId];
    final generation = _clientGenerations[resource.connectionId] ?? 0;
    if (profile == null || client == null) return;
    final operationToken = Object();
    _operationTokens[viewModel.id] = operationToken;
    _resourceActions[viewModel.id] = action;
    _operationMessages[viewModel.id] = '正在检查资源状态和权限…';
    _notify();
    var submitted = false;
    try {
      final session = await _freshSession(resource.connectionId);
      if (session == null || !_isActiveClient(profile, client, generation)) {
        throw const PveAuthenticationException('会话已过期，请重新登录。');
      }
      final currentResources = await _sampleResources(
        profile,
        client,
        generation,
        session,
      );
      final permissions = await client.fetchPermissions(session);
      if (!_isActiveClient(profile, client, generation)) return;
      resource = _firstWhereOrNull(
        currentResources,
        (item) => item.stableId == viewModel.id,
      );
      _permissions[profile.id] = permissions;
      if (resource == null ||
          (action != ResourcePowerAction.start &&
              resource.node != viewModel.nodeName) ||
          resource.displayName != viewModel.name ||
          resource.isTemplate ||
          resource.lock != null) {
        throw const PveProtocolException('资源不可用或已锁定，已取消电源操作。');
      }
      if (!permissions.canPowerResource(resource.vmId)) {
        throw const PvePermissionException('当前账号没有资源电源管理权限。');
      }
      if (_nodeIsBusy(resource.connectionId, resource.node)) {
        throw const PveProtocolException('宿主机正在执行电源任务，请等待任务结束。');
      }
      if ((action == ResourcePowerAction.start &&
              resource.status != PveResourceStatus.stopped) ||
          (action != ResourcePowerAction.start && !resource.isRunning)) {
        throw const PveProtocolException('资源状态已变化，已取消电源操作。');
      }
      _operationMessages[viewModel.id] = '操作已提交，正在等待 PVE 任务…';
      submitted = true;
      _notify();
      final task = await client.powerResource(
        session,
        resource,
        switch (action) {
          ResourcePowerAction.start => PveResourceAction.start,
          ResourcePowerAction.shutdown => PveResourceAction.shutdown,
          ResourcePowerAction.reboot => PveResourceAction.reboot,
        },
      );
      final job = rememberJob(
        viewModel,
        task.upid,
        resource.type == PveResourceType.qemu
            ? 'qm${action.name}'
            : 'vz${action.name}',
      );
      await client.waitForTask(session, task);
      if (!_isActiveClient(profile, client, generation)) return;
      _operationMessages[viewModel.id] = '操作已完成。';
      if (_recent[job.key]?.running == true) {
        _recent[job.key] = job.stopped('OK');
        await _refreshPowerJob(job);
      }
    } on Object catch (error) {
      if (!_isActiveClient(profile, client, generation)) return;
      _operationMessages[viewModel.id] =
          '${submitted ? '操作结果不确定' : '操作已取消'}：${_friendlyError(error)}';
      _showNotice(_operationMessages[viewModel.id]!, isError: true);
      if (_isActiveClient(profile, client, generation)) {
        await _refreshConnection(profile);
      }
    } finally {
      if (identical(_operationTokens[viewModel.id], operationToken)) {
        _operationTokens.remove(viewModel.id);
        _resourceActions.remove(viewModel.id);
        _notify();
      }
    }
  }

  Future<void> runNodeAction(
    NodeViewModel viewModel,
    NodePowerAction action,
  ) async {
    if (_nodeIsBusy(viewModel.connectionId, viewModel.name)) return;
    var node = _findNode(viewModel.id);
    if (node == null || !_canOperateConnection(node.connectionId)) return;
    final profile = profileById(node.connectionId);
    final client = _clients[node.connectionId];
    final generation = _clientGenerations[node.connectionId] ?? 0;
    if (profile == null || client == null) return;
    final operationToken = Object();
    final taskId = _uuid.v4();
    _operationTokens[viewModel.id] = operationToken;
    _nodeActions[viewModel.id] = action;
    _operationMessages[viewModel.id] = '正在检查节点、来宾状态和权限…';
    _nodePowerTasks[taskId] = NodePowerTaskViewModel(
      id: taskId,
      nodeId: viewModel.id,
      connectionId: profile.id,
      connectionName: _alias(profile, node.name),
      nodeName: node.name,
      action: action,
      stage: NodePowerStage.preparing,
      startedAt: _now(),
      updatedAt: _now(),
      message: _operationMessages[viewModel.id],
    );
    _pruneNodePowerTasks();
    _notify();
    var submitted = false;
    var observing = false;
    bool isCurrent() =>
        _isActiveClient(profile, client, generation) &&
        identical(_operationTokens[viewModel.id], operationToken);
    try {
      final session = await _freshSession(node.connectionId);
      if (!isCurrent()) return;
      if (session == null) {
        throw const PveAuthenticationException('会话已过期，请重新登录。');
      }
      final currentNodes = await _sampleNodes(
        profile,
        client,
        generation,
        session,
      );
      final permissions = await client.fetchPermissions(session);
      if (!isCurrent()) return;
      node = _firstWhereOrNull(currentNodes, (item) => item.name == node!.name);
      if (node == null || !node.isOnline) {
        throw const PveProtocolException('节点当前不在线，已取消电源操作。');
      }
      _permissions[profile.id] = permissions;
      if (!permissions.canPowerNode(node.name)) {
        throw const PvePermissionException('当前账号没有节点电源管理权限。');
      }
      _requireCompleteGuestVisibility(permissions);
      final resources = await _sampleResources(
        profile,
        client,
        generation,
        session,
      );
      if (!isCurrent()) return;
      final guests = resources
          .where(
            (resource) => resource.node == node!.name && !resource.isTemplate,
          )
          .toList();
      _setPowerTask(taskId, guests: _guestModels(guests));
      if (guests.any((guest) => _resourceActions.containsKey(guest.stableId))) {
        throw const PveProtocolException('节点上还有正在执行的资源电源任务，请等待其结束。');
      }
      if (guests.any((guest) => guest.status == PveResourceStatus.unknown)) {
        throw const PveProtocolException('部分来宾状态未知，无法开始宿主机电源任务，请先刷新确认。');
      }
      if (guests.any((guest) => guest.status != PveResourceStatus.stopped)) {
        if (!permissions.allows('VM.PowerMgmt', '/')) {
          throw const PvePermissionException(
            '正常关闭节点上的来宾需要根路径 / 的 VM.PowerMgmt 权限；请联系管理员授权后重试。',
          );
        }
        if (guests.any((guest) => guest.lock != null)) {
          throw const PveProtocolException('部分来宾已锁定，已停止宿主机电源任务，请先处理锁定任务。');
        }
        _setPowerTask(
          taskId,
          stage: NodePowerStage.stoppingGuests,
          message: '正在通过 PVE 正常关闭虚拟机和容器…',
        );
        submitted = true;
        final stopTask = await client.stopNodeGuests(session, node);
        if (!isCurrent()) return;
        if (!await _waitForGuestShutdown(
          profile,
          client,
          generation,
          session,
          node,
          stopTask,
          taskId,
          isCurrent,
        )) {
          return;
        }
      }
      // The parent stopall worker can report OK even when a child failed.
      // Revalidate the inventory and permission immediately before powering off.
      final finalResources = await _sampleResources(
        profile,
        client,
        generation,
        session,
      );
      final finalNodes = await _sampleNodes(
        profile,
        client,
        generation,
        session,
      );
      final finalPermissions = await client.fetchPermissions(session);
      if (!isCurrent()) return;
      _permissions[profile.id] = finalPermissions;
      final finalNode = finalNodes
          .where((item) => item.name == node!.name)
          .firstOrNull;
      if (finalNode == null || !finalNode.isOnline) {
        throw const PveProtocolException('节点状态已变化，已停止后续电源操作。');
      }
      if (!finalPermissions.canPowerNode(node.name)) {
        throw const PvePermissionException('节点电源管理权限已变化，已停止后续操作。');
      }
      _requireCompleteGuestVisibility(finalPermissions);
      _updatePowerGuests(taskId, finalResources, node.name);
      _requireGuestsStopped(taskId, finalResources, node.name);
      node = finalNode;
      _setPowerTask(
        taskId,
        stage: NodePowerStage.sendingCommand,
        message: action == NodePowerAction.shutdown
            ? '来宾已确认停止，正在发送物理机关机命令…'
            : '来宾已确认停止，正在发送物理机重启命令…',
      );
      submitted = true;
      _nodeCommandTasks.add(taskId);
      await client.powerNode(
        session,
        node,
        action == NodePowerAction.shutdown
            ? PveNodeAction.shutdown
            : PveNodeAction.reboot,
      );
      if (!isCurrent()) return;
      _setPowerTask(
        taskId,
        stage: NodePowerStage.waitingOffline,
        message: action == NodePowerAction.shutdown
            ? '关机命令已发送，等待节点离线。'
            : '重启命令已发送，等待节点离线后重新上线。',
      );
      observing = true;
      unawaited(
        _observeNodeTransition(
          profile,
          client,
          generation,
          operationToken,
          session,
          node,
          action,
          taskId,
        ),
      );
      return;
    } on Object catch (error) {
      if (!isCurrent()) return;
      final uncertain =
          submitted &&
          (error is PveNetworkException ||
              error is PveTimeoutException ||
              (error is PveException && error.operationMayHaveSucceeded));
      _setPowerTask(
        taskId,
        stage: uncertain ? NodePowerStage.unconfirmed : NodePowerStage.failed,
        message:
            '${uncertain
                ? '任务结果待确认，未自动重试'
                : submitted
                ? '任务已停止'
                : '命令已取消'}：${_friendlyError(error)}',
      );
      if (error is PveAuthenticationException ||
          error is PveCertificateException ||
          error is PveNetworkException ||
          error is PveTimeoutException) {
        _recordConnectionError(profile, error);
      }
      _showNotice(_operationMessages[viewModel.id]!, isError: true);
    } finally {
      if (!observing &&
          identical(_operationTokens[viewModel.id], operationToken)) {
        _operationTokens.remove(viewModel.id);
        _nodeActions.remove(viewModel.id);
        _notify();
      }
    }
  }

  Future<ConsoleLaunch?> consoleLaunchFor(ResourceViewModel viewModel) async {
    var resource = _findResource(viewModel.id);
    if (resource == null ||
        !_canOperateConnection(resource.connectionId) ||
        _nodeIsBusy(resource.connectionId, resource.node)) {
      return null;
    }
    final profile = profileById(resource.connectionId);
    final client = _clients[resource.connectionId];
    final generation = _clientGenerations[resource.connectionId] ?? 0;
    if (profile == null || client == null) return null;
    try {
      final session = await _freshSession(resource.connectionId);
      if (session == null || !_isActiveClient(profile, client, generation)) {
        throw const PveAuthenticationException('会话已过期，请重新登录。');
      }
      final currentResources = await _sampleResources(
        profile,
        client,
        generation,
        session,
      );
      final permissions = await client.fetchPermissions(session);
      if (!_isActiveClient(profile, client, generation)) return null;
      _permissions[profile.id] = permissions;
      _notify();
      resource = _firstWhereOrNull(
        currentResources,
        (item) => item.stableId == viewModel.id,
      );
      if (resource == null ||
          !resource.isRunning ||
          resource.isTemplate ||
          resource.lock != null) {
        throw const PveProtocolException('资源当前无法打开控制台，请刷新后重试。');
      }
      if (!permissions.canOpenConsole(resource.vmId)) {
        throw const PvePermissionException('当前账号没有控制台权限。');
      }
      if (_nodeIsBusy(resource.connectionId, resource.node)) {
        throw const PveProtocolException('宿主机正在执行电源任务，请等待任务结束。');
      }
      return ConsoleLaunch(
        title: resource.displayName,
        origin: profile.origin.toString(),
        ticket: session.ticket,
        consoleType: resource.type.name,
        node: resource.node,
        vmid: resource.vmId,
        pinnedSha256: _certificatePins[resource.connectionId],
      );
    } on Object catch (error) {
      _showNotice(_friendlyError(error), isError: true);
      return null;
    }
  }

  bool _canOperateConnection(String connectionId) =>
      _sessions.containsKey(connectionId) &&
      _connectionStatuses[connectionId] == ConnectionStatus.connected;

  ConnectionProfile? profileById(String id) =>
      _firstWhereOrNull(_profiles, (profile) => profile.id == id);

  ConnectionFormValue formValueFor(ConnectionProfile profile) {
    return ConnectionFormValue(
      name: profile.name,
      host: profile.host,
      port: profile.port,
      username: profile.username,
      realm: profile.realm,
      password: '',
      rememberPassword: profile.rememberPassword,
    );
  }

  Future<ConnectionFlowResult> _attemptPendingPasswordLogin(
    _PendingConnection pending,
  ) async {
    if (!_isCurrentPending(pending)) return _cancelledConnection;
    try {
      final client =
          _pendingClient ??
          await _preparePendingClient(pending, pin: _approvedPendingPin);
      if (client == null || !_isCurrentPending(pending, client: client)) {
        return _cancelledConnection;
      }
      final session = await client.login(password: pending.password);
      return _completePendingConnection(
        session,
        expectedPending: pending,
        expectedClient: client,
      );
    } on PveTotpRequiredException catch (error) {
      if (!_isCurrentPending(pending)) {
        return _cancelledConnection;
      }
      _pendingTotpChallenge = error.challenge;
      return ConnectionFlowNeedsTotp(availableMethods: error.availableMethods);
    } on PveCertificateException catch (error) {
      if (!_isCurrentPending(pending)) {
        return _cancelledConnection;
      }
      _pendingCertificateError = error;
      return ConnectionFlowNeedsCertificate(
        prompt: CertificatePromptViewModel(
          endpoint: Uri(
            scheme: 'https',
            host: error.host,
            port: error.port,
          ).toString(),
          sha256Fingerprint: error.actualFingerprint,
          previousFingerprint: error is PveCertificateMismatchException
              ? error.expectedFingerprint
              : null,
          isChanged: error is PveCertificateMismatchException,
        ),
      );
    } on Object catch (error) {
      return ConnectionFlowFailed(_friendlyError(error));
    }
  }

  Future<ConnectionFlowResult> _completePendingConnection(
    PveSession session, {
    required _PendingConnection expectedPending,
    required PveApiClient expectedClient,
  }) async {
    final pending = expectedPending;
    if (!_isCurrentPending(pending, client: expectedClient)) {
      return _cancelledConnection;
    }
    final profile = pending.profile;
    if (pending.saveOnSuccess) {
      final pin = _pendingClientPin;
      final approvedPin = _approvedPendingPin;
      final previous = profileById(profile.id);
      final identityChanged =
          previous != null &&
          (previous.authority != profile.authority ||
              previous.userId != profile.userId);
      final saved = await _persistConnection(
        profile,
        password: pending.password,
        approvedPin: approvedPin,
        isCurrent: () => _isCurrentPending(pending, client: expectedClient),
      );
      if (!saved || !_isCurrentPending(pending, client: expectedClient)) {
        return _cancelledConnection;
      }
      _replaceProfile(profile);
      if (identityChanged) {
        _clearConnectionOperations(profile.id);
        _lastUpdatedAt.remove(profile.id);
        _sessions.remove(profile.id);
        _resources.remove(profile.id);
        _nodes.remove(profile.id);
        _permissions.remove(profile.id);
      }
      _installActiveClient(profile, expectedClient, pin: pin);
      _pendingClient = null;
      _sessions[profile.id] = session;
      _connectionStatuses[profile.id] = ConnectionStatus.connected;
      _connectionDetails[profile.id] = '已连接';
      _certificateErrors.remove(profile.id);
      _clearPendingConnection();
      await _refreshConnection(profile);
      _showNotice('连接已保存并验证。');
      _notify();
      return const ConnectionFlowSucceeded(saved: true);
    }

    _pendingClient?.close();
    _pendingClient = null;
    _clearPendingConnection();
    return const ConnectionFlowSucceeded(saved: false);
  }

  Future<PveApiClient?> _prepareClient(
    ConnectionProfile profile, {
    String? pin,
  }) async {
    final savedPin = pin ?? await _store.readCertificatePin(profile);
    if (_disposed) return null;
    final client = _clientFactory(profile, savedPin);
    _installActiveClient(profile, client, pin: savedPin);
    return client;
  }

  Future<PveApiClient?> _preparePendingClient(
    _PendingConnection pending, {
    String? pin,
  }) async {
    if (!_isCurrentPending(pending)) return null;
    final profile = pending.profile;
    final savedPin = pin ?? await _store.readCertificatePin(profile);
    if (!_isCurrentPending(pending)) return null;
    _pendingClient?.close();
    final client = _clientFactory(profile, savedPin);
    _pendingClient = client;
    _pendingClientPin = savedPin;
    return client;
  }

  static const _cancelledConnection = ConnectionFlowFailed('登录流程已取消。');

  bool _isCurrentAttempt(int generation) =>
      !_disposed && generation == _pendingGeneration;

  bool _isCurrentPending(_PendingConnection pending, {PveApiClient? client}) =>
      _isCurrentAttempt(pending.generation) &&
      identical(_pendingConnection, pending) &&
      (client == null || identical(_pendingClient, client));

  Future<bool> _persistConnection(
    ConnectionProfile profile, {
    String? password,
    String? approvedPin,
    required bool Function() isCurrent,
  }) {
    final result = _connectionWrites.then((_) async {
      if (!isCurrent()) return false;
      final previous = profileById(profile.id);
      final previousPassword = previous?.rememberPassword == true
          ? await _store.readPassword(profile.id)
          : null;
      if (!isCurrent()) return false;
      final previousPin = previous == null
          ? null
          : await _store.readCertificatePin(previous);
      if (!isCurrent()) return false;
      var writesStarted = false;
      var saved = false;
      try {
        writesStarted = true;
        await _store.saveProfile(profile);
        if (!isCurrent()) return false;
        if (password != null && profile.rememberPassword) {
          await _store.writePassword(profile, password);
          if (!isCurrent()) return false;
        }
        if (approvedPin != null) {
          await _store.writeCertificatePin(profile, approvedPin);
          if (!isCurrent()) return false;
        }
        saved = true;
        return true;
      } finally {
        if (writesStarted && !saved) {
          if (previous == null) {
            await _store.deleteProfile(profile.id);
          } else {
            await _store.saveProfile(previous);
            if (previousPassword == null) {
              await _store.deletePassword(previous.id);
            } else {
              await _store.writePassword(previous, previousPassword);
            }
            if (previousPin == null) {
              await _store.deleteCertificatePin(previous.id);
            } else {
              await _store.writeCertificatePin(previous, previousPin);
            }
          }
        }
      }
    });
    _connectionWrites = result.then<void>(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {},
    );
    return result;
  }

  void _installActiveClient(
    ConnectionProfile profile,
    PveApiClient client, {
    required String? pin,
  }) {
    // A same-account re-login still replaces the generation. Preserve its old
    // task as a terminal result instead of leaving an abandoned busy task.
    final prefix = '${profile.id}:';
    final activeTasks = _nodePowerTasks.values
        .where((task) => task.connectionId == profile.id && task.isActive)
        .toList();
    for (final task in activeTasks) {
      final submitted = task.stage != NodePowerStage.preparing;
      _setPowerTask(
        task.id,
        stage: submitted ? NodePowerStage.unconfirmed : NodePowerStage.failed,
        message: submitted
            ? '连接会话已更新，旧任务可能仍在 PVE 执行，结果待确认；未重复发送命令。'
            : '连接会话已更新，旧任务已取消。',
      );
      _recoveredPowerTasks.add(task.id);
    }
    _operationTokens.removeWhere((id, _) => id.startsWith(prefix));
    _resourceActions.removeWhere((id, _) => id.startsWith(prefix));
    _nodeActions.removeWhere((id, _) => id.startsWith(prefix));
    _resourceSampleTokens.remove(profile.id);
    _nodeSampleTokens.remove(profile.id);
    _clearConnectionMonitoring(profile.id);
    _clients.remove(profile.id)?.close();
    _clientGenerations[profile.id] = (_clientGenerations[profile.id] ?? 0) + 1;
    _clients[profile.id] = client;
    _certificatePins[profile.id] = pin;
  }

  Future<void> _autoLogin(ConnectionProfile profile) async {
    if (_disposed) return;
    if (!profile.rememberPassword) {
      _connectionStatuses[profile.id] = ConnectionStatus.authenticationRequired;
      _connectionDetails[profile.id] = '需要登录';
      return;
    }
    _connectionStatuses[profile.id] = ConnectionStatus.reconnecting;
    _connectionDetails[profile.id] = '正在重连 ${profile.name}…';
    final password = await _store.readPassword(profile.id);
    if (_disposed) return;
    if (password == null || password.isEmpty) {
      _connectionStatuses[profile.id] = ConnectionStatus.authenticationRequired;
      _connectionDetails[profile.id] = '未找到已保存的密码';
      return;
    }
    _connectionStatuses[profile.id] = ConnectionStatus.checking;
    final client = _clients[profile.id];
    final generation = _clientGenerations[profile.id] ?? 0;
    if (client == null) return;
    try {
      final session = await _withNetworkRetry(
        () => client.login(password: password),
        client: client,
      );
      if (!_isActiveClient(profile, client, generation)) return;
      _sessions[profile.id] = session;
      _connectionStatuses[profile.id] = ConnectionStatus.connected;
      _connectionDetails[profile.id] = '已连接';
    } on PveTotpRequiredException {
      if (!_isActiveClient(profile, client, generation)) return;
      _connectionStatuses[profile.id] = ConnectionStatus.authenticationRequired;
      _connectionDetails[profile.id] = '需要 TOTP 验证';
    } on PveCertificateException catch (error) {
      if (!_isActiveClient(profile, client, generation)) return;
      _certificateErrors[profile.id] = error;
      _connectionStatuses[profile.id] = ConnectionStatus.certificateRequired;
      _connectionDetails[profile.id] = _friendlyError(error);
    } on Object catch (error) {
      if (!_isActiveClient(profile, client, generation)) return;
      _connectionStatuses[profile.id] = _statusForError(error);
      _connectionDetails[profile.id] = _friendlyError(error);
    }
  }

  Future<void> _refreshConnection(
    ConnectionProfile profile, {
    bool allowRelogin = true,
  }) async {
    if (_connectionStatuses[profile.id] ==
        ConnectionStatus.certificateRequired) {
      return;
    }
    var session = _sessions[profile.id];
    final client = _clients[profile.id];
    final generation = _clientGenerations[profile.id] ?? 0;
    if (session == null || client == null) return;
    try {
      if (allowRelogin &&
          session.isExpired(_now()) &&
          profile.rememberPassword) {
        if (await _loginStoredPassword(profile, client, generation)) {
          await _refreshConnection(profile, allowRelogin: false);
        }
        return;
      }
      if (allowRelogin && session.shouldRenew(_now())) {
        final previousSession = session;
        session = await _withNetworkRetry(
          () => client.renewSession(previousSession),
          client: client,
        );
        if (!_isActiveClient(profile, client, generation)) return;
        _sessions[profile.id] = session;
      }
      final errors = <Object>[];
      Future<void> readPart(Future<void> Function() read) async {
        try {
          if (_peers(
            profile.id,
          ).any((p) => p.id != profile.id && _canOperateConnection(p.id))) {
            await read();
            return;
          }
          await _withNetworkRetry(
            () async {
              await read();
              return true;
            },
            client: client,
            resetOnRetry: false,
          );
        } on Object catch (error) {
          errors.add(error);
        }
      }

      late List<PveResource> guests;
      late List<PveNode> nodes;
      final activeSession = session;
      ClusterIdentity? identity;
      await Future.wait<void>([
        () async {
          try {
            identity = ClusterIdentity.parse(
              await client.getData('/cluster/status', session: activeSession),
              profile.host,
            );
          } on PveException catch (error) {
            if (error is PveNetworkException || error is PveTimeoutException) {
              identity = _identities[profile.id];
            }
          } on Object {
            // Optional discovery may be unsupported by a transport.
          }
        }(),
        readPart(() async {
          guests = await _sampleResources(
            profile,
            client,
            generation,
            activeSession,
          );
        }),
        readPart(() async {
          nodes = await _sampleNodes(
            profile,
            client,
            generation,
            activeSession,
          );
        }),
        readPart(() async {
          final permissions = await client.fetchPermissions(activeSession);
          if (_isActiveClient(profile, client, generation)) {
            _permissions[profile.id] = permissions;
          }
        }),
      ]);
      if (!_isActiveClient(profile, client, generation)) return;
      if (errors.isNotEmpty) {
        final error =
            errors.whereType<PveAuthenticationException>().firstOrNull ??
            errors.whereType<PveCertificateException>().firstOrNull ??
            errors.first;
        if (allowRelogin &&
            error is PveAuthenticationException &&
            profile.rememberPassword &&
            await _loginStoredPassword(profile, client, generation)) {
          await _refreshConnection(profile, allowRelogin: false);
          return;
        }
        _recordConnectionError(profile, error);
        return;
      }
      if (identity == null) {
        _identities.remove(profile.id);
      } else {
        _identities[profile.id] = identity!;
      }
      if (identity != null &&
          !_preferred.containsKey(identity!.key) &&
          _peers(profile.id).length > 1) {
        _preferred[identity!.key] = _peers(profile.id).first.id;
      }
      _hostSnapshots[profile.id] = _summarizeHost(nodes, guests);
      _connectionStatuses[profile.id] = ConnectionStatus.connected;
      _connectionDetails[profile.id] = '已连接';
      _certificateErrors.remove(profile.id);
    } on PveAuthenticationException catch (error) {
      if (!_isActiveClient(profile, client, generation)) return;
      if (allowRelogin &&
          profile.rememberPassword &&
          await _loginStoredPassword(profile, client, generation)) {
        await _refreshConnection(profile, allowRelogin: false);
      } else {
        _sessions.remove(profile.id);
        _connectionStatuses[profile.id] =
            ConnectionStatus.authenticationRequired;
        _connectionDetails[profile.id] = _friendlyError(error);
      }
    } on PveCertificateException catch (error) {
      if (!_isActiveClient(profile, client, generation)) return;
      _certificateErrors[profile.id] = error;
      _connectionStatuses[profile.id] = ConnectionStatus.certificateRequired;
      _connectionDetails[profile.id] = _friendlyError(error);
    } on Object catch (error) {
      if (!_isActiveClient(profile, client, generation)) return;
      _recordConnectionError(profile, error);
    }
  }

  Future<bool> _loginStoredPassword(
    ConnectionProfile profile,
    PveApiClient client,
    int generation,
  ) async {
    final password = await _store.readPassword(profile.id);
    if (!_isActiveClient(profile, client, generation)) return false;
    if (password == null || password.isEmpty) {
      _sessions.remove(profile.id);
      _connectionStatuses[profile.id] = ConnectionStatus.authenticationRequired;
      _connectionDetails[profile.id] = '未找到已保存的密码';
      return false;
    }
    try {
      final session = await _withNetworkRetry(
        () => client.login(password: password),
        client: client,
      );
      if (!_isActiveClient(profile, client, generation)) return false;
      _sessions[profile.id] = session;
      return true;
    } on PveTotpRequiredException {
      _sessions.remove(profile.id);
      _connectionStatuses[profile.id] = ConnectionStatus.authenticationRequired;
      _connectionDetails[profile.id] = '需要人工完成 TOTP 验证';
      return false;
    } on PveCertificateException catch (error) {
      _certificateErrors[profile.id] = error;
      _connectionStatuses[profile.id] = ConnectionStatus.certificateRequired;
      _connectionDetails[profile.id] = _friendlyError(error);
      return false;
    } on PveNetworkException catch (error) {
      _recordConnectionError(profile, error);
      return false;
    } on PveTimeoutException catch (error) {
      _recordConnectionError(profile, error);
      return false;
    } on Object catch (error) {
      final status = _statusForError(error);
      if (status == ConnectionStatus.authenticationRequired) {
        _sessions.remove(profile.id);
      }
      _connectionStatuses[profile.id] = status;
      _connectionDetails[profile.id] = _friendlyError(error);
      return false;
    }
  }

  Future<List<PveResource>> _sampleResources(
    ConnectionProfile profile,
    PveApiClient client,
    int generation,
    PveSession session,
  ) async {
    final token = Object();
    final requestedAt = _now();
    _resourceSampleTokens[profile.id] = token;
    try {
      final resources = {
        for (final r in await client.fetchResources(session))
          (r.node, r.type, r.vmId): r,
      }.values.toList();
      if (_isActiveClient(profile, client, generation) &&
          identical(_resourceSampleTokens[profile.id], token)) {
        // Keep raw samples for write preconditions. Current reads take
        // precedence for display while cluster inventory can still lag.
        _livePower.removeWhere(
          (key, value) =>
              key.startsWith('${profile.id}:') &&
              !requestedAt.isBefore(value.until),
        );
        _resources[profile.id] = resources;
        _resourceRefreshErrors.remove(profile.id);
        _resourceUpdatedAt[profile.id] = _now();
        _lastUpdatedAt[profile.id] = _now();
      }
      return resources;
    } on Object {
      if (_isActiveClient(profile, client, generation) &&
          identical(_resourceSampleTokens[profile.id], token)) {
        _resourceRefreshErrors.add(profile.id);
      }
      rethrow;
    }
  }

  Future<List<PveNode>> _sampleNodes(
    ConnectionProfile profile,
    PveApiClient client,
    int generation,
    PveSession session,
  ) async {
    final token = Object();
    _nodeSampleTokens[profile.id] = token;
    try {
      final nodes = {
        for (final n in await client.fetchNodes(session)) n.name: n,
      }.values.toList();
      if (_isActiveClient(profile, client, generation) &&
          identical(_nodeSampleTokens[profile.id], token)) {
        _nodes[profile.id] = nodes;
        _nodeRefreshErrors.remove(profile.id);
        for (final node in nodes) {
          _unavailableNodes.remove(node.stableId);
          final task = _powerTaskForNode(node.stableId);
          if (node.isOnline && task != null && !task.isActive) {
            _recoveredPowerTasks.add(task.id);
          }
        }
      }
      return nodes;
    } on Object {
      if (_isActiveClient(profile, client, generation) &&
          identical(_nodeSampleTokens[profile.id], token)) {
        _nodeRefreshErrors.add(profile.id);
      }
      rethrow;
    }
  }

  NodePowerTaskViewModel? _expectedConnectionPowerTask(String connectionId) =>
      nodePowerTasks.where((task) {
        if (task.connectionId != connectionId ||
            !_nodeCommandTasks.contains(task.id) ||
            _recoveredPowerTasks.contains(task.id) ||
            task.stage == NodePowerStage.failed ||
            (task.isComplete && task.action == NodePowerAction.reboot)) {
          return false;
        }
        final refreshedAt = _resourceUpdatedAt[connectionId];
        return !task.isComplete ||
            refreshedAt == null ||
            !refreshedAt.isAfter(task.updatedAt);
      }).firstOrNull;

  void _recordConnectionError(ConnectionProfile profile, Object error) {
    if (error is PveAuthenticationException) _sessions.remove(profile.id);
    if (error is PveCertificateException) {
      _certificateErrors[profile.id] = error;
    }
    final task = _expectedConnectionPowerTask(profile.id);
    if (task != null &&
        (error is PveNetworkException || error is PveTimeoutException)) {
      _connectionStatuses[profile.id] = task.isActive
          ? ConnectionStatus.checking
          : ConnectionStatus.unknown;
      _connectionDetails[profile.id] =
          '${task.nodeName} ${task.action == NodePowerAction.shutdown ? '关机' : '重启'}任务：${task.message ?? '连接已断开，结果待确认。'}';
      _unavailableNodes.add(task.nodeId);
    } else {
      _connectionStatuses[profile.id] = _statusForError(error);
      _connectionDetails[profile.id] = _friendlyError(error);
    }
  }

  Future<PveSession?> _freshSession(String connectionId) async {
    var session = _sessions[connectionId];
    final client = _clients[connectionId];
    final profile = profileById(connectionId);
    final generation = _clientGenerations[connectionId] ?? 0;
    if (session == null || client == null || profile == null) return null;
    if (!session.shouldRenew(_now())) return session;
    final previousSession = session;
    try {
      session = await _withNetworkRetry(
        () => client.renewSession(previousSession),
        client: client,
      );
      if (!_isActiveClient(profile, client, generation)) return null;
      _sessions[connectionId] = session;
      return session;
    } on PveAuthenticationException catch (error) {
      if (!_isActiveClient(profile, client, generation)) return null;
      if (profile.rememberPassword &&
          await _loginStoredPassword(profile, client, generation)) {
        return _sessions[connectionId];
      }
      _sessions.remove(connectionId);
      _connectionStatuses[connectionId] =
          ConnectionStatus.authenticationRequired;
      _connectionDetails[connectionId] = _friendlyError(error);
      _notify();
      return null;
    } on Object catch (error) {
      if (!_isActiveClient(profile, client, generation)) return null;
      if ((error is! PveNetworkException && error is! PveTimeoutException) ||
          previousSession.isExpired(_now())) {
        _sessions.remove(connectionId);
      }
      if (error is PveCertificateException) {
        _certificateErrors[connectionId] = error;
      }
      _connectionStatuses[connectionId] = _statusForError(error);
      _connectionDetails[connectionId] = _friendlyError(error);
      _notify();
      return null;
    }
  }

  bool _isActiveClient(
    ConnectionProfile expectedProfile,
    PveApiClient expectedClient,
    int expectedGeneration,
  ) {
    final activeProfile = profileById(expectedProfile.id);
    return !_disposed &&
        identical(_clients[expectedProfile.id], expectedClient) &&
        (_clientGenerations[expectedProfile.id] ?? 0) == expectedGeneration &&
        activeProfile != null &&
        activeProfile.authority == expectedProfile.authority &&
        activeProfile.userId == expectedProfile.userId;
  }

  void _requireCompleteGuestVisibility(PvePermissions permissions) {
    if (!permissions.propagates('VM.Audit', '/')) {
      throw const PvePermissionException(
        '无法确认完整来宾清单：需要根路径 / 向下传播的 VM.Audit 权限；请联系管理员授权后重试。',
      );
    }
  }

  List<NodePowerGuestViewModel> _guestModels(List<PveResource> resources) =>
      resources
          .map(
            (resource) => NodePowerGuestViewModel(
              id: resource.stableId,
              name: resource.displayName,
              guestId: resource.vmId.toString(),
              kind: resource.type == PveResourceType.qemu
                  ? ResourceKind.qemu
                  : ResourceKind.lxc,
              status: resource.status == PveResourceStatus.stopped
                  ? GuestShutdownStatus.stopped
                  : GuestShutdownStatus.waiting,
            ),
          )
          .toList();

  void _pruneNodePowerTasks() {
    final completedIds = _nodePowerTasks.values
        .where((task) => !task.isActive)
        .map((task) => task.id)
        .toList();
    while (_nodePowerTasks.length > 10 && completedIds.isNotEmpty) {
      final id = completedIds.removeAt(0);
      _nodePowerTasks.remove(id);
      _nodeCommandTasks.remove(id);
      _recoveredPowerTasks.remove(id);
    }
  }

  void _setPowerTask(
    String taskId, {
    NodePowerStage? stage,
    String? message,
    List<NodePowerGuestViewModel>? guests,
    List<String>? logs,
  }) {
    final task = _nodePowerTasks[taskId];
    if (task == null || _disposed) return;
    final next = task.copyWith(
      stage: stage,
      message: message,
      guests: guests,
      logs: logs,
      updatedAt: _now(),
    );
    _nodePowerTasks[taskId] = next;
    if (next.message != null) _operationMessages[next.nodeId] = next.message!;
    _notify();
  }

  void _updatePowerGuests(
    String taskId,
    List<PveResource> resources,
    String nodeName, {
    Set<String> startedGuestIds = const {},
  }) {
    final task = _nodePowerTasks[taskId];
    if (task == null) return;
    final guests = <NodePowerGuestViewModel>[];
    final knownIds = task.guests.map((guest) => guest.id).toSet();
    for (final guest in task.guests) {
      final resource = resources
          .where((item) => item.stableId == guest.id)
          .firstOrNull;
      if (resource == null ||
          resource.node != nodeName ||
          resource.isTemplate) {
        guests.add(
          guest.copyWith(
            status: GuestShutdownStatus.unknown,
            detail: '资源已迁移或不可见，不能确认已关闭。',
          ),
        );
      } else if (resource.status == PveResourceStatus.stopped) {
        guests.add(
          guest.copyWith(
            status: GuestShutdownStatus.stopped,
            detail: 'PVE 已确认停止',
          ),
        );
      } else if (resource.status == PveResourceStatus.unknown) {
        guests.add(
          guest.copyWith(
            status: GuestShutdownStatus.unknown,
            detail: 'PVE 未返回确定状态',
          ),
        );
      } else {
        guests.add(
          guest.copyWith(
            status:
                startedGuestIds.contains(guest.guestId) ||
                    guest.status == GuestShutdownStatus.shuttingDown
                ? GuestShutdownStatus.shuttingDown
                : GuestShutdownStatus.waiting,
            detail: '等待 PVE 确认停止',
          ),
        );
      }
    }
    guests.addAll(
      _guestModels(
        resources
            .where(
              (resource) =>
                  resource.node == nodeName &&
                  !resource.isTemplate &&
                  !knownIds.contains(resource.stableId),
            )
            .toList(),
      ),
    );
    _setPowerTask(taskId, guests: guests);
  }

  bool _allGuestsStopped(
    String taskId,
    List<PveResource> resources,
    String nodeName,
  ) {
    final guests = _nodePowerTasks[taskId]?.guests;
    if (guests == null) return false;
    return guests.every(
          (guest) => resources.any(
            (resource) =>
                resource.stableId == guest.id &&
                resource.node == nodeName &&
                !resource.isTemplate &&
                resource.status == PveResourceStatus.stopped,
          ),
        ) &&
        resources
            .where(
              (resource) => resource.node == nodeName && !resource.isTemplate,
            )
            .every((resource) => resource.status == PveResourceStatus.stopped);
  }

  void _requireGuestsStopped(
    String taskId,
    List<PveResource> resources,
    String nodeName,
  ) {
    if (_allGuestsStopped(taskId, resources, nodeName)) return;
    final task = _nodePowerTasks[taskId];
    final pending =
        task?.guests
            .where((guest) => guest.status != GuestShutdownStatus.stopped)
            .toList() ??
        [];
    _setPowerTask(
      taskId,
      guests: task?.guests
          .map(
            (guest) => guest.status == GuestShutdownStatus.stopped
                ? guest
                : guest.copyWith(
                    status: guest.status == GuestShutdownStatus.unknown
                        ? GuestShutdownStatus.unknown
                        : GuestShutdownStatus.failed,
                    detail: '未确认正常关闭，已停止物理机后续操作',
                  ),
          )
          .toList(),
    );
    final names = pending
        .take(5)
        .map((guest) => '${guest.name} (${guest.guestId})')
        .join('、');
    throw PveProtocolException(
      '${names.isEmpty ? '部分来宾' : names}仍未确认正常关闭，已停止物理机关机或重启。',
    );
  }

  Future<bool> _waitForGuestShutdown(
    ConnectionProfile profile,
    PveApiClient client,
    int generation,
    PveSession session,
    PveNode node,
    PveTask stopTask,
    String taskId,
    bool Function() isCurrent,
  ) async {
    final deadline = _now().add(guestShutdownTimeout);
    DateTime? taskCompletedAt;
    var current = stopTask;
    var logStart = 0;
    var logReadWarningShown = false;
    final startedGuestIds = <String>{};
    while (!_now().isAfter(deadline)) {
      current = await client.getTaskStatus(session, current);
      if (!isCurrent()) return false;
      try {
        final lines = await client.getTaskLog(
          session,
          stopTask,
          start: logStart,
        );
        if (!isCurrent()) return false;
        logStart += lines.length;
        final logs = [
          ..._nodePowerTasks[taskId]!.logs,
          ...lines.map(
            (line) => line.length > 500 ? '${line.substring(0, 500)}…' : line,
          ),
        ];
        if (logs.length > 100) logs.removeRange(0, logs.length - 100);
        final stopping = RegExp(
          r'(?:stopping|shutting down|shutdown)\s+(?:VM|CT|container)\s+(\d+)\b',
          caseSensitive: false,
        );
        for (final line in lines) {
          for (final match in stopping.allMatches(line)) {
            startedGuestIds.add(match.group(1)!);
          }
        }
        _setPowerTask(taskId, logs: logs);
      } on PveAuthenticationException {
        rethrow;
      } on PveCertificateException {
        rethrow;
      } on Object {
        if (!isCurrent()) return false;
        if (!logReadWarningShown) {
          logReadWarningShown = true;
          _setPowerTask(
            taskId,
            logs: [..._nodePowerTasks[taskId]!.logs, '任务日志暂不可用，继续依据资源状态确认进度。'],
          );
        }
      }
      if (!isCurrent()) return false;
      final resources = await _sampleResources(
        profile,
        client,
        generation,
        session,
      );
      if (!isCurrent()) return false;
      _updatePowerGuests(
        taskId,
        resources,
        node.name,
        startedGuestIds: startedGuestIds,
      );
      final task = _nodePowerTasks[taskId]!;
      _setPowerTask(
        taskId,
        message:
            '正在正常关闭来宾，已确认停止 ${task.stoppedGuestCount}/${task.guests.length} 台。',
      );
      if (current.isComplete) {
        if (!current.succeeded) {
          throw PveProtocolException(
            'PVE 来宾关机任务失败：${current.exitStatus ?? '未知结果'}；已停止物理机后续操作。',
          );
        }
        taskCompletedAt ??= _now();
        if (_allGuestsStopped(taskId, resources, node.name)) return true;
        if (_now().difference(taskCompletedAt) >=
            guestStatusConfirmationTimeout) {
          _requireGuestsStopped(taskId, resources, node.name);
        }
      }
      await _operationDelay(const Duration(seconds: 2));
      if (!isCurrent()) return false;
    }
    throw const PveTimeoutException(
      '等待来宾正常关机超时，PVE 任务可能仍在执行；已停止物理机后续操作，请查看任务日志。',
      operationMayHaveSucceeded: true,
    );
  }

  Future<void> _observeNodeTransition(
    ConnectionProfile profile,
    PveApiClient client,
    int generation,
    Object operationToken,
    PveSession session,
    PveNode node,
    NodePowerAction action,
    String taskId,
  ) async {
    bool isCurrent() =>
        _isActiveClient(profile, client, generation) &&
        identical(_operationTokens[node.stableId], operationToken);
    var observedUnavailable = false;
    var observedExplicitOffline = false;
    try {
      await client.waitForNodePowerTransition(
        session,
        node,
        action == NodePowerAction.shutdown
            ? PveNodeAction.shutdown
            : PveNodeAction.reboot,
        // Observation starts only after powerNode has acknowledged the command.
        allowShutdownDisconnectCompletion: action == NodePowerAction.shutdown,
        onObservation: (nodes) {
          if (!isCurrent()) {
            throw StateError('Node power observation superseded.');
          }
          if (nodes == null) {
            observedUnavailable = true;
            _unavailableNodes.add(node.stableId);
            _resourceRefreshErrors.add(profile.id);
            _nodeRefreshErrors.add(profile.id);
            _connectionStatuses[profile.id] = ConnectionStatus.checking;
            _setPowerTask(
              taskId,
              stage: action == NodePowerAction.reboot
                  ? NodePowerStage.waitingOnline
                  : NodePowerStage.waitingOffline,
              message: action == NodePowerAction.reboot
                  ? '节点连接已断开，正在等待物理机重新上线；尚未确认重启完成。'
                  : '关机命令已接受，正在连续探测节点；持续无法连接后自动完成。',
            );
            _connectionDetails[profile.id] = _nodePowerTasks[taskId]!.message!;
            return;
          }
          _nodes[profile.id] = nodes;
          _nodeRefreshErrors.remove(profile.id);
          final match = nodes
              .where((item) => item.name == node.name)
              .firstOrNull;
          if (match != null) _unavailableNodes.remove(node.stableId);
          if (match?.status == PveNodeStatus.offline) {
            observedUnavailable = true;
            observedExplicitOffline = true;
          }
          if (action == NodePowerAction.reboot && observedUnavailable) {
            _setPowerTask(
              taskId,
              stage: NodePowerStage.waitingOnline,
              message: observedExplicitOffline
                  ? '已观察到节点离线，正在确认物理机重新上线。'
                  : '节点连接已恢复，正在核实物理机是否完成重启。',
            );
          }
          _notify();
        },
      );
      if (!isCurrent()) return;
      _setPowerTask(
        taskId,
        stage: NodePowerStage.completed,
        message: action == NodePowerAction.shutdown
            ? observedExplicitOffline
                  ? '节点已离线，关机任务已完成。'
                  : '关机命令已接受，持续探测无法连接，已按关机完成收尾。'
            : '节点已重新上线。',
      );
    } on Object catch (error) {
      if (!isCurrent()) return;
      _setPowerTask(
        taskId,
        stage: NodePowerStage.unconfirmed,
        message: '宿主机电源任务结果待确认：${_friendlyError(error)}',
      );
      _recordConnectionError(profile, error);
    } finally {
      if (identical(_operationTokens[node.stableId], operationToken)) {
        _operationTokens.remove(node.stableId);
        _nodeActions.remove(node.stableId);
        _notify();
        if (_isActiveClient(profile, client, generation)) {
          await _refreshConnection(profile);
        }
        _notify();
      }
    }
  }

  PveResource? _findResource(String stableId) {
    for (final items in _resources.values) {
      final match = _firstWhereOrNull(
        items,
        (item) => item.stableId == stableId,
      );
      if (match != null) return match;
    }
    return null;
  }

  PveNode? _findNode(String stableId) {
    for (final items in _nodes.values) {
      final match = _firstWhereOrNull(
        items,
        (item) => item.stableId == stableId,
      );
      if (match != null) return match;
    }
    return null;
  }

  void _replaceProfile(ConnectionProfile profile) {
    final index = _profiles.indexWhere((item) => item.id == profile.id);
    if (index < 0) {
      _profiles.add(profile);
    } else {
      _profiles[index] = profile;
    }
    for (final entry in _nodePowerTasks.entries.toList()) {
      if (_scope(entry.value.connectionId) == _scope(profile.id)) {
        _nodePowerTasks[entry.key] = entry.value.copyWith(
          connectionName: _alias(profile, entry.value.nodeName),
        );
      }
    }
  }

  void _ensureSelections() {
    if (_resourceFilter.connectionId?.contains(':') == true &&
        !physicalHosts.any((h) => h.id == _resourceFilter.connectionId)) {
      _resourceFilter = _resourceFilter.copyWith(clearConnection: true);
    }
    final resources = resourceViewModels;
    if (_selectedResourceId != null &&
        !resources.any((item) => item.id == _selectedResourceId)) {
      _selectedResourceId = null;
    }
    final nodes = nodeViewModels;
    if (_selectedNodeId != null &&
        !nodes.any((item) => item.id == _selectedNodeId)) {
      _selectedNodeId = null;
    }
  }

  void _scheduleRefresh() {
    _refreshTimer?.cancel();
    if (_disposed || !_foreground) return;
    _refreshTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (!_refreshing) unawaited(refreshAll(showSpinner: false));
    });
  }

  void _clearPendingConnection() {
    _pendingConnection = null;
    _pendingTotpChallenge = null;
    _approvedPendingPin = null;
    _pendingClientPin = null;
    _pendingCertificateError = null;
  }

  void _showNotice(String message, {bool isError = false}) {
    _notice = message;
    _noticeIsError = isError;
    _noticeSerial += 1;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  static ConnectionStatus _statusForError(Object error) {
    return switch (error) {
      PveAuthenticationException() => ConnectionStatus.authenticationRequired,
      PveCertificateException() => ConnectionStatus.certificateRequired,
      PveNetworkException() ||
      PveTimeoutException() => ConnectionStatus.networkUnavailable,
      _ => ConnectionStatus.error,
    };
  }

  static String _friendlyError(Object error) {
    return switch (error) {
      PveUntrustedCertificateException(:final actualFingerprint) =>
        '证书不受系统信任，指纹：$actualFingerprint',
      PveCertificateMismatchException(
        :final expectedFingerprint,
        :final actualFingerprint,
      ) =>
        '证书指纹已改变。已固定：$expectedFingerprint；收到：$actualFingerprint',
      PveAuthenticationException() => '认证失败，请检查账号、密码、认证域和系统时间。',
      PvePermissionException(:final message) =>
        RegExp(r'[\u4e00-\u9fff]').hasMatch(message)
            ? message
            : '当前 PVE 账号没有执行此操作的权限。',
      PveTimeoutException(:final operationMayHaveSucceeded) =>
        operationMayHaveSucceeded ? '请求超时，操作可能已到达 PVE，已禁止自动重试。' : '连接 PVE 超时。',
      PveNetworkException(:final operationMayHaveSucceeded) =>
        operationMayHaveSucceeded
            ? '网络中断，操作可能已到达 PVE，已禁止自动重试。'
            : '无法连接 PVE，请检查局域网或 VPN。',
      PveUnsupportedSecondFactorException() =>
        '该账号需要当前客户端不支持的 WebAuthn/U2F 验证方式。',
      PveException(:final message) => message,
      ArgumentError(:final message) => message?.toString() ?? '输入无效。',
      FormatException(:final message) => message,
      _ => '操作失败，请稍后重试。',
    };
  }

  static ResourceStatus _resourceStatus(PveResourceStatus value) {
    return switch (value) {
      PveResourceStatus.running => ResourceStatus.running,
      PveResourceStatus.stopped => ResourceStatus.stopped,
      PveResourceStatus.paused ||
      PveResourceStatus.suspended => ResourceStatus.paused,
      PveResourceStatus.unknown => ResourceStatus.unknown,
    };
  }

  @override
  void dispose() {
    _disposed = true;
    for (final timer in _powerRetries.values) {
      timer.cancel();
    }
    _powerRetries.clear();
    _refreshTimer?.cancel();
    _pendingClient?.close();
    for (final client in _clients.values) {
      client.close();
    }
    super.dispose();
  }
}

class _PendingConnection {
  const _PendingConnection({
    required this.profile,
    required this.password,
    required this.saveOnSuccess,
    required this.generation,
  });

  final ConnectionProfile profile;
  final String password;
  final bool saveOnSuccess;
  final int generation;
}

T? _firstWhereOrNull<T>(Iterable<T> items, bool Function(T item) test) {
  for (final item in items) {
    if (test(item)) return item;
  }
  return null;
}
