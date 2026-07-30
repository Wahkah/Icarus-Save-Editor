# Icarus Save Editor

A save editor for [Icarus](https://store.steampowered.com/app/1149460/ICARUS/). Repair or buff
your gear, edit currencies, and manage what drops with you — without touching your skill tree.

## What it can do

**Station storage** — the account-level inventory that survives between worlds, and the best
place to change anything:

- add, duplicate and delete items, from the game's full list of 3,073
- repair durability
- give an item any of 2,645 named stats — damage, attack speed, stamina cost, wear rate

Stats set here travel with the item into **every** world you take it to.

**Drop loadout** — see what is queued to travel into a world, unqueue individual items, or
clear a drop entirely.

**Worlds** — everything inside a single world save: carried gear plus the contents of chests,
benches and other deployables.

- repair one item, or every worn item at once
- edit stats and mods on any item
- gear is labelled by owner, so in co-op you will not edit a friend's kit by mistake

**Player buffs** — apply any of the game's 731 buffs to a player. A buff changes the player
rather than an item, so gear stays visually untouched. Buffs the game refuses to save are
hidden, because it discards them on load.

**Account** — credits, exotics and other currencies, plus XP per character. Talents are shown
for reference and are never written.

## Safety

- every file is copied to `<name>.editor_backup_<timestamp>` before it is overwritten
- nothing is written until you press save
- a world save is only written if the whole file parsed **and** the repacked bytes match what
  was edited, so a partial understanding of the format can never reach your disk
- **close Icarus first.** The game rewrites its saves when it exits and will overwrite your
  changes. Editing station storage from the main menu is fine — the game re-reads that file
  when you enter the station.

## Building

Needs [Flutter](https://docs.flutter.dev/get-started/install/windows) and Visual Studio with
the C++ desktop workload.

```powershell
flutter pub get
flutter build windows --release
```

The build lands in `build\windows\x64\runner\Release\`. Keep `icarus_save_editor.exe`,
`flutter_windows.dll` and the `data\` folder together.

## Game data

The editor ships no game content. It needs six tables out of the game's `data.pak`, which are
extracted locally and compiled into Dart lookups — only the generated Dart is committed.

```powershell
.\scripts\Extract-Tables.ps1 -UnrealPak C:\tools\UnrealPakTool\UnrealPak.exe
dart run tool/generate_tables.dart
```

Extracting needs [UnrealPakTool](https://github.com/allcoolthingsatoneplace/UnrealPakTool).
Re-run both steps after a game update, otherwise newly added items are unknown to the editor.

The app icon is generated too:

```powershell
python tool/make_icon.py
```

## How it works

Icarus splits a save across several files:

```
%LOCALAPPDATA%\Icarus\Saved\PlayerData\<steamId>\
  Characters.json          XP and talents
  Profile.json             currencies
  MetaInventory.json       station storage — survives every world
  Loadout\Loadouts.json    what drops with you
  Prospects\<world>.json   one world
```

The first four are plain JSON. A world save is not: it is a zlib-compressed Unreal property
blob, base64'd inside a JSON wrapper, alongside a SHA-1 of the uncompressed bytes and three
length fields that all have to agree.

Editing it means parsing Unreal's tagged-property format, and any change in length has to be
repaired in every enclosing length field. Rather than re-serialising the whole file — where one
wrong length corrupts the save — the editor splices only the edited range and adjusts the
lengths that span it, copying every other byte verbatim. Two invariants make that sound, both
measured against real saves:

- a property's declared size equals the bytes its value occupies
- a struct array's element-header size equals its element bodies

`lib/data/format/` carries the detail, and `test/` has the round-trip tests that prove an edit
and its reverse return the original bytes exactly.

## Credit

The idea, and the knowledge that this save format was worth editing at all, came from
[dealloc/icarus_editor](https://github.com/dealloc/icarus_editor). This is an independent
implementation with no code from that project, but it is what showed the way.
