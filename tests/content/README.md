# Content installation tests

`detect.sh` builds fake game installs from your real content files in throwaway home folders (an EA App install
in a Lutris Wine prefix, an Origin install in a Steam Proton prefix, a folder named in `ra2-game-dir`, nothing at
all) and checks what `./utility.sh --install-content auto` finds and installs, including that placeholder movie
archives are skipped. Needs the RA2 + YR content in `~/.config/openra/Content/ra2`. Exit status = failures.
