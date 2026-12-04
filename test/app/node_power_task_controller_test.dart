import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pve_manager/app/app_controller.dart';
import 'package:pve_manager/core/errors/pve_exception.dart';
import 'package:pve_manager/core/network/pve_api_client.dart';
import 'package:pve_manager/features/connections/data/connection_store.dart';
import 'package:pve_manager/features/connections/domain/connection_profile.dart';
import 'package:pve_manager/features/connections/domain/pve_session.dart';
import 'package:pve_manager/features/nodes/domain/pve_node.dart';
import 'package:pve_manager/presentation/nodes/node_power_task.dart';
import 'package:pve_manager/presentation/view_models.dart';

void main() {
  late _PowerHarness harness;

  setUp(() async {
    harness = _PowerHarness();
    await harness.initialize();
  });

  tearDown(() => harness.controller.dispose());

  test(
    'stopall updates each guest and summary before powering the host',
    () async {
      final runningCounts = <int>[];
      final guestProgress = <List<GuestShutdownStatus>>[];
      harness.controller.addListener(() {
        runningCounts.add(harness.runningCount);
        final task = harness.controller.nodePowerTasks.firstOrNull;
        if (task != null) {
          guestProgress.add(task.guests.map((guest) => guest.status).toList());
        }
      });
      harness.onHostPower = () {
        expect(harness.runningCount, 0);
        expect(harness.stoppedCount, 2);
        expect(runningCounts, containsAllInOrder([2, 1, 0]));
        expect(harness.task.stoppedGuestCount, 2);
        expect(harness.task.stage, NodePowerStage.sendingCommand);
      };

      await harness.controller.runNodeAction(
        harness.controller.nodeViewModels.single,
        NodePowerAction.shutdown,
      );
      await harness.waitForSettledTask();

      expect(harness.writes.map((request) => request.url.path), [
        '/api2/json/nodes/pve-a/stopall',
        '/api2/json/nodes/pve-a/status',
      ]);
      expect(Uri.splitQueryString(harness.writes.first.body), {
        'force-stop': '0',
        'timeout': '180',
      });
      expect(
        guestProgress,
        contains(
          equals([
            GuestShutdownStatus.stopped,
            GuestShutdownStatus.shuttingDown,
          ]),
        ),
      );
      expect(harness.task.stage, NodePowerStage.completed);
      expect(harness.task.logs, contains('shutdown CT 101'));
      expect(harness.controller.latestNodePowerTaskId, harness.task.id);
      expect(
        harness.controller.nodePowerTaskById(harness.task.id),
        harness.task,
      );
    },
  );

  test('parent task OK cannot power off a host with a running guest', () async {
    harness.keepGuestsRunning = true;
    final before = harness.now;

    await harness.controller.runNodeAction(
      harness.controller.nodeViewModels.single,
      NodePowerAction.shutdown,
    );

    expect(harness.stopallWrites, hasLength(1));
    expect(harness.hostPowerWrites, isEmpty);
    expect(harness.task.stage, NodePowerStage.failed);
    expect(harness.task.message, contains('仍未确认正常关闭'));
    expect(harness.task.message, contains('fixture-vm'));
    expect(harness.runningCount, 2);
    expect(
      harness.now.difference(before),
      greaterThanOrEqualTo(const Duration(seconds: 4)),
    );
    expect(harness.statusPolls, greaterThan(1));
  });

  for (final action in NodePowerAction.values) {
    test(
      '${action.name} transport loss retains an unconfirmed power task',
      () async {
        harness.guestStates.updateAll((_, _) => 'stopped');
        await harness.controller.refreshAll();
        final observationStarted = Completer<void>();
        final observationGate = Completer<void>();
        harness.observeTransition =
            (_, onObservation, allowDisconnectCompletion) async {
              expect(
                allowDisconnectCompletion,
                action == NodePowerAction.shutdown,
              );
              harness.networkUnavailable = true;
              onObservation?.call(null);
              observationStarted.complete();
              await observationGate.future;
              throw const PveTimeoutException(
                'fixture observation timeout',
                operationMayHaveSucceeded: true,
              );
            };

        await harness.controller.runNodeAction(
          harness.controller.nodeViewModels.single,
          action,
        );
        await observationStarted.future;
        expect(
          harness.task.stage,
          action == NodePowerAction.shutdown
              ? NodePowerStage.waitingOffline
              : NodePowerStage.waitingOnline,
        );
        expect(
          harness.controller.nodeViewModels.single.status,
          NodeStatus.unknown,
        );
        expect(harness.controller.nodeViewModels.single.cpuUsage, isNull);
        expect(
          harness.controller.nodeViewModels.single.memoryUsedBytes,
          isNull,
        );
        expect(harness.controller.partialErrors, isEmpty);

        await harness.controller.refreshAll();
        observationGate.complete();
        await harness.waitForSettledTask();
        await harness.controller.refreshAll();

        expect(harness.hostPowerWrites, hasLength(1));
        expect(harness.task.stage, NodePowerStage.unconfirmed);
        expect(harness.task.message, contains('结果待确认'));
        expect(harness.controller.nodePowerTasks, hasLength(1));
        expect(
          harness.controller.connectionViewModels.single.detail,
          contains(action == NodePowerAction.shutdown ? '关机任务' : '重启任务'),
        );
        expect(
          harness.controller.connectionViewModels.single.detail,
          isNot(contains('检查局域网或 VPN')),
        );
        expect(
          harness.controller.resourceViewModels,
          everyElement(
            predicate<ResourceViewModel>(
              (resource) =>
                  resource.cpuUsage == null && resource.memoryUsedBytes == null,
            ),
          ),
        );
        expect(
          harness.controller.resourceViewModels.map(
            (resource) => resource.status,
          ),
          everyElement(
            action == NodePowerAction.shutdown
                ? ResourceStatus.stopped
                : ResourceStatus.unknown,
          ),
        );
        if (action == NodePowerAction.shutdown) {
          expect(
            harness.controller.resourceViewModels.first.operationMessage,
            contains('关机前已确认停止'),
          );
        }
      },
    );
  }

  test(
    'accepted shutdown completes after the observer confirms sustained disconnection',
    () async {
      harness.observeTransition =
          (action, onObservation, allowDisconnectCompletion) async {
            expect(action, PveNodeAction.shutdown);
            expect(allowDisconnectCompletion, isTrue);
            expect(harness.hostPowerWrites, hasLength(1));
            harness.networkUnavailable = true;
            onObservation?.call(null);
            // Returning represents the API observer's completed sustained-loss
            // policy, not a claim that a single null sample proves shutdown.
          };

      await harness.controller.runNodeAction(
        harness.controller.nodeViewModels.single,
        NodePowerAction.shutdown,
      );
      await harness.waitForSettledTask();
      await harness.controller.refreshAll();

      expect(harness.observationModes, [true]);
      expect(harness.task.stage, NodePowerStage.completed);
      expect(harness.task.isActive, isFalse);
      expect(harness.task.stoppedGuestCount, 2);
      final node = harness.controller.nodeViewModels.single;
      expect(node.status, NodeStatus.offline);
      expect(node.isBusy, isFalse);
      expect(node.cpuUsage, isNull);
      expect(node.memoryUsedBytes, isNull);
      expect(
        harness.controller.nodeViewModels.where((node) => node.isOnline),
        isEmpty,
      );
      expect(
        harness.controller.nodeViewModels.where(
          (node) => node.status == NodeStatus.offline,
        ),
        hasLength(1),
      );
      expect(harness.runningCount, 0);
      expect(harness.stoppedCount, 2);
      for (final resource in harness.controller.resourceViewModels) {
        expect(resource.status, ResourceStatus.stopped);
        expect(resource.cpuUsage, isNull);
        expect(resource.memoryUsedBytes, isNull);
      }
      expect(
        harness.controller.connectionViewModels.single.detail,
        isNot(contains('检查局域网或 VPN')),
      );

      await harness.controller.runNodeAction(node, NodePowerAction.shutdown);
      expect(harness.hostPowerWrites, hasLength(1));
      expect(harness.controller.nodePowerTasks, hasLength(1));
    },
  );

  for (final timedOut in [false, true]) {
    test(
      'an ${timedOut ? 'ambiguous timeout' : 'interrupted response'} to shutdown POST never enables disconnection completion',
      () async {
        harness.hostPowerError = timedOut
            ? TimeoutException('fixture host POST timeout')
            : const SocketException('fixture host POST interrupted');
        harness.onHostPower = () => harness.networkUnavailable = true;

        await harness.controller.runNodeAction(
          harness.controller.nodeViewModels.single,
          NodePowerAction.shutdown,
        );
        await harness.controller.refreshAll();

        expect(harness.hostPowerWrites, hasLength(1));
        expect(harness.observationModes, isEmpty);
        expect(harness.task.stage, NodePowerStage.unconfirmed);
        expect(harness.task.isActive, isFalse);
        expect(harness.task.message, contains('结果待确认'));
        expect(
          harness.controller.nodeViewModels.single.status,
          NodeStatus.unknown,
        );
        expect(harness.controller.nodeViewModels.single.isBusy, isFalse);
        expect(harness.runningCount, 0);
        expect(harness.controller.nodeViewModels.single.cpuUsage, isNull);
      },
    );
  }

  test(
    'a rejected shutdown POST never starts the disconnect observer',
    () async {
      harness.hostPowerStatusCode = 403;

      await harness.controller.runNodeAction(
        harness.controller.nodeViewModels.single,
        NodePowerAction.shutdown,
      );

      expect(harness.hostPowerWrites, hasLength(1));
      expect(harness.observationModes, isEmpty);
      expect(harness.task.stage, NodePowerStage.failed);
      expect(harness.task.isComplete, isFalse);
      expect(harness.controller.nodeViewModels.single.isBusy, isFalse);
      expect(
        harness.controller.nodeViewModels.single.status,
        NodeStatus.online,
      );
    },
  );

  test('ordinary network loss makes cached running statuses unknown', () async {
    expect(harness.runningCount, 2);
    harness.networkUnavailable = true;

    await harness.controller.refreshAll();

    expect(harness.controller.nodePowerTasks, isEmpty);
    expect(harness.observationModes, isEmpty);
    expect(harness.runningCount, 0);
    expect(harness.stoppedCount, 0);
    expect(harness.controller.resourceViewModels, hasLength(2));
    for (final resource in harness.controller.resourceViewModels) {
      expect(resource.status, ResourceStatus.unknown);
      expect(resource.cpuUsage, isNull);
      expect(resource.memoryUsedBytes, isNull);
      expect(resource.capabilities.canPower, isFalse);
      expect(resource.capabilities.canConsole, isFalse);
    }
    expect(harness.controller.nodeViewModels.single.status, NodeStatus.unknown);
    expect(harness.controller.nodeViewModels.single.cpuUsage, isNull);
    expect(harness.controller.partialErrors.single.message, contains('无法连接'));
  });

  test(
    'node power permission without root VM.PowerMgmt refuses every write',
    () async {
      harness.allowRootGuestPower = false;

      await harness.controller.runNodeAction(
        harness.controller.nodeViewModels.single,
        NodePowerAction.shutdown,
      );

      expect(harness.writes, isEmpty);
      expect(harness.task.stage, NodePowerStage.failed);
      expect(harness.task.message, contains('VM.PowerMgmt'));
      expect(harness.task.message, contains('根路径 /'));
    },
  );

  test(
    'permission endpoint failure preserves successful inventory refresh',
    () async {
      harness.guestStates[100] = 'stopped';
      harness.permissionEndpointFails = true;
      harness.now = harness.now.add(const Duration(seconds: 5));

      await harness.controller.refreshAll();

      expect(harness.runningCount, 1);
      expect(harness.stoppedCount, 1);
      expect(
        harness.controller.resourceViewModels.first.status,
        ResourceStatus.stopped,
      );
      expect(
        harness.controller.resourceViewModels.last.status,
        ResourceStatus.running,
      );
      expect(
        harness.controller.lastUpdatedAtFor(harness.profile.id),
        harness.now,
      );
      expect(harness.controller.partialErrors.single.message, contains('权限'));
      expect(harness.writes, isEmpty);
    },
  );

  for (final rootAuditPresent in [false, true]) {
    test(
      '${rootAuditPresent ? 'non-inherited' : 'missing'} root VM.Audit refuses a deceptively stopped inventory',
      () async {
        harness.rootAuditPresent = rootAuditPresent;
        harness.rootAuditPropagation = 0;
        harness.guestStates.updateAll((_, _) => 'stopped');

        await harness.controller.runNodeAction(
          harness.controller.nodeViewModels.single,
          NodePowerAction.shutdown,
        );

        expect(harness.writes, isEmpty);
        expect(harness.task.stage, NodePowerStage.failed);
        expect(harness.task.message, contains('VM.Audit'));
      },
    );
  }

  test(
    'revoked full guest visibility blocks the final host power POST',
    () async {
      harness.revokeAuditAfterGuestShutdown = true;

      await harness.controller.runNodeAction(
        harness.controller.nodeViewModels.single,
        NodePowerAction.shutdown,
      );

      expect(harness.stopallWrites, hasLength(1));
      expect(harness.hostPowerWrites, isEmpty);
      expect(harness.task.stage, NodePowerStage.failed);
      expect(harness.task.message, contains('VM.Audit'));
    },
  );

  for (final submitted in [false, true]) {
    test(
      'same-host re-login terminates a ${submitted ? 'submitted' : 'preflight'} power task',
      () async {
        final gate = Completer<void>();
        if (submitted) {
          harness.statusGate = gate;
        } else {
          harness.resourceGate = gate;
        }
        final operation = harness.controller.runNodeAction(
          harness.controller.nodeViewModels.single,
          NodePowerAction.shutdown,
        );
        await (submitted
            ? harness.statusStarted.future
            : harness.resourceStarted.future);
        final taskId = harness.task.id;

        expect(
          await harness.controller.beginConnection(
            ConnectionFormValue(
              name: harness.profile.name,
              host: harness.profile.host,
              port: harness.profile.port,
              username: harness.profile.username,
              realm: harness.profile.realm,
              password: 'new-offline-fixture-password',
              rememberPassword: false,
            ),
            connectionId: harness.profile.id,
          ),
          isA<ConnectionFlowSucceeded>(),
        );
        expect(
          harness.controller.nodePowerTaskById(taskId)?.stage,
          submitted ? NodePowerStage.unconfirmed : NodePowerStage.failed,
        );
        expect(
          harness.controller.nodePowerTasks.any((task) => task.isActive),
          isFalse,
        );
        gate.complete();
        await operation;

        expect(harness.hostPowerWrites, isEmpty);
        expect(harness.stopallWrites, hasLength(submitted ? 1 : 0));
        expect(harness.runningCount, 2);
      },
    );
  }

  for (final replaceHost in [false, true]) {
    test(
      '${replaceHost ? 'replacing' : 'deleting'} the connection stops the old host power task',
      () async {
        final gate = Completer<void>();
        harness.statusGate = gate;
        final operation = harness.controller.runNodeAction(
          harness.controller.nodeViewModels.single,
          NodePowerAction.shutdown,
        );
        await harness.statusStarted.future;

        if (replaceHost) {
          expect(
            await harness.controller.beginConnection(
              const ConnectionFormValue(
                name: 'Replacement lab',
                host: 'replacement.example.test',
                port: 8006,
                username: 'operator',
                realm: 'pve',
                password: 'offline-fixture-password',
                rememberPassword: false,
              ),
              connectionId: harness.profile.id,
            ),
            isA<ConnectionFlowSucceeded>(),
          );
        } else {
          await harness.controller.deleteConnection(harness.profile.id);
        }
        gate.complete();
        await operation;

        expect(harness.stopallWrites, hasLength(1));
        expect(harness.hostPowerWrites, isEmpty);
        expect(harness.controller.nodePowerTasks, isEmpty);
        if (replaceHost) {
          expect(
            harness.controller.profiles.single.host,
            'replacement.example.test',
          );
          expect(harness.runningCount, 2);
          expect(harness.controller.nodeViewModels.single.activeAction, isNull);
        } else {
          expect(harness.controller.profiles, isEmpty);
        }
      },
    );
  }
}

typedef _TransitionObserver =
    Future<void> Function(
      PveNodeAction action,
      void Function(List<PveNode>? nodes)? onObservation,
      bool allowShutdownDisconnectCompletion,
    );

class _PowerHarness {
  final profile = ConnectionProfile(
    id: 'power-lab',
    name: 'Power task lab',
    host: 'power.example.test',
    username: 'operator',
    realm: 'pve',
    rememberPassword: true,
  );
  DateTime now = DateTime.now();
  final guestStates = <int, String>{100: 'running', 101: 'running'};
  bool networkUnavailable = false;
  bool keepGuestsRunning = false;
  bool allowRootGuestPower = true;
  bool permissionEndpointFails = false;
  bool rootAuditPresent = true;
  int rootAuditPropagation = 1;
  bool revokeAuditAfterGuestShutdown = false;
  String nodeStatus = 'online';
  int statusPolls = 0;
  final writes = <http.Request>[];
  Completer<void>? statusGate;
  final statusStarted = Completer<void>();
  Completer<void>? resourceGate;
  final resourceStarted = Completer<void>();
  void Function()? onHostPower;
  Object? hostPowerError;
  int hostPowerStatusCode = 200;
  final observationModes = <bool>[];
  _TransitionObserver? observeTransition;
  late AppController controller;

  List<http.Request> get stopallWrites =>
      writes.where((request) => request.url.path.endsWith('/stopall')).toList();
  List<http.Request> get hostPowerWrites => writes
      .where((request) => request.url.path.endsWith('/nodes/pve-a/status'))
      .toList();
  int get runningCount => controller.resourceViewModels
      .where((resource) => resource.status == ResourceStatus.running)
      .length;
  int get stoppedCount => controller.resourceViewModels
      .where((resource) => resource.status == ResourceStatus.stopped)
      .length;
  NodePowerTaskViewModel get task => controller.nodePowerTasks.single;

  Future<void> initialize() async {
    final store = ConnectionStore(
      metadataStore: _MemoryMetadata(),
      secretStore: _MemorySecrets(),
    );
    await store.saveProfile(profile);
    await store.writePassword(profile, 'offline-fixture-password');
    controller = AppController(
      store: store,
      now: () => now,
      operationDelay: (duration) async {
        now = now.add(duration);
      },
      guestShutdownTimeout: const Duration(seconds: 20),
      guestStatusConfirmationTimeout: const Duration(seconds: 4),
      clientFactory: (profile, pin) => _PowerApi(
        profile: profile,
        pinnedCertificateFingerprint: pin,
        client: MockClient(_respond),
        now: () => now,
        observe: (action, onObservation, allowDisconnectCompletion) async {
          observationModes.add(allowDisconnectCompletion);
          if (observeTransition case final observer?) {
            await observer(action, onObservation, allowDisconnectCompletion);
          } else {
            nodeStatus = action == PveNodeAction.shutdown
                ? 'offline'
                : 'online';
            onObservation?.call([
              PveNode.fromClusterJson(
                connectionId: profile.id,
                json: _nodeJson,
              ),
            ]);
          }
        },
      ),
    );
    await controller.initialize();
    controller.setForeground(false);
  }

  Future<void> waitForSettledTask() async {
    for (var i = 0; i < 100; i++) {
      if (!task.isActive &&
          controller.nodeViewModels.single.activeAction == null) {
        await Future<void>.delayed(Duration.zero);
        return;
      }
      await Future<void>.delayed(Duration.zero);
    }
    fail('The node power task did not settle.');
  }

  Map<String, Object?> get _nodeJson => {
    'type': 'node',
    'node': 'pve-a',
    'status': nodeStatus,
    'cpu': .3,
    'mem': 8 * 1024 * 1024 * 1024,
    'maxmem': 16 * 1024 * 1024 * 1024,
    'uptime': 10000,
  };

  Future<http.Response> _respond(http.Request request) async {
    if (networkUnavailable) throw const SocketException('offline fixture');
    final path = request.url.path;
    if (path == '/api2/json/access/ticket') {
      final issuedAt = (now.millisecondsSinceEpoch ~/ 1000).toRadixString(16);
      return _response({
        'username': 'operator@pve',
        'ticket': 'PVE:operator@pve:$issuedAt::fixture',
        'CSRFPreventionToken': 'fixture-csrf',
      });
    }
    if (path == '/api2/json/access/permissions') {
      if (permissionEndpointFails) {
        return http.Response('{"errors":"permission denied"}', 403);
      }
      return _response({
        '/': {
          if (rootAuditPresent)
            'VM.Audit': revokeAuditAfterGuestShutdown && statusPolls >= 2
                ? 0
                : rootAuditPropagation,
          'VM.Console': 1,
          'Sys.Audit': 1,
          if (allowRootGuestPower) 'VM.PowerMgmt': 1,
        },
        '/nodes/pve-a': {'Sys.PowerMgmt': 1, 'Sys.Audit': 1},
      });
    }
    if (path == '/api2/json/cluster/resources') {
      if (request.url.queryParameters['type'] == 'node') {
        return _response([_nodeJson]);
      }
      if (resourceGate case final gate?) {
        resourceGate = null;
        resourceStarted.complete();
        await gate.future;
      }
      return _response(
        guestStates.entries
            .map(
              (guest) => {
                'type': guest.key == 100 ? 'qemu' : 'lxc',
                'node': 'pve-a',
                'vmid': guest.key,
                'name': guest.key == 100 ? 'fixture-vm' : 'fixture-container',
                'status': guest.value,
                'cpu': .25,
                'mem': 1024 * 1024 * 1024,
                'maxmem': 2 * 1024 * 1024 * 1024,
              },
            )
            .toList(),
      );
    }
    if (request.method == 'POST' && path.endsWith('/stopall')) {
      writes.add(request);
      return _response('UPID:pve-a:fixture-stopall:');
    }
    if (request.method == 'POST' && path == '/api2/json/nodes/pve-a/status') {
      writes.add(request);
      onHostPower?.call();
      if (hostPowerError case final error?) throw error;
      if (hostPowerStatusCode != 200) {
        return http.Response(
          '{"errors":"permission denied"}',
          hostPowerStatusCode,
        );
      }
      return _response(null);
    }
    if (path.contains('/tasks/') && path.endsWith('/status')) {
      if (!statusStarted.isCompleted) statusStarted.complete();
      await statusGate?.future;
      statusPolls++;
      if (!keepGuestsRunning) {
        guestStates[100] = 'stopped';
        if (statusPolls >= 2) guestStates[101] = 'stopped';
      }
      return _response({
        'status': keepGuestsRunning || statusPolls >= 2 ? 'stopped' : 'running',
        if (keepGuestsRunning || statusPolls >= 2) 'exitstatus': 'OK',
      });
    }
    if (path.contains('/tasks/') && path.endsWith('/log')) {
      return _response(
        request.url.queryParameters['start'] == '0'
            ? [
                {'n': 1, 't': 'shutdown VM 100'},
                {'n': 2, 't': 'shutdown CT 101'},
              ]
            : <Object?>[],
      );
    }
    throw StateError('Unexpected fixture request: ${request.method} $path');
  }
}

class _PowerApi extends PveApiClient {
  _PowerApi({
    required super.profile,
    required super.pinnedCertificateFingerprint,
    required super.client,
    required super.now,
    required this.observe,
  });

  final _TransitionObserver observe;

  @override
  Future<void> waitForNodePowerTransition(
    PveSession session,
    PveNode node,
    PveNodeAction action, {
    Duration timeout = const Duration(minutes: 5),
    void Function(List<PveNode>? nodes)? onObservation,
    bool allowShutdownDisconnectCompletion = false,
  }) => observe(action, onObservation, allowShutdownDisconnectCompletion);
}

class _MemoryMetadata implements ProfileMetadataStore {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

class _MemorySecrets implements SecretStore {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

http.Response _response(Object? data) => http.Response(
  jsonEncode({'data': data}),
  200,
  headers: {'content-type': 'application/json'},
);
