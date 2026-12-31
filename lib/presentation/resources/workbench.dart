part of 'resource_detail_pane.dart';

Future<void> showRecent(BuildContext context, AppController controller) =>
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => _Workbench(controller: controller, page: 3),
      ),
    );

class _Workbench extends StatefulWidget {
  const _Workbench({
    super.key,
    this.controller,
    this.resource,
    this.pane,
    this.page = 0,
  });
  final AppController? controller;
  final ResourceViewModel? resource;
  final ResourceDetailPane? pane;
  final int page;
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
  final createForm = GlobalKey();
  final name = TextEditingController(), description = TextEditingController();
  bool memory = false, busy = false, polling = false, active = false;
  Timer? timer;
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
          await c.pollJob(j);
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
      await c.loadJobs(widget.resource);
      jobError = null;
    } on Object {
      jobError = '部分节点任务不可用，请检查审计权限或连接';
    }
    changed();
  }

  Future<void> loadSnapshots() async {
    try {
      snaps = await c.snapshots(r);
      snapError = null;
    } on Object {
      snapError = '无法读取快照，请检查权限或连接';
    }
    changed();
  }

  Future<void> loadBackups() async {
    try {
      final available = await c.backupStores(r);
      if (!mounted) return;
      stores = available;
      if (!stores.contains(storage)) storage = stores.firstOrNull;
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
      copies = lists.expand((v) => v).toList()
        ..sort((a, b) => epoch(b['ctime']).compareTo(epoch(a['ctime'])));
      backupError = denied
          ? '部分备份无法读取，请检查存储权限或连接'
          : stores.isEmpty
          ? '没有可用的备份存储，请检查存储内容和权限'
          : null;
    } on Object catch (e) {
      stores = [];
      storage = null;
      copies = [];
      backupError = e is PvePermissionException
          ? '无权查看备份存储，请申请存储审计权限'
          : '无法读取备份存储，请检查连接';
    }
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
        ..showSnackBar(SnackBar(content: Text(text)));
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
          title: Text(title),
          content: Text('$target · ${r.name}\n$warning'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('取消'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: warning!.contains('丢失') || title.contains('删除')
                    ? Colors.red.shade800
                    : null,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('确认执行'),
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
      Text(t, style: inventoryText(15, weight: FontWeight.w700));
  Widget note(String t) =>
      Text(t, style: inventoryText(12, color: PveTheme.secondaryText));
  Widget stack(List<Widget> items, {double gap = 10}) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, item) in items.indexed) ...[
        if (i > 0) SizedBox(height: gap),
        item,
      ],
    ],
  );
  Widget card(List<Widget> items) =>
      InventorySurface(padding: const EdgeInsets.all(14), child: stack(items));
  Widget scroll(Widget child) => SingleChildScrollView(
    padding: const EdgeInsets.only(bottom: 20),
    child: child,
  );
  Widget split(Widget left, Widget right) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(flex: 6, child: scroll(left)),
      const SizedBox(width: 14),
      Expanded(flex: 5, child: scroll(right)),
    ],
  );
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
          size: 42,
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
                  style: inventoryText(18, weight: FontWeight.w700),
                ),
                ResourceStatusBadge(r.status),
              ],
            ),
            note(target),
          ], gap: 3),
        ),
      ],
    );
    if (!wide) {
      return stack([
        Row(
          children: [
            Expanded(
              child: InventoryDetailHeading(
                title: '资源详情',
                backLabel: '返回资源列表',
                onBack: pane.onBack,
              ),
            ),
            if (widget.controller != null)
              IconButton(
                tooltip: '最近任务',
                onPressed: () => showRecent(context, c),
                icon: const Icon(Icons.list_alt_rounded),
              ),
          ],
        ),
        title,
      ]);
    }
    Widget power(bool shutdown) {
      final action = shutdown ? pane.onShutdown : pane.onReboot;
      final label = shutdown ? '关机' : '重启';
      return OutlinedButton(
        onPressed: can && r.isRunning && action != null
            ? () => _confirmPowerAction(
                context,
                title: '$label ${r.name}？',
                message: '$target\n将向客户机发送正常$label请求。',
                confirmLabel: label,
                icon: shutdown ? PveIconName.power : PveIconName.rotateCw,
                action: () => action(r),
              )
            : null,
        child: Text(label),
      );
    }

    final start = r.status == ResourceStatus.stopped;
    final action = start ? pane.onStart : pane.onOpenConsole;
    final actions = Wrap(
      spacing: 6,
      children: [
        FilledButton(
          style: inventoryPrimaryButtonStyle(),
          onPressed:
              action != null &&
                  (start
                      ? can
                      : r.isRunning && !r.isBusy && r.capabilities.canConsole)
              ? () => action(r)
              : null,
          child: Text(start ? '开机' : '控制台'),
        ),
        power(true),
        power(false),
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
      '备份',
      '任务 · ${jobs.length}',
    ];
    return LayoutBuilder(
      builder: (_, box) {
        final narrow =
            MediaQuery.textScalerOf(context).scale(13) > 18 ||
            box.maxWidth < 300;
        return Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (var i = wide ? 0 : 1; i < 4; i++)
              SizedBox(
                width: wide
                    ? null
                    : narrow
                    ? box.maxWidth
                    : (box.maxWidth - 12) / 3,
                child: TextButton(
                  key: ValueKey('protection-$i'),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 10,
                    ),
                    backgroundColor: i == tab || !wide && i == 1
                        ? PveTheme.primarySoft
                        : Colors.white,
                    foregroundColor: i == tab || !wide && i == 1
                        ? PveTheme.primaryBlue
                        : PveTheme.textColor,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: BorderSide(
                        color: i == tab
                            ? PveTheme.primaryBlue
                            : PveTheme.cardBorder,
                      ),
                    ),
                  ),
                  onPressed: () => open(i),
                  child: Text(
                    labels[i],
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget address(String ip, {bool label = false}) => Row(
    children: [
      if (label) note('IP 地址'),
      Expanded(
        child: Text(
          ip,
          textAlign: TextAlign.right,
          style: inventoryText(13, weight: FontWeight.w600),
        ),
      ),
      IconButton(
        tooltip: '复制 IP',
        visualDensity: VisualDensity.compact,
        onPressed: () async {
          await Clipboard.setData(ClipboardData(text: ip));
          toast('已复制');
        },
        icon: const Icon(
          Icons.copy_rounded,
          size: 17,
          color: PveTheme.primaryBlue,
        ),
      ),
    ],
  );
  void showAddresses() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('IP 地址'),
        content: stack([for (final ip in ips) address(ip)]),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  Widget configuration() {
    Widget field(String label, String value) =>
        InventoryMetadataRow(label: label, value: value);
    return InventorySurface(
      padding: const EdgeInsets.all(14),
      child: stack([
        heading(wide ? '配置与网络' : '基本信息'),
        if (ips.isEmpty) field('IP 地址', '暂无 IP'),
        if (ips.isNotEmpty) address(ips.first, label: true),
        if (ips.length > 1)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                minimumSize: const Size(48, 36),
                padding: const EdgeInsets.symmetric(horizontal: 6),
              ),
              onPressed: showAddresses,
              child: Text('+${ips.length - 1} 个地址'),
            ),
          ),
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
      ], gap: wide ? 5 : 7),
    );
  }

  Widget activity() {
    Widget link(int page, String title, String detail, IconData icon) =>
        Material(
          color: page == 1 ? PveTheme.primarySoft : const Color(0xffeff9f7),
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            onTap: () => open(page),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Icon(
                    icon,
                    color: page == 1
                        ? PveTheme.primaryBlue
                        : const Color(0xff0d9488),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: stack([heading(title), note(detail)], gap: 4),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),
            ),
          ),
        );
    return card([
      heading('保护与最近动态'),
      link(
        1,
        '最新快照',
        snapError ??
            (snaps.isEmpty
                ? '暂无快照'
                : '${snaps.first['name']} · ${time(snaps.first['snaptime'])}'),
        Icons.photo_camera_outlined,
      ),
      link(
        2,
        '上次备份',
        backupError ??
            (copies.isEmpty
                ? '暂无备份'
                : '${copies.first['storage']} · ${time(copies.first['ctime'])}'),
        Icons.inventory_2_outlined,
      ),
      if (jobs.isNotEmpty) jobCard(jobs.first, summary: true),
    ]);
  }

  Widget overview() {
    final p = widget.pane!;
    return scroll(
      stack([
        _ResourceMetrics(resource: r),
        if (!wide) tabs(),
        if (wide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: configuration()),
              const SizedBox(width: 14),
              Expanded(child: activity()),
            ],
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

  Widget snapshotForm() => card([
    KeyedSubtree(key: createForm, child: heading('创建新快照')),
    note('记录当前状态，快照不能代替独立备份。'),
    TextField(
      controller: name,
      decoration: const InputDecoration(
        labelText: '快照名称',
        hintText: 'before-upgrade',
      ),
    ),
    TextField(
      controller: description,
      decoration: const InputDecoration(labelText: '备注（选填）'),
    ),
    if (r.isRunning && r.kind == ResourceKind.qemu)
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('同时保存内存状态'),
        value: memory,
        onChanged: (v) => setState(() => memory = v),
      ),
    FilledButton(
      onPressed: busy
          ? null
          : () => submit(() async {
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
            }),
      child: const Text('创建快照'),
    ),
  ]);
  Widget snapshotList() => stack([
    heading('已有快照（${snaps.length}）'),
    if (snapError != null || snaps.isEmpty) note(snapError ?? '暂无快照'),
    for (final row in snaps)
      card([
        heading('${row['name']}'),
        note('${time(row['snaptime'])}  ${safeTaskText(row['description'])}'),
        Wrap(
          spacing: 10,
          children: [
            FilledButton.tonal(
              onPressed: busy
                  ? null
                  : () => submit(
                      () => c.snapshotAction(r, 'rollback', row['name']),
                      title: '确认回滚快照？',
                      warning:
                          '将回退至快照「${row['name']}」的状态，之后的更改及未保存数据会丢失。此操作不可撤销。',
                    ),
              child: const Text('回滚到此快照'),
            ),
            OutlinedButton(
              onPressed: busy
                  ? null
                  : () => submit(
                      () => c.snapshotAction(r, 'delsnapshot', row['name']),
                      title: '删除快照？',
                      warning: '将永久删除快照「${row['name']}」，无法撤销。',
                    ),
              child: Text('删除', style: TextStyle(color: Colors.red.shade800)),
            ),
          ],
        ),
      ]),
  ]);
  Widget field(
    String label,
    List<String> values,
    String? selected,
    ValueChanged<String> change,
  ) => DropdownButtonFormField<String>(
    key: ValueKey((label, selected)),
    initialValue: selected,
    isExpanded: true,
    decoration: InputDecoration(labelText: label),
    items: [
      for (final value in values)
        DropdownMenuItem(
          value: value,
          child: Text(value == '0' ? '不压缩' : value),
        ),
    ],
    onChanged: busy
        ? null
        : (v) {
            if (v != null) setState(() => change(v));
          },
  );
  Widget backupForm() => stack([
    card([
      heading('立即备份'),
      if (stores.isNotEmpty) field('目标存储', stores, storage, (v) => storage = v),
      field('备份模式', ['snapshot', 'suspend', 'stop'], mode, (v) => mode = v),
      field('压缩方式', ['zstd', 'gzip', '0'], compression, (v) => compression = v),
      FilledButton(
        onPressed:
            busy ||
                storage == null ||
                jobs.any((j) => j.action == 'vzdump' && j.running)
            ? null
            : () {
                final destination = storage!;
                submit(
                  () => c.backupNow(
                    r,
                    destination,
                    mode: mode,
                    compress: compression,
                  ),
                  title: '确认立即备份？',
                  warning:
                      '目标存储 $destination · $mode · $compression\n${mode == 'snapshot'
                          ? '备份可能增加磁盘负载。'
                          : mode == 'suspend'
                          ? '将暂停客户机，服务可能中断。'
                          : '将关闭客户机，造成停机中断。'}',
                );
              },
        child: const Text('开始备份'),
      ),
    ]),
    for (final j in jobs.where((j) => j.action == 'vzdump' && j.running))
      jobCard(j, summary: true),
    if (jobError != null) note(jobError!),
  ]);
  Widget backupList() => stack([
    heading('历史备份'),
    if (backupError != null || copies.isEmpty) note(backupError ?? '暂无备份'),
    for (final row in copies)
      card([
        heading(time(row['ctime'])),
        note(
          '${row['storage']} · ${formatBytes(epoch(row['size']))} · ${row['format'] ?? '—'}',
        ),
        if (row['notes'] != null) note(safeTaskText(row['notes'])),
      ]),
  ]);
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
        title: const Text('任务日志末尾'),
        content: SelectableText(text.isEmpty ? '暂无日志' : text),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  Widget jobCard(RecentJob j, {bool summary = false}) {
    final color = j.running
        ? PveTheme.primaryBlue
        : j.failed
        ? Colors.red.shade800
        : const Color(0xff087f70);
    return GestureDetector(
      onTap: summary
          ? () => open(3)
          : j.failed
          ? () => logs(j)
          : null,
      child: card([
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 8,
          children: [
            heading(j.label),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: color.withValues(alpha: .09),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                j.running
                    ? '运行中'
                    : j.failed
                    ? '失败'
                    : '成功',
                style: inventoryText(12, color: color, weight: FontWeight.w600),
              ),
            ),
          ],
        ),
        if (!summary) note(c.jobTarget(j)),
        note(time(j.started)),
        if (j.running) const LinearProgressIndicator(),
        if (j.failed)
          Text('${j.exit} · 查看日志', style: inventoryText(12, color: color)),
      ]),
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
        if (!global)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => showRecent(context, c),
              child: const Text('全局任务'),
            ),
          ),
        Wrap(
          spacing: 6,
          children: [
            for (var i = 0; i < 3; i++)
              ChoiceChip(
                showCheckmark: false,
                label: Text(labels[i]),
                selected: i == filter,
                onSelected: (_) => setState(() => filter = i),
              ),
          ],
        ),
        if (jobError != null) note(jobError!),
        if (groups[filter].isEmpty) note('暂无任务'),
        for (final j in groups[filter]) jobCard(j),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final body = switch (tab) {
      1 =>
        wide
            ? split(snapshotList(), snapshotForm())
            : scroll(stack([snapshotList(), snapshotForm()])),
      2 =>
        wide
            ? split(backupList(), backupForm())
            : scroll(stack([backupForm(), backupList()])),
      3 => taskList(),
      _ => overview(),
    };
    if (widget.page != 0) {
      return Scaffold(
        appBar: AppBar(
          title: Text(['', '快照管理', '备份', '最近任务'][tab]),
          actions: [
            if (tab == 1)
              IconButton(
                tooltip: '创建新快照',
                onPressed: () => Scrollable.ensureVisible(
                  createForm.currentContext!,
                  duration: const Duration(milliseconds: 250),
                ),
                icon: const Icon(Icons.add),
              ),
            IconButton(
              onPressed: reload,
              tooltip: '刷新',
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!global)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: note(target),
                  ),
                Expanded(child: body),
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
