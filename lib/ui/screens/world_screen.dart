import 'package:flutter/material.dart';

import '../../data/data.dart';
import '../../services/game_save.dart';
import '../../services/world_save.dart';
import '../theme.dart';
import '../widgets/picker_dialog.dart';
import '../widgets/stats_dialog.dart';
import 'screen_scaffold.dart';

/// Gear inside one world save — carried items, plus everything in chests,
/// benches and other deployables.
///
/// Edits here only affect this world. For gear that should be buffed everywhere,
/// station storage is the better place.
class WorldScreen extends StatefulWidget {
  final GameSave save;
  final WorldSave world;

  const WorldScreen({super.key, required this.save, required this.world});

  @override
  State<WorldScreen> createState() => _WorldScreenState();
}

enum _View { durability, stats, mods }

class _WorldScreenState extends State<WorldScreen> {
  _View _view = _View.durability;
  bool _mineOnly = true;
  String _query = '';
  String _error = '';

  WorldSave get world => widget.world;

  @override
  Widget build(BuildContext context) {
    final worn = world.wornItems.length;

    return ScreenScaffold(
      title: world.name,
      subtitle: '${world.itemCount} items · '
          '${world.durableItems.length} with durability · $worn worn'
          '${world.hasChanges ? ' · unsaved changes' : ''}',
      actions: [
        if (_view == _View.durability && worn > 0)
          FilledButton.icon(
            onPressed: world.isComplete
                ? () {
                    final count = world.repairAll();
                    setState(() {});
                    widget.save.touch();
                    _toast('Repaired $count item(s)');
                  }
                : null,
            icon: const Icon(Icons.build_outlined),
            label: Text('Repair all ($worn)'),
          ),
        if (world.hasChanges) ...[
          const SizedBox(width: EditorTheme.gapSm),
          TextButton(
            onPressed: () {
              setState(world.reset);
              widget.save.touch();
            },
            child: const Text('Discard'),
          ),
        ],
      ],
      onSearch: (value) => setState(() => _query = value),
      searchHint: 'Search gear in this world',
      banner: _buildBanner(),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SegmentedButton<_View>(
                segments: const [
                  ButtonSegment(
                      value: _View.durability,
                      label: Text('Durability'),
                      icon: Icon(Icons.shield_outlined)),
                  ButtonSegment(
                      value: _View.stats,
                      label: Text('Stats'),
                      icon: Icon(Icons.tune)),
                  ButtonSegment(
                      value: _View.mods,
                      label: Text('Mods'),
                      icon: Icon(Icons.extension_outlined)),
                ],
                selected: {_view},
                onSelectionChanged: (value) =>
                    setState(() => _view = value.first),
              ),
              const Spacer(),
              if (_view != _View.durability)
                FilterChip(
                  label: const Text('Only my gear'),
                  selected: _mineOnly,
                  onSelected: (value) => setState(() => _mineOnly = value),
                ),
            ],
          ),
          const SizedBox(height: EditorTheme.gapMd),
          Expanded(
            child: switch (_view) {
              _View.durability => _buildDurability(),
              _View.stats => _buildItems(stats: true),
              _View.mods => _buildItems(stats: false),
            },
          ),
        ],
      ),
    );
  }

  Widget? _buildBanner() {
    if (!world.isComplete) {
      return WarningBanner(
        message: '${world.parseFailures.length} part(s) of this save could not '
            'be read, so editing is disabled to avoid corrupting it.',
      );
    }
    if (_error.isNotEmpty) return WarningBanner(message: _error);

    return null;
  }

  // --- durability -----------------------------------------------------------

  Widget _buildDurability() {
    final items = world.durableItems
        .where((item) => _matches(item.label, item.staticName))
        .toList()
      ..sort((a, b) => a.staticName.compareTo(b.staticName));

    if (items.isEmpty) {
      return const EmptyState(
          icon: Icons.shield_outlined, title: 'Nothing matches');
    }

    return ListView.separated(
      itemCount: items.length,
      separatorBuilder: (_, __) => const SizedBox(height: EditorTheme.gapXs),
      itemBuilder: (context, index) {
        final item = items[index];
        final current = world.durabilityOf(item);
        final max = item.maxDurability;
        final worn = world.isWorn(item);

        return Card(
          child: ListTile(
            title: Text(item.label),
            subtitle: Text(
              '${max == null ? '$current / unknown' : '$current / $max'}'
              '  ·  ${world.describeLocation(item)}',
              style: codeStyle(context),
            ),
            trailing: FilledButton.tonal(
              onPressed: world.isComplete && worn
                  ? () {
                      setState(() => world.repair(item));
                      widget.save.touch();
                    }
                  : null,
              child: const Text('Repair'),
            ),
          ),
        );
      },
    );
  }

  // --- stats and mods -------------------------------------------------------

  Widget _buildItems({required bool stats}) {
    var items = world.items();
    if (_mineOnly) {
      items = items
          .where((item) => item.ownerId == world.localSteamId)
          .toList();
    }
    items = items
        .where((item) => _matches(itemLabel(item.staticName), item.staticName))
        .toList();
    if (!stats) {
      // Mods are rarer; showing every item would bury the ones that have any.
      items = items.where((item) => item.mods.isNotEmpty).toList();
    }

    if (items.isEmpty) {
      return EmptyState(
        icon: stats ? Icons.tune : Icons.extension_outlined,
        title: stats ? 'Nothing matches' : 'No modded gear here',
        message: stats
            ? null
            : 'Mods are only listed for items that already have some.',
      );
    }

    return ListView.separated(
      itemCount: items.length,
      separatorBuilder: (_, __) => const SizedBox(height: EditorTheme.gapXs),
      itemBuilder: (context, index) {
        final item = items[index];
        final mine = item.ownerId == world.localSteamId;
        final effects = item.additionalStats
            .where((stat) => !stat.isTypeTag)
            .map((stat) => stat.description)
            .toList();
        final mods = item.mods.map(alterationLabel).join(' + ');

        return Card(
          child: ListTile(
            leading: Icon(item.belongsToPlayer
                ? (item.isEquipped ? Icons.person : Icons.backpack_outlined)
                : Icons.inventory_2_outlined),
            title: Text('${itemLabel(item.staticName)}'
                '${mine && item.isEquipped ? '  · worn' : ''}'),
            subtitle: Text(
              stats
                  ? '${effects.isEmpty ? 'no stats' : effects.join(', ')}'
                      '  ·  ${item.describeLocation(world.localSteamId)}'
                  : '${mods.isEmpty ? 'no mods' : mods}'
                      '  ·  ${item.describeLocation(world.localSteamId)}',
              style: codeStyle(context),
            ),
            trailing: FilledButton.tonal(
              onPressed: world.isComplete
                  ? () => stats ? _editStats(item) : _editMods(item)
                  : null,
              child: Text(stats ? 'Edit stats' : 'Edit mods'),
            ),
          ),
        );
      },
    );
  }

  Future<void> _editStats(ModdableItem item) async {
    final result = await showStatsDialog(
      context,
      itemName: itemLabel(item.staticName),
      stats: item.additionalStats,
    );
    if (result == null) return;

    _run(() => world.setStats(item, result));
  }

  Future<void> _editMods(ModdableItem item) async {
    final options = alterationRows.values.toList()
      ..sort((a, b) => a.label.compareTo(b.label));

    final chosen = await showPicker<AlterationRow>(
      context: context,
      title: 'Add a mod to ${itemLabel(item.staticName)}',
      options: options,
      label: (row) => row.label,
      detail: (row) => row.effects.isEmpty
          ? row.name
          : '${row.name}  ·  ${row.effects.join(', ')}',
      matches: (row, query) => row.matches(query),
      searchHint: 'Search ${alterationRows.length} mods',
      note: 'Any mod can go on any item, and the same mod more than once. Match '
          'the stat to the item — a bonus it never reads does nothing.',
    );
    if (chosen == null) return;

    _run(() => world.setMods(item, [...item.mods, chosen.name]));
  }

  void _run(void Function() action) {
    try {
      action();
      setState(() => _error = '');
      widget.save.touch();
    } on WorldSaveException catch (error) {
      setState(() => _error = error.message);
    } on Exception catch (error) {
      setState(() => _error = error.toString());
    }
  }

  bool _matches(String label, String rowName) {
    if (_query.isEmpty) return true;
    final needle = _query.toLowerCase();

    return label.toLowerCase().contains(needle) ||
        rowName.toLowerCase().contains(needle);
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}
