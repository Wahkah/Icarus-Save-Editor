import 'package:flutter/material.dart';

import '../../services/game_save.dart';
import '../../services/loadout.dart';
import '../../services/save_item.dart';
import '../theme.dart';
import '../widgets/save_item_tile.dart';
import '../widgets/stats_dialog.dart';
import 'screen_scaffold.dart';

/// The drop loadout — gear queued to travel from the station into a world.
///
/// Removing something here only cancels its assignment; the item stays in station
/// storage. Adding is deliberately not offered: the game builds these entries
/// itself when you queue gear at the station, and letting it do so is safer than
/// constructing one.
class LoadoutScreen extends StatefulWidget {
  final GameSave save;

  const LoadoutScreen({super.key, required this.save});

  @override
  State<LoadoutScreen> createState() => _LoadoutScreenState();
}

class _LoadoutScreenState extends State<LoadoutScreen> {
  @override
  Widget build(BuildContext context) {
    final loadout = widget.save.loadout;

    if (loadout == null) {
      return const ScreenScaffold(
        title: 'Drop loadout',
        body: EmptyState(
          icon: Icons.flight_takeoff_outlined,
          title: 'No drop loadout yet',
          message: 'One appears once a world has been claimed.',
        ),
      );
    }

    return ScreenScaffold(
      title: 'Drop loadout',
      subtitle: '${loadout.queuedCount} item(s) queued to drop',
      body: loadout.entries.isEmpty
          ? const EmptyState(
              icon: Icons.flight_takeoff_outlined,
              title: 'No loadouts recorded',
            )
          : ListView.separated(
              padding: const EdgeInsets.only(bottom: EditorTheme.gapLg),
              itemCount: loadout.entries.length,
              separatorBuilder: (_, __) =>
                  const SizedBox(height: EditorTheme.gapMd),
              itemBuilder: (context, index) =>
                  _buildEntry(loadout.entries[index]),
            ),
    );
  }

  Widget _buildEntry(LoadoutEntry entry) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.public, size: 18, color: theme.colorScheme.primary),
            const SizedBox(width: EditorTheme.gapSm),
            Expanded(
              child: Text(
                entry.mapName.isEmpty
                    ? entry.worldName
                    : '${entry.worldName}  ·  ${entry.mapName}',
                style: theme.textTheme.titleMedium,
              ),
            ),
            if (entry.items.isNotEmpty)
              TextButton.icon(
                onPressed: () => _clear(entry),
                icon: const Icon(Icons.remove_done, size: 18),
                label: const Text('Clear all'),
              ),
          ],
        ),
        const SizedBox(height: EditorTheme.gapSm),
        if (entry.items.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: EditorTheme.gapSm),
            child: Text('Nothing queued to drop.',
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          )
        else
          for (final item in entry.items)
            Padding(
              padding: const EdgeInsets.only(bottom: EditorTheme.gapSm),
              child: SaveItemTile(
                item: item,
                actions: [
                  TextButton.icon(
                    onPressed: () => _editStats(item),
                    icon: const Icon(Icons.tune, size: 18),
                    label: Text(item.effectStats.isEmpty
                        ? 'Stats'
                        : 'Stats (${item.effectStats.length})'),
                  ),
                  IconButton(
                    tooltip: 'Unqueue — keeps it in station storage',
                    icon: const Icon(Icons.remove_circle_outline),
                    onPressed: () {
                      setState(() => entry.remove(item));
                      widget.save.touch();
                    },
                  ),
                ],
              ),
            ),
      ],
    );
  }

  Future<void> _editStats(SaveItem item) async {
    final result = await showStatsDialog(
      context,
      itemName: item.label,
      stats: item.stats,
    );
    if (result == null) return;

    setState(() => item.stats = result);
    widget.save.touch();
  }

  Future<void> _clear(LoadoutEntry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear drop items'),
        content: Text(
            'Unqueue all ${entry.items.length} item(s) bound for '
            '${entry.worldName}?\n\n'
            'They stay in station storage — only the drop assignment is '
            'cancelled.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(entry.clear);
    widget.save.touch();
  }
}
