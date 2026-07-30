import 'package:flutter/material.dart';

import '../../data/data.dart';
import '../theme.dart';
import 'picker_dialog.dart';

/// Edits the named stats on one item.
///
/// Returns the new list, or null when cancelled.
///
/// Stats apply to the player while the item is **held**, and are shown on the
/// tooltip as intrinsic properties rather than as mods. Verified in game: a knife
/// with `BaseMeleeDamage_+% = 50` read 1.5x its base damage, and a sprint-stamina
/// stat on that same knife reduced sprint drain — a stat unrelated to knives.
Future<List<ItemStat>?> showStatsDialog(
  BuildContext context, {
  required String itemName,
  required List<ItemStat> stats,
}) {
  return showDialog<List<ItemStat>>(
    context: context,
    builder: (context) => _StatsDialog(itemName: itemName, stats: stats),
  );
}

class _StatsDialog extends StatefulWidget {
  final String itemName;
  final List<ItemStat> stats;

  const _StatsDialog({required this.itemName, required this.stats});

  @override
  State<_StatsDialog> createState() => _StatsDialogState();
}

class _StatsDialogState extends State<_StatsDialog> {
  late List<ItemStat> _stats;

  @override
  void initState() {
    super.initState();
    _stats = List<ItemStat>.from(widget.stats);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720, maxHeight: 640),
        child: Padding(
          padding: const EdgeInsets.all(EditorTheme.gapLg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Stats on ${widget.itemName}',
                  style: theme.textTheme.titleLarge),
              const SizedBox(height: EditorTheme.gapXs),
              Text(
                'Applies while the item is held. Keep any *_Enum entries — they '
                'tell the game what the item is.',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: EditorTheme.gapMd),
              Expanded(
                child: _stats.isEmpty
                    ? Center(
                        child: Text('No stats on this item.',
                            style: theme.textTheme.bodyMedium),
                      )
                    : ListView.separated(
                        itemCount: _stats.length,
                        separatorBuilder: (_, __) =>
                            const SizedBox(height: EditorTheme.gapXs),
                        itemBuilder: (context, index) => _buildRow(index),
                      ),
              ),
              const SizedBox(height: EditorTheme.gapMd),
              Row(
                children: [
                  FilledButton.icon(
                    onPressed: _addStat,
                    icon: const Icon(Icons.add),
                    label: const Text('Add stat'),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: EditorTheme.gapSm),
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(_stats),
                    child: const Text('Apply'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRow(int index) {
    final theme = Theme.of(context);
    final stat = _stats[index];

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: EditorTheme.gapMd, vertical: EditorTheme.gapSm),
        child: Row(
          children: [
            Icon(
              stat.isTypeTag ? Icons.lock_outline : Icons.tune,
              size: 18,
              color: stat.isTypeTag
                  ? theme.colorScheme.onSurfaceVariant
                  : theme.colorScheme.primary,
            ),
            const SizedBox(width: EditorTheme.gapMd),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(stat.description),
                  Text(
                    stat.isTypeTag
                        ? '${stat.name} · identifies the item, keep it'
                        : stat.name,
                    style: codeStyle(context),
                  ),
                ],
              ),
            ),
            const SizedBox(width: EditorTheme.gapMd),
            SizedBox(
              width: 120,
              child: TextFormField(
                initialValue: stat.value.toString(),
                textAlign: TextAlign.end,
                decoration: const InputDecoration(labelText: 'Value'),
                onChanged: (text) {
                  final value = int.tryParse(text);
                  if (value != null) _stats[index] = stat.withValue(value);
                },
              ),
            ),
            IconButton(
              tooltip: 'Remove',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => setState(() => _stats.removeAt(index)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _addStat() async {
    final taken = _stats.map((stat) => stat.name).toSet();
    final options = statRows.values
        .where((row) => !taken.contains(row.name))
        .toList()
      ..sort((a, b) => a.name.compareTo(b.name));

    final chosen = await showPicker<StatRow>(
      context: context,
      title: 'Add a stat',
      options: options,
      label: (row) => row.template.isEmpty ? row.name : row.describe(100),
      detail: (row) =>
          row.category.isEmpty ? row.name : '${row.name}  ·  ${row.category}',
      matches: (row, query) => row.matches(query),
      searchHint: 'Search by name, effect or category',
      note: 'Values are set after adding. Try "melee", "stamina" or "wear".',
    );
    if (chosen == null) return;

    setState(() => _stats.add(ItemStat(chosen.name, 100)));
  }
}
