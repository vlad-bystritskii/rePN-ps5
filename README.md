<div align="center">

# rePN-ps5

**Psychonauts (2005) as a native PlayStation 5 homebrew app**

[Русский](README.ru.md) · [Status](#status) · [Controls](#controls) · [Building](#building) · [Credits](#credits)

![Raz and Oleander in Basic Braining](screenshots/basic-braining.jpg)

</div>

rePN-ps5 is an unofficial static recompilation port. The Linux version of Psychonauts from Steam is translated to C, then compiled for the PS5 together with a small runtime that stands in for Linux, OpenGL and SDL. It is not an emulator and it does not stream from a PC.

It is based on [PsychoSW](https://github.com/i3sey/PsychoSW), the Nintendo Switch port by i3sey.

> [!WARNING]
> **The port has not been run on a real PS5 yet.** It builds and packages for the console, but everything marked as tested below was tested with the same code on a PC.

> [!IMPORTANT]
> There are no game files here, and no translated game code. You need your own copy of [Psychonauts on Steam](https://store.steampowered.com/app/3830/Psychonauts/).

## Screenshots

Taken from the PC build of this port, with the optional Russian text.

| | |
|:---:|:---:|
| ![Main menu](screenshots/main-menu.jpg) | ![Whispering Rock camp](screenshots/camp.jpg) |
| Main menu | Whispering Rock |
| ![PlayStation button prompt](screenshots/button-prompts.jpg) | ![Basic Braining](screenshots/basic-braining.jpg) |
| PlayStation button prompts | Basic Braining |

## Features

- **DualSense support:** PlayStation button prompts, rumble, and trigger resistance on L2 and R2.
- **Settings by gamepad:** the mouse-only settings pages can be used with the stick.
- **60 FPS limit:** the game's physics is tied to the frame rate, so the port never runs faster.
- **1080p rendering**, scaled to 4K output by the console.
- **HD mods:** replacement textures and cutscenes load from a `mods` folder, original files stay as they are.
- **Russian text by Buka** as an optional extra. You supply the files.
- **Fixes over the original recompilation:** a heap bug that crashed Waterloo World on every load, a crash after about an hour of play, missing subtitles in prerendered cutscenes, and ground that vanished after explosions.

## Status

| What | On PC | On PS5 |
|---|---|---|
| Build | ✅ | ✅ |
| All 49 levels load | ✅ | not tested |
| Autosave, manual save, load | ✅ | not tested |
| Cutscene playback with sound | ✅ | not tested |
| Playing with a DualSense Edge | ✅ | not tested |
| Settings menu by gamepad | ✅ pages open, sliders not checked | not tested |
| Rumble and adaptive triggers | not confirmed | not tested |
| Full playthrough | not done | not done |

## Controls

| Button | Action |
|---|---|
| ✕ | Jump, confirm |
| □ | Attack |
| ○ | Cancel |
| △ | Use, pick up |
| L1 | Lock on |
| R1 / L2 / R2 | Psi powers 1 / 2 / 3 |
| L3 | Stats |
| R3 | First-person view |
| Touchpad | Choose psi powers |
| Options | Journal and pause |

To turn off trigger resistance, set `adaptive_triggers=0` in `RecompSettings.ini`.

## Building

You build the port yourself from your own copy of the game: a ready-made app would contain Psychonauts code, so there isn't one to download. One script does everything.

You need:

- x86-64 Ubuntu 24.04. On Windows, install it with `wsl --install Ubuntu-24.04`.
- About 15 GB of free space on the Linux disk, and an internet connection.
- The Linux version of Psychonauts from Steam.

### 1. Get the game

On Linux, install Psychonauts in Steam as the native version, without Proton. On Windows, Steam installs the wrong version, so download the Linux one with [SteamCMD](https://developer.valvesoftware.com/wiki/SteamCMD):

```text
steamcmd +@sSteamCmdForcePlatformType linux +force_install_dir C:\psychonauts-linux +login YOUR_STEAM_NAME +app_update 3830 validate +quit
```

In WSL that folder is `/mnt/c/psychonauts-linux`. The script checks that the version is right and never changes the game folder.

### 2. Build

Keep the project on the Linux disk, for example in your home folder.

```bash
./build-ps5.sh /path/to/psychonauts-linux
```

The first build took about 6 minutes on a 20-thread PC.

If packages are missing, the script stops and prints the `apt-get` command to install them. If it stops on an error, fix the cause and run it again: finished steps are skipped. Downloads and build files go to `~/ps5`; set `PS5_PARENT` to use another folder.

### 3. Copy to the console

The result is a `PPSA98128` folder with the app and your game files, about 5 GB. Copy all of it to `/data/homebrew/` on a console that can run homebrew. Don't share the folder, because it contains the game.

Each launch writes its own log to `PPSA98128/data/logs`. If something breaks, attach the newest one to an [issue](https://github.com/vlad-bystritskii/rePN-ps5/issues). To have the console send logs to a PC on your home network, put the PC's address in `PPSA98128/data/log-server.txt` and run `tools/pc/log-server.ps1` on the PC. Without that file nothing is sent.

### HD mods

Put replacement files in `PPSA98128/game/mods`: textures in `mods/textures`, with the same paths as in the game, and cutscenes in `mods/cutscenes`. The [Shibanauts HD Mod](https://www.nexusmods.com/psychonauts/mods/21) was tested this way on a PC. It has not been tried on a PS5, where it may need too much memory, so start without it.

### Playing on a PC

This is handy for testing without a console. The packages to install are listed at the top of the first script. It adds PlayStation button icons to the game folder, so use a copy of the game in `~/psy/game`.

```bash
tools/pc/setup-and-build.sh ~/psy/game   # translate the game and build
tools/pc/play.sh                         # play in a window: 720p, 1080p, 1440p or 4k
```

### Russian text

Download the text-only archive from [Trup's guide](https://steamcommunity.com/sharedfiles/filedetails/?id=1563292349), then run this before building, on a copy of the game:

```bash
tools/pc/install-russian.sh /path/to/text_only.zip /path/to/copy
```

The port turns it on by itself. Voices stay in English.

## How it works

```text
Psychonauts (Linux, x86)
   └─ tools/recomp/lift.py ──► C code, generated locally
                                 └─ src/runtime ──► memory, scripts, input, sound, OpenGL
                                                      ├─ PC:  system OpenGL and SDL2
                                                      └─ PS5: Mesa Zink ► RADV, SDL2, OpenAL Soft, FFmpeg
```

| Folder | Contents |
|---|---|
| `src/runtime` | Runtime shared by all platforms |
| `ps5` | PS5 startup code, video driver, patches and build scripts |
| `tools/pc` | PC build, play and test scripts |
| `tools/recomp` | Translator from the game's executable to C |

Working notes are in [AGENTS.md](AGENTS.md) and [PS5.md](PS5.md), in Russian. The Switch scripts from PsychoSW are still in `tools`; for Switch instructions and releases, go to [the original project](https://github.com/i3sey/PsychoSW).

## Credits

- [PsychoSW](https://github.com/i3sey/PsychoSW) by i3sey: the recompilation and runtime this port is built on
- [PS5_Vulkan and PS5_VulkanTemplate](https://github.com/mihawk-99) by mihawk-99: Vulkan driver and SDK for the PS5
- [xash3d-ps5](https://github.com/GordonProsperoMan/xash3d-ps5): the recipe and patch for Mesa Zink
- [ps5-payload-dev](https://github.com/ps5-payload-dev): the SDL2 fork for the PS5
- [Mesa](https://www.mesa3d.org), [OpenAL Soft](https://github.com/kcat/openal-soft) and [FFmpeg](https://ffmpeg.org)

## License

The original code in this repository is under the [MIT license](LICENSE). `ps5/tools/build-zink.sh`, `ps5/tools/link-title.sh` and `ps5/patches/ps5-mesa-zink.patch` are based on xash3d-ps5 and are under [GPL-3.0-or-later](LICENSES/GPL-3.0-or-later.txt). Patched and linked libraries keep their own licenses, see [THIRD_PARTY.md](THIRD_PARTY.md).

Psychonauts belongs to Double Fine Productions and its rights holders. This is a fan project. It is not affiliated with or endorsed by Double Fine or Sony Interactive Entertainment.
