# BlueBubbles Move

A native Mac app (Swift, SwiftUI) that moves a BlueBubbles server to another Mac. Made for a move from Monterey 12.7.6 to an Intel Mac on Ventura 13.7.8. The repo is public, so take screenshots only with made-up details.

## Where things live

- `Sources/Core`: no interface code. `Core.swift` reads and restores settings, installs, starts, stops and checks. `Care.swift` has the security advice and the update check. `PrivateAPI.swift` changes BlueBubbles' settings and prepares the Mac for Recovery. `Checklist.swift` is the list of setup steps and their status. `Tunnel.swift` connects a person's own domain through Cloudflare. `Wire.swift` is the encrypted link between the Macs.
- `Sources/App`: the window. Colours, icons and shared controls are in `Theme.swift`, and the walkthroughs are in `Guides.swift`, with their drawings in `Pictures.swift`. `Tools.swift` has the screens that change BlueBubbles for the user.
- `Tests/main.swift` runs a whole move on made-up Macs. `Tests/screens.swift` draws every screen to a folder.
- `Resources/make-icon.swift` redraws the app icon from Phosphor shapes.
- `scripts`: the same move by hand, for when the Macs can't see each other.

## Run and check

- After each change: `./test.sh` and `./build.sh`, then look at the screens you touched.
- Try the app without touching this Mac by setting `BBM_HOME`, `BBM_APP`, `BBM_MACOS`, `BBM_SIP` (`on` or `off`) and `BBM_PRETEND` (a log file; commands that change the Mac go there and aren't run).
- To release, when the user asks: raise the version in `Info.plist`, test, build, push, then attach `build/BlueBubbles-Move.zip` to a GitHub release `vX.Y.Z`. The button needs that exact file name.

## Rules

- Never delete BlueBubbles data; set it aside. The old Mac must always be able to take over again.
- Never run both servers at once: stop the old one before starting the new one.
- Never put a password or token in a command's arguments, a log or a screenshot.
- The BlueBubbles version and both checksums are pinned in `Core.swift` and `scripts/2…`. Change them together. Service minimums are in `Proxy`. Cloudflare's tool is pinned in `Tunnel.swift`: 2025.6.0 is the last one that runs before macOS 15.
- The update icon only links to the release page. Never download or install a new version of this app automatically.
- Every check that can fail needs a guide that says how to fix it.
- Stop BlueBubbles before changing its settings: it keeps them in memory. Use `changeSettings`.
- Always say what turning SIP off risks and ask first, and always offer the way back.
- Icons are always Phosphor. Add codes from its `style.css` to `Icon`.

## Working without Xcode

- It must run on macOS 12, so nothing newer without a check, and no Swift concurrency: the tools have no Intel compatibility library for it.
- SwiftUI's `@State` doesn't compile. Keep state in `MoveModel`.
