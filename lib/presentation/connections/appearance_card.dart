import 'package:pve_manager/app/l10n.dart';
import 'package:flutter/material.dart';
import '../../app/preferences.dart';
import '../theme/pve_theme.dart';
import '../widgets/inventory_widgets.dart';
import '../widgets/workbench_controls.dart';

class AppearanceCard extends StatelessWidget {
  const AppearanceCard({super.key});
  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    Theme.of(context);
    return InventorySurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(tr('外观与语言'), style: inventoryText(15, weight: FontWeight.w700)),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: PveTheme.subtleSurface,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Row(
              children: [
                for (final mode in ThemeMode.values)
                  Expanded(
                    child: DeskButton(
                      ['跟随系统', '浅色', '深色'][mode.index],
                      () => preferences.change(theme: mode),
                      tone: preferences.mode == mode
                          ? ActionTone.dark
                          : ActionTone.muted,
                      px: 2,
                      height: 34,
                      size: 12,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.language, size: 16),
                  const SizedBox(width: 6),
                  Flexible(child: Text(tr('界面语言'), style: inventoryText(13))),
                ],
              ),
              DropdownButtonHideUnderline(
                child: DropdownButton<bool>(
                  value: preferences.english,
                  items: const [
                    DropdownMenuItem(value: false, child: Text('简体中文')),
                    DropdownMenuItem(value: true, child: Text('English')),
                  ],
                  onChanged: (v) => preferences.change(en: v),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
