# Integration tests

Scripted scenarios played in the real game (offscreen) to reproduce and guard against
engine/mod bugs that unit tests can't reach: world, actor-map and spawner state.

```sh
make                              # build engine + mod first
tests/integration/run.sh          # every scenario
tests/integration/run.sh smoke    # one scenario
```

Requirements: installed RA2 + Yuri's Revenge content (default `~/.config/openra/Content`,
override with `RV_CONTENT_DIR`), `xvfb-run` and Mesa. The game runs on Xvfb with Mesa's
software renderer in a throwaway support dir, so your own settings, maps and logs are not
touched. `RV_TEST_VISIBLE=1` shows the game on your display, and `RV_TEST_KEEP=1` keeps the
logs of passing runs. The exit status is the number of failed scenarios.

## Layout

- `base/`: the shared test map (terrain from *Billy Middlewins*): one human slot (`Multi0`,
  America) and a non-playable `Enemy` (Russia), no spawns, no win conditions. `harness.lua`
  provides `RVTest.Pass/Fail/Log/ActorsOfType` and calls the scenario's `RVTest.Setup()` and
  `RVTest.OnTick(t)`.
- `scenarios/<name>/test.lua`: the scenario. It must end with `RVTest.Pass` or `RVTest.Fail`.
- `scenarios/<name>/rules.yaml` (optional): rule overrides for the scenario.
- `scenarios/<name>/map-visibility` (optional): replaces the map's `Visibility` (e.g. `Lobby` to
  play it as a skirmish map, where defeated players become spectators).

A scenario passes only if it reports PASS **and** the engine logged no exception.

## Writing scenarios

- A regression scenario must fail on the unfixed code. Check this once by reverting the fix
  (see the commit messages for how each one was verified).
- RA2 maps are isometric, so hand-written `CPos` values can be off the map. Use known cells
  (e.g. next to the base map's oil derricks, as `missile-double-launch` does) or
  `Map.RandomCell()`.
- Lua returns a fresh wrapper per call for the same actor. Key tables by `tostring(actor)`.
- `actor.Destroy()` queues `RemoveSelf` after current activities. Call `actor.Stop()` first
  to remove an actor immediately.
- Lua is 5.1: no `//` operator, so use `math.floor`.
