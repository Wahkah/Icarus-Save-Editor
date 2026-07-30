import 'package:flutter/material.dart';

import '../../data/data.dart';
import '../../services/game_save.dart';
import '../../services/save_item.dart';
import '../theme.dart';
import '../widgets/picker_dialog.dart';
import '../widgets/save_item_tile.dart';
import '../widgets/stats_dialog.dart';
import 'screen_scaffold.dart';

/// Station storage — account-level gear, shared across every world.
///
/// The best place to buff equipment: stats written here survive the trip through
/// the drop loadout into whichever world you take the item to, so one edit
/// applies everywhere and outlives any single world.
class InventoryScreen extends StatefulWidget {
  final GameSave save;

  const InventoryScreen({super.key, required this.save});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final inventory = widget.save.metaInventory;
    final items = _query.isEmpty
        ? inventory.items
        : inventory.items
            .where((item) =>
                item.label.toLowerCase().contains(_query.toLowerCase()) ||
                item.rowName.toLowerCase().contains(_query.toLowerCase()))
            .toList();

    return ScreenScaffold(
      title: 'Station storage',
      subtitle: '${inventory.items.length} item(s) · kept between worlds',
      actions: [
        FilledButton.icon(
          onPressed: _addItem,
          icon: const Icon(Icons.add),
          label: const Text('Add item'),
        ),
      ],
      onSearch: (value) => setState(() => _query = value),
      searchHint: 'Search stored gear',
      body: items.isEmpty
          ? EmptyState(
              icon: Icons.inventory_2_outlined,
              title: inventory.isEmpty
                  ? 'Nothing in station storage'
                  : 'Nothing matches "$_query"',
              message: inventory.isEmpty
                  ? 'Gear you leave at the station appears here, including MXC '
                      'workshop items.'
                  : null,
            )
          : ListView.separated(
              padding: const EdgeInsets.only(bottom: EditorTheme.gapLg),
              itemCount: items.length,
              separatorBuilder: (_, __) =>
                  const SizedBox(height: EditorTheme.gapSm),
              itemBuilder: (context, index) => _buildItem(items[index]),
            ),
    );
  }

  Widget _buildItem(SaveItem item) {
    return SaveItemTile(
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
          tooltip: 'Repair to full',
          icon: const Icon(Icons.build_outlined),
          onPressed: item.isWorn
              ? () {
                  setState(item.repair);
                  widget.save.touch();
                }
              : null,
        ),
        IconButton(
          tooltip: 'Duplicate, stats and all',
          icon: const Icon(Icons.copy_outlined),
          onPressed: () {
            setState(() => widget.save.metaInventory.duplicate(item));
            widget.save.touch();
            _toast('Duplicated ${item.label}');
          },
        ),
        IconButton(
          tooltip: 'Delete',
          icon: const Icon(Icons.delete_outline),
          onPressed: () => _delete(item),
        ),
      ],
    );
  }

  Future<void> _addItem() async {
    final options = itemsStatic.values.toList()
      ..sort((a, b) => a.label.compareTo(b.label));

    final chosen = await showPicker<ItemRow>(
      context: context,
      title: 'Add an item',
      options: options,
      label: (row) => row.label,
      detail: (row) => row.isDurable
          ? '${row.name}  ·  ${row.maxDurability} durability'
          : row.name,
      matches: (row, query) => row.matches(query),
      searchHint: 'Search ${itemsStatic.length} items',
      note: 'Created with the shape the game writes, at full durability, with a '
          'fresh GUID.',
    );
    if (chosen == null) return;

    setState(() => widget.save.metaInventory.add(chosen.name));
    widget.save.touch();
    _toast('Added ${chosen.label}');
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

  Future<void> _delete(SaveItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete item'),
        content: Text('Remove ${item.label} from station storage?\n\n'
            'The file is backed up when you save, so this can be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => widget.save.metaInventory.remove(item));
    widget.save.touch();
    _toast('Deleted ${item.label}');
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}
