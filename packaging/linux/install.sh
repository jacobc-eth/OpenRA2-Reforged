#!/bin/sh
# OpenRA2 Reforged installer for Linux.
#
#   sh install.sh                     install (or update) and set up the game files
#   sh install.sh --game-dir PATH     ...using the Red Alert 2 / Yuri's Revenge files in PATH
#   sh install.sh --uninstall         remove the game (keeps settings, saves and game files)
#
# Run it next to the downloaded OpenRA2-Reforged-*.AppImage (and SHA256SUMS). It:
#   1. checks the download, copies the AppImage to ~/.local/share/openra2-reforged and keeps the previous version,
#   2. adds "OpenRA2 Reforged" to the application menu and an `openra2-reforged` command,
#   3. works around missing FUSE 2 (AppImages need it; many new distros don't ship it),
#   4. finds your Red Alert 2 + Yuri's Revenge files (Steam, EA App/Origin/The First Decade incl. under Wine,
#      Proton, Lutris, Bottles, Heroic, mounted discs) and copies what the game needs, so it starts straight
#      into the main menu.
# Nothing is installed system-wide; no root password is needed.
set -u

APP_ID=openra2-reforged
NAME="OpenRA2 Reforged"
DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
DEST="$DATA/$APP_ID"
BIN="$HOME/.local/bin"
CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}/openra"
HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)

say() { printf '%s\n' "$*"; }
step() { printf '\n==> %s\n' "$*"; }
die() { printf '\nError: %s\n' "$*" >&2; exit 1; }

GAME_DIR=""
case "${1:-}" in
	--uninstall)
		rm -f "$BIN/$APP_ID" "$DATA/applications/$APP_ID.desktop" "$DATA/icons/hicolor/256x256/apps/$APP_ID.png"
		rm -rf "$DEST"
		command -v update-desktop-database > /dev/null && update-desktop-database "$DATA/applications" 2> /dev/null
		say "$NAME removed. Settings, replays and game files stay in $CONFIG (delete that folder to remove them too)."
		exit 0 ;;
	--game-dir)
		[ -n "${2:-}" ] || die "--game-dir needs a folder"
		GAME_DIR=$(cd -- "$2" 2> /dev/null && pwd) || die "no such folder: $2" ;;
	--help|-h)
		sed -n '2,17p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
	"") ;;
	*) die "unknown option $1 (see --help)" ;;
esac

# --- 1. The AppImage -------------------------------------------------------------------------------------------
step "Checking the download"
APPIMAGE=$(ls -t "$HERE"/OpenRA2-Reforged-*-x86_64.AppImage 2> /dev/null | head -n 1)
[ -n "$APPIMAGE" ] || die "OpenRA2-Reforged-<version>-x86_64.AppImage not found next to this script ($HERE).
Download it from the release page into the same folder and run this again."
FILE=$(basename "$APPIMAGE")
VERSION=${FILE#OpenRA2-Reforged-}; VERSION=${VERSION%-x86_64.AppImage}

if [ -f "$HERE/SHA256SUMS" ] && grep -q "$FILE" "$HERE/SHA256SUMS"; then
	(cd "$HERE" && grep "$FILE" SHA256SUMS | sha256sum -c - > /dev/null 2>&1) || die "$FILE is damaged or incomplete
(checksum mismatch). Download it again."
	say "$FILE: checksum OK"
else
	say "$FILE: no SHA256SUMS next to it, skipping the checksum check"
fi

[ "$(uname -m)" = "x86_64" ] || die "this build is for x86_64 (64-bit Intel/AMD) PCs; this one is $(uname -m)."

step "Installing $NAME $VERSION"
mkdir -p "$DEST" "$BIN"
if [ "$APPIMAGE" != "$DEST/$FILE" ]; then
	cp -f "$APPIMAGE" "$DEST/$FILE.part" && mv -f "$DEST/$FILE.part" "$DEST/$FILE" || die "could not copy to $DEST"
fi
chmod +x "$DEST/$FILE"
# Keep the version being replaced (for rollback), drop anything older.
PREVIOUS=$(readlink "$DEST/current.AppImage" 2> /dev/null || true)
ln -sfn "$FILE" "$DEST/current.AppImage"
for old in "$DEST"/OpenRA2-Reforged-*-x86_64.AppImage; do
	b=$(basename "$old")
	[ "$b" = "$FILE" ] || [ "$b" = "$(basename "${PREVIOUS:-none}")" ] || rm -f "$old"
done
say "Installed to $DEST/$FILE"

# AppImages need FUSE 2 (libfuse.so.2). Without it, run them unpacked instead (slower first start, same game).
FUSE_ENV=""
if ! { ldconfig -p 2> /dev/null | grep -q 'libfuse\.so\.2'; } && [ ! -e /usr/lib/libfuse.so.2 ] && [ ! -e /usr/lib64/libfuse.so.2 ] \
		&& [ ! -e /usr/lib/x86_64-linux-gnu/libfuse.so.2 ]; then
	FUSE_ENV="APPIMAGE_EXTRACT_AND_RUN=1"
	say "FUSE 2 isn't installed: the game will start without it (installing your distro's fuse2/libfuse2 package
makes startup faster)."
fi

cat > "$BIN/$APP_ID" << EOF
#!/bin/sh
# $NAME launcher (written by install.sh; reinstall to update).
exec env $FUSE_ENV "$DEST/current.AppImage" "\$@"
EOF
chmod +x "$BIN/$APP_ID"

# Menu entry and icon (from inside the AppImage).
ICON="$DATA/icons/hicolor/256x256/apps/$APP_ID.png"
mkdir -p "$(dirname "$ICON")" "$DATA/applications"
TMP=$(mktemp -d)
(cd "$TMP" && env $FUSE_ENV "$DEST/$FILE" --appimage-extract '*.png' > /dev/null 2>&1 || \
	"$DEST/$FILE" --appimage-extract '*.png' > /dev/null 2>&1)
PNG=$(ls -S "$TMP"/squashfs-root/*.png "$TMP"/squashfs-root/usr/share/icons/hicolor/*/apps/*.png 2> /dev/null | head -n 1)
[ -n "$PNG" ] && cp -f "$PNG" "$ICON"
rm -rf "$TMP"
cat > "$DATA/applications/$APP_ID.desktop" << EOF
[Desktop Entry]
Type=Application
Name=$NAME
GenericName=Real-time strategy game
Comment=Red Alert 2 and Yuri's Revenge on OpenRA, with the original campaign
Exec=$BIN/$APP_ID
Icon=$APP_ID
Terminal=false
Categories=Game;StrategyGame;
StartupWMClass=openra-rv-$VERSION
EOF
command -v update-desktop-database > /dev/null && update-desktop-database "$DATA/applications" 2> /dev/null
say "Added \"$NAME\" to your application menu"
case ":$PATH:" in *":$BIN:"*) ;; *) say "(Add $BIN to your PATH to start it with the command $APP_ID.)" ;; esac

# --- 2. Game files -----------------------------------------------------------------------------------------------
step "Looking for your Red Alert 2 and Yuri's Revenge files"
mkdir -p "$CONFIG"
if [ -n "$GAME_DIR" ]; then
	# Remember it: the in-game content installer looks there too.
	printf '%s\n' "$GAME_DIR" > "$CONFIG/ra2-game-dir"
	say "Using $GAME_DIR"
fi
say "(This searches Steam, Wine/Proton/Lutris/Bottles/Heroic prefixes and mounted drives; it can take a minute.)"
OUT=$(env $FUSE_ENV "$DEST/current.AppImage" --utility --install-content auto 2>&1)
RC=$?
printf '%s\n' "$OUT" | grep -E '^(Found|Installed|No game files)' | sed 's/^/  /'

have() { printf '%s\n' "$OUT" | grep -q "\[x\] $1"; }
step "Done"
if [ $RC -eq 0 ] && have "ra2 " && have "yr "; then
	say "The game files are installed. Start $NAME from your application menu."
	missing=""
	have ra2-allied-campaign || missing="$missing maps01.mix"
	have ra2-soviet-campaign || missing="$missing maps02.mix"
	have ra2-allied-movies || missing="$missing movies01.mix"
	have ra2-soviet-movies || missing="$missing movies02.mix"
	if [ -n "$missing" ]; then
		say "
Optional, not found:$missing
  maps01/02.mix add the Allied/Soviet campaigns, movies01/02.mix their cutscenes. Some digital editions don't
  include the movies. Copy them from your Red Alert 2 discs or install into $CONFIG/Content/ra2/,
  or use Manage Content in the game's main menu with a disc inserted."
	fi
else
	say "$NAME is installed, but your Red Alert 2 + Yuri's Revenge files weren't found. You need your own copy
(Steam: \"Command & Conquer Red Alert 2 and Yuri's Revenge\", the EA App / Origin \"C&C The Ultimate Collection\",
The First Decade, or the original discs). Then either:
  - run again pointing at the game folder (the one with ra2.mix and ra2md.mix):
      sh install.sh --game-dir \"/path/to/Command and Conquer Red Alert II\"
  - or start the game and follow its content installer (it can also read mounted discs)."
	exit 2
fi
