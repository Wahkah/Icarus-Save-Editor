import 'package:flutter/material.dart';

import '../../data/data.dart';
import '../../services/game_save.dart';
import '../../services/world_save.dart';
import '../theme.dart';
import '../widgets/picker_dialog.dart';
import 'screen_scaffold.dart';

/// Buffs on each player in each world.
///
/// A buff's stats land on the **player**, so it raises damage without modifying
/// any gear — no attachment, no item stat, and none of the visual treatment the
/// game gives altered equipment. The cost is an icon in the buff bar.
///
/// Buffs the game does not persist are hidden by default: it discards them when
/// the save loads, so adding one achieves nothing. `Ape_Slam_Boost` is the
/// cautionary case — identical to `Melee_Boost` apart from that flag, and it had
/// no effect in game.
class BuffsScreen extends StatefulWidget {
  final GameSave save;

  const BuffsScreen({super.key, required this.save});

  @override
  State<BuffsScreen> createState() => _BuffsScreenState();
}

class _BuffsScreenState extends State<BuffsScreen> {
  String _error = '';

  @override
  Widget build(BuildContext context) {
    final worlds = widget.save.worlds.where((w) => w.isComplete).toList();

    return ScreenScaffold(
      title: 'Player buffs',
      subtitle: 'Applied to a player, so gear stays untouched',
      banner: _error.isEmpty ? null : WarningBanner(message: _error),
      body: worlds.isEmpty
          ? const EmptyState(
              icon: Icons.local_hospital_outlined,
              title: 'No editable worlds',
            )
          : ListView(
              padding: const EdgeInsets.only(bottom: EditorTheme.gapLg),
              children: [
                for (final world in worlds) ..._buildWorld(world),
              ],
            ),
    );
  }

  List<Widget> _buildWorld(WorldSave world) {
    final theme = Theme.of(context);
    final byPlayer = world.playerBuffs();

    return [
      Row(
        children: [
          Icon(Icons.public, size: 18, color: theme.colorScheme.primary),
          const SizedBox(width: EditorTheme.gapSm),
          Text(world.name, style: theme.textTheme.titleMedium),
        ],
      ),
      const SizedBox(height: EditorTheme.gapSm),
      if (byPlayer.isEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: EditorTheme.gapMd),
          child: Text('No players recorded in this world.',
              style: theme.textTheme.bodyMedium),
        ),
      for (final entry in byPlayer.entries)
        Padding(
          padding: const EdgeInsets.only(bottom: EditorTheme.gapMd),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(EditorTheme.gapMd),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(world.describePlayer(entry.key),
                                style: theme.textTheme.titleSmall),
                            Text(entry.key, style: codeStyle(context)),
                          ],
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: () =>
                            _addBuff(world, entry.key, entry.value),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Add buff'),
                      ),
                    ],
                  ),
                  const SizedBox(height: EditorTheme.gapSm),
                  if (entry.value.isEmpty)
                    Text('No buffs.', style: theme.textTheme.bodyMedium)
                  else
                    for (var i = 0; i < entry.value.length; i++)
                      _buildBuff(world, entry.key, entry.value, i),
                ],
              ),
            ),
          ),
        ),
    ];
  }

  Widget _buildBuff(WorldSave world, String steamId,
      List<PlayerModifier> buffs, int index) {
    final theme = Theme.of(context);
    final buff = buffs[index];
    final row = modifierRows[buff.rowName];
    final permanent = buff.timeRemaining >= _permanentSeconds;

    final effects = row == null
        ? 'unknown buff'
        : (row.effects.isEmpty ? 'no stat changes' : row.effects.join(', '));

    void replace(PlayerModifier updated) {
      final next = [...buffs];
      next[index] = updated;
      _run(() => world.setPlayerBuffs(steamId, next));
    }

    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        row != null && !row.savable
            ? Icons.warning_amber
            : Icons.auto_awesome_outlined,
        color: row != null && !row.savable ? theme.colorScheme.error : null,
      ),
      title: Text(row?.label ?? buff.rowName),
      subtitle: Text(
        '$effects  ·  ${_describeDuration(buff.timeRemaining)}'
        '${row != null && !row.savable ? '  ·  the game discards this on load' : ''}',
        style: codeStyle(context),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          FilterChip(
            label: const Text('permanent'),
            selected: permanent,
            onSelected: (value) => replace(PlayerModifier(
              buff.rowName,
              // Dropping "permanent" leaves an hour rather than zero, so the buff
              // does not vanish the moment the save loads.
              timeRemaining: value ? _permanentSeconds : 3600,
              initialLifetime: buff.initialLifetime,
              durationBuff: buff.durationBuff,
              effectiveness: buff.effectiveness,
            )),
          ),
          const SizedBox(width: EditorTheme.gapSm),
          SizedBox(
            width: 96,
            child: TextFormField(
              initialValue: buff.effectiveness.toString(),
              textAlign: TextAlign.end,
              decoration: const InputDecoration(labelText: 'Power %'),
              onFieldSubmitted: (text) {
                final value = int.tryParse(text);
                if (value == null) return;
                replace(PlayerModifier(
                  buff.rowName,
                  timeRemaining: buff.timeRemaining,
                  initialLifetime: buff.initialLifetime,
                  durationBuff: buff.durationBuff,
                  effectiveness: value,
                ));
              },
            ),
          ),
          IconButton(
            tooltip: 'Remove',
            icon: const Icon(Icons.delete_outline),
            onPressed: () {
              final next = [...buffs]..removeAt(index);
              _run(() => world.setPlayerBuffs(steamId, next));
            },
          ),
        ],
      ),
    );
  }

  Future<void> _addBuff(
      WorldSave world, String steamId, List<PlayerModifier> current) async {
    final options = modifierRows.values.where((row) => row.isUsable).toList()
      ..sort((a, b) => a.label.compareTo(b.label));

    final chosen = await showPicker<ModifierRow>(
      context: context,
      title: 'Add a buff',
      options: options,
      label: (row) => row.label,
      detail: (row) => row.effects.isEmpty
          ? row.name
          : '${row.name}  ·  ${row.effects.join(', ')}',
      matches: (row, query) => row.matches(query),
      searchHint: 'Search ${options.length} buffs',
      note: 'Only buffs the game saves are listed — the rest are discarded when '
          'the save loads.',
      badge: (row) => row.visible
          ? const SizedBox.shrink()
          : const Chip(label: Text('no icon')),
    );
    if (chosen == null) return;

    _run(() => world.setPlayerBuffs(
        steamId, [...current, PlayerModifier(chosen.name)]));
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

  /// About three years: long enough never to run out.
  ///
  /// `-1` was tried first, since that is how the save marks "no expiry"
  /// elsewhere. It does not work for buffs — the game ignores a negative timer.
  static const double _permanentSeconds = 99999999;

  String _describeDuration(double seconds) {
    if (seconds < 0) return 'negative timer — the game ignores this';
    if (seconds >= 1000000) return 'permanent';
    if (seconds >= 3600) return '${(seconds / 3600).toStringAsFixed(1)}h left';
    if (seconds >= 60) return '${(seconds / 60).toStringAsFixed(0)}m left';

    return '${seconds.toStringAsFixed(0)}s left';
  }
}
