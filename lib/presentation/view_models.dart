import 'dart:async';

enum AppSection { resources, nodes, connections }

enum PaneStatus {
  ready,
  loading,
  empty,
  authenticationRequired,
  certificateRequired,
  error,
}

enum ResourceKind { qemu, lxc }

enum ResourceStatus { running, stopped, paused, unknown }

enum NodeStatus { online, offline, unknown }

enum ResourcePowerAction { start, shutdown, reboot }

enum NodePowerAction { shutdown, reboot }

enum ConnectionStatus {
  connected,
  checking,
  reconnecting,
  authenticationRequired,
  networkUnavailable,
  certificateRequired,
  error,
  unknown,
}

enum CertificateStatus { systemTrusted, pinned, untrusted, changed, unknown }

typedef UiAction = FutureOr<void> Function();
typedef ResourceAction = FutureOr<void> Function(ResourceViewModel resource);
typedef NodeAction = FutureOr<void> Function(NodeViewModel node);
typedef ConnectionAction =
    FutureOr<void> Function(ConnectionViewModel connection);
typedef ConnectionFormAction =
    FutureOr<void> Function(ConnectionFormValue value);
typedef TotpAction = FutureOr<void> Function(String code);

class PaneStateViewModel {
  const PaneStateViewModel({
    this.status = PaneStatus.ready,
    this.title,
    this.message,
    this.actionLabel,
  });

  const PaneStateViewModel.loading({String? message})
    : this(status: PaneStatus.loading, message: message);

  const PaneStateViewModel.empty({
    String? title,
    String? message,
    String? actionLabel,
  }) : this(
         status: PaneStatus.empty,
         title: title,
         message: message,
         actionLabel: actionLabel,
       );

  const PaneStateViewModel.authenticationRequired({String? message})
    : this(
        status: PaneStatus.authenticationRequired,
        title: '需要重新登录',
        message: message,
        actionLabel: '重新登录',
      );

  const PaneStateViewModel.certificateRequired({String? message})
    : this(
        status: PaneStatus.certificateRequired,
        title: '证书需要确认',
        message: message,
        actionLabel: '查看证书',
      );

  const PaneStateViewModel.error({String? title, String? message})
    : this(
        status: PaneStatus.error,
        title: title ?? '加载失败',
        message: message,
        actionLabel: '重试',
      );

  final PaneStatus status;
  final String? title;
  final String? message;
  final String? actionLabel;

  bool get showsContent => status == PaneStatus.ready;
}

class ScopedErrorViewModel {
  const ScopedErrorViewModel({
    required this.id,
    required this.title,
    required this.message,
    this.connectionId,
  });

  final String id;
  final String title;
  final String message;
  final String? connectionId;
}

class ResourceCapabilitiesViewModel {
  const ResourceCapabilitiesViewModel({
    this.canAudit = true,
    this.canPower = false,
    this.canConsole = false,
  });

  final bool canAudit;
  final bool canPower;
  final bool canConsole;
}

class ResourceViewModel {
  String get hostLabel => connectionName.isEmpty || connectionName == nodeName
      ? nodeName
      : '$connectionName · $nodeName';
  final String? physicalId;
  final int? cores, diskBytes;
  String get groupId => physicalId ?? connectionId;
  const ResourceViewModel({
    this.physicalId,
    this.cores,
    this.diskBytes,
    required this.id,
    required this.connectionId,
    required this.connectionName,
    required this.nodeName,
    required this.guestId,
    required this.name,
    required this.kind,
    required this.status,
    this.cpuUsage,
    this.memoryUsedBytes,
    this.memoryTotalBytes,
    this.capabilities = const ResourceCapabilitiesViewModel(),
    this.activeAction,
    this.operationMessage,
  });

  final String id;
  final String connectionId;
  final String connectionName;
  final String nodeName;
  final String guestId;
  final String name;
  final ResourceKind kind;
  final ResourceStatus status;
  final double? cpuUsage;
  final int? memoryUsedBytes;
  final int? memoryTotalBytes;
  final ResourceCapabilitiesViewModel capabilities;
  final ResourcePowerAction? activeAction;
  final String? operationMessage;

  bool get isRunning => status == ResourceStatus.running;
  bool get isBusy => activeAction != null;
}

class ConnectionOptionViewModel {
  const ConnectionOptionViewModel({
    required this.id,
    required this.name,
    this.status = ConnectionStatus.unknown,
  });

  final String id;
  final String name;
  final ConnectionStatus status;
}

class ResourceFilterViewModel {
  const ResourceFilterViewModel({
    this.query = '',
    this.kind,
    this.status,
    this.connectionId,
  });

  final String query;
  final ResourceKind? kind;
  final ResourceStatus? status;
  final String? connectionId;

  bool matches(ResourceViewModel resource) {
    if (kind != null && resource.kind != kind ||
        status != null && resource.status != status ||
        connectionId != null && resource.groupId != connectionId) {
      return false;
    }
    final search = query.trim().toLowerCase();
    return search.isEmpty ||
        [
          resource.name,
          resource.guestId,
          resource.nodeName,
          resource.connectionName,
        ].any((s) => s.toLowerCase().contains(search));
  }

  ResourceFilterViewModel copyWith({
    String? query,
    ResourceKind? kind,
    bool clearKind = false,
    ResourceStatus? status,
    bool clearStatus = false,
    String? connectionId,
    bool clearConnection = false,
  }) {
    return ResourceFilterViewModel(
      query: query ?? this.query,
      kind: clearKind ? null : kind ?? this.kind,
      status: clearStatus ? null : status ?? this.status,
      connectionId: clearConnection ? null : connectionId ?? this.connectionId,
    );
  }
}

class NodeCapabilitiesViewModel {
  const NodeCapabilitiesViewModel({
    this.canAudit = true,
    this.canPower = false,
  });

  final bool canAudit;
  final bool canPower;
}

class NodeViewModel {
  bool get hasAlias => connectionName.isNotEmpty && connectionName != name;
  String get title => hasAlias ? connectionName : name;
  final int? guestCount;
  final bool hasContainers;
  const NodeViewModel({
    this.guestCount,
    this.hasContainers = false,
    required this.id,
    required this.connectionId,
    required this.connectionName,
    required this.name,
    required this.status,
    this.cpuUsage,
    this.rootBytes,
    this.rootCapacity,
    this.memoryUsedBytes,
    this.memoryTotalBytes,
    this.uptime,
    this.capabilities = const NodeCapabilitiesViewModel(),
    this.activeAction,
    this.operationMessage,
  });

  final String id;
  final String connectionId;
  final String connectionName;
  final String name;
  final NodeStatus status;
  final double? cpuUsage;
  final int? rootBytes, rootCapacity;
  final int? memoryUsedBytes;
  final int? memoryTotalBytes;
  final Duration? uptime;
  final NodeCapabilitiesViewModel capabilities;
  final NodePowerAction? activeAction;
  final String? operationMessage;

  bool get isOnline => status == NodeStatus.online;
  bool get isBusy => activeAction != null;
}

class NodeFilterViewModel {
  const NodeFilterViewModel({this.query = '', this.connectionId});

  final String query;
  final String? connectionId;

  NodeFilterViewModel copyWith({
    String? query,
    String? connectionId,
    bool clearConnection = false,
  }) {
    return NodeFilterViewModel(
      query: query ?? this.query,
      connectionId: clearConnection ? null : connectionId ?? this.connectionId,
    );
  }
}

enum HostErrorKind { authentication, certificate, network, other }

class HostViewModel {
  const HostViewModel({
    required this.id,
    required this.alias,
    required this.endpoint,
    required this.status,
    required this.lastSuccess,
    required this.isStale,
  });
  final String id;
  final String alias;
  final String endpoint;
  final ConnectionStatus status;
  final HostSnapshot? lastSuccess;
  final bool isStale;
  DateTime? get lastUpdatedAt => lastSuccess?.updatedAt;
  HostSnapshot? get live => isStale ? null : lastSuccess;
  HostErrorKind? get errorKind => switch (status) {
    ConnectionStatus.authenticationRequired => HostErrorKind.authentication,
    ConnectionStatus.certificateRequired => HostErrorKind.certificate,
    ConnectionStatus.networkUnavailable => HostErrorKind.network,
    ConnectionStatus.error => HostErrorKind.other,
    _ => null,
  };
}

/// One successful refresh of nodes, guests and permissions. Counts include
/// offline nodes and all returned QEMU/LXC entries (including templates).
/// CPU is core-weighted over online nodes. Memory is summed over those same
/// nodes. A missing sample invalidates only its metric, never implies zero.
class HostSnapshot {
  const HostSnapshot({
    required this.updatedAt,
    required this.nodeCount,
    required this.onlineNodeCount,
    required this.resourceCount,
    required this.cpuUsage,
    required this.memoryBytes,
    required this.maxMemoryBytes,
  });
  final DateTime updatedAt;
  final int nodeCount;
  final int onlineNodeCount;
  final int resourceCount;
  final double? cpuUsage;
  final int? memoryBytes;
  final int? maxMemoryBytes;
  double? get memoryUsage =>
      memoryBytes == null || maxMemoryBytes == null || maxMemoryBytes! <= 0
      ? null
      : memoryBytes! / maxMemoryBytes!;
}

class ConnectionViewModel {
  final String? entryRole, localNode, groupKey;
  const ConnectionViewModel({
    this.entryRole,
    this.localNode,
    this.groupKey,
    required this.id,
    required this.name,
    required this.host,
    required this.port,
    required this.username,
    required this.realm,
    required this.status,
    required this.certificateStatus,
    this.rememberPassword = false,
    this.detail,
  });

  final String id;
  final String name;
  final String host;
  final int port;
  final String username;
  final String realm;
  final ConnectionStatus status;
  final CertificateStatus certificateStatus;
  final bool rememberPassword;
  final String? detail;

  String get endpoint =>
      Uri(scheme: 'https', host: host, port: port).toString();
  String get account => username.contains('@') ? username : '$username@$realm';
}

class ConnectionFormValue {
  const ConnectionFormValue({
    required this.name,
    required this.host,
    required this.port,
    required this.username,
    required this.realm,
    required this.password,
    required this.rememberPassword,
  });

  final String name;
  final String host;
  final int port;
  final String username;
  final String realm;
  final String password;
  final bool rememberPassword;

  factory ConnectionFormValue.defaults() {
    return const ConnectionFormValue(
      name: '',
      host: '',
      port: 8006,
      username: '',
      realm: 'pam',
      password: '',
      rememberPassword: false,
    );
  }
}

class CertificatePromptViewModel {
  const CertificatePromptViewModel({
    required this.endpoint,
    required this.sha256Fingerprint,
    this.previousFingerprint,
    this.isChanged = false,
  });

  final String endpoint;
  final String sha256Fingerprint;
  final String? previousFingerprint;
  final bool isChanged;
}
