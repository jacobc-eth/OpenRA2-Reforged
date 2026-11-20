# Installing Romanov's Vengeance (jacobc-eth build) on Linux

This build is a self-contained AppImage: OpenRA engine, .NET runtime and the mod in one file. It does not
replace or modify an OpenRA you already have installed; it runs next to it and shares the usual OpenRA
settings folder (`~/.config/openra`), so game files you installed for another OpenRA mod are reused.

## 1. Download

From the latest release on GitHub (Releases → newest `stable-...`), download:

- `Romanovs.Vengeance-<version>-x86_64.AppImage`
- `SHA256SUMS`

Check and make it executable:

```sh
sha256sum -c SHA256SUMS
chmod +x Romanovs.Vengeance-*-x86_64.AppImage
```

## 2. Run

```sh
./Romanovs.Vengeance-*-x86_64.AppImage
```

- AppImages need FUSE 2. If it fails with a FUSE/`libfuse.so.2` error, install your distro's `fuse2`/`libfuse2`
  package, or run it with `--appimage-extract-and-run` instead.
- Wayland desktops are fine (the launcher forces X11/XWayland where needed).

## 3. Game files (required, one time)

Romanov's Vengeance needs **Red Alert 2 and Yuri's Revenge** files, which can't be distributed. On first start
the game opens its content installer. Use **one** of:

- Your RA2 discs (Allied or Soviet) and the Yuri's Revenge disc: mount/insert them and choose "Install from Disc".
- An installed copy of The Ultimate Collection (Steam or EA App/Origin) or The First Decade: "Install from
  Disc/Folder" detects it.

The files end up in `~/.config/openra/Content/ra2/` (`ra2.mix`, `language.mix`, `ra2md.mix`, `langmd.mix`, and
optionally the music `theme.mix`, `thememd.mix`). If you already have RV's content from an earlier RV
install, it is reused automatically.

## 4. Original campaign missions (optional)

Singleplayer → Missions plays the original RA2 missions ported so far (Allied 01-03, Soviet 01-03). They are
converted from **your** RA2 files when the game starts, so they need:

| File | Where it comes from | What it adds |
|---|---|---|
| `maps01.mix` | RA2 **Allied** disc | Allied missions |
| `maps02.mix` | RA2 **Soviet** disc | Soviet missions |
| `movies01.mix` | RA2 **Allied** disc | Allied cutscenes |
| `movies02.mix` | RA2 **Soviet** disc | Soviet cutscenes |

With the discs, "Manage Content" in the main menu offers them as "Red Alert 2 Allied/Soviet Campaign
Maps/Movies". Digital versions aren't detected for these yet: copy the four files from the RA2 install folder
into `~/.config/openra/Content/ra2/` by hand. The Missions button stays greyed out until a maps file is there.

## 5. Playing together

- Both players must run the **same release** (same AppImage version); otherwise the server refuses the
  connection or the game desyncs.
- The host needs TCP and UDP port **1234** open in the firewall (e.g. `sudo ufw allow 1234`), or both players
  use a direct LAN game.
