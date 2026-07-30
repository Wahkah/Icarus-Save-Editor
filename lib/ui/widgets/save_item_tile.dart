import 'package:flutter/material.dart';

import '../../services/save_item.dart';
import '../theme.dart';

/// One item from a JSON save, with its durability and stats.
///
/// Shared by station storage and the drop loadout, which store items identically
/// and so should look identical.
class SaveItemTile extends StatelessWidget {
  final SaveItem item;

  /// Buttons for whatever the containing screen allows.
  final List<Widget> actions;

  const SaveItemTile({super.key, required this.item, this.actions = const []});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final effects = item.effectStats;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(EditorTheme.gapMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.label, style: theme.textTheme.titleMedium),
                      Text(item.rowName, style: codeStyle(context)),
                    ],
                  ),
                ),
                _buildDurability(context),
                if (actions.isNotEmpty) ...[
                  const SizedBox(width: EditorTheme.gapMd),
                  ...actions,
                ],
              ],
            ),
            if (effects.isNotEmpty) ...[
              const SizedBox(height: EditorTheme.gapMd),
              Wrap(
                spacing: EditorTheme.gapSm,
                runSpacing: EditorTheme.gapSm,
                children: [
                  for (final stat in effects)
                    Chip(
                      label: Text(stat.description),
                      visualDensity: VisualDensity.compact,
                      backgroundColor: theme.colorScheme.surfaceContainerHighest,
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildDurability(BuildContext context) {
    final theme = Theme.of(context);
    final percent = item.durabilityPercent;
    if (percent == null) {
      return Text(
        item.hasDurability ? '${item.durability}' : 'no durability',
        style: theme.textTheme.bodySmall,
      );
    }

    // Colour by remaining life so worn gear is obvious at a glance.
    final fraction = (percent / 100).clamp(0.0, 1.0);
    final colour = fraction >= 0.66
        ? theme.colorScheme.primary
        : fraction >= 0.33
            ? Colors.orange
            : theme.colorScheme.error;

    return SizedBox(
      width: 150,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text('${item.durability} / ${item.maxDurability}',
              style: theme.textTheme.bodyMedium),
          const SizedBox(height: EditorTheme.gapXs),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: fraction,
              minHeight: 6,
              backgroundColor: theme.colorScheme.surfaceContainerHighest,
              valueColor: AlwaysStoppedAnimation(colour),
            ),
          ),
          const SizedBox(height: EditorTheme.gapXs),
          Text('${percent.toStringAsFixed(0)}%',
              style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}
