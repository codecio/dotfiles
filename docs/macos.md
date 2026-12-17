# macOS settings

`make macos` compares the rows in [`Macosfile`](../Macosfile) with the Mac and lists the ones that differ. It writes nothing. `make macos FORCE=1` writes only the differing rows and restarts the Dock or Finder only when one of their rows changed. Only the exact value `FORCE=1` applies. Any other value shows.

Each row is `domain|key|type|value`. A domain may start with `-currentHost`. Booleans are `1` or `0` in the table. Add a setting by adding a row, then run `make macos`. Clock, trackpad, and keyboard rows can need a log out to take effect.

## Click-only settings

These have no row in `Macosfile`. Set them by hand on a new Mac and edit this list when one changes.

- Dock apps, in order: Launchpad, App Store, Ghostty, Visual Studio Code, Grok Build, Brave Browser, Slack, Microsoft Outlook, Windows App, System Settings, Activity Monitor, Maps, Notes, Spotify, Claude.
- Default browser is Brave. Plain text files open in Visual Studio Code.
- Docker Desktop: 12 CPUs, 8 GB memory, 61 GB disk, Kubernetes off, no start at login.
- Power: display and system never sleep, on battery and on power.
- Keyboard shortcuts: 24 are turned off in System Settings.
- Siri is off.
