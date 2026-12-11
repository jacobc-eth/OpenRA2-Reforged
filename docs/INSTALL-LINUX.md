# Installing OpenRA2 Reforged on Linux

You need a 64-bit Linux PC and your own copy of **Red Alert 2 + Yuri's Revenge** (Steam, the EA App / Origin
"C&C The Ultimate Collection", The First Decade, or the original discs). The game itself is one file; the
installer script does the rest.

## Install (about two minutes)

1. From the latest release (GitHub → Releases → newest `stable-...`), download these three files **into the same
   folder** (e.g. Downloads):
   - `OpenRA2-Reforged-<version>-x86_64.AppImage`
   - `install.sh`
   - `SHA256SUMS`
2. Open a terminal in that folder and run:
   ```sh
   sh install.sh
   ```
3. Start **OpenRA2 Reforged** from your application menu.

The installer:

- checks the download and installs the game into `~/.local/share/openra2-reforged` (no root password, nothing
  system-wide), keeping the previous version when you update;
- adds it to your application menu and as the command `openra2-reforged`;
- works around a missing FUSE 2 (which AppImages normally need) automatically;
- finds your Red Alert 2 + Yuri's Revenge files and copies what the game needs into `~/.config/openra/Content/ra2`.
  It looks in Steam libraries (also Proton prefixes), Wine prefixes (plain Wine, Lutris, Bottles, Heroic,
  PlayOnLinux: where the EA App / Origin installs end up on Linux), mounted drives and `~/Games`.

To **update**, download the new AppImage next to `install.sh` and run `sh install.sh` again.
To **uninstall**: `sh install.sh --uninstall` (your settings, replays and game files stay in `~/.config/openra`).

## If your game files aren't found

The installer tells you. Point it at the folder that contains `ra2.mix` and `ra2md.mix`:

```sh
sh install.sh --game-dir "/path/to/Command and Conquer Red Alert II"
```

The folder is remembered, so the game's own content screen (Manage Content in the main menu) finds it later too.
With discs, insert or mount them and use the content screen's disc option; it reads all three discs (Allied,
Soviet, Yuri's Revenge). Copying the files into `~/.config/openra/Content/ra2/` by hand also works.

## The original campaign

Singleplayer → **Missions** has all 24 original Red Alert 2 missions (Allied and Soviet 1-12). They are converted
from your own game files when the game starts, so they need, besides the base game:

| File | What it adds | Where it is |
|---|---|---|
| `maps01.mix` | Allied missions | digital editions' game folder; RA2 Allied disc |
| `maps02.mix` | Soviet missions | digital editions' game folder; RA2 Soviet disc |
| `movies01.mix` | Allied cutscenes | Allied disc; some digital editions only have placeholders |
| `movies02.mix` | Soviet cutscenes | Soviet disc; some digital editions only have placeholders |

The installer copies whichever are present and says which are missing. Missions work without the movies.
The Missions button stays greyed out until a maps file is installed.

## Playing together

- Everyone must run the **same release**; the lobby refuses a different version.
- The host needs TCP and UDP port **1234** open (e.g. `sudo ufw allow 1234`), or play a LAN game.

## Troubleshooting

| Problem | Fix |
|---|---|
| Nothing happens / it closes right away | Start `openra2-reforged` in a terminal to see the error. Logs: `~/.config/openra/Logs/`. |
| "FUSE" / `libfuse.so.2` error when starting the AppImage directly | Use the installer (it works around it), or install your distro's `fuse2`/`libfuse2` package. |
| Game files not found | `sh install.sh --game-dir /path/to/game/folder` (see above). |
| Missions button greyed out | `maps01.mix`/`maps02.mix` are missing, see "The original campaign". |
| Black screen or crash on Wayland | The game already forces X11/XWayland; make sure XWayland is installed. |

It runs next to any other OpenRA you have and shares its settings folder (`~/.config/openra`), so game files you
installed for another RA2-based OpenRA mod are reused.
