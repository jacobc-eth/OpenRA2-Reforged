# Ruleset overlays (Classic RA2 / Classic Yuri's Revenge)

`gen_rulesets.py` writes `mods/rv/rules/rulesets.yaml` and `mods/rv/weapons/classic.yaml`, the overlays behind
the lobby option **Ruleset** (Romanov's Vengeance / Classic Red Alert 2 / Classic Yuri's Revenge). Re-run it
after changing units or weapons in `mods/rv/rules` / `mods/rv/weapons`:

```sh
git clone --depth 1 https://github.com/OpenRA/ra2.git /tmp/openra-ra2
python3 tools/rulesets/gen_rulesets.py mods/rv /tmp/openra-ra2/mods/ra2 RULES.INI RULESMD.INI --report /tmp/report.txt
make test
```

- Classic RA2 numbers come from OpenRA's official Red Alert 2 mod (GPLv3). Units it lacks (V3 Launcher,
  Dreadnought), the unit lists and Yuri's Revenge's changes come from RA2's `rules.ini` and YR's `rulesmd.ini`
  (extract them from your own game with `./utility.sh --extract rules.ini rulesmd.ini`; they are not part of
  the repository), converted the way the official mod converts them (`ini_rules.py`).
- How a classic stat is applied (the "approximate" part): hit points through a DamageMultiplier, speed/sight
  through multipliers, cost/build time through prerequisite-based multipliers, armour and weapons exactly
  (conditional Armor/Armament copies with classic weapons that inherit RV's visuals). Everything else
  (abilities, projectiles, AI, RV mechanics without a counterpart) stays Romanov's Vengeance's.
- Units the classic game didn't have are hidden through prerequisites granted per faction
  (`LobbyOptionFactionPrerequisite` in `rules/player.yaml`). RV's extra countries play as generic members of
  their side; the Baku Pact keeps its units; in Classic RA2 the Psi-Corps uses Yuri's Revenge's rules.
- `--report` lists what could not be expressed (weapons without a damage warhead, etc.).
