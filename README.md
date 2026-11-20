**Playing this build on Linux:** see [docs/INSTALL-LINUX.md](docs/INSTALL-LINUX.md).

# Red Alert 2: Romanov's Vengeance

Romanov's Vengeance is a 3rd party [OpenRA](http://www.openra.net) mod based on OpenRA [Red Alert 2](http://www.github.com/OpenRA/ra2) mod. It aims to create a Red Alert 2 with balanced multiplayer experience, improvements that comes from OpenRA and other improvements from more modern Command & Conquer games. A custom campaign is also being planned, but not much of a work is done on it yet.

Please note that mod is still under developement, even the playtest versions are susceptible to bugs. There are still a few features from the original game that are still missing, there are seveal placeholder artwork and new stuff and balancing are always subject to change.

Installing the mod is done the same way as another [OpenRAModSDK](http://www.github.com/OpenRA/OpenRAModSDK) mod.

You can join our Discord server [here](https://discord.gg/SrvArjQ).

You can also follow the developement on [our ModDB Page](https://www.moddb.com/mods/romanovs-vengeance).

## About this fork

This is a stabilization fork of [MustaphaTR/Romanovs-Vengeance](https://github.com/MustaphaTR/Romanovs-Vengeance)
(GPLv3). It fixes crashes, desyncs and other open issues of the upstream project and builds against a matching
engine fork. Fixes are also offered upstream. See [docs/FAQ.md](docs/FAQ.md) for common questions (default lobby
settings, installing from discs, keyboard layouts, Linux/macOS display problems).

Development:

```sh
make                         # fetch/build engine and mod
make test                    # rules, maps and lints
make unittest                # NUnit tests (OpenRA.Mods.RA2.Test)
make integrationtest         # scripted scenarios played offscreen (needs installed RA2/YR content)
tests/soak/run.sh -m 10 all  # AI-vs-AI soak games on every map

```
