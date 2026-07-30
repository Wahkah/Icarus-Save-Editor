import 'package:flutter/material.dart';

import '../../services/account.dart';
import '../../services/game_save.dart';
import '../theme.dart';
import 'screen_scaffold.dart';

/// Account-wide things: characters and currencies.
///
/// Talents are shown but never edited — a character's earned skill tree is left
/// alone, since gear stats and buffs achieve the same ends without rewriting
/// progress.
class AccountScreen extends StatefulWidget {
  final GameSave save;

  const AccountScreen({super.key, required this.save});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final characters = widget.save.characters.all;

    return ScreenScaffold(
      title: 'Account',
      subtitle: 'Steam ID ${widget.save.paths.steamId}',
      body: ListView(
        padding: const EdgeInsets.only(bottom: EditorTheme.gapLg),
        children: [
          Text('Currencies', style: theme.textTheme.titleMedium),
          const SizedBox(height: EditorTheme.gapSm),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(EditorTheme.gapMd),
              child: Column(
                children: [
                  for (final entry in Profile.currencies.entries)
                    Padding(
                      padding:
                          const EdgeInsets.symmetric(vertical: EditorTheme.gapXs),
                      child: Row(
                        children: [
                          Expanded(child: Text(entry.value)),
                          SizedBox(
                            width: 180,
                            child: TextFormField(
                              initialValue: widget.save.profile
                                  .amountOf(entry.key)
                                  .toString(),
                              textAlign: TextAlign.end,
                              keyboardType: TextInputType.number,
                              onChanged: (text) {
                                final value = int.tryParse(text);
                                if (value == null) return;
                                widget.save.profile
                                    .setAmount(entry.key, value);
                                widget.save.touch();
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: EditorTheme.gapLg),
          Text('Characters', style: theme.textTheme.titleMedium),
          const SizedBox(height: EditorTheme.gapXs),
          Text(
            'Talents are listed for reference only — this editor never changes '
            'them.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: EditorTheme.gapSm),
          for (final character in characters)
            Padding(
              padding: const EdgeInsets.only(bottom: EditorTheme.gapSm),
              child: _buildCharacter(character),
            ),
        ],
      ),
    );
  }

  Widget _buildCharacter(Character character) {
    final theme = Theme.of(context);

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
                      Text(character.name, style: theme.textTheme.titleMedium),
                      Text(
                        '${character.talentCount} talents'
                        '${character.lastWorld.isEmpty ? '' : '  ·  last in ${character.lastWorld}'}',
                        style: codeStyle(context),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  width: 180,
                  child: TextFormField(
                    initialValue: character.xp.toString(),
                    textAlign: TextAlign.end,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'XP'),
                    onChanged: (text) {
                      final value = int.tryParse(text);
                      if (value == null) return;
                      character.xp = value;
                      widget.save.touch();
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: EditorTheme.gapSm),
            Row(
              children: [
                FilterChip(
                  label: const Text('Dead'),
                  selected: character.isDead,
                  onSelected: (value) {
                    setState(() => character.isDead = value);
                    widget.save.touch();
                  },
                ),
                const SizedBox(width: EditorTheme.gapSm),
                FilterChip(
                  label: const Text('Abandoned'),
                  selected: character.isAbandoned,
                  onSelected: (value) {
                    setState(() => character.isAbandoned = value);
                    widget.save.touch();
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
