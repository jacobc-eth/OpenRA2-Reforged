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
