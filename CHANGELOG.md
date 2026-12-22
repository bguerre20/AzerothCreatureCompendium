# Azeroth Creature Compendium

## v1.1.1 (2026-12-22)
- Updated addon author metadata and license to Kaelisk.

## v1.1.0 (2026-12-21)
- Added automatic post-dungeon creature name resolution so mobs recorded as `Creature <ID>` while inside restricted instances update to their real names once you leave the dungeon, with live updates in the Compendium window and a `/acc resolve` slash command.
- Added creature level prefixes (`[12]`, `[12-14]`, `[??]`) to the Compendium browser list and hover tooltips.
- Added Zone, Level, and Kills sort buttons to the Compendium browser with ascending and descending direction toggles saved between sessions.
- Changed the Compendium browser to open the Loot Table tab by default when viewing a creature.
- Split the dungeon and raid API restriction tooltip notice into three compact lines so narrow tooltips do not stretch wide.
- Added an Options setting and `/acc notice` slash command to hide or show the dungeon and raid API restriction tooltip notice.

## v1.0.0 (2026-11-08)
- Promoted Azeroth Creature Compendium from beta to full release (`v1.0.0`) for the World of Warcraft Forever launch.
- Includes all features and stability fixes from the beta testing cycle:
  - Compendium browser (`/acc`) with 3D creature models, zone and dungeon lists, subzone locations, and search filtering.
  - Creature research ranks (*Safari Greenhorn* through *The Hemetinator*) with medallion and portrait icons.
  - Loot, Combat, and Profession tooltip sections supporting Sidecar or Embedded layouts, customizable hotkeys (`Shift`, `Ctrl`, `Alt`, `Always`, `Never`), and cursor or tooltip anchoring.
  - Zero-taint combat tracking for enemy spells and immunities using standard unit and UI events.
  - Automatic inactivity in PvP battlegrounds and arenas, plus safe handling of restricted unit values inside instances.

## v0.10.6-beta (2026-10-15)
- Fixed a bug where destroying enemy totems, wards (such as Murloc Healing Wards), or secondary targets mid-combat without looting them did not always count as a kill.
- Added a check so creatures tapped by other players are not counted toward your kill total.

## v0.10.5-beta (2026-10-15)
- Fixed a Lua error when hovering over creatures inside dungeons and battlegrounds.
- Disabled all addon activity while inside PvP battlegrounds and arenas.
- Added dungeon zone detection so creatures looted inside dungeons are recorded under the dungeon name instead of Unknown Zone.
- Added a tooltip notice when WoW addon API restrictions block unit information inside instances.
- Added a fail-safe mode that suppresses unexpected API restriction errors by default, with a Debug Mode toggle in the Options panel and `/acc debug` slash command.

## v0.10.4-beta (2026-10-14)
- Fixed the minimap button appearing as a blank white circle when used with minimap addons such as Leatrix Plus and MinimapButtonBag.
- Added support for square minimaps and LibDataBroker display bars.

## v0.10.3-beta (2026-10-14)
- Added a setting in the Options panel and `/acc newmob` slash command to hide tooltip info on unrecorded creatures.
- Fixed creature tooltips so friendly NPCs, unattackable NPCs, pets, and critters are ignored.

## v0.10.2-beta (2026-10-03)
- Fixed a Lua error when zoning into dungeons caused by restricted nameplate identifiers.

## v0.10.1-beta (2026-10-02)
- Added medallion and portrait icons to creature research ranks on Pokédex cards and zone tooltips.
- Added automated release publishing to both CurseForge and GitHub Releases.

## v0.10.0-beta (2026-10-02)
- Added subzone tracking to record the local areas where each creature is found (e.g., Coldridge Valley or Kharanos within Dun Morogh).
- Added a "Found in:" line on creature cards showing recorded subzones.
- Added subzone matching to the Compendium search bar.

## v0.9.7-beta (2026-10-02)
- Fixed Lua errors when nearby enemies cast spells with protected client values.
- Added fallback handling so restricted enemy abilities are grouped under `Unknown (Protected Ability)` instead of causing errors.
- Added automatic cleanup for placeholder spell names once out of combat.

## v0.9.6-beta (2026-10-02)
- Added Bestiary research ranks (*Safari Greenhorn* through *The Hemetinator*) that progress as you kill, loot, and harvest creatures.
- Added zone progression tooltips when hovering over zones in the Compendium list.
- Simplified tooltip headers to *Compendium - Loot*, *Compendium - Combat*, and *Compendium - Professions*.

## v0.9.5-beta (2026-10-02)
- Fixed a bug where looting a corpse counted as an extra kill.
- Fixed an issue that prevented `/acc` and `/compendium` slash commands from working.
- Fixed `/acc status` inflating the total harvest count when run multiple times.

## v0.9.4-beta (2026-10-01)
- Added an Embedded tooltip mode to show creature data directly inside Blizzard's default tooltip.
- Added `Always` and `Never` display options for Loot, Combat, and Profession tooltip sections alongside `Shift`, `Ctrl`, and `Alt`.
- Added an option to stack sidecar tooltips vertically (above/below) or horizontally (beside).
- Added an option to anchor tooltips to the mouse cursor.
- Added `/acc anchor`, `/acc layout`, and `/acc dock` slash commands.
- Adjusted button font size and padding in the Options panel so labels fit cleanly.

## v0.9.1-beta (2026-10-01)
- Added a tooltip indicator when encountering an undocumented creature for the first time.
- Improved account-wide database loading across characters.
- Added a setting to show or hide tooltip hotkey hints.

## v0.9.0-beta (2026-10-01)
- Added the Compendium browser window (`/acc`) with 3D creature models, zone lists, loot tables, abilities, and immunities.
- Added combat tracking for enemy spells and immunities using standard unit and UI events.
- Added loot and profession gathering tracking (Skinning, Mining, Herbalism, Engineering).
- Added companion tooltips for loot, combat, and profession data.
- Added a draggable minimap button.
