# <img src="docs/images/icon.png" width="48" align="absmiddle" alt=""> BlueBubbles Move

**Moving your BlueBubbles server to another Mac? Don't want to set it all up again?**

BlueBubbles Move is a small Mac app that moves your server for you. Open it on both Macs, type
a code, and it brings over your settings, password and notifications, then switches from the
old Mac to the new one.

[![Download for Mac](https://img.shields.io/github/v/release/salmonroe17/bluebubbles-move?style=for-the-badge&label=Download%20for%20Mac&color=5db2f2&cacheSeconds=300)](https://github.com/salmonroe17/bluebubbles-move/releases/latest/download/BlueBubbles-Move.zip)

![The first screen: Which Mac is this? The old Mac, or the new Mac](docs/images/choose.png)

## <img src="docs/images/icons/move.svg" width="32" align="absmiddle" alt=""> Connect your two Macs

The old Mac shows a code. Type it on the new one, and your settings come across over your own
network.

![The old Mac showing a 12-character code](docs/images/code.png)

- **Nothing to copy by hand:** no files, keys or passwords to move yourself.
- **The old Mac keeps working** until the new one is ready.

## <img src="docs/images/icons/setup.svg" width="32" align="absmiddle" alt=""> Set up the new Mac

It downloads BlueBubbles, checks the download is the real one, installs it and puts your
settings in place. It also stops the Mac sleeping and restarts it after a power cut.

![Choosing between ngrok and your own address, because Cloudflare needs a newer macOS](docs/images/connection.png)

- **It checks what your Mac can run.** Cloudflare needs macOS 15 and zrok needs macOS 14. On an
  older Mac, you choose ngrok or your own address instead.
- **Three things are yours to do:** sign in to Messages, turn on Full Disk Access for
  BlueBubbles, and turn on Text Message Forwarding on your iPhone. The app opens the right
  places on the Mac.

![The list of things to do yourself, with the first one ticked](docs/images/yours.png)

## <img src="docs/images/icons/switch.svg" width="32" align="absmiddle" alt=""> Switch over in one click

It stops BlueBubbles on the old Mac, starts it on the new one, and checks that it really works.

![BlueBubbles has moved, with four checks passed](docs/images/done.png)

- The server is running and your password works.
- It can read your messages.
- It has an address that answers.
- Your notification setup came across.

If something isn't right, it says what to fix.

## <img src="docs/images/icons/back.svg" width="32" align="absmiddle" alt=""> Change your mind

**Go back to the old Mac** stops the new server and starts the old one again. Nothing is deleted
on the old Mac, and any BlueBubbles settings already on the new one are kept beside the new ones.

## <img src="docs/images/icons/lock.svg" width="32" align="absmiddle" alt=""> Your settings stay private

They go straight from one Mac to the other, encrypted with the code on the screen. The code is
new each time you open the app, and nothing is sent to anyone else.

## Installing

You need macOS 12 or later on both Macs, with an Intel or Apple chip. Download the app on
each Mac, or once and AirDrop the zip to the other.

Open the zip on each Mac. The first time, macOS says it can't check the app, because it isn't
signed with a paid developer certificate:

- **macOS 12 to 14:** right-click the app, choose **Open**, then **Open** again.
- **macOS 15 or later:** open System Settings > Privacy & Security, scroll down and choose
  **Open Anyway**.

## Good to know

- Both Macs need to be on the same network. If they can't see each other, use the
  [scripts](scripts) instead, which move the settings in an encrypted file.
- Your devices are offline for a minute or two while it switches.
- Private API comes across switched off, because each Mac has to be prepared for it. See the
  [BlueBubbles guide](https://docs.bluebubbles.app/private-api/installation).
- If FileVault is on, BlueBubbles stays off after a restart until someone logs in.
- It installs BlueBubbles 1.9.12, unless BlueBubbles is already on the new Mac.
- The screenshots here use made-up details.

## Build it yourself

Install Apple's command line tools (`xcode-select --install`), then get the code:

```bash
git clone https://github.com/salmonroe17/bluebubbles-move.git
cd bluebubbles-move
```

Run `./test.sh`, then `./build.sh`. The app and its zip are in `build`.

## Uninstall

Move BlueBubbles Move to the Trash on both Macs. It keeps no settings of its own.

This is a personal project and isn't made by the BlueBubbles team. Icons are from
[Phosphor](https://phosphoricons.com) (MIT).
