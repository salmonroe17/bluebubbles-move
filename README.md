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

![The list of things to do yourself, each with a Show me how button](docs/images/yours.png)

## <img src="docs/images/icons/walk.svg" width="32" align="absmiddle" alt=""> Walkthroughs with pictures

Click **Show me how** and the app takes you through it one step at a time. A drawing shows what
to look for, with an orange outline around what to click, and a button opens the right place.

![Step 2 of Turn on Full Disk Access: a drawing of BlueBubbles being dragged into the list](docs/images/walkthrough.png)

## <img src="docs/images/icons/switch.svg" width="32" align="absmiddle" alt=""> Switch over in one click

It stops BlueBubbles on the old Mac, starts it on the new one, and checks that it really works.

![The setup checklist: finished steps are ticked and the next one is highlighted](docs/images/done.png)

The **Setup checklist** then shows every step, what's done and what's left:

- **This Mac:** BlueBubbles is running, can read your messages, and has an address and notifications.
- **Your phone:** connect it and test it.
- **Private API:** turn off SIP, then turn Private API on. Skip this if you don't want reactions and
  typing indicators.
- **Finish:** restart the Mac, and later clear the old one.

The app ticks what it can check, and you tick the rest. **Show me how** or **Fix this** takes you
through each step, and the next one to do is highlighted.

Already moved? Open the app again and choose **Setup checklist**.

## <img src="docs/images/icons/phone.svg" width="32" align="absmiddle" alt=""> The confusing parts, done for you

These change BlueBubbles' settings for you, restart it and check that it still works.

- **Connect a phone:** makes the code to scan, with your address and password in it.
- **Use your own domain:** finds out where your address leads. If it's with Cloudflare and doesn't
  reach this Mac, the app sets up the connection for you. You sign in and click Authorize.
- **Change the server password:** makes a strong one and saves it.
- **Private API:** for reactions and typing indicators. It needs Apple's SIP protection off, which
  makes the Mac less safe. The app prepares the Mac, restarts an Intel Mac into Recovery and
  finishes the setup afterwards. Apple makes you type one line yourself, and the app shows you
  where. It can put everything back too.

![Set up Private API, with a button to turn SIP off](docs/images/private-api.png)

## <img src="docs/images/icons/back.svg" width="32" align="absmiddle" alt=""> Change your mind

**Go back to the old Mac** stops the new server and starts the old one again. Nothing is deleted
on the old Mac, and any BlueBubbles settings already on the new one are kept beside the new ones.

## <img src="docs/images/icons/lock.svg" width="32" align="absmiddle" alt=""> Your settings stay private

They go straight from one Mac to the other, encrypted with the code on the screen. The code is
new each time you open the app, and your settings aren't sent to anyone else.

After the move, it also checks how safe the server is, and shows you what to do about:

- a short server password, because BlueBubbles doesn't limit guesses
- an address that isn't encrypted
- a version of BlueBubbles that's out of date
- a version of macOS that Apple no longer updates regularly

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
- When a new version of this app is out, a download icon with a red dot appears in the corner and
  links to it. It
  asks GitHub for the version number when it opens, and never installs anything by itself.
- BlueBubbles has its own updates, separate from this app.
- Your devices are offline for a minute or two while it switches.
- Private API comes across switched off, because each Mac has to be prepared for it.
- If FileVault is on, BlueBubbles stays off after a restart until someone logs in.
- It installs BlueBubbles 1.9.12, unless BlueBubbles is already on the new Mac.
- The pictures in the walkthroughs are drawings, so your screen may look a little different.
- The screenshots here use made-up details.

## Build it yourself

Install Apple's command line tools (`xcode-select --install`), then get the code:

```bash
git clone https://github.com/salmonroe17/bluebubbles-move.git
cd bluebubbles-move
```

Run `./test.sh`, then `./build.sh`. The app and its zip are in `build`.

## Uninstall

Move BlueBubbles Move to the Trash on both Macs. To clear its one
setting too, delete `~/Library/Preferences/ca.dezc.bluebubblesmove.plist`.

If the app connected your own domain, that keeps working without it. Leave
`~/Library/Application Support/BlueBubbles Move` where it is, because your address depends on it.

This is a personal project and isn't made by the BlueBubbles team. Icons are from
[Phosphor](https://phosphoricons.com) (MIT).
