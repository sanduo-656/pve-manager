import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pve_manager/app/app_controller.dart';
import 'package:pve_manager/core/network/pve_api_client.dart';
import 'package:pve_manager/features/connections/data/connection_store.dart';
import 'package:pve_manager/features/connections/domain/connection_profile.dart';
import 'package:pve_manager/presentation/view_models.dart';

void main() {
  test(
    'normal polling keeps connected host steady without flashing reconnecting',
    () async {
      final h = _Harness(rememberPassword: true);
      await h.init();
      addTearDown(h.controller.dispose);

      expect(h.controller.connectionViewModels.single.status, ConnectionStatus.connected);
      final seen = <ConnectionStatus>[];
      void watch() => seen.add(h.controller.connectionViewModels.single.status);
      h.controller.addListener(watch);
      await h.controller.refreshAll(showSpinner: false);
      h.controller.removeListener(watch);

      expect(seen, isNot(contains(ConnectionStatus.reconnecting)));
      expect(h.controller.connectionViewModels.single.status, ConnectionStatus.connected);
      expect(h.controller.hostViewModels.single.isStale, isFalse);
    },
  );

  test(
    'expired session skips renewal and auto-relogins once with saved password',
    () async {
      final h = _Harness(rememberPassword: true);
      await h.init();
      addTearDown(h.controller.dispose);

      final beforeTickets = h.ticketPasswords.length;
      h.clockOffset = const Duration(hours: 2, minutes: 5);
      await h.controller.refreshAll(showSpinner: false);

      final added = h.ticketPasswords.sublist(beforeTickets);
      expect(added, ['fixture-pass']);
      expect(added.any((p) => p.startsWith('PVE:')), isFalse);
      expect(h.controller.connectionViewModels.single.status, ConnectionStatus.connected);
      expect(h.controller.hostViewModels.single.live, isNotNull);
    },
  );

  test(
    'expired session hitting network drop stays networkUnavailable and recovers later',
    () async {
      final h = _Harness(rememberPassword: true);
      await h.init();
      addTearDown(h.controller.dispose);

      h.clockOffset = const Duration(hours: 2, minutes: 5);
      h.offline = true;
      await h.controller.refreshAll(showSpinner: false);

      expect(
        h.controller.connectionViewModels.single.status,
        ConnectionStatus.networkUnavailable,
      );
      expect(h.controller.hostViewModels.single.isStale, isTrue);
      expect(h.controller.resourceViewModels, hasLength(1));

      h.offline = false;
      await h.controller.refreshAll(showSpinner: false);
      expect(
        h.controller.connectionViewModels.single.status,
        ConnectionStatus.connected,
      );
      expect(h.controller.hostViewModels.single.isStale, isFalse);
    },
  );

  test(
    'unauthenticated host without saved password never flashes reconnecting on poll',
    () async {
      final h = _Harness(rememberPassword: false);
      await h.init();
      addTearDown(h.controller.dispose);

      expect(
        h.controller.connectionViewModels.single.status,
        ConnectionStatus.authenticationRequired,
      );
      final seen = <ConnectionStatus>[];
      h.controller.addListener(
        () => seen.add(h.controller.connectionViewModels.single.status),
      );
      await h.controller.refreshAll(showSpinner: false);

      expect(seen, isNot(contains(ConnectionStatus.reconnecting)));
      expect(
        h.controller.connectionViewModels.single.status,
        ConnectionStatus.authenticationRequired,
      );
    },
  );

  test(
    'transient read failure retries without resetting shared client pool',
    () async {
      final h = _Harness(rememberPassword: true);
      await h.init();
      addTearDown(h.controller.dispose);

      h.failNextResourceReads = 1;
      await h.controller.refreshAll(showSpinner: false);

      expect(h.resetCalls, 0);
      expect(h.controller.connectionViewModels.single.status, ConnectionStatus.connected);
    },
  );
}

class _Harness {
  _Harness({required bool rememberPassword})
    : profile = ConnectionProfile(
        id: 'conn-1',
        name: 'Lab',
        host: 'pve.test',
        username: 'ops',
        rememberPassword: rememberPassword,
      );

  final ConnectionProfile profile;
  late AppController controller;
  Duration clockOffset = Duration.zero;
  bool offline = false;
  int failNextResourceReads = 0;
  int resetCalls = 0;
  final ticketPasswords = <String>[];

  Future<void> init() async {
    final store = ConnectionStore(
      metadataStore: _MemMeta(),
      secretStore: _MemSecret(),
    );
    await store.saveProfile(profile);
    if (profile.rememberPassword) {
      await store.writePassword(profile, 'fixture-pass');
    }
    controller = AppController(
      now: () => DateTime.now().add(clockOffset),
      operationDelay: (_) async {},
      store: store,
      clientFactory: (p, pin) => _CountingClient(
        profile: p,
        pinnedCertificateFingerprint: pin,
        client: MockClient(_respond),
        onReset: () => resetCalls++,
      ),
    );
    await controller.initialize();
  }

  Future<http.Response> _respond(http.Request req) async {
    if (offline) throw const SocketException('offline');
    if (req.url.path == '/api2/json/access/ticket') {
      final form = Uri.splitQueryString(req.body);
      ticketPasswords.add(form['password'] ?? '');
      final issued = (DateTime.now().add(clockOffset).millisecondsSinceEpoch ~/ 1000)
          .toRadixString(16);
      return _json({
        'username': form['username'],
        'ticket': 'PVE:${form['username']}:$issued::sig',
        'CSRFPreventionToken': 'csrf',
      });
    }
    if (req.url.path == '/api2/json/access/permissions') {
      return _json({'/': {'VM.Audit': 1, 'Sys.Audit': 1}});
    }
    if (req.url.path == '/api2/json/cluster/resources') {
      if (req.url.queryParameters['type'] == 'node') {
        return _json([
          {'type': 'node', 'node': 'pve-a', 'status': 'online'},
        ]);
      }
      if (failNextResourceReads > 0) {
        failNextResourceReads--;
        throw const SocketException('transient drop');
      }
      return _json([
        {
          'type': 'qemu',
          'node': 'pve-a',
          'vmid': 100,
          'name': 'vm-100',
          'status': 'running',
        },
      ]);
    }
    throw StateError('Unexpected ${req.url}');
  }
}

class _CountingClient extends PveApiClient {
  _CountingClient({
    required super.profile,
    required super.pinnedCertificateFingerprint,
    required super.client,
    required this.onReset,
  });

  final void Function() onReset;

  @override
  void resetConnections() {
    onReset();
    super.resetConnections();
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
