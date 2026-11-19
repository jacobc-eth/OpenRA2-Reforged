# Romanov's Vengeance FAQ

## How do I change the default skirmish/lobby settings? (#126)

Lobby defaults come from the mod's rules. The game only remembers the last map you picked, so every
other option resets to the rule default each time. The host's defaults are the ones that apply.

| Lobby option | Rule (file) | Default |
|---|---|---|
| Starting cash | `PlayerResources: DefaultCash` (`mods/rv/rules/player.yaml`) | 10000 |
| Explored map | `Shroud: ExploredMapCheckboxEnabled` (`player.yaml`) | True |
| Fog of war | `Shroud: FogCheckboxEnabled` (`player.yaml`) | engine default (on) |
| Crates | `LobbySystemActorConditionCheckbox@CRATES: Enabled` (`world.yaml`) | false |
| Commander's Powers | `ScriptLobbyDropdown@CPMODIFIER: Default` (`world.yaml`) | `earlyend` |
| Tech level, game speed, short game | `MapOptions: TechLevel / GameSpeed / ShortGameCheckboxEnabled` (`world.yaml`) | engine defaults |
| Build radius | `MapBuildRadius: BuildRadiusCheckboxEnabled / AllyBuildRadiusCheckboxEnabled` (`world.yaml`) | engine defaults |

To change a default for yourself, edit that value in your installed copy of the mod. Updates
overwrite it. For a custom map, put the same keys in the map's own rules, which ship with the map.

## Installing the game files

Romanov's Vengeance needs Red Alert 2 **and** Yuri's Revenge files. The in-game content installer
detects:

- Red Alert 2 discs (Allied or Soviet, English)
- the **retail Yuri's Revenge disc** (English), new in this fork (#122)
- The First Decade, The Ultimate Collection (Origin) and Steam installs

Without the GUI, from a source checkout:

```sh
Mod=rv-content ./utility.sh --install-content /path/to/disc-or-install
```

Non-English discs (#48) are not detected yet. Their files work if you copy them by hand into the
content folder (`~/.config/openra/Content/ra2/` on Linux): `ra2.mix`, `language.mix` (from
`INSTALL/Game1.CAB`), `theme.mix`, plus `ra2md.mix`, `langmd.mix` and `thememd.mix` from Yuri's Revenge.

## Linux: the game crashes at start on a Wayland desktop

Older builds can segfault on start under Wayland (NVIDIA or Mesa): the bundled SDL creates its
X11 window through EGL, and EGL picks the wrong platform. This fork's launchers set
`EGL_PLATFORM=x11` automatically. For older builds, start them with `EGL_PLATFORM=x11`.

## Hotkeys don't work / show numbers with a non-Latin keyboard layout (#133)

Fixed in this fork: with Cyrillic, Greek, Hebrew, etc. layouts, hotkeys now use the physical key
position (e.g. the key labelled H on a US keyboard), so default bindings work and rebinding
shows the right key name.

## macOS: the bottom of the screen is cut off in fullscreen (#84, #110)

The engine includes upstream OpenRA's fix for MacBooks with a notch. If you still see it, open the
app's Get Info panel in Finder and enable **Scale to fit below built-in camera**.

## FreeBSD (#111)

There is no FreeBSD package. The game is plain .NET 8 plus SDL2, OpenAL, Lua 5.1 and FreeType, so
building from source on FreeBSD's community .NET port (`make`, then `./launch-game.sh`) should work.
It has not been tested.
