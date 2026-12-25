import '../view_models.dart';

enum NodePowerStage {
  preparing,
  stoppingGuests,
  sendingCommand,
  waitingOffline,
  waitingOnline,
  completed,
  failed,
  unconfirmed,
}

enum GuestShutdownStatus { waiting, shuttingDown, stopped, unknown, failed }

class NodePowerGuestViewModel {
  const NodePowerGuestViewModel({
    required this.id,
    required this.name,
    required this.guestId,
    required this.kind,
    required this.status,
    this.detail,
  });

  final String id;
  final String name;
  final String guestId;
  final ResourceKind kind;
  final GuestShutdownStatus status;
  final String? detail;

  NodePowerGuestViewModel copyWith({
    GuestShutdownStatus? status,
    String? detail,
  }) => NodePowerGuestViewModel(
    id: id,
    name: name,
    guestId: guestId,
    kind: kind,
    status: status ?? this.status,
    detail: detail ?? this.detail,
  );
}

class NodePowerTaskViewModel {
  const NodePowerTaskViewModel({
    required this.id,
    required this.nodeId,
    required this.connectionId,
    required this.connectionName,
    required this.nodeName,
    required this.action,
    required this.stage,
    required this.startedAt,
    required this.updatedAt,
    this.guests = const [],
    this.logs = const [],
    this.message,
    this.lastActiveStage,
  });

  final String id;
  final String nodeId;
  final String connectionId;
  final String connectionName;
  final String nodeName;
  final NodePowerAction action;
  final NodePowerStage stage;
  final DateTime startedAt;
  final DateTime updatedAt;
  final List<NodePowerGuestViewModel> guests;
  final List<String> logs;
  final String? message;
  final NodePowerStage? lastActiveStage;

  bool get isActive => switch (stage) {
    NodePowerStage.preparing ||
    NodePowerStage.stoppingGuests ||
    NodePowerStage.sendingCommand ||
    NodePowerStage.waitingOffline ||
    NodePowerStage.waitingOnline => true,
    _ => false,
  };

  bool get isComplete => stage == NodePowerStage.completed;
  int get stoppedGuestCount => guests
      .where((guest) => guest.status == GuestShutdownStatus.stopped)
      .length;

  NodePowerTaskViewModel copyWith({
    String? connectionName,
    NodePowerStage? stage,
    List<NodePowerGuestViewModel>? guests,
    List<String>? logs,
    String? message,
    DateTime? updatedAt,
  }) => NodePowerTaskViewModel(
    id: id,
    nodeId: nodeId,
    connectionId: connectionId,
    connectionName: connectionName ?? this.connectionName,
    nodeName: nodeName,
    action: action,
    stage: stage ?? this.stage,
    startedAt: startedAt,
    updatedAt: updatedAt ?? this.updatedAt,
    guests: guests ?? this.guests,
    logs: logs ?? this.logs,
    message: message ?? this.message,
    lastActiveStage: isActive ? this.stage : lastActiveStage,
  );
}
