import 'dart:convert';

/// Require a complete multi-member signature. Local/online flags differ
/// between endpoints and must never participate in identity.
class ClusterIdentity {
  const ClusterIdentity(this.key, this.localNode, [this.members = const {}]);
  final Set<String> members;
  final String key;
  final String? localNode;

  static ClusterIdentity? parse(Object? data, String host) {
    if (data is! List) return null;
    final rows = data.whereType<Map>();
    final clusters = rows.where((r) => r['type'] == 'cluster');
    if (clusters.length != 1) return null;
    final cluster = clusters.single;
    final name = cluster['name'];
    if (name is! String || name.trim().isEmpty) return null;
    final members = rows.where((r) => r['type'] == 'node').toList();
    if (members.length < 2 ||
        (cluster['nodes'] != null &&
            cluster['nodes'].toString() != members.length.toString())) {
      return null;
    }
    final names = <String>{}, ips = <String>{}, ids = <int>{};
    final signature = <String>[], local = <String>[], matches = <String>[];
    for (final row in members) {
      final node = row['name'], ip = row['ip'];
      final id = int.tryParse(row['nodeid'].toString());
      if (node is! String ||
          node.isEmpty ||
          !names.add(node) ||
          ip is! String ||
          ip.isEmpty ||
          !ips.add(ip) ||
          id == null ||
          id <= 0 ||
          !ids.add(id)) {
        return null;
      }
      signature.add(jsonEncode([node, ip, id]));
      if (row['local'] == true || row['local'].toString() == '1') {
        local.add(node);
      }
      if (host == ip || host == node) matches.add(node);
    }
    return ClusterIdentity(
      jsonEncode([name, signature..sort()]),
      local.length == 1
          ? local.single
          : matches.length == 1
          ? matches.single
          : null,
      Set.unmodifiable(names),
    );
  }
}
