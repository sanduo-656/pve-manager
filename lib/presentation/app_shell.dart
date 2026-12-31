import 'package:pve_manager/app/l10n.dart';
import '../app/preferences.dart';
import 'package:flutter/material.dart';

import '../core/platform/device_layout.dart';
import 'theme/pve_theme.dart';
import 'view_models.dart';
import 'widgets/pve_icon.dart';
import 'widgets/workbench_controls.dart';

class AppShell extends StatelessWidget {
  const AppShell({
    super.key,
    required this.selectedSection,
    required this.onSectionSelected,
    required this.body,
    this.title = 'PVE 管家',
    this.versionLabel,
    this.actions = const [],
    this.floatingActionButton,
    this.showAppBar = true,
    this.onJobs,
  });
  final AppSection selectedSection;
  final ValueChanged<AppSection> onSectionSelected;
  final Widget body;
  final String title;
  final String? versionLabel;
  final List<Widget> actions;
  final Widget? floatingActionButton;
  final bool showAppBar;
  final VoidCallback? onJobs;

  @override
  Widget build(BuildContext context) {
    final tablet = DeviceLayout.isTabletOf(context);
    final textScaler = MediaQuery.textScalerOf(context);
    final subtitle = switch (selectedSection) {
      AppSection.resources => '你的基础设施，一目了然',
      AppSection.nodes => '点击物理机查看详情',
      AppSection.connections => '管理你的服务器连接',
    };
    final titleStyle = PveTheme.text(
      tablet
          ? 21
          : preferences.english && textScaler.scale(14) > 20
          ? 16
          : 24,
      tablet
          ? 28
          : preferences.english && textScaler.scale(14) > 20
          ? 21
          : 30,
      weight: FontWeight.w700,
      letterSpacing: -0.4,
    );
    final subtitleStyle = PveTheme.text(12, 17, color: PveTheme.secondaryText);
    final headerWidth =
        (MediaQuery.sizeOf(context).width -
                44 -
                (actions.length + (!tablet && onJobs != null ? 1 : 0)) * 48)
            .clamp(1.0, double.infinity);
    double textHeight(String text, TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(text: tr(text), style: style),
        textDirection: Directionality.of(context),
        textScaler: textScaler,
      )..layout(maxWidth: headerWidth);
      final height = painter.height;
      painter.dispose();
      return height;
    }

    final headerHeight =
        ((tablet ? 24 : 30) +
                textHeight(
                  versionLabel == null ? title : '${tr(title)} $versionLabel',
                  titleStyle,
                ) +
                4 +
                textHeight(subtitle, subtitleStyle))
            .clamp(tablet ? 72.0 : 86.0, double.infinity);
    final navigationHeight = (38 + textScaler.scale(11) * 16 / 11).clamp(
      66.0,
      double.infinity,
    );
    return Scaffold(
      appBar: showAppBar
          ? PreferredSize(
              preferredSize: Size.fromHeight(headerHeight),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(20, 12, 20, tablet ? 10 : 14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(tr(title), style: titleStyle),
                                if (versionLabel != null &&
                                    versionLabel!.isNotEmpty)
                                  Container(
                                    key: const ValueKey('app-version-badge'),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: PveTheme.subtleSurface,
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: PveTheme.cardBorder,
                                      ),
                                    ),
                                    child: Text(
                                      tr(versionLabel!),
                                      style: TextStyle(
                                        fontFamily: 'Inter',
                                        fontSize: 11,
                                        height: 1.3,
                                        fontWeight: FontWeight.w600,
                                        color: PveTheme.secondaryText,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(tr(subtitle), style: subtitleStyle),
                          ],
                        ),
                      ),
                      if (!tablet && onJobs != null)
                        SquareAction(
                          '最近任务',
                          Icons.format_list_bulleted_rounded,
                          onJobs,
                        ),
                      const SizedBox(width: 6),
                      ...actions,
                    ],
                  ),
                ),
              ),
            )
          : null,
      body: SafeArea(
        top: !showAppBar,
        bottom: tablet,
        child: tablet
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _TabletNavigation(
                    onJobs: onJobs,
                    selectedSection: selectedSection,
                    onSectionSelected: onSectionSelected,
                  ),
                  VerticalDivider(
                    width: 1,
                    thickness: 1,
                    color: PveTheme.cardBorder,
                  ),
                  Expanded(child: body),
                ],
              )
            : body,
      ),
      bottomNavigationBar: tablet
          ? null
          : SafeArea(
              top: false,
              minimum: const EdgeInsets.only(bottom: 14),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Container(
                  key: const ValueKey('app-navigation-bar'),
                  height: navigationHeight,
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: PveTheme.card,
                    borderRadius: BorderRadius.circular(33),
                    border: Border.all(color: PveTheme.cardBorder),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x0F0F172A),
                        blurRadius: 24,
                        offset: Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      for (final section in AppSection.values) ...[
                        if (section != AppSection.resources)
                          const SizedBox(width: 4),
                        Expanded(
                          child: _NavigationItem(
                            section: section,
                            selected: section == selectedSection,
                            onTap: () => onSectionSelected(section),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
      floatingActionButton: floatingActionButton,
    );
  }
}

class _TabletNavigation extends StatelessWidget {
  const _TabletNavigation({
    required this.onJobs,
    required this.selectedSection,
    required this.onSectionSelected,
  });

  final AppSection selectedSection;
  final ValueChanged<AppSection> onSectionSelected;

  final VoidCallback? onJobs;
  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('app-navigation-rail'),
      width: 82,
      color: PveTheme.card,
      child: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Column(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.asset(
                      'assets/branding/pve-manager-icon-mark.png',
                      width: 42,
                      height: 42,
                      fit: BoxFit.cover,
                      excludeFromSemantics: true,
                    ),
                  ),
                  const SizedBox(height: 22),
                  for (final section in AppSection.values)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                      child: SizedBox(
                        height:
                            (44 + MediaQuery.textScalerOf(context).scale(16))
                                .clamp(62.0, double.infinity),
                        width: double.infinity,
                        child: _NavigationItem(
                          section: section,
                          selected: selectedSection == section,
                          onTap: () => onSectionSelected(section),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (onJobs != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: SquareAction(
                '最近任务',
                Icons.format_list_bulleted_rounded,
                onJobs,
                rail: true,
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: SquareAction(
              PveTheme.dark ? '切换浅色' : '切换深色',
              PveTheme.dark
                  ? Icons.light_mode_outlined
                  : Icons.dark_mode_outlined,
              () => preferences.change(
                theme: PveTheme.dark ? ThemeMode.light : ThemeMode.dark,
              ),
              rail: true,
            ),
          ),
        ],
      ),
    );
  }
}

class _NavigationItem extends StatelessWidget {
  const _NavigationItem({
    required this.section,
    required this.selected,
    required this.onTap,
  });
  final AppSection section;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final label = switch (section) {
      AppSection.resources => '资源',
      AppSection.nodes => '节点',
      AppSection.connections => '连接',
    };
    return Semantics(
      button: true,
      selected: selected,
      label: tr(label),
      child: Material(
        color: selected ? PveTheme.primarySoft : Colors.transparent,
        borderRadius: BorderRadius.circular(24),
        child: InkWell(
          key: ValueKey('navigation-${section.name}'),
          borderRadius: BorderRadius.circular(24),
          onTap: onTap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              PveIcon(
                switch (section) {
                  AppSection.resources => PveIconName.layers,
                  AppSection.nodes => PveIconName.server,
                  AppSection.connections => PveIconName.link,
                },
                size: 19,
                color: selected ? PveTheme.primaryBlue : PveTheme.hintText,
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  tr(label),
                  style: PveTheme.text(
                    11,
                    16,
                    weight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected
                        ? PveTheme.primaryBlue
                        : PveTheme.secondaryText,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
