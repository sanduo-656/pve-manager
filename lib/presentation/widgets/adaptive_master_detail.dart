import 'package:flutter/material.dart';

import '../../core/platform/device_layout.dart';

/// Keeps both panes mounted while a tablet window changes size.
class AdaptiveMasterDetail extends StatefulWidget {
  const AdaptiveMasterDetail({
    super.key,
    required this.master,
    required this.detail,
    this.showDetailOnCompact = false,
    this.masterFraction = .38,
  });
  final Widget master;
  final Widget detail;
  final bool showDetailOnCompact;
  final double masterFraction;

  static bool isDualPane(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return DeviceLayout.isTabletOf(context) &&
        MediaQuery.sizeOf(context).width >= 840 * scale.clamp(1.0, 2.0);
  }

  @override
  State<AdaptiveMasterDetail> createState() => _AdaptiveMasterDetailState();
}

class _AdaptiveMasterDetailState extends State<AdaptiveMasterDetail> {
  final _masterKey = GlobalKey();
  final _detailKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final dualPane = AdaptiveMasterDetail.isDualPane(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final masterWidth = (constraints.maxWidth * widget.masterFraction)
            .clamp(320.0, 420.0);
        Widget pane(GlobalKey key, Widget child, {required bool active}) =>
            KeyedSubtree(
              key: key,
              child: ExcludeFocus(
                excluding: !active,
                child: TickerMode(
                  enabled: active,
                  child: PrimaryScrollController.none(child: child),
                ),
              ),
            );
        final master = pane(
          _masterKey,
          widget.master,
          active: dualPane || !widget.showDetailOnCompact,
        );
        final detail = pane(
          _detailKey,
          widget.detail,
          active: dualPane || widget.showDetailOnCompact,
        );
        if (!dualPane) {
          return Stack(
            fit: StackFit.expand,
            children: [
              Offstage(offstage: widget.showDetailOnCompact, child: master),
              Offstage(offstage: !widget.showDetailOnCompact, child: detail),
            ],
          );
        }
        return Row(
          key: const ValueKey('adaptive-dual-pane'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              key: const ValueKey('adaptive-master-pane'),
              width: masterWidth,
              child: master,
            ),
            const VerticalDivider(width: 1, thickness: 1),
            Expanded(
              child: SizedBox(
                key: const ValueKey('adaptive-detail-pane'),
                child: detail,
              ),
            ),
          ],
        );
      },
    );
  }
}
