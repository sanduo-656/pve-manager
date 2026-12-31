import 'package:pve_manager/app/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/pve_theme.dart';
import '../view_models.dart';
import '../widgets/feedback_views.dart';
import '../widgets/inventory_widgets.dart';
import '../widgets/pve_icon.dart';

class ConnectionForm extends StatefulWidget {
  const ConnectionForm({
    super.key,
    required this.onSubmit,
    this.initialValue,
    this.onTest,
    this.onCancel,
    this.isSubmitting = false,
    this.isTesting = false,
    this.requirePassword = true,
    this.statusMessage,
    this.statusIsError = false,
    this.title,
    this.showHeader = true,
    this.isEditing = false,
  });

  final ConnectionFormValue? initialValue;
  final ConnectionFormAction onSubmit;
  final ConnectionFormAction? onTest;
  final VoidCallback? onCancel;
  final bool isSubmitting;
  final bool isTesting;
  final bool requirePassword;
  final String? statusMessage;
  final bool statusIsError;
  final String? title;
  final bool showHeader;
  final bool isEditing;

  @override
  State<ConnectionForm> createState() => _ConnectionFormState();
}

class _ConnectionFormState extends State<ConnectionForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _hostController;
  late final TextEditingController _portController;
  late final TextEditingController _usernameController;
  late final TextEditingController _realmController;
  late final TextEditingController _passwordController;
  late bool _rememberPassword;
  bool _obscurePassword = true;
  bool _advancedExpanded = false;

  bool get _busy => widget.isSubmitting || widget.isTesting;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialValue ?? ConnectionFormValue.defaults();
    _nameController = TextEditingController(text: initial.name);
    _hostController = TextEditingController(text: initial.host);
    _portController = TextEditingController(text: initial.port.toString());
    _usernameController = TextEditingController(text: initial.username);
    _realmController = TextEditingController(text: initial.realm);
    _passwordController = TextEditingController(text: initial.password);
    _rememberPassword = initial.rememberPassword;
    _portController.addListener(_refreshSummary);
    _realmController.addListener(_refreshSummary);
  }

  void _refreshSummary() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _nameController.dispose();
    _hostController.dispose();
    _portController.dispose();
    _usernameController.dispose();
    _realmController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  ConnectionFormValue _value() {
    final host = _hostController.text.trim();
    final name = _nameController.text.trim();
    return ConnectionFormValue(
      name: name.isEmpty ? host : name,
      host: host,
      port: int.tryParse(_portController.text) ?? 8006,
      username: _usernameController.text.trim(),
      realm: _realmController.text.trim(),
      password: _passwordController.text,
      rememberPassword: _rememberPassword,
    );
  }

  void _run(ConnectionFormAction action) {
    if (_busy) return;
    // Advanced fields stay mounted while collapsed so their values and
    // validators survive toggling. Reveal them when a hidden value is invalid.
    if (_validatePort(_portController.text) != null ||
        _validateRealm(_realmController.text) != null) {
      setState(() => _advancedExpanded = true);
    }
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    action(_value());
  }

  Future<void> _selectRealm(String value) async {
    if (_busy) return;
    if (value != 'custom') {
      _realmController.text = value;
      return;
    }
    final result = await showDialog<String>(
      context: context,
      builder: (context) =>
          _CustomRealmDialog(initialRealm: _realmController.text),
    );
    if (mounted && !_busy && result != null && result.isNotEmpty) {
      _realmController.text = result;
    }
  }

  String get _advancedSummary {
    final realm = _realmController.text.trim();
    final realmLabel = switch (realm) {
      'pam' => 'Linux PAM',
      'pve' => 'Proxmox VE',
      '' => '认证域',
      _ => realm,
    };
    return '${_portController.text} · $realmLabel';
  }

  String? _validatePort(String? value) {
    final port = int.tryParse(value ?? '');
    return port == null || port < 1 || port > 65535 ? tr('请输入 1–65535') : null;
  }

  String? _validateRealm(String? value) =>
      _usernameController.text.contains('@')
      ? null
      : _required(tr('请输入认证域'))(value);

  InputDecoration _inputDecoration({
    String? hint,
    Widget? suffix,
  }) => InputDecoration(
    hintText: hint == null ? null : tr(hint),
    hintStyle: _textStyle(14.5, PveTheme.hintText, height: 21 / 14.5),
    isDense: true,
    filled: true,
    fillColor: PveTheme.fieldFill,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    constraints: const BoxConstraints(minHeight: 48),
    border: _inputBorder,
    enabledBorder: _inputBorder,
    disabledBorder: _inputBorder,
    focusedBorder: _inputBorder.copyWith(
      borderSide: BorderSide(color: PveTheme.primaryBlue, width: 1.4),
    ),
    errorBorder: _inputBorder.copyWith(
      borderSide: BorderSide(color: Theme.of(context).colorScheme.error),
    ),
    errorMaxLines: 3,
    errorStyle: _textStyle(
      11,
      Theme.of(context).colorScheme.error,
      height: 16 / 11,
    ),
    suffixIcon: suffix,
    suffixIconConstraints: const BoxConstraints(minWidth: 48, minHeight: 48),
  );

  static OutlineInputBorder get _inputBorder => OutlineInputBorder(
    borderRadius: BorderRadius.all(Radius.circular(11)),
    borderSide: BorderSide(color: PveTheme.cardBorder),
  );

  @override
  Widget build(BuildContext context) {
    final fieldStyle = _textStyle(15, PveTheme.textColor, height: 22 / 15);
    return ColoredBox(
      color: PveTheme.background,
      child: SafeArea(
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (widget.showHeader) ...[
                      _ConnectionHeader(
                        title: widget.title ?? '登录 PVE',
                        onCancel: _busy ? null : widget.onCancel,
                        showCancel: widget.onCancel != null,
                      ),
                      const SizedBox(height: 20),
                    ],
                    Form(
                      key: _formKey,
                      child: Column(
                        key: const ValueKey('connection-form-surface'),
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          InventorySurface(
                            padding: const EdgeInsets.all(18),
                            radius: 18,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _LabeledField(
                                  label: '主机名称（别名）',
                                  optionalLabel: '选填',
                                  help: '留空默认使用服务器地址，连接后可随时离线改名。',
                                  child: TextFormField(
                                    key: const ValueKey(
                                      'connection-name-field',
                                    ),
                                    controller: _nameController,
                                    enabled: !_busy,
                                    style: fieldStyle,
                                    textInputAction: TextInputAction.next,
                                    maxLength: 32,
                                    inputFormatters: [
                                      FilteringTextInputFormatter.deny(
                                        RegExp(r'[\x00-\x1F\x7F]'),
                                      ),
                                    ],
                                    decoration: _inputDecoration(
                                      hint: '例如：主控主机 A (机房)',
                                    ).copyWith(counterText: ''),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  tr('留空默认使用服务器地址，连接后可随时离线改名'),
                                  style: _textStyle(
                                    11,
                                    PveTheme.secondaryText,
                                    height: 16 / 11,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                _LabeledField(
                                  label: '服务器地址',
                                  required: true,
                                  child: TextFormField(
                                    key: const ValueKey(
                                      'connection-host-field',
                                    ),
                                    controller: _hostController,
                                    enabled: !_busy,
                                    style: fieldStyle,
                                    keyboardType: TextInputType.url,
                                    textInputAction: TextInputAction.next,
                                    autocorrect: false,
                                    enableSuggestions: false,
                                    decoration: _inputDecoration(
                                      hint: '192.168.1.10',
                                    ),
                                    validator: (value) {
                                      final host = value?.trim() ?? '';
                                      if (host.isEmpty) return tr('请输入主机名或 IP');
                                      if (host.contains('://') ||
                                          host.contains('/')) {
                                        return tr('仅输入主机名或 IP，不含协议和路径');
                                      }
                                      return null;
                                    },
                                  ),
                                ),
                                const SizedBox(height: 16),
                                _LabeledField(
                                  label: '用户名',
                                  required: true,
                                  child: TextFormField(
                                    key: const ValueKey(
                                      'connection-username-field',
                                    ),
                                    controller: _usernameController,
                                    enabled: !_busy,
                                    style: fieldStyle,
                                    textInputAction: TextInputAction.next,
                                    autocorrect: false,
                                    enableSuggestions: false,
                                    autofillHints: const [
                                      AutofillHints.username,
                                    ],
                                    decoration: _inputDecoration(hint: 'root'),
                                    validator: _required(tr('请输入用户名')),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                _LabeledField(
                                  label: '密码',
                                  required: widget.requirePassword,
                                  child: TextFormField(
                                    key: const ValueKey(
                                      'connection-password-field',
                                    ),
                                    controller: _passwordController,
                                    enabled: !_busy,
                                    style: fieldStyle,
                                    obscureText: _obscurePassword,
                                    textInputAction: TextInputAction.done,
                                    autofillHints: const [
                                      AutofillHints.password,
                                    ],
                                    autocorrect: false,
                                    enableSuggestions: false,
                                    onFieldSubmitted: (_) =>
                                        _run(widget.onSubmit),
                                    decoration: _inputDecoration(
                                      hint: widget.requirePassword
                                          ? '登录密码'
                                          : '留空则不更改',
                                      suffix: IconButton(
                                        tooltip: _obscurePassword
                                            ? '显示密码'
                                            : '隐藏密码',
                                        padding: EdgeInsets.zero,
                                        style: IconButton.styleFrom(
                                          minimumSize: const Size(48, 48),
                                          tapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                        ),
                                        onPressed: _busy
                                            ? null
                                            : () => setState(
                                                () => _obscurePassword =
                                                    !_obscurePassword,
                                              ),
                                        icon: PveIcon(
                                          _obscurePassword
                                              ? PveIconName.eye
                                              : PveIconName.eyeOff,
                                          size: 20,
                                          color: PveTheme.hintText,
                                        ),
                                      ),
                                    ),
                                    validator: widget.requirePassword
                                        ? _required(tr('请输入密码'))
                                        : null,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          InventorySurface(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 4,
                            ),
                            radius: 14,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _AdvancedToggle(
                                  summary: _advancedSummary,
                                  expanded: _advancedExpanded,
                                  onTap: _busy
                                      ? null
                                      : () => setState(
                                          () => _advancedExpanded =
                                              !_advancedExpanded,
                                        ),
                                ),
                                Offstage(
                                  offstage: !_advancedExpanded,
                                  child: Padding(
                                    key: const ValueKey(
                                      'connection-advanced-fields',
                                    ),
                                    padding: const EdgeInsets.only(
                                      top: 12,
                                      bottom: 14,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        _FieldPair(
                                          leading: _LabeledField(
                                            label: '端口',
                                            child: TextFormField(
                                              key: const ValueKey(
                                                'connection-port-field',
                                              ),
                                              controller: _portController,
                                              enabled: !_busy,
                                              style: fieldStyle,
                                              keyboardType:
                                                  TextInputType.number,
                                              textInputAction:
                                                  TextInputAction.next,
                                              inputFormatters: [
                                                FilteringTextInputFormatter
                                                    .digitsOnly,
                                              ],
                                              decoration: _inputDecoration(),
                                              validator: _validatePort,
                                            ),
                                          ),
                                          trailing: _LabeledField(
                                            label: '认证域',
                                            help:
                                                'Linux 系统账号请选择 pam，也可直接填写 root@pam。',
                                            child: TextFormField(
                                              key: const ValueKey(
                                                'connection-realm-field',
                                              ),
                                              controller: _realmController,
                                              enabled: !_busy,
                                              style: fieldStyle,
                                              textInputAction:
                                                  TextInputAction.next,
                                              autocorrect: false,
                                              enableSuggestions: false,
                                              decoration: _inputDecoration(
                                                suffix: PopupMenuButton<String>(
                                                  key: const ValueKey(
                                                    'connection-realm-menu',
                                                  ),
                                                  tooltip: tr('选择认证域'),
                                                  enabled: !_busy,
                                                  padding: EdgeInsets.zero,
                                                  icon: PveIcon(
                                                    PveIconName.chevronDown,
                                                    size: 16,
                                                    color: PveTheme.hintText,
                                                  ),
                                                  onSelected: _selectRealm,
                                                  itemBuilder: (_) => [
                                                    PopupMenuItem(
                                                      value: 'pam',
                                                      child: Text(
                                                        tr('pam · Linux 系统账号'),
                                                      ),
                                                    ),
                                                    PopupMenuItem(
                                                      value: 'pve',
                                                      child: Text(
                                                        tr(
                                                          'pve · Proxmox VE 账号',
                                                        ),
                                                      ),
                                                    ),
                                                    PopupMenuItem(
                                                      value: 'custom',
                                                      child: Text(
                                                        tr('自定义认证域…'),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              validator: _validateRealm,
                                            ),
                                          ),
                                        ),
                                        if (widget.onTest != null) ...[
                                          const SizedBox(height: 12),
                                          TextButton(
                                            key: const ValueKey(
                                              'test-connection-button',
                                            ),
                                            onPressed: _busy
                                                ? null
                                                : () => _run(widget.onTest!),
                                            style: TextButton.styleFrom(
                                              foregroundColor:
                                                  PveTheme.primaryBlue,
                                              minimumSize:
                                                  const Size.fromHeight(42),
                                              textStyle: _textStyle(
                                                13,
                                                PveTheme.primaryBlue,
                                                weight: FontWeight.w600,
                                              ),
                                            ),
                                            child: Text(
                                              tr(
                                                widget.isTesting
                                                    ? '正在测试…'
                                                    : '测试连接',
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          InventorySurface(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            radius: 14,
                            child: _RememberPassword(
                              value: _rememberPassword,
                              onChanged: _busy
                                  ? null
                                  : (value) => setState(
                                      () => _rememberPassword = value,
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    FilledButton(
                      key: const ValueKey('save-connection-button'),
                      onPressed: _busy ? null : () => _run(widget.onSubmit),
                      style: FilledButton.styleFrom(
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        backgroundColor: PveTheme.solid,
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(50),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 14,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                        textStyle: _textStyle(
                          15,
                          Colors.white,
                          height: 22 / 15,
                          weight: FontWeight.w600,
                        ),
                      ),
                      child: Text(
                        tr(
                          widget.isSubmitting
                              ? '正在保存…'
                              : !widget.isEditing
                              ? '登录并保存'
                              : widget.requirePassword
                              ? '保存并重新登录'
                              : '保存',
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const _FormHint(),
                    if (widget.statusMessage case final message?) ...[
                      const SizedBox(height: 18),
                      OperationNotice(
                        message: message,
                        isError: widget.statusIsError,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  FormFieldValidator<String> _required(String message) =>
      (value) => (value?.trim().isEmpty ?? true) ? message : null;
}

TextStyle _textStyle(
  double size,
  Color color, {
  double height = 1.4,
  FontWeight weight = FontWeight.w400,
}) => TextStyle(
  fontFamily: 'Noto Sans SC',
  fontSize: size,
  color: color,
  height: height,
  fontWeight: weight,
  letterSpacing: 0,
);

class _CustomRealmDialog extends StatefulWidget {
  const _CustomRealmDialog({required this.initialRealm});
  final String initialRealm;

  @override
  State<_CustomRealmDialog> createState() => _CustomRealmDialogState();
}

class _CustomRealmDialogState extends State<_CustomRealmDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialRealm,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(tr('自定义认证域')),
    content: TextField(
      key: const ValueKey('custom-realm-field'),
      controller: _controller,
      autofocus: true,
      autocorrect: false,
      enableSuggestions: false,
      decoration: InputDecoration(labelText: tr('认证域名称')),
      onSubmitted: (value) => Navigator.pop(context, value.trim()),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(tr('取消')),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _controller.text.trim()),
        child: Text(tr('确定')),
      ),
    ],
  );
}

class _ConnectionHeader extends StatelessWidget {
  const _ConnectionHeader({
    required this.title,
    required this.onCancel,
    required this.showCancel,
  });
  final String title;
  final VoidCallback? onCancel;
  final bool showCancel;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr(title),
              style: _textStyle(
                28,
                PveTheme.textColor,
                height: 40 / 28,
                weight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              tr('连接你的 Proxmox VE 服务器'),
              style: _textStyle(13, PveTheme.secondaryText, height: 19 / 13),
            ),
          ],
        ),
      ),
      if (showCancel)
        IconButton(
          tooltip: tr('取消'),
          onPressed: onCancel,
          padding: EdgeInsets.zero,
          style: IconButton.styleFrom(
            minimumSize: const Size(40, 44),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          icon: PveIcon(PveIconName.x, size: 21, color: PveTheme.secondaryText),
        ),
    ],
  );
}

class _FieldPair extends StatelessWidget {
  const _FieldPair({required this.leading, required this.trailing});
  final Widget leading;
  final Widget trailing;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth < 300 ||
          MediaQuery.textScalerOf(context).scale(1) > 1.3) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [leading, const SizedBox(height: 22), trailing],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: leading),
          const SizedBox(width: 14),
          Expanded(child: trailing),
        ],
      );
    },
  );
}

class _LabeledField extends StatelessWidget {
  const _LabeledField({
    required this.label,
    required this.child,
    this.help,
    this.required = false,
    this.optionalLabel,
  });
  final String label;
  final Widget child;
  final String? help;
  final bool required;
  final String? optionalLabel;

  @override
  Widget build(BuildContext context) {
    final labelRow = Row(
      children: [
        Flexible(
          child: Text(
            tr(label),
            style: _textStyle(
              12.5,
              PveTheme.bodyText,
              height: 18 / 12.5,
              weight: FontWeight.w600,
            ),
          ),
        ),
        if (required) ...[
          const SizedBox(width: 4),
          Text(
            '*',
            style: _textStyle(
              12.5,
              PveTheme.offlineText,
              height: 18 / 12.5,
              weight: FontWeight.w600,
            ),
          ),
        ] else if (optionalLabel != null) ...[
          const SizedBox(width: 6),
          Text(
            tr(optionalLabel!),
            style: _textStyle(11, PveTheme.secondaryText, height: 16 / 11),
          ),
        ],
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        help == null ? labelRow : Tooltip(message: help!, child: labelRow),
        const SizedBox(height: 7),
        Semantics(label: label, child: child),
      ],
    );
  }
}

class _AdvancedToggle extends StatelessWidget {
  const _AdvancedToggle({
    required this.summary,
    required this.expanded,
    required this.onTap,
  });
  final String summary;
  final bool expanded;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    expanded: expanded,
    child: InkWell(
      key: const ValueKey('connection-advanced-toggle'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: LayoutBuilder(
          builder: (context, constraints) => Row(
            children: [
              Expanded(
                child: Text(
                  tr('高级设置'),
                  style: _textStyle(
                    13,
                    PveTheme.bodyText,
                    weight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: constraints.maxWidth * 0.65,
                ),
                child: Text(
                  tr(summary),
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 12,
                    height: 1.4,
                    color: PveTheme.secondaryText,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              RotatedBox(
                quarterTurns: expanded ? 2 : 0,
                child: PveIcon(
                  PveIconName.chevronDown,
                  size: 16,
                  color: PveTheme.secondaryText,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _FormHint extends StatelessWidget {
  const _FormHint();

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: EdgeInsets.only(top: 1.6),
        child: PveIcon(
          PveIconName.shieldCheck,
          size: 16,
          color: PveTheme.primaryBlue,
        ),
      ),
      const SizedBox(width: 7),
      Expanded(
        child: Text(
          tr('使用 HTTPS 连接；首次登录需验证服务器证书。'),
          style: _textStyle(12, PveTheme.secondaryText, height: 1.6),
        ),
      ),
    ],
  );
}

class _RememberPassword extends StatelessWidget {
  const _RememberPassword({required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '记住密码',
    toggled: value,
    enabled: onChanged != null,
    child: InkWell(
      key: const ValueKey('remember-password-switch'),
      onTap: onChanged == null ? null : () => onChanged!(!value),
      borderRadius: BorderRadius.circular(8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr('记住密码'),
                    style: _textStyle(
                      13,
                      PveTheme.textColor,
                      height: 19 / 13,
                      weight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    tr('默认关闭；开启后加密保存，会话过期自动恢复'),
                    style: _textStyle(
                      11,
                      PveTheme.secondaryText,
                      height: 16 / 11,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              width: 40,
              height: 24,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: value ? PveTheme.solid : PveTheme.cardBorder,
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              child: const SizedBox.square(
                dimension: 18,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
