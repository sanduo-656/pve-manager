part of 'resource_detail_pane.dart';

Future<void> showRecent(BuildContext context, AppController controller) =>
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => _Workbench(controller: controller, page: 3),
      ),
    );

Widget embeddedJobs(AppController controller) =>
    _Workbench(controller: controller, page: 3, embedded: true);

class _Workbench extends StatefulWidget {
  const _Workbench({
    super.key,
    this.controller,
    this.resource,
    this.pane,
    this.page = 0,
    this.embedded = false,
  });
  final AppController? controller;
  final ResourceViewModel? resource;
  final ResourceDetailPane? pane;
  final int page;
  final bool embedded;
  @override
  State<_Workbench> createState() => _WorkbenchState();
}

class _WorkbenchState extends State<_Workbench> {
  AppController get c => widget.controller!;
  ResourceViewModel get r => widget.resource!;
  bool get global => widget.resource == null;
  late int tab = widget.page;
  int filter = 0;
  List<String> ips = [], stores = [];
  List<PveRow> snaps = [], copies = [];
  String? snapError, backupError, jobError, storage;
  String mode = 'snapshot', compression = 'zstd';

  final name = TextEditingController(), description = TextEditingController();
  bool memory = false, busy = false, polling = false, active = false;
  Timer? timer;
  final _retries = <Timer>{};

  void _trackRetry(Timer retry) {
    if (!mounted) {
      retry.cancel();
      return;
    }
    _retries.removeWhere((t) => !t.isActive);
    _retries.add(retry);
  }

  List<RecentJob> get jobs => widget.controller?.jobs(widget.resource) ?? [];
  bool get wide => widget.page == 0 && AdaptiveMasterDetail.isDualPane(context);
  String get target =>
      '${r.hostLabel} / ${r.kind == ResourceKind.qemu ? 'VM' : 'CT'} ${r.guestId}';
  @override
  void initState() {
    super.initState();
    reload();
  }

  @override
  void didUpdateWidget(_Workbench old) {
    super.didUpdateWidget(old);
    schedule();
    if (old.resource?.status != widget.resource?.status) {
      memory = false;
      reload();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    active = TickerMode.valuesOf(context).enabled;
    schedule();
  }

  @override
  void dispose() {
    timer?.cancel();
    debounce?.cancel();
    for (final retry in _retries) {
      retry.cancel();
    }
    for (final p in periods) {
      p.dispose();
    }
    name.dispose();
    description.dispose();
    super.dispose();
  }

  void changed() {
    if (mounted) {
      setState(() {});
      schedule();
    }
  }

  void schedule() {
    if (!active || polling || !jobs.any((j) => j.running)) {
      timer?.cancel();
      return;
    }
    if (timer?.isActive != true) {
      timer = Timer(const Duration(seconds: 4), poll);
    }
  }

  Future<void> poll() async {
    polling = true;
    final pending = jobs.where((j) => j.running).toList();
    var failed = false;
    await Future.wait(
      pending.map((j) async {
        try {
          await c.pollJob(j, onRetry: _trackRetry);
        } on Object {
          failed = true;
        }
      }),
    );
    polling = false;
    if (!mounted) return;
    jobError = failed ? '暂时无法更新任务状态' : null;
    if (pending.any((j) => !c.jobs().any((e) => j.key == e.key && e.running)) &&
        !global) {
      loadSnapshots();
      loadBackups();
    }
    changed();
  }

  Future<void> reload() async {
    if (widget.controller == null) return;
    await Future.wait([
      if (!global && widget.page == 0)
        c.addresses(r).then((v) {
          ips = v;
          changed();
        }),
      if (!global && widget.page <= 1) loadSnapshots(),
      if (!global && (widget.page == 0 || widget.page == 2)) loadBackups(),
      loadJobs(),
    ]);
  }

  Future<void> loadJobs() async {
    try {
      await c.loadJobs(widget.resource, _trackRetry);
      jobsReady = true;
      jobError = null;
    } on Object {
      jobError = '部分节点任务不可用，请检查审计权限或连接';
    }
    changed();
  }

  Future<void> loadSnapshots() async {
    try {
      snaps = await c.snapshots(r);
      snapshotsReady = true;
      snapError = null;
    } on Object {
      snapError = '无法读取快照，请检查权限或连接';
    }
    changed();
  }

  Future<void> loadBackups() async {
    final id = ++loadRevision;
    try {
      final available = await c.backupStores(r);
      if (!mounted || id != loadRevision) return;
      var denied = false;
      final lists = await Future.wait(
        available.map((s) async {
          try {
            return await c.backups(r, s);
          } on Object {
            denied = true;
            return <PveRow>[];
          }
        }),
      );
      if (!mounted || id != loadRevision) return;
      stores = available;
      if (!stores.contains(storage)) storage = stores.firstOrNull;
      copies = lists.expand((v) => v).toList()
        ..sort((a, b) => epoch(b['ctime']).compareTo(epoch(a['ctime'])));
      backupError = denied
          ? '部分备份无法读取，请检查存储权限或连接'
          : stores.isEmpty
          ? '没有可用的备份存储，请检查存储内容和权限'
          : null;
    } on Object catch (e) {
      if (!mounted || id != loadRevision) return;
      stores = [];
      storage = null;
      copies = [];
      backupError = e is PvePermissionException
          ? '无权查看备份存储，请申请存储审计权限'
          : '无法读取备份存储，请检查连接';
    }
    backupsReady = true;
    refreshPreview();
    changed();
  }

  Future<void> open(int page) async {
    if (wide) {
      setState(() {
        tab = page;
        filter = 0;
      });
      return;
    }
    if (widget.controller == null) return;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => _Workbench(controller: c, resource: r, page: page),
      ),
    );
    if (mounted) reload();
  }

  void toast(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(tr(text))));
    }
  }

  Future<void> submit(
    Future<void> Function() run, {
    String? title,
    String? warning,
  }) async {
    if (busy) return;
    if (title != null) {
      final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          title: Text(tr(title)),
          content: Text('$target · ${r.name}\n${tr(warning ?? "")}'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr('取消')),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor:
                    warning!.contains('不可撤销') ||
                        warning.contains('丢失') ||
                        title.contains('删除')
                    ? Colors.red.shade800
                    : null,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(tr('确认执行')),
            ),
          ],
        ),
      );
      if (yes != true || !mounted || busy) return;
    }
    setState(() => busy = true);
    try {
      await run();
      if (!mounted) return;
      changed();
      if (tab == 2) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final form = backupAnchor.currentContext;
          if (form != null) Scrollable.ensureVisible(form);
        });
      }
      toast('请求已提交，请查看最近任务');
      await reload();
    } on FormatException catch (e) {
      toast(e.message);
    } on PvePermissionException {
      toast('当前账号没有执行该操作的权限');
    } on Object {
      toast('无法确认操作结果，请先核对最近任务，避免重复提交');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String time(Object? raw) {
    final seconds = epoch(raw);
    if (seconds <= 0 || seconds > 253402300799) return '时间未知';
    return DateTime.fromMillisecondsSinceEpoch(
      seconds * 1000,
    ).toString().substring(0, 16);
  }

  Widget heading(String t) =>
      Text(tr(t), style: inventoryText(15, weight: FontWeight.w700));
  Widget note(String t, {bool literal = false}) => Text(
    literal ? t : tr(t),
    style: inventoryText(12, color: PveTheme.secondaryText),
  );
  Widget stack(List<Widget> items, {double gap = 10}) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, item) in items.indexed) ...[
        if (i > 0) SizedBox(height: gap),
        item,
      ],
    ],
  );
  bool get large => MediaQuery.textScalerOf(context).scale(14) > 18;
  Widget card(List<Widget> items, {double gap = 10}) =>
      InventorySurface(child: stack(items, gap: gap));
  Widget scroll(Widget child) => SingleChildScrollView(
    physics: const AlwaysScrollableScrollPhysics(),
    padding: const EdgeInsets.only(bottom: 18),
    child: child,
  );
  Widget split(Widget left, Widget right) => LayoutBuilder(
    builder: (_, box) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: scroll(left)),
        const SizedBox(width: 16),
        SizedBox(
          width: box.maxWidth < 560
              ? box.maxWidth * .47
              : box.maxWidth < 710
              ? (box.maxWidth * .42).clamp(268, 288).toDouble()
              : (box.maxWidth * .4).clamp(300, 316).toDouble(),
          child: scroll(right),
        ),
      ],
    ),
  );
  Widget moreAction() => SquareAction(
    '更多',
    Icons.more_vert,
    busy || widget.controller == null ? null : showMore,
    tablet: wide,
  );
  Future<T?> panel<T>(Widget body) {
    final content = SingleChildScrollView(
      padding: const EdgeInsets.all(18),
      child: body,
    );
    return wide
        ? showDialog<T>(
            context: context,
            builder: (_) => Dialog(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: content,
              ),
            ),
          )
        : showModalBottomSheet<T>(
            context: context,
            isScrollControlled: true,
            useSafeArea: true,
            showDragHandle: true,
            builder: (_) => SafeArea(child: content),
          );
  }

  Future<void> showMore() async {
    if (busy) return;
    setState(() => busy = true);
    final current = await c.currentPowerState(r);
    if (!mounted) return;
    setState(() => busy = false);
    final nodes = current == r.status ? c.migrationNodes(r) : <NodeViewModel>[];
    final canMove = nodes.any((n) => c.canMoveTo(r, n));
    Widget item(
      String op,
      String title,
      IconData icon,
      bool enabled, {
      bool danger = false,
    }) => ListTile(
      contentPadding: EdgeInsets.zero,
      enabled: enabled,
      leading: Icon(
        icon,
        size: 19,
        color: danger && enabled ? PveTheme.offlineText : null,
      ),
      title: Text(
        tr(title),
        style: inventoryText(
          14,
          color: !enabled
              ? PveTheme.hintText
              : danger
              ? PveTheme.offlineText
              : PveTheme.bodyText,
        ),
      ),
      onTap: enabled ? () => Navigator.pop(context, op) : null,
    );
    final choice = await panel<String>(
      stack([
        if (canMove) item('migrate', '迁移到其他物理机…', Icons.east, true),
        if (r.kind == ResourceKind.qemu) ...[
          item(
            'suspend',
            current == ResourceStatus.paused ? '暂停虚拟机（当前已暂停）' : '暂停虚拟机',
            Icons.pause,
            c.allowsExtra(r, 'suspend', state: current),
          ),
          item(
            'resume',
            current == ResourceStatus.paused ? '恢复运行' : '恢复运行（当前未暂停）',
            Icons.play_arrow_outlined,
            c.allowsExtra(r, 'resume', state: current),
          ),
        ],
        const Divider(height: 1),
        item(
          'stop',
          '强制停止（硬断电）',
          Icons.power_settings_new,
          c.allowsExtra(r, 'stop', state: current),
          danger: true,
        ),
      ], gap: 1),
    );
    if (!mounted || choice == null) return;
    if (choice == 'migrate') {
      await movePanel(nodes);
      return;
    }
    await submit(
      () => c.extraPower(r, choice),
      title: switch (choice) {
        'suspend' => '确认暂停虚拟机？',
        'resume' => '确认恢复运行？',
        _ => '确认强制停止（硬断电）？',
      },
      warning: switch (choice) {
        'suspend' => '虚拟机将暂停运行，服务将中断。',
        'resume' => '虚拟机将继续运行。',
        _ => '硬断电可能导致文件系统损坏或数据丢失，此操作不可撤销！',
      },
    );
  }

  Future<void> movePanel(List<NodeViewModel> nodes) async {
    final ordered = [
      ...nodes.where((n) => c.canMoveTo(r, n)),
      ...nodes.where((n) => !c.canMoveTo(r, n)),
    ];
    var selected = ordered.first.name;
    final destination = await panel<String>(
      StatefulBuilder(
        builder: (ctx, update) => stack([
          heading(r.kind == ResourceKind.qemu ? '迁移虚拟机' : '迁移容器'),
          InventorySurface(
            child: stack([
              Text(
                '${r.name} · ${r.guestId}',
                style: inventoryText(15, weight: FontWeight.w700),
              ),
              note('${tr('当前位于')} $target', literal: true),
            ]),
          ),
          note('选择目标物理机'),
          for (final n in ordered)
            Builder(
              builder: (_) {
                final enabled = c.canMoveTo(r, n), chosen = n.name == selected;
                final detail = n.name == r.nodeName
                    ? '当前所在节点'
                    : n.isOnline
                    ? '在线 · 内存 ${formatPercent(memoryFraction(n.memoryUsedBytes, n.memoryTotalBytes))}'
                    : '离线';
                return Material(
                  color: chosen ? PveTheme.primarySoft : PveTheme.fieldFill,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: chosen
                          ? PveTheme.primaryBlue
                          : PveTheme.cardBorder,
                    ),
                  ),
                  child: ListTile(
                    enabled: enabled,
                    leading: large
                        ? null
                        : Icon(
                            Icons.circle,
                            size: 8,
                            color: enabled
                                ? PveTheme.onlineDot
                                : PveTheme.hintText,
                          ),
                    minLeadingWidth: 8,
                    onTap: enabled
                        ? () => update(() => selected = n.name)
                        : null,
                    title: Text(
                      n.title,
                      style: inventoryText(
                        14,
                        weight: FontWeight.w700,
                        color: chosen
                            ? PveTheme.primaryBlue
                            : enabled
                            ? PveTheme.textColor
                            : PveTheme.hintText,
                      ),
                    ),
                    subtitle: note('${n.name} · $detail'),
                    trailing: chosen
                        ? Icon(Icons.check, color: PveTheme.primaryBlue)
                        : null,
                  ),
                );
              },
            ),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: PveTheme.primarySoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              tr(
                !r.isRunning
                    ? '将离线迁移已关机资源。'
                    : r.kind == ResourceKind.qemu
                    ? '将尝试在线迁移，网络可能短暂中断。'
                    : '容器将重启迁移，服务会短暂中断。',
              ),
              style: inventoryText(12, color: PveTheme.infoText),
            ),
          ),
          Builder(
            builder: (_) {
              final go = DeskButton.submit(
                '确认迁移到 $selected',
                Icons.east,
                () => Navigator.pop(ctx, selected),
              );
              final cancel = DeskButton(
                '取消',
                () => Navigator.pop(ctx),
                height: 42,
              );
              return large
                  ? stack([go, cancel])
                  : Row(
                      children: [
                        SizedBox(width: 86, child: cancel),
                        const SizedBox(width: 10),
                        Expanded(child: go),
                      ],
                    );
            },
          ),
        ]),
      ),
    );
    if (mounted && destination != null) {
      await submit(() => c.migrateGuest(r, destination));
    }
  }

  Widget titleBar() {
    final pane = widget.pane!;
    final can = r.capabilities.canPower && !r.isBusy;
    final title = Row(
      children: [
        InventoryIcon(
          icon: r.kind == ResourceKind.qemu
              ? PveIconName.monitor
              : PveIconName.box,
          secondary: r.kind == ResourceKind.lxc,
          size: 48,
          detail: true,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: stack([
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  r.name,
                  key: const ValueKey('guest-title'),
                  maxLines: wide ? 1 : null,
                  overflow: wide ? TextOverflow.ellipsis : null,
                  style: inventoryText(20, weight: FontWeight.w700),
                ),
                ResourceStatusBadge(r.status),
              ],
            ),
            note(target, literal: true),
          ], gap: 3),
        ),
      ],
    );
    if (!wide) {
      return stack([
        PageHeading(
          '资源详情',
          moreAction(),
          back: pane.onBack,
          backLabel: '返回资源列表',
        ),
        title,
      ]);
    }
    Widget power(bool shutdown) {
      final action = shutdown ? pane.onShutdown : pane.onReboot;
      final label = shutdown ? '关机' : '重启';
      return DeskButton(
        label,
        can && r.isRunning && action != null
            ? () => _confirmPowerAction(
                context,
                title: '$label ${r.name}？',
                message: '$target\n将向客户机发送正常$label请求。',
                confirmLabel: label,
                icon: shutdown ? PveIconName.power : PveIconName.rotateCw,
                action: () => action(r),
              )
            : null,
        icon: shutdown
            ? Icons.power_settings_new_rounded
            : Icons.refresh_rounded,
      );
    }

    final start = r.status == ResourceStatus.stopped;
    final action = start ? pane.onStart : pane.onOpenConsole;
    final actions = Wrap(
      spacing: 6,
      children: [
        DeskButton(
          start ? '开机' : '控制台',
          action != null &&
                  (start
                      ? can
                      : r.isRunning && !r.isBusy && r.capabilities.canConsole)
              ? () => action(r)
              : null,
          tone: ActionTone.dark,
          icon: start ? Icons.play_arrow_outlined : Icons.terminal_rounded,
        ),
        power(true),
        power(false),
        moreAction(),
      ],
    );
    return LayoutBuilder(
      builder: (_, box) =>
          box.maxWidth >= 560 &&
              MediaQuery.textScalerOf(context).scale(14) <= 17
          ? Row(
              children: [
                Expanded(child: title),
                actions,
              ],
            )
          : stack([title, actions]),
    );
  }

  Widget tabs() {
    final labels = [
      '概览',
      '快照 · ${snapError == null ? snaps.length : '—'}',
      count == '查看' ? '备份' : '备份 · ${copies.length}',
      '任务 · ${jobs.length}',
    ];
    if (!wide) {
      final subtitles = [
        '',
        snapshotsReady && snapError == null ? '${snaps.length} 个' : '查看',
        count,
        jobsReady && jobError == null ? '${jobs.length} 条' : '查看',
      ];
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 1; i < 4; i++) ...[
              if (i > 1) const SizedBox(width: 9),
              Expanded(
                child: Material(
                  key: ValueKey('protection-$i'),
                  color: PveTheme.card,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(
                      color: i == 2 ? PveTheme.formBorder : PveTheme.cardBorder,
                      width: i == 2 ? 1.4 : 1,
                    ),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => open(i),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 9,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            [
                              Icons.home,
                              Icons.photo_camera_outlined,
                              Icons.inventory_2_outlined,
                              Icons.format_list_bulleted_rounded,
                            ][i],
                            size: 18,
                            color: [
                              PveTheme.bodyText,
                              PveTheme.primaryBlue,
                              PveTheme.tealAccent,
                              PveTheme.bodyText,
                            ][i],
                          ),
                          const SizedBox(height: 4),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              tr(['', '快照', '备份', '任务'][i]),
                              style: inventoryText(13, weight: FontWeight.w600),
                            ),
                          ),
                          const SizedBox(height: 2),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              tr(subtitles[i]),
                              textAlign: TextAlign.center,
                              style: inventoryText(
                                11,
                                color: i == 2
                                    ? PveTheme.tealAccent
                                    : PveTheme.secondaryText,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    }
    return LayoutBuilder(
      builder: (_, box) => Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Container(
                key: const ValueKey('segment-track'),
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: PveTheme.subtleSurface,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < 4; i++) ...[
                      if (i > 0) const SizedBox(width: 3),
                      Semantics(
                        selected: i == tab,
                        button: true,
                        child: Material(
                          key: ValueKey('protection-$i'),
                          color: i == tab ? PveTheme.card : Colors.transparent,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(9),
                            side: i == tab
                                ? BorderSide(color: PveTheme.cardBorder)
                                : BorderSide.none,
                          ),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(9),
                            onTap: () => open(i),
                            child: Container(
                              constraints: const BoxConstraints(minHeight: 34),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                tr(labels[i]),
                                style: inventoryText(
                                  12.5,
                                  weight: i == tab
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                  color: i == tab
                                      ? PveTheme.textColor
                                      : PveTheme.secondaryText,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          if (box.maxWidth >= 680 && !large)
            Text(
              tr('右栏页内切换，不跳离当前双栏'),
              style: inventoryText(11, color: PveTheme.secondaryText),
            ),
        ],
      ),
    );
  }

  String shortTime(Object? raw) {
    final stamp = time(raw);
    if (stamp.length < 16) return stamp;
    final date = DateTime.parse(stamp);
    final now = DateTime.now();
    final days = DateUtils.dateOnly(
      now,
    ).difference(DateUtils.dateOnly(date)).inDays;
    return '${days == 0
        ? '今天'
        : days == 1
        ? '昨天'
        : '${date.month}月${date.day}日'} ${stamp.substring(11)}';
  }

  Widget address(String ip, {bool label = false}) => Row(
    children: [
      if (label) note('IP 地址'),
      Expanded(
        child: Text(
          tr(ip),
          textAlign: TextAlign.right,
          style: inventoryText(12.5, weight: FontWeight.w500),
        ),
      ),
      const SizedBox(width: 6),
      Tooltip(
        message: '复制 IP',
        child: DeskButton(
          '复制',
          () async {
            await Clipboard.setData(ClipboardData(text: ip));
            toast('已复制');
          },
          icon: Icons.copy_rounded,
          iconSize: 11,
          tone: ActionTone.soft,
          height: 24,
          radius: 7,
          px: 7,
          size: 10.5,
        ),
      ),
    ],
  );
  void showAddresses() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(tr('IP 地址')),
        content: stack([for (final ip in ips) address(ip)]),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('关闭')),
          ),
        ],
      ),
    );
  }

  Widget configuration() {
    Widget field(String label, String value) =>
        InventoryMetadataRow(label: label, value: value);
    final rows = <Widget>[
      if (ips.isEmpty)
        field('IP 地址', '暂无 IP')
      else
        stack([
          address(ips.first, label: true),
          if (ips.length > 1)
            Align(
              alignment: Alignment.centerRight,
              child: DeskButton(
                '+${ips.length - 1} 个地址',
                showAddresses,
                tone: ActionTone.muted,
                height: 22,
                radius: 7,
                px: 7,
                size: 10.5,
              ),
            ),
        ], gap: 3),
      field('CPU 核数', (r.cores ?? 0) > 0 ? '${r.cores} 核' : '—'),
      field(
        '内存总量',
        (r.memoryTotalBytes ?? 0) > 0
            ? formatMemoryCapacity(r.memoryTotalBytes!)
            : '—',
      ),
      field(
        '磁盘容量',
        (r.diskBytes ?? 0) > 0 ? formatMemoryCapacity(r.diskBytes!) : '—',
      ),
      field('所在物理机', r.hostLabel),
      field('资源 ID', r.guestId),
    ];
    return InventorySurface(
      key: const ValueKey('config-card'),
      child: stack([
        heading(wide ? '配置与网络' : '基本信息'),
        for (final (i, row) in rows.indexed) ...[
          if (i > 0)
            Divider(height: 1, thickness: 1, color: PveTheme.dividerColor),
          row,
        ],
      ], gap: wide ? 5 : 4),
    );
  }

  Widget activity() {
    Widget link(
      int page,
      IconData icon,
      String label,
      String detail,
      Widget end, {
      bool accent = false,
    }) => Material(
      color: accent ? PveTheme.primarySoft : PveTheme.subtleSurface,
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        borderRadius: BorderRadius.circular(11),
        onTap: () => open(page),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              Icon(
                icon,
                size: 16,
                color: page == 2 ? PveTheme.tealAccent : PveTheme.primaryBlue,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: stack([
                  Text(
                    tr(label),
                    style: inventoryText(12, weight: FontWeight.w600),
                  ),
                  note(detail),
                ], gap: 2),
              ),
              const SizedBox(width: 5),
              end,
            ],
          ),
        ),
      ),
    );
    final snap = snaps.firstOrNull,
        backup = copies.firstOrNull,
        job = jobs.firstOrNull;
    return InventorySurface(
      key: const ValueKey('activity-card'),
      child: stack([
        heading('保护与最近动态'),
        link(
          1,
          Icons.photo_camera_outlined,
          snap == null ? '最新快照' : '最新快照 · ${snap['name']}',
          snapError ?? (snap == null ? '暂无快照' : shortTime(snap['snaptime'])),
          Text(
            tr('管理 →'),
            style: inventoryText(11, color: PveTheme.primaryBlue),
          ),
        ),
        link(
          2,
          Icons.inventory_2_outlined,
          backup == null ? '上次备份' : '上次备份 · ${shortTime(backup['ctime'])}',
          backupError ??
              (backup == null
                  ? '暂无备份'
                  : '${formatBytes(epoch(backup['size']))} · 共 $count · ${backup['storage']}'),
          Text(
            tr('立即备份'),
            style: inventoryText(11, color: PveTheme.tealAccent),
          ),
        ),
        if (job != null)
          link(
            3,
            Icons.format_list_bulleted_rounded,
            job.label,
            shortTime(job.started),
            status(job),
            accent: true,
          )
        else
          link(
            3,
            Icons.format_list_bulleted_rounded,
            '最近任务',
            jobError ?? '暂无任务',
            const Icon(Icons.chevron_right, size: 14),
            accent: true,
          ),
      ]),
    );
  }

  Widget overview() {
    final p = widget.pane!;
    return scroll(
      stack([
        _ResourceMetrics(resource: r),
        if (!wide) tabs(),
        if (wide)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: configuration()),
                const SizedBox(width: 14),
                Expanded(child: activity()),
              ],
            ),
          )
        else
          configuration(),
        if (r.operationMessage case final message?)
          OperationNotice(message: message),
        if (!wide) ...[
          _ActionBar(
            resource: r,
            onStart: p.onStart,
            onShutdown: p.onShutdown,
            onReboot: p.onReboot,
            onOpenConsole: p.onOpenConsole,
          ),
          note('关机与重启需要确认，并自动跟踪执行结果。'),
        ],
      ], gap: 12),
    );
  }

  Widget formCard(List<Widget> items, String tip) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: PveTheme.card,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(
        color: wide || tab == 2 ? PveTheme.formBorder : PveTheme.cardBorder,
        width: wide || tab == 2 ? 1.2 : 1,
      ),
    ),
    child: stack([
      ...items,
      if (wide || tab == 2)
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: PveTheme.subtleSurface,
            borderRadius: BorderRadius.circular(10),
          ),
          child: note(tip),
        ),
    ], gap: tab == 2 ? 9 : 13),
  );

  Widget input(
    String label,
    String hint,
    TextEditingController controller, {
    bool number = false,
  }) => DeskField(
    label,
    TextField(
      controller: controller,
      keyboardType: number ? TextInputType.number : null,
      inputFormatters: number ? [FilteringTextInputFormatter.digitsOnly] : null,
      onChanged: number ? (_) => setState(refreshPreview) : null,
      style: inventoryText(13),
      decoration: InputDecoration(
        isCollapsed: true,
        filled: false,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        disabledBorder: InputBorder.none,
        contentPadding: EdgeInsets.zero,
        hintText: tr(hint),
        hintStyle: inventoryText(12, color: PveTheme.secondaryText),
      ),
    ),
  );
  Future<void> createSnapshot() => submit(() async {
    await c.snapshotAction(
      r,
      'snapshot',
      name.text,
      description: description.text,
      memory: memory,
    );
    if (mounted) {
      name.clear();
      description.clear();
      memory = false;
    }
  });
  Future<void> snapshotSheet() async {
    String? error;
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: PveTheme.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            20,
            18,
            20,
            20 + MediaQuery.viewInsetsOf(ctx).bottom,
          ),
          child: StatefulBuilder(
            builder: (ctx, update) => snapshotForm(
              sheetContext: ctx,
              update: update,
              error: error,
              submitSheet: () {
                if (!validSnapshot(name.text)) {
                  update(
                    () => error = '以字母开头，仅限字母、数字、_ 和 -，最多 40 字符，不能为 current',
                  );
                  return;
                }
                Navigator.pop(ctx, true);
              },
            ),
          ),
        ),
      ),
    );
    if (mounted && confirmed == true) await createSnapshot();
  }

  Widget snapshotForm({
    BuildContext? sheetContext,
    StateSetter? update,
    String? error,
    VoidCallback? submitSheet,
  }) {
    final fields = [
      heading('创建新快照'),
      input('快照名称', 'before-upgrade', name),
      if (error != null)
        Text(tr(error), style: inventoryText(11, color: PveTheme.offlineText)),
      input('备注（选填）', '例如：升级前备份状态', description),
      if (r.isRunning && r.kind == ResourceKind.qemu)
        Row(
          children: [
            Expanded(
              child: Text(
                tr('同时保存内存状态'),
                style: inventoryText(12.5, color: PveTheme.bodyText),
              ),
            ),
            Switch.adaptive(
              activeTrackColor: PveTheme.primaryBlue,
              value: memory,
              onChanged: (v) => (update ?? setState)(() => memory = v),
            ),
          ],
        ),
      if (sheetContext == null)
        DeskButton.submit('创建快照', Icons.add, busy ? null : createSnapshot)
      else
        Row(
          children: [
            Expanded(
              child: DeskButton(
                '取消',
                () => Navigator.pop(sheetContext),
                height: 42,
                radius: 11,
                tone: ActionTone.muted,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(child: DeskButton.submit('创建', Icons.add, submitSheet)),
          ],
        ),
    ];
    return sheetContext == null
        ? formCard(fields, '快照用于快速回滚，不能代替独立备份。')
        : stack(fields, gap: 14);
  }

  Widget snapshotActions(PveRow row) {
    final rollback = DeskButton(
      '回滚到此快照',
      busy
          ? null
          : () => submit(
              () => c.snapshotAction(r, 'rollback', row['name']),
              title: '确认回滚快照？',
              warning: '将回退至快照「${row['name']}」的状态，之后的更改及未保存数据会丢失。此操作不可撤销。',
            ),
      icon: Icons.undo_rounded,
      tone: ActionTone.soft,
      height: 36,
      radius: 9,
      size: 12,
      px: 6,
    );
    final remove = DeskButton(
      '删除',
      busy
          ? null
          : () => submit(
              () => c.snapshotAction(r, 'delsnapshot', row['name']),
              title: '删除快照？',
              warning: '将永久删除快照「${row['name']}」，无法撤销。',
            ),
      icon: Icons.delete_outline_rounded,
      tone: ActionTone.danger,
      height: 36,
      radius: 9,
      size: 12,
      px: 6,
    );
    return LayoutBuilder(
      builder: (_, box) => large || box.maxWidth < 220
          ? stack([rollback, remove], gap: 8)
          : Row(
              children: [
                Expanded(child: rollback),
                const SizedBox(width: 8),
                SizedBox(width: 82, child: remove),
              ],
            ),
    );
  }

  Widget snapshotList() => stack([
    if (wide) heading('已有快照（${snaps.length}）'),
    if (snapError != null || snaps.isEmpty) note(snapError ?? '暂无快照'),
    for (final row in snaps)
      card([
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            heading('${row['name']}'),
            if ('${row['vmstate']}' == '1') const DeskBadge('含内存'),
          ],
        ),
        note(
          [
            tr(shortTime(row['snaptime'])),
            if (safeTaskText(row['description']).isNotEmpty)
              safeTaskText(row['description']),
          ].join(' · '),
          literal: true,
        ),
        snapshotActions(row),
      ], gap: 7),
    if (!wide) Center(child: note('回滚和删除均需二次确认，请求超时不自动重发。')),
  ], gap: 12);
  Widget field(
    String label,
    List<String> values,
    String? selected,
    ValueChanged<String> change,
  ) {
    String display(String value) {
      if (label != '备份模式 / 压缩') return value;
      final parts = value.split('/');
      final action = switch (parts.first) {
        'snapshot' => '快照（不停机）',
        'suspend' => '暂停',
        _ => '停机',
      };
      return '$action · ${parts.last == '0' ? '不压缩' : parts.last}';
    }

    return DeskField(
      label,
      DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: selected,
          isExpanded: true,
          isDense: true,
          style: inventoryText(13),
          icon: Icon(
            Icons.expand_more,
            size: 18,
            color: PveTheme.secondaryText,
          ),
          items: [
            for (final v in values)
              DropdownMenuItem(value: v, child: Text(tr(display(v)))),
          ],
          onChanged: busy
              ? null
              : (v) {
                  if (v != null) setState(() => change(v));
                },
        ),
      ),
      badge: label == '备份模式 / 压缩' && mode == 'snapshot'
          ? DeskBadge(
              '快照 · ${compression == '0' ? '不压缩' : compression}',
              good: true,
            )
          : null,
    );
  }

  bool rotating = false,
      more = false,
      loadingPreview = false,
      backupsReady = false,
      jobsReady = false,
      snapshotsReady = false;
  int last = 3, revision = 0, loadRevision = 0;
  final periods = List.generate(3, (_) => TextEditingController());
  Map<String, bool>? marks;
  Timer? debounce;
  String get count =>
      backupsReady && backupError == null ? '${copies.length} 份' : '查看';
  BackupRetention? get policy {
    if (!rotating) return null;
    final ns = periods
        .map((p) => p.text.isEmpty ? 0 : int.tryParse(p.text) ?? -1)
        .toList();
    if (ns.any((n) => n < 0)) return null;
    return BackupRetention(last, daily: ns[0], weekly: ns[1], monthly: ns[2]);
  }

  void refreshPreview() {
    debounce?.cancel();
    final generation = ++revision;
    marks = null;
    final destination = storage, rule = policy;
    loadingPreview = false;
    if (destination == null || rule == null) return;
    loadingPreview = true;
    debounce = Timer(const Duration(milliseconds: 250), () async {
      Map<String, bool>? result;
      try {
        result = await c.previewRetention(r, destination, rule);
        final ids = copies
            .where((e) => e['storage'] == destination)
            .map((e) => e['volid'])
            .toSet();
        if (backupError != null ||
            result.length != ids.length ||
            !ids.containsAll(result.keys)) {
          result = null;
        }
      } on Object {
        result = null;
      }
      if (!mounted || generation != revision) return;
      setState(() {
        marks = result;
        loadingPreview = false;
      });
    });
  }

  bool? mark(PveRow row) =>
      row['storage'] == storage ? (marks?[row['volid']]) : null;
  String get previewText {
    if (policy == null) return '请填写有效的非负整数';
    if (loadingPreview) return '正在向 PVE 请求只读试算…';
    if (marks == null) return '当前服务端不支持试算预览，将按所选规则在本次备份完成后轮转。';
    final removed = copies.where((e) => mark(e) == true).toList();
    final space = removed.every((e) => e['size'] != null)
        ? '可释放约 ${totalSize(removed)}'
        : '释放空间未知';
    return '预览：保留 ${marks!.length - removed.length} 份，清理 ${removed.length} 份 · $space\n仅预览未删除，仅计现有备份，新增后可能变化。';
  }

  String totalSize(List<PveRow> rows) =>
      formatBytes(rows.fold<int>(0, (sum, e) => sum + epoch(e['size'])));
  static Color get amber => PveTheme.warnText;
  Widget previewBox() => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
    decoration: BoxDecoration(
      color: PveTheme.caution,
      borderRadius: BorderRadius.circular(9),
    ),
    child: Text(tr(previewText), style: inventoryText(11, color: amber)),
  );
  Widget retentionControls() {
    Widget step(int d) => DeskButton(
      d < 0 ? '−' : '+',
      busy || last + d < 1 || last + d > 30
          ? null
          : () => setState(() {
              last += d;
              refreshPreview();
            }),
      height: 28,
      px: 8,
      radius: 7,
      size: 15,
    );
    final counter = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        step(-1),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Text(
            tr('$last 份'),
            style: inventoryText(13, weight: FontWeight.w700),
          ),
        ),
        step(1),
      ],
    );
    return stack([
      Divider(height: 1, color: PveTheme.dividerColor),
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        children: [
          Text(
            tr('备份留存（PVE 内置）'),
            style: inventoryText(13, weight: FontWeight.w700),
          ),
          note('默认不清理'),
        ],
      ),
      Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: PveTheme.subtleSurface,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            for (final v in [false, true])
              Expanded(
                child: DeskButton(
                  v ? '按份数保留' : '全部保留',
                  busy
                      ? null
                      : () => setState(() {
                          rotating = v;
                          refreshPreview();
                        }),
                  tone: v == rotating ? ActionTone.plain : ActionTone.muted,
                  height: 30,
                  px: 2,
                  size: 12,
                  radius: 8,
                ),
              ),
          ],
        ),
      ),
      if (rotating) ...[
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: PveTheme.fieldFill,
            border: Border.all(color: PveTheme.cardBorder),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [note('只保留最近'), counter],
          ),
        ),
        InkWell(
          onTap: () => setState(() => more = !more),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  tr('更多规则（每日 / 每周 / 每月）'),
                  style: inventoryText(11, color: PveTheme.primaryBlue),
                ),
              ),
              Icon(
                more ? Icons.expand_less : Icons.chevron_right,
                size: 16,
                color: PveTheme.primaryBlue,
              ),
            ],
          ),
        ),
        if (more)
          for (final (i, p) in periods.indexed)
            input(['每日', '每周', '每月'][i], '0', p, number: true),
        previewBox(),
      ],
    ], gap: 8);
  }

  final backupAnchor = GlobalKey();
  Widget backupForm() => KeyedSubtree(
    key: backupAnchor,
    child: stack([
      for (final j in jobs.where((j) => j.action == 'vzdump' && j.running))
        jobCard(j, summary: true),
      formCard([
        heading(wide ? '立即备份' : '手动立即备份'),
        if (stores.isNotEmpty)
          field('目标存储', stores, storage, (v) {
            storage = v;
            refreshPreview();
          }),
        field(
          '备份模式 / 压缩',
          [
            for (final m in ['snapshot', 'suspend', 'stop'])
              for (final z in ['zstd', 'gzip', '0']) '$m/$z',
          ],
          '$mode/$compression',
          (v) {
            mode = v.split('/').first;
            compression = v.split('/').last;
          },
        ),
        retentionControls(),
        DeskButton.submit(
          rotating ? '立即备份并应用留存' : '立即备份',
          Icons.inventory_2_outlined,
          busy ||
                  loadingPreview ||
                  rotating && policy == null ||
                  storage == null ||
                  jobs.any((j) => j.action == 'vzdump' && j.running)
              ? null
              : () {
                  final destination = storage!, rule = policy;
                  final existing = copies
                      .where((row) => row['storage'] == destination)
                      .length;
                  final details = rule == null
                      ? (backupError == null
                            ? '全部保留（现有 $existing 份），清理 0 份。'
                            : '全部保留，不清理旧备份。')
                      : '${rule.rule}\n$previewText\n旧备份清理不可撤销！';
                  submit(
                    () => c.backupNow(
                      r,
                      destination,
                      mode: mode,
                      compress: compression,
                      retention: rule,
                    ),
                    title: rotating ? '确认备份并应用留存？' : '确认立即备份？',
                    warning:
                        '$details\n'
                        '目标存储 $destination · $mode · $compression\n${mode == 'snapshot'
                            ? '备份可能增加磁盘负载。'
                            : mode == 'suspend'
                            ? '将暂停客户机，服务可能中断。'
                            : '将关闭客户机，造成停机中断。'}',
                  );
                },
        ),
      ], '仅本次生效，不改定时计划或全局策略。'),

      if (jobError != null) note(jobError!),
    ]),
  );
  Widget backupSummary() {
    final latest = copies.firstOrNull;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          colors: [PveTheme.heroStart, PveTheme.heroEnd],
        ),
      ),
      child: LayoutBuilder(
        builder: (_, box) {
          final details = stack([
            Text(tr('上次备份'), style: inventoryText(12, color: Colors.white70)),
            Text(
              tr(
                latest == null
                    ? (backupError ?? '暂无备份')
                    : shortTime(latest['ctime']),
              ),
              style: inventoryText(
                21,
                color: Colors.white,
                weight: FontWeight.w700,
              ),
            ),
            if (latest != null)
              Text(
                tr(
                  "${formatBytes(epoch(latest['size']))} · ${latest['storage']} · ${latest['format'] ?? '—'}",
                ),
                style: inventoryText(11, color: Colors.white70),
              ),
          ], gap: 3);
          if (count == '查看') return details;
          final stats = Container(
            decoration: BoxDecoration(
              color: Colors.black12,
              borderRadius: BorderRadius.circular(12),
            ),
            padding: const EdgeInsets.all(10),
            child: Column(
              children: [
                Text(
                  tr(count),
                  style: inventoryText(
                    20,
                    color: Colors.white,
                    weight: FontWeight.w700,
                  ),
                ),
                if (copies.isNotEmpty)
                  Text(
                    tr(
                      copies.any((e) => e['size'] == null)
                          ? '总量未知'
                          : '共 ${totalSize(copies)}',
                    ),
                    style: inventoryText(11, color: const Color(0xff93c5fd)),
                  ),
              ],
            ),
          );
          return large || box.maxWidth < 235
              ? stack([details, stats])
              : Row(
                  children: [
                    Expanded(child: details),
                    stats,
                  ],
                );
        },
      ),
    );
  }

  Widget backupList() => InventorySurface(
    padding: EdgeInsets.zero,
    child: stack([
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: PveTheme.fieldFill,
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          children: [
            heading('历史备份（${copies.length}）'),
            note(
              rotating
                  ? wide && marks != null
                        ? '按右侧规则：将清理 ${marks!.values.where((v) => v).length} 份'
                        : '仅预览未删除'
                  : '只读查看',
            ),
          ],
        ),
      ),

      if (backupError != null || copies.isEmpty)
        Padding(
          padding: const EdgeInsets.all(14),
          child: note(backupError ?? '暂无备份'),
        ),
      for (final row in copies) ...[
        Divider(height: 1, color: PveTheme.dividerColor),
        Container(
          color: mark(row) == true ? PveTheme.warnSoft : null,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: LayoutBuilder(
            builder: (_, box) {
              final details = stack([
                Wrap(
                  spacing: 7,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      tr(shortTime(row['ctime'])),
                      style: inventoryText(
                        13,
                        color: mark(row) == true ? amber : PveTheme.textColor,
                      ),
                    ),
                    if (mark(row) == false) const DeskBadge('保留', good: true),
                    if (mark(row) == true)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: PveTheme.caution,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          tr('将被清理'),
                          style: inventoryText(10.5, color: amber),
                        ),
                      ),
                  ],
                ),
                note(
                  [
                    row['storage'],
                    if (row['mode'] != null) row['mode'],
                    row['format'] ?? '—',
                  ].join(' · '),
                ),
                if (row['notes'] != null)
                  note(safeTaskText(row['notes']), literal: true),
              ], gap: 3);
              final size = Text(
                tr(formatBytes(epoch(row['size']))),
                style: inventoryText(13, weight: FontWeight.w600),
              );
              return large || box.maxWidth < 205
                  ? stack([details, size])
                  : Row(
                      children: [
                        Expanded(child: details),
                        size,
                      ],
                    );
            },
          ),
        ),
      ],
    ], gap: 0),
  );
  Future<void> logs(RecentJob j) async {
    String text;
    try {
      text = await c.logTail(j);
    } on Object {
      text = '无法读取日志，请检查任务审计权限或连接';
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(tr('任务日志末尾')),
        content: SelectableText(text.isEmpty ? '暂无日志' : text),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('关闭')),
          ),
        ],
      ),
    );
  }

  Widget status(RecentJob j) => DeskBadge(
    j.running
        ? '运行中'
        : j.failed
        ? '失败'
        : '成功',
    good: !j.failed && !j.running,
    failed: j.failed,
  );
  Widget jobCard(RecentJob j, {bool summary = false}) {
    final target = c.jobTarget(j);
    final label = j.guest.isEmpty ? j.host : target.split(' / ').last;
    final resource =
        widget.resource ??
        c.resourceViewModels
            .where((v) => v.groupId == j.physical && v.guestId == j.guest)
            .firstOrNull;
    final title = j.action == 'vzdump' && resource?.guestId == j.guest
        ? resource!.name
        : label;
    if (summary) {
      return Material(
        color: PveTheme.infoSoft,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: () => open(3),
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: stack([
              Text(
                tr('正在备份 $label · 进行中'),
                style: inventoryText(12, color: PveTheme.infoText),
              ),
              LinearProgressIndicator(
                color: PveTheme.primaryBlue,
                minHeight: 4,
              ),
            ]),
          ),
        ),
      );
    }
    final details = stack([
      Text(
        '${tr(j.label)} · $title',
        style: inventoryText(14, weight: FontWeight.w600),
      ),
      Wrap(
        spacing: 8,
        children: [note(target, literal: true), note(shortTime(j.started))],
      ),
    ], gap: 2);
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: j.failed ? () => logs(j) : null,
      child: card([
        if (large) ...[
          Align(alignment: Alignment.centerLeft, child: status(j)),
          details,
        ] else
          Row(
            children: [
              Expanded(child: details),
              const SizedBox(width: 6),
              status(j),
            ],
          ),
        if (j.running)
          LinearProgressIndicator(color: PveTheme.primaryBlue, minHeight: 4),
        if (j.failed)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: PveTheme.offlineSoft,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '${tr('原因：')}${j.exit}${tr('（点击查看任务日志）')}',
              style: inventoryText(11, color: PveTheme.offlineText),
            ),
          ),
      ], gap: 8),
    );
  }

  Widget taskList() {
    final all = jobs;
    final groups = [
      all,
      all.where((j) => j.running).toList(),
      all.where((j) => j.failed).toList(),
    ];
    final labels = [
      '全部',
      '进行中 · ${groups[1].length}',
      '失败 · ${groups[2].length}',
    ];
    return scroll(
      stack([
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          runSpacing: 6,
          children: [
            Wrap(
              spacing: 5,
              runSpacing: 6,
              children: [
                for (var i = 0; i < 3; i++)
                  DeskButton(
                    labels[i],
                    () => setState(() => filter = i),
                    tone: i == filter ? ActionTone.dark : ActionTone.plain,
                    height: 30,
                    radius: 999,
                    size: 11.5,
                  ),
              ],
            ),
            if (!global)
              DeskButton(
                '全局任务',
                () => showRecent(context, c),
                height: 30,
                radius: 999,
                size: 11.5,
                px: 11,
                icon: Icons.format_list_bulleted_rounded,
                iconSize: 13,
              ),
          ],
        ),
        if (jobError != null) note(jobError!),
        if (groups[filter].isEmpty) note('暂无任务'),
        for (final j in groups[filter]) jobCard(j),
      ], gap: 12),
    );
  }

  @override
  Widget build(BuildContext context) {
    final body = switch (tab) {
      1 =>
        wide ? split(snapshotList(), snapshotForm()) : scroll(snapshotList()),
      2 =>
        wide
            ? split(stack([backupSummary(), backupList()]), backupForm())
            : scroll(
                stack([backupSummary(), backupForm(), backupList()], gap: 12),
              ),
      3 => taskList(),
      _ => overview(),
    };
    if (widget.embedded) return body;
    if (widget.page != 0) {
      return Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeading(
                  ['', '快照管理', '备份管理', '最近任务'][tab],
                  tab == 1
                      ? DeskButton(
                          '创建快照',
                          busy ? null : snapshotSheet,
                          height: 36,
                          radius: 11,
                          size: large ? 11 : 12.5,
                          px: large ? 6 : 12,
                          icon: Icons.add,
                          tone: ActionTone.brand,
                        )
                      : SquareAction('刷新', Icons.refresh_rounded, reload),
                ),
                const SizedBox(height: 12),
                if (!global && tab != 3) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: PveTheme.subtleSurface,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.circle,
                          size: 7,
                          color: r.isRunning
                              ? PveTheme.onlineDot
                              : PveTheme.hintText,
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            '$target · ${r.name}',
                            style: inventoryText(
                              11.5,
                              color: PveTheme.bodyText,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                Expanded(
                  child: RefreshIndicator(onRefresh: reload, child: body),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(wide ? 16 : 22, 10, wide ? 16 : 22, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          titleBar(),
          const SizedBox(height: 12),
          if (wide) ...[tabs(), const SizedBox(height: 12)],
          Expanded(
            child: RefreshIndicator(onRefresh: reload, child: body),
          ),
        ],
      ),
    );
  }
}
