import 'package:pve_manager/app/l10n.dart';
import 'preferences.dart';
import '../presentation/connections/appearance_card.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/platform/device_layout.dart';
import '../features/console/console.dart';
import '../presentation/nodes/node_power_task.dart';
import '../presentation/nodes/node_power_task_panel.dart';
import '../presentation/presentation.dart';
import '../presentation/widgets/workbench_controls.dart';
import 'app_controller.dart';
import 'app_info.dart';
import 'connection_editor_page.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>();

GoRouter createAppRouter() {
  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/',
    routes: <RouteBase>[
      GoRoute(path: '/', builder: (context, state) => const HomePage()),
      GoRoute(
        path: '/connection/new',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => ConnectionEditorPage(
          controller: ProviderScope.containerOf(
            context,
          ).read(appControllerProvider),
        ),
      ),
      GoRoute(
        path: '/connection/:id',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final controller = ProviderScope.containerOf(
            context,
          ).read(appControllerProvider);
          final profile = controller.profileById(state.pathParameters['id']!);
          if (profile == null) return const _MissingConnectionPage();
          return ConnectionEditorPage(controller: controller, profile: profile);
        },
      ),
      GoRoute(
        path: '/console',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final launch = state.extra;
          if (launch is! ConsoleLaunch) return const _MissingConsolePage();
          return ConsoleScreen(
            title: launch.title,
            origin: launch.origin,
            ticket: launch.ticket,
            consoleType: launch.consoleType,
            node: launch.node,
            vmid: launch.vmid,
            pinnedSha256: launch.pinnedSha256,
          );
        },
      ),
    ],
  );
}

class PveManagerApp extends StatefulWidget {
  const PveManagerApp({super.key});

  @override
  State<PveManagerApp> createState() => _PveManagerAppState();
}

class _PveManagerAppState extends State<PveManagerApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    preferences.addListener(update);
    WidgetsBinding.instance.addObserver(this);
  }

  void update() => setState(() {});
  @override
  void didChangePlatformBrightness() => update();
  late final GoRouter _router = createAppRouter();

  @override
  void dispose() {
    preferences.removeListener(update);
    WidgetsBinding.instance.removeObserver(this);
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    PveTheme.dark =
        preferences.mode == ThemeMode.dark ||
        preferences.mode == ThemeMode.system &&
            WidgetsBinding.instance.platformDispatcher.platformBrightness ==
                Brightness.dark;
    final icons = PveTheme.dark ? Brightness.light : Brightness.dark;
    return MaterialApp.router(
      title: AppInfo.name,
      debugShowCheckedModeBanner: false,
      routerConfig: _router,
      theme: PveTheme.light(),
      themeMode: preferences.mode,
      themeAnimationDuration: Duration.zero,
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle(
          statusBarColor: PveTheme.background,
          statusBarIconBrightness: icons,
          statusBarBrightness: PveTheme.dark
              ? Brightness.dark
              : Brightness.light,
          systemNavigationBarColor: PveTheme.background,
          systemNavigationBarIconBrightness: icons,
        ),
        child: DeviceLayoutScope(child: child!),
      ),
      locale: preferences.english
          ? const Locale('en')
          : const Locale('zh', 'CN'),
      supportedLocales: const <Locale>[Locale('zh', 'CN'), Locale('en')],
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
    );
  }
}

class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage>
    with WidgetsBindingObserver {
  int _shownNotice = -1;
  bool _openedInitialConnectionForm = false;
  String? _shownNodePowerTaskId;
  bool _nodePowerSheetOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(appControllerProvider).setForeground(true);
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      ref.read(appControllerProvider).setForeground(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = ref.watch(appControllerProvider);
    _scheduleNotice(controller);
    Localizations.localeOf(context);
    Theme.of(context);
    _scheduleFirstConnection(controller);
    _scheduleNodePowerTask(controller);

    final hasSelectedDetail = switch (controller.section) {
      AppSection.resources => controller.selectedResource != null,
      AppSection.nodes => controller.selectedNode != null,
      AppSection.connections => false,
    };
    final hasCompactDetail =
        hasSelectedDetail && !AdaptiveMasterDetail.isDualPane(context);
    return PopScope(
      canPop: !hasCompactDetail,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop || !hasCompactDetail) return;
        if (controller.section == AppSection.resources) {
          controller.selectResource(null);
        } else {
          controller.selectNode(null);
        }
      },
      child: AppShell(
        showAppBar: !hasCompactDetail,
        onJobs: () => showRecent(context, controller),
        selectedSection: controller.section,
        onSectionSelected: controller.setSection,
        title: AppInfo.name,
        versionLabel: 'v${AppInfo.version}',
        actions: <Widget>[
          if (controller.isRefreshing)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 10),
              child: Center(
                child: SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else if (controller.section != AppSection.connections)
            SquareAction(
              '刷新',
              Icons.refresh_rounded,
              controller.profiles.isEmpty ? null : controller.refreshAll,
              tablet: DeviceLayout.isTabletOf(context),
            ),
        ],
        body: Column(
          children: [
            Expanded(
              child: switch (controller.section) {
                AppSection.resources => _ResourcesPage(controller: controller),
                AppSection.nodes => _NodesPage(controller: controller),
                AppSection.connections => _ConnectionsPage(
                  controller: controller,
                ),
              },
            ),
            if (controller.nodePowerTasks.isNotEmpty) ...[
              const Divider(height: 1),
              NodePowerTaskBar(
                tasks: controller.nodePowerTasks,
                onOpen: (id) => _openNodePowerTask(controller, id),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _scheduleNodePowerTask(AppController controller) {
    final taskId = controller.latestNodePowerTaskId;
    if (taskId == null ||
        taskId == _shownNodePowerTaskId ||
        _nodePowerSheetOpen) {
      return;
    }
    _shownNodePowerTaskId = taskId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _openNodePowerTask(controller, taskId, automatic: true);
    });
  }

  Future<void> _openNodePowerTask(
    AppController controller,
    String taskId, {
    bool automatic = false,
  }) async {
    final initialTask = controller.nodePowerTaskById(taskId);
    if (_nodePowerSheetOpen || initialTask == null) return;
    _nodePowerSheetOpen = true;
    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        constraints: const BoxConstraints(maxWidth: 720),
        builder: (sheetContext) => SizedBox(
          height: MediaQuery.sizeOf(sheetContext).height * .88,
          child: _LiveNodePowerTaskSheet(
            controller: controller,
            initialTask: initialTask,
            autoCollapseWhenCompleted:
                automatic &&
                initialTask.isActive &&
                initialTask.action == NodePowerAction.shutdown,
          ),
        ),
      );
    } finally {
      _nodePowerSheetOpen = false;
      if (mounted) setState(() {});
    }
  }

  void _scheduleNotice(AppController controller) {
    if (controller.notice == null || controller.noticeSerial == _shownNotice) {
      return;
    }
    _shownNotice = controller.noticeSerial;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || controller.notice == null) return;
      final colors = Theme.of(context).colorScheme;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(tr(controller.notice!)),
            backgroundColor: controller.noticeIsError
                ? colors.error
                : colors.inverseSurface,
          ),
        );
    });
  }

  void _scheduleFirstConnection(AppController controller) {
    if (_openedInitialConnectionForm ||
        controller.isInitializing ||
        controller.profiles.isNotEmpty) {
      return;
    }
    _openedInitialConnectionForm = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.push('/connection/new');
    });
  }
}

class _LiveNodePowerTaskSheet extends StatefulWidget {
  const _LiveNodePowerTaskSheet({
    required this.controller,
    required this.initialTask,
    required this.autoCollapseWhenCompleted,
  });

  final AppController controller;
  final NodePowerTaskViewModel initialTask;
  final bool autoCollapseWhenCompleted;

  @override
  State<_LiveNodePowerTaskSheet> createState() =>
      _LiveNodePowerTaskSheetState();
}

class _LiveNodePowerTaskSheetState extends State<_LiveNodePowerTaskSheet> {
  NodePowerTaskViewModel? _task;
  Timer? _completionTimer;

  @override
  void initState() {
    super.initState();
    _task = widget.initialTask;
    widget.controller.addListener(_onTaskChanged);
    _onTaskChanged();
  }

  void _onTaskChanged() {
    final previous = _task;
    _task = widget.controller.nodePowerTaskById(widget.initialTask.id);
    if (widget.autoCollapseWhenCompleted &&
        previous?.isActive == true &&
        _task?.action == NodePowerAction.shutdown &&
        _task?.isComplete == true) {
      _completionTimer ??= Timer(const Duration(seconds: 1), () {
        if (!mounted) return;
        final current = widget.controller.nodePowerTaskById(
          widget.initialTask.id,
        );
        // This sheet owns the timer. Never pop a newer sheet or another route
        // that was opened during the brief completion feedback.
        if (current?.action == NodePowerAction.shutdown &&
            current?.isComplete == true &&
            ModalRoute.of(context)?.isCurrent == true) {
          Navigator.of(context).pop();
        }
      });
    } else if (_task?.isComplete != true) {
      _completionTimer?.cancel();
      _completionTimer = null;
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _completionTimer?.cancel();
    widget.controller.removeListener(_onTaskChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final task = _task;
    return task == null
        ? Center(child: Text(tr('此任务已移除。')))
        : NodePowerTaskPanel(
            task: task,
            onCollapse: () => Navigator.pop(context),
          );
  }
}

class _ResourcesPage extends StatelessWidget {
  const _ResourcesPage({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final resources = controller.resourceViewModels;
    final hosts = controller.physicalHosts;
    final route = controller.routeFor(controller.resourceFilter.connectionId);
    final selected = controller.selectedResource;
    if (AdaptiveMasterDetail.isDualPane(context) && resources.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted &&
            controller.section == AppSection.resources &&
            AdaptiveMasterDetail.isDualPane(context)) {
          controller.selectFirstVisible();
        }
      });
    }
    return AdaptiveMasterDetail(
      masterFraction: .33,
      showDetailOnCompact: selected != null,
      master: ResourceListPane(
        lastUpdatedAt: controller.lastUpdatedAtFor(route),
        connectionOnline: controller.connectionIsOnline(route),
        onReconnectConnection: (id) =>
            controller.reconnectConnection(controller.routeFor(id)!),
        resources: resources,
        connections: [
          for (final h in hosts)
            ConnectionOptionViewModel(
              id: h.id,
              name: h.alias,
              status: h.status,
            ),
        ],
        hosts: hosts,
        physical: true,
        filter: controller.resourceFilter,
        onFilterChanged: controller.setResourceFilter,
        onResourceSelected: controller.selectResource,
        selectedResourceId: controller.selectedResourceId,
        state: controller.resourcesPaneState,
        partialErrors: controller.partialErrors
            .where(
              (e) =>
                  controller.resourceFilter.connectionId == null ||
                  e.connectionId == route,
            )
            .toList(),
        onStateAction: () => _openConnections(context, controller),
        onRetryPartialErrors: controller.refreshAll,
        onRefresh: controller.refreshAll,
      ),
      detail: ResourceDetailPane(
        controller: controller,
        resource: selected,
        onBack: AdaptiveMasterDetail.isDualPane(context)
            ? null
            : () => controller.selectResource(null),
        onStart: (item) =>
            controller.runResourceAction(item, ResourcePowerAction.start),
        onShutdown: (item) =>
            controller.runResourceAction(item, ResourcePowerAction.shutdown),
        onReboot: (item) =>
            controller.runResourceAction(item, ResourcePowerAction.reboot),
        onOpenConsole: (item) async {
          final launch = await controller.consoleLaunchFor(item);
          if (launch != null && context.mounted) {
            await context.push('/console', extra: launch);
          }
        },
      ),
    );
  }
}

class _NodesPage extends StatelessWidget {
  const _NodesPage({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final selected = controller.selectedNode;
    if (selected == null &&
        AdaptiveMasterDetail.isDualPane(context) &&
        controller.nodeViewModels.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted &&
            controller.selectedNode == null &&
            controller.section == AppSection.nodes) {
          final node = controller.nodeViewModels
              .where(
                (n) =>
                    controller.nodeFilter.connectionId == null ||
                    controller.nodeFilter.connectionId == n.connectionId,
              )
              .firstOrNull;
          if (node != null) controller.selectNode(node);
        }
      });
    }
    return AdaptiveMasterDetail(
      showDetailOnCompact: selected != null,
      master: NodeListPane(
        lastUpdatedAt: controller.lastUpdatedAtFor(
          controller.nodeFilter.connectionId,
        ),
        connectionOnline: controller.connectionIsOnline(
          controller.nodeFilter.connectionId,
        ),
        onReconnectConnection: controller.reconnectConnection,
        nodes: controller.nodeViewModels,
        connections: controller.connectionOptions,
        hosts: controller.hostViewModels,
        filter: controller.nodeFilter,
        onFilterChanged: controller.setNodeFilter,
        onNodeSelected: controller.selectNode,
        selectedNodeId: controller.selectedNodeId,
        state: controller.nodesPaneState,
        partialErrors: controller.partialErrors
            .where(
              (e) =>
                  controller.nodeFilter.connectionId == null ||
                  e.connectionId == controller.nodeFilter.connectionId,
            )
            .toList(),
        onStateAction: () => _openConnections(context, controller),
        onRetryPartialErrors: controller.refreshAll,
        onRefresh: controller.refreshAll,
      ),
      detail: NodeDetailPane(
        wakeId: selected == null ? null : controller.wakeKey(selected),
        node: selected,
        guests: controller.resourceViewModels
            .where(
              (r) =>
                  r.connectionId == selected?.connectionId &&
                  r.nodeName == selected?.name,
            )
            .toList(),
        onGuestSelected: (r) {
          controller.setResourceFilter(const ResourceFilterViewModel());
          controller.selectResource(r);
          controller.setSection(AppSection.resources);
        },
        monitoring: controller.selectedNodeMonitoring,
        onMonitoringTimeframeChanged: controller.setNodeMonitoringTimeframe,
        onRefreshMonitoring: () =>
            controller.refreshNodeMonitoring(forceHistory: true),
        onBack: AdaptiveMasterDetail.isDualPane(context)
            ? null
            : () => controller.selectNode(null),
        onShutdown: (item) =>
            controller.runNodeAction(item, NodePowerAction.shutdown),
        onReboot: (item) =>
            controller.runNodeAction(item, NodePowerAction.reboot),
      ),
    );
  }
}

class _ConnectionsPage extends StatelessWidget {
  const _ConnectionsPage({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final wide = AdaptiveMasterDetail.isDualPane(context);
    final pane = ConnectionsPane(
      preferences: wide ? null : const AppearanceCard(),
      connections: controller.connectionViewModels,
      state: controller.connectionsPaneState,
      partialErrors: controller.partialErrors,
      versionText: '${AppInfo.name} v${AppInfo.version}',
      onAdd: () => context.push('/connection/new'),
      onStateAction: () => context.push('/connection/new'),
      onRetryPartialErrors: controller.refreshAll,
      onEdit: (connection) => context.push('/connection/${connection.id}'),
      onRelogin: (connection) => controller.reconnectConnection(connection.id),
      onRename: (connection) async {
        final nameController = TextEditingController(text: connection.name);
        final name = await showDialog<String>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(tr('重命名主机')),
            content: TextField(
              controller: nameController,
              autofocus: true,
              maxLength: 32,
              decoration: InputDecoration(labelText: tr('主机名称（别名）')),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(tr('取消')),
              ),
              FilledButton(
                onPressed: () =>
                    Navigator.pop(dialogContext, nameController.text),
                child: Text(tr('保存')),
              ),
            ],
          ),
        );
        nameController.dispose();
        if (name != null) {
          final error = await controller.renameConnection(connection.id, name);
          if (error != null && context.mounted) {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(tr(error))));
          }
        }
      },
      onTest: (connection) async {
        final profile = controller.profileById(connection.id);
        if (profile != null) {
          await context.push('/connection/${profile.id}');
        }
      },
      onDelete: (connection) async {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(tr('删除 ${connection.name}？')),
            content: Text(tr('保存的密码和证书指纹也会从此设备删除。')),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(tr('取消')),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.error,
                ),
                onPressed: () => Navigator.pop(context, true),
                child: Text(tr('删除')),
              ),
            ],
          ),
        );
        if (confirmed == true) {
          await controller.deleteConnection(connection.id);
        }
      },
    );
    if (!wide) return pane;
    return AdaptiveMasterDetail(
      master: pane,
      detail: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const AppearanceCard(),
            const SizedBox(height: 14),
            Text(
              tr('全局最近任务'),
              style: PveTheme.text(16, 24, weight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Expanded(child: embeddedJobs(controller)),
          ],
        ),
      ),
    );
  }
}

void _openConnections(BuildContext context, AppController controller) {
  controller.setSection(AppSection.connections);
}

class _MissingConnectionPage extends StatelessWidget {
  const _MissingConnectionPage();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('连接不存在'))),
      body: Center(child: Text(tr('该 PVE 连接已被删除。'))),
    );
  }
}

class _MissingConsolePage extends StatelessWidget {
  const _MissingConsolePage();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('无法打开控制台'))),
      body: Center(child: Text(tr('控制台参数已失效，请返回资源页重试。'))),
    );
  }
}
