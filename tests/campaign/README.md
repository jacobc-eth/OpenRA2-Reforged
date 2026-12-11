# Campaign mission tests

Scripted checks for the original Red Alert 2 missions that the mod converts from the player's
game files at startup (`mods/rv/campaign/ra2/`, `ImportRA2MissionCommand`).

```sh
make                                   # build first
tests/campaign/run.sh                  # every scenario
tests/campaign/run.sh allied-01-win-path
RV_TEST_DIFFICULTY=hard tests/campaign/run.sh soviet-01-win-path
```

Requirements: everything `tests/integration` needs, plus the campaign maps: `maps01.mix` (Allied
disc) and/or `maps02.mix` (Soviet disc) in `Content/ra2` (content packages
`ra2-allied-campaign` / `ra2-soviet-campaign`).

## How it works

1. `run.sh` converts the missions into a throwaway support dir with
   `./utility.sh --import-ra2-missions <dir>`.
2. It copies `harness.lua` and the scenario's `test.lua` into the mission folder and appends them
   to the mission's `Scripts`, so they load after the mission script. The harness wraps the
   mission's `WorldLoaded`/`Tick` and then calls `RVTest.Setup()` / `RVTest.OnTick(t)`.
3. Optional `rules.yaml` in the scenario is added to the map's rules (e.g. to make Tanya
   invulnerable so a win-path test checks logic, not combat).
4. The game runs offscreen at `ludicrous` speed (`RV_TEST_SPEED`) until the test prints
   `RVTEST PASS` or `RVTEST FAIL`. The mission's `import.stamp` is kept, so the game does not
   regenerate (and wipe) the patched folder when it starts.

Tests can read the mission's globals (`Tanya`, `FortObjective`, `PentagonDestroyed`, ...) and
`RA2Data` (waypoints, cell tags, tagged actors, exported strings). Helpers: `RVTest.After`,
`RVTest.WaitFor(what, timeout, cond, fn)`, `RVTest.Expect`, `RVTest.EnterCellTag(trigger, owner)`.

## Scenarios

- `allied-01-win-path`, `soviet-01-win-path`: every objective appears, completes and leads to a win;
  the reinforcement/story triggers fire.
- `allied-01-defeat`, `soviet-01-defeat`: the loss conditions end the mission.
- `allied-01-balance`: the Dreadnoughts take at least 150 s to destroy the Statue of Liberty and
  Tanya can sink a Dreadnought alone within 90 s (the mission's timer and its intended solution).
- `*-ai-production` (Allied/Soviet 01): the enemy AI really builds units at its factories.
- Allied 02/03 and Soviet 02/03 each have `-win-path`, defeat scenarios (`-defeat`, `-defeat-chapel`,
  `-defeat-wiped`, `-lab-destroyed`, `-all-lost`) and a `-balance` measurement of the fight the mission hinges on
  (Tanya vs. the Academy flak, the opening Soviet waves in Washington, the Hostile Shore landing, the Psychic
  Beacon defence).
- `soviet-01-bridges`: high bridges carry traffic; the one broken at the start blocks a tank until its
  sections are restored.
- `dialogue-ducking`: mission speech queues and finishes (runs without the mission script). Its sound
  levels are measured by `audio/ducking.sh` (below).

Screenshots: `RVTest.Screenshot(name, pos)` grabs the offscreen screen into `RV_TEST_SHOTS` (default:
the run's support dir). Use `RV_TEST_SPEED=default` or `slowest` so the scene is still there ~2 s later.

## UI checks (`ui/`)

Orders Lua can't issue are checked by clicking the real UI offscreen. `ui/hut-repair.sh` builds a small
XTest clicker (`ui/xclick.c`, needs gcc and the libX11/libXtst headers), runs `ui/hut-repair`, selects
the Engineer it spawns next to the Soviet 01 bridge hut and right-clicks the hut; the scenario passes
when the bridge is repaired. `ui/airport-capture.sh` does the same for the Soviet 01 airport, whose yard
uses RA2 tunnel-floor tiles the mod's tileset marks impassable (the importer's `TerrainOverride` restores
them). Not part of `run.sh`'s default set. `xclick X Y 0` only moves the pointer (for cursor screenshots).

## Audio checks (`audio/`)

`audio/ducking.sh` plays `dialogue-ducking` with sound on, records the mix through OpenAL Soft's wave
writer (`RV_TEST_AUDIO=out.wav`, see `run.sh`) and measures it: a dialogue line must be at least 3 dB
louder than the same file played as a plain sound, the other sounds must drop by at least 10 dB while it
plays, and the line must end up at least 6 dB above the combat noise (plain speech sits ~15 dB below it).
Needs ffmpeg and numpy. `RV_TEST_ARGS` passes extra launch arguments (it uses `Sound.MusicVolume=0`).
