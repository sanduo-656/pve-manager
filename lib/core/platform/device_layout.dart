import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Device identity comes from the display, not a resized or letterboxed window.
abstract final class DeviceLayout {
  static const tabletShortestSide = 600.0;
  static const tabletOrientations = <DeviceOrientation>[
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ];

  static bool isTabletDisplay({
    required Size physicalSize,
    required double devicePixelRatio,
  }) =>
      devicePixelRatio.isFinite &&
      devicePixelRatio > 0 &&
      physicalSize.shortestSide / devicePixelRatio >= tabletShortestSide;

  static bool isTabletOf(BuildContext context) {
    final data = context
        .dependOnInheritedWidgetOfExactType<_DeviceLayoutData>();
    if (data != null) return data.isTablet;
    return _isTabletView(View.of(context));
  }

  static bool _isTabletView(ui.FlutterView view) => isTabletDisplay(
    physicalSize: view.display.size,
    devicePixelRatio: view.display.devicePixelRatio,
  );

  static List<DeviceOrientation> preferredOrientations({
    required bool isTablet,
  }) => isTablet ? tabletOrientations : const <DeviceOrientation>[];
}

/// Keeps Pad orientation consistent across routes, rotation and display changes.
class DeviceLayoutScope extends StatefulWidget {
  const DeviceLayoutScope({required this.child, super.key});

  final Widget child;

  @override
  State<DeviceLayoutScope> createState() => _DeviceLayoutScopeState();
}

class _DeviceLayoutScopeState extends State<DeviceLayoutScope>
    with WidgetsBindingObserver {
  ui.FlutterView? _view;
  bool? _isTablet;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _view = View.of(context);
    _updateDevice();
  }

  void _updateDevice() {
    final view = _view;
    if (view == null) return;
    final isTablet = DeviceLayout._isTabletView(view);
    if (_isTablet == isTablet) return;
    _isTablet = isTablet;
    unawaited(_applyOrientation());
  }

  Future<void> _applyOrientation() async {
    try {
      await SystemChrome.setPreferredOrientations(
        DeviceLayout.preferredOrientations(isTablet: _isTablet ?? false),
      );
    } on PlatformException catch (error) {
      // Window managers may reject orientation changes in multi-window mode.
      debugPrint('Could not apply device orientation policy: ${error.code}');
    }
  }

  @override
  void didChangeMetrics() {
    final previous = _isTablet;
    _updateDevice();
    if (mounted && previous != _isTablet) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _isTablet == true) {
      unawaited(_applyOrientation());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _DeviceLayoutData(isTablet: _isTablet ?? false, child: widget.child);
}

class _DeviceLayoutData extends InheritedWidget {
  const _DeviceLayoutData({required this.isTablet, required super.child});

  final bool isTablet;

  @override
  bool updateShouldNotify(_DeviceLayoutData oldWidget) =>
      isTablet != oldWidget.isTablet;
}
