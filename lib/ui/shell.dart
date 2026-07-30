import 'package:flutter/material.dart';

import '../services/game_save.dart';
import 'screens/account_screen.dart';
import 'screens/buffs_screen.dart';
import 'screens/inventory_screen.dart';
import 'screens/loadout_screen.dart';
import 'screens/world_screen.dart';
import 'theme.dart';

/// The editor window: a navigation rail on the left, the current screen on the
/// right, and one save action for everything.
///
/// Worlds are listed individually, named from their files, so any number of them
/// with any names appear automatically.
class EditorShell extends StatefulWidget {
  final GameSave save;

  const EditorShell({super.key, required this.save});

  @override
  State<EditorShell> createState() => _EditorShellState();
}

class _EditorShellState extends State<EditorShell> {
  int _index = 0;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    widget.save.addListener(_onSaveChanged);
  }

  @override
  void dispose() {
    widget.save.removeListener(_onSaveChanged);
    super.dispose();
  }

  void _onSaveChanged() => setState(() {});

  /// Destinations, built fresh so the world list tracks what is loaded.
  List<_Destination> get _destinations => [
        _Destination(
          label: 'Storage',
          icon: Icons.inventory_2_outlined,
          selectedIcon: Icons.inventory_2,
          builder: () => InventoryScreen(save: widget.save),
        ),
        _Destination(
          label: 'Drop',
          icon: Icons.flight_takeoff_outlined,
          selectedIcon: Icons.flight_takeoff,
          builder: () => LoadoutScreen(save: widget.save),
        ),
        for (final world in widget.save.worlds)
          _Destination(
            label: world.name,
            icon: Icons.public_outlined,
            selectedIcon: Icons.public,
            dirty: world.hasChanges,
            builder: () => WorldScreen(save: widget.save, world: world),
          ),
        _Destination(
          label: 'Buffs',
          icon: Icons.auto_awesome_outlined,
          selectedIcon: Icons.auto_awesome,
          builder: () => BuffsScreen(save: widget.save),
        ),
        _Destination(
          label: 'Account',
          icon: Icons.person_outline,
          selectedIcon: Icons.person,
          builder: () => AccountScreen(save: widget.save),
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final destinations = _destinations;
    final index = _index.clamp(0, destinations.length - 1);

    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            selectedIndex: index,
            onDestinationSelected: (value) => setState(() => _index = value),
            leading: Padding(
              padding: const EdgeInsets.symmetric(vertical: EditorTheme.gapMd),
              child: Icon(Icons.savings_outlined,
                  color: theme.colorScheme.primary),
            ),
            trailing: Expanded(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: EditorTheme.gapMd),
                  child: _buildSaveButton(),
                ),
              ),
            ),
            destinations: [
              for (final destination in destinations)
                NavigationRailDestination(
                  icon: destination.dirty
                      ? Badge(child: Icon(destination.icon))
                      : Icon(destination.icon),
                  selectedIcon: destination.dirty
                      ? Badge(child: Icon(destination.selectedIcon))
                      : Icon(destination.selectedIcon),
                  label: SizedBox(
                    width: 68,
                    child: Text(
                      destination.label,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(child: destinations[index].builder()),
        ],
      ),
    );
  }

  Widget _buildSaveButton() {
    final dirty = widget.save.changedWorlds.isNotEmpty;

    return Column(
      children: [
        IconButton.filled(
          tooltip: 'Save all changes',
          onPressed: _saving ? null : _saveAll,
          icon: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.save_outlined),
        ),
        const SizedBox(height: EditorTheme.gapXs),
        Text(
          dirty ? 'unsaved' : 'saved',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }

  Future<void> _saveAll() async {
    setState(() => _saving = true);
    try {
      await widget.save.saveAll();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Saved. Each file was backed up first.'),
      ));
    } on Exception catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Could not save: $error'),
        backgroundColor: Theme.of(context).colorScheme.errorContainer,
      ));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

class _Destination {
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final Widget Function() builder;
  final bool dirty;

  const _Destination({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.builder,
    this.dirty = false,
  });
}
