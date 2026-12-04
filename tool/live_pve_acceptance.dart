// Read-only live acceptance using the application's actual API client.
// Supply host, port, username, realm, password and pin as JSON over stdin.
// Never pass credentials on the command line or save them with test reports.
import 'dart:convert';
import 'dart:io';

import 'package:pve_manager/core/errors/pve_exception.dart';
import 'package:pve_manager/core/network/pve_api_client.dart';
import 'package:pve_manager/features/connections/domain/connection_profile.dart';
import 'package:pve_manager/features/nodes/domain/pve_node_metrics.dart';

Future<void> main() async {
  final input = jsonDecode(await stdin.transform(utf8.decoder).join()) as Map;
  final profile = ConnectionProfile(
    id: 'live-acceptance',
    name: 'Live acceptance',
    host: input['host'] as String,
    port: (input['port'] as num?)?.toInt() ?? 8006,
    username: input['username'] as String,
    realm: input['realm'] as String? ?? 'pam',
  );
  final client = PveApiClient(
    profile: profile,
    pinnedCertificateFingerprint: input['pin'] as String,
  );
  final checks = <Map<String, Object?>>[];
  Future<void> check(
    String name,
    Future<Map<String, Object?>> Function() body,
  ) async {
    final watch = Stopwatch()..start();
    try {
      checks.add({
        'check': name,
        'passed': true,
        ...await body(),
        'ms': watch.elapsedMilliseconds,
      });
    } catch (error) {
      checks.add({
        'check': name,
        'passed': false,
        'error_type': error.runtimeType.toString(),
        'ms': watch.elapsedMilliseconds,
      });
      exitCode = 1;
    }
  }

  void require(bool condition, String message) {
    if (!condition) throw StateError(message);
  }

  try {
    final session = await client.login(password: input['password'] as String);
    input.clear();
    checks.add({'check': 'password_login', 'passed': true});
    await check('version', () async => await client.fetchVersion(session));
    await check('ticket_renewal', () async {
      final renewed = await client.renewSession(session);
      await client.fetchResources(renewed);
      return {};
    });
    final nodes = await client.fetchNodes(session);
    final permissions = await client.fetchPermissions(session);
    final resources = await client.fetchResources(session);
    for (final resource in resources) {
      await check('guest_state:${resource.vmId}', () async {
        final state =
            await client.getData(
                  '/nodes/${resource.node}/${resource.type.name}/${resource.vmId}/status/current',
                  session: session,
                )
                as Map;
        final tasks =
            await client.getData(
                  '/nodes/${resource.node}/tasks',
                  session: session,
                  queryParameters: {
                    'vmid': resource.vmId.toString(),
                    'limit': '10',
                  },
                )
                as List;
        return {
          'status': state['status'],
          'uptime': state['uptime'],
          'tasks': tasks
              .map(
                (t) => {
                  'type': (t as Map)['type'],
                  'starttime': t['starttime'],
                  'endtime': t['endtime'],
                  'status': t['status'],
                },
              )
              .toList(),
        };
      });
    }
    checks.add({
      'check': 'inventory_permissions',
      'passed': true,
      'nodes': nodes
          .map(
            (n) => {
              'name': n.name,
              'online': n.isOnline,
              'audit': permissions.canAuditNode(n.name),
            },
          )
          .toList(),
      'guests': resources
          .map(
            (r) => {
              'id': r.vmId,
              'type': r.type.name,
              'status': r.status.name,
              'power': permissions.canPowerResource(r.vmId),
              'console': permissions.canOpenConsole(r.vmId),
            },
          )
          .toList(),
    });
    for (final node in nodes.where((n) => n.isOnline)) {
      await check('node_status:${node.name}', () async {
        final m = await client.fetchNodeMetrics(session, node: node.name);
        require(
          m.cpuUsage != null && m.cpuUsage! >= 0 && m.cpuUsage! <= 1,
          'CPU ratio',
        );
        require(
          (m.memoryTotalBytes ?? 0) > 0 && m.memoryUsedBytes != null,
          'memory',
        );
        require(
          (m.rootfsTotalBytes ?? 0) > 0 && m.rootfsUsedBytes != null,
          'rootfs',
        );
        require(m.loadAverage.length == 3, 'load average');
        return {
          'cpu': m.cpuUsage,
          'io_wait': m.ioWait,
          'load': m.loadAverage,
          'memory_used': m.memoryUsedBytes,
          'memory_total': m.memoryTotalBytes,
          'swap_total': m.swapTotalBytes,
          'rootfs_total': m.rootfsTotalBytes,
        };
      });
      for (final timeframe in PveNodeTimeframe.values) {
        await check('rrd:${node.name}:${timeframe.name}', () async {
          final points = await client.fetchNodeHistory(
            session,
            node: node.name,
            timeframe: timeframe,
          );
          require(points.isNotEmpty, 'RRD samples');
          for (var i = 1; i < points.length; i++) {
            require(
              !points[i].time.isBefore(points[i - 1].time),
              'RRD ordering',
            );
          }
          return {
            'samples': points.length,
            'all_cpu_samples_missing': points.every((p) => p.cpuUsage == null),
            'cpu_samples': points.where((p) => p.cpuUsage != null).length,
            'network_samples': points
                .where(
                  (p) =>
                      p.netInBytesPerSecond != null &&
                      p.netOutBytesPerSecond != null,
                )
                .length,
            'latest_time': points.last.time.toIso8601String(),
          };
        });
      }
      await check('storages:${node.name}', () async {
        final storages = await client.fetchNodeStorages(
          session,
          node: node.name,
        );
        require(storages.isNotEmpty, 'storage list');
        for (final s in storages.where((s) => s.isActive == true)) {
          require(
            (s.totalBytes ?? 0) > 0 &&
                s.usedBytes != null &&
                s.availableBytes != null,
            'active storage capacity',
          );
        }
        return {
          'storages': storages
              .map(
                (s) => {
                  'id': s.id,
                  'active': s.isActive,
                  'total': s.totalBytes,
                  'used': s.usedBytes,
                  'available': s.availableBytes,
                },
              )
              .toList(),
        };
      });
    }
    await check('wrong_certificate_pin_rejected', () async {
      final badClient = PveApiClient(
        profile: profile,
        pinnedCertificateFingerprint: List.filled(64, '0').join(),
      );
      try {
        await badClient.fetchVersion(session);
        throw StateError('Wrong pin was accepted');
      } on PveCertificateMismatchException {
        return {};
      } finally {
        badClient.close();
      }
    });
    await check('untrusted_certificate_rejected', () async {
      final untrustedClient = PveApiClient(profile: profile);
      try {
        await untrustedClient.fetchVersion(session);
        throw StateError('Untrusted certificate was accepted');
      } on PveUntrustedCertificateException {
        return {};
      } finally {
        untrustedClient.close();
      }
    });
  } catch (error) {
    checks.add({
      'check': 'session_setup',
      'passed': false,
      'error_type': error.runtimeType.toString(),
    });
    exitCode = 1;
  } finally {
    input.clear();
    client.close();
    stdout.writeln(
      jsonEncode({
        'checks': checks,
        'passed': checks.every((c) => c['passed'] == true),
      }),
    );
  }
}
