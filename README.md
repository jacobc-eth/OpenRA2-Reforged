**Playing on Linux:** download the AppImage, `install.sh` and `SHA256SUMS` from the latest release into one folder and run `sh install.sh`; details in [docs/INSTALL-LINUX.md](docs/INSTALL-LINUX.md).

# OpenRA2 Reforged

OpenRA2 Reforged is a fork of [Romanov's Vengeance](https://github.com/MustaphaTR/Romanovs-Vengeance) by MustaphaTR
and contributors, a 3rd party [OpenRA](http://www.openra.net) mod based on OpenRA's
[Red Alert 2](http://www.github.com/OpenRA/ra2) mod. It keeps Romanov's Vengeance's gameplay, fixes crashes and desyncs
against a matching engine fork, and adds the original Red Alert 2 campaign (Allied and Soviet missions 1-12),
converted at startup from the player's own game files. No EA game data is distributed; you need Red Alert 2 and
Yuri's Revenge.

It is a beta: expect bugs, balance changes and missing features.

## About this fork

OpenRA2 Reforged started as a stabilization fork of [MustaphaTR/Romanovs-Vengeance](https://github.com/MustaphaTR/Romanovs-Vengeance)
(GPLv3). It fixes crashes, desyncs and other open issues of the upstream project and builds against a matching
engine fork. The internal mod id stays `rv`, so settings, maps and replays carry over. See [docs/FAQ.md](docs/FAQ.md) for common questions (default lobby
settings, installing from discs, keyboard layouts, Linux/macOS display problems).

Development:

```sh
make                         # fetch/build engine and mod
make test                    # rules, maps and lints
make unittest                # NUnit tests (OpenRA.Mods.RA2.Test)
make integrationtest         # scripted scenarios played offscreen (needs installed RA2/YR content)
tests/soak/run.sh -m 10 all  # AI-vs-AI soak games on every map

```
