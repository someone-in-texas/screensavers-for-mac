# Troubleshooting

## Downloaded saver blocked by Gatekeeper

Try the [recommended Terminal installer](../README.md#screensavers-for-mac), which
downloads and verifies the published ZIP and installs matching bundles for your
user. It needs no developer tools and preserves preferences and cached maps.
Append `--verify-only` to its command to check downloads without installing.
It does not disable Gatekeeper or remove quarantine attributes; the release's
documented signing/notarization status still applies. If it fails, retain the
Terminal error and macOS version when reporting the issue.

## Native previews and direct Options

The standard pack includes **Screensavers for Mac.app** in `~/Applications`.
Use it to browse, preview fullscreen, and open the same saved Options directly if
System Settings fails to present its remote sheet. Quit and reopen System Settings
after installing an update; a running saver host can retain an older loaded bundle.
The app does not change your chosen system screen saver when you browse its sidebar.

## Picker thumbnails and reopening Options

The bundles include real preview artwork in legacy PNG and TIFF formats. Recent
System Settings versions may still show the blue swirl: Apple confirms there is
[no supported API to replace this thumbnail](https://developer.apple.com/forums/thread/806641).
This does not affect the actual saver. We do not modify System Settings’ private caches.

Options now retains one configuration window per saver instance, explicitly detaches
and hides it on Done, and refreshes controls when reopened. If macOS is still running
a previously loaded bundle after an update, quit System Settings with ⌘Q and reopen
it. Logging out and back in reloads the legacy saver host too.

## Adjusting Options and reporting problems

Options apply and save changes as controls are committed. On smaller displays,
settings scroll while Done, Restore Defaults, and Revert Changes remain visible. **Revert Changes** restores the settings
from when that sheet was opened, including after **Restore Defaults**. **Done** keeps
your changes. **Escape** restores opening settings and closes, including when text is still being edited. Revert Changes is disabled when saved settings match the opening snapshot. Reopening Options begins a new revert point. This changes only saver
preferences, not cached maps, notebook archives, or account setup.

Seeded savers let you enter an unsigned whole-number seed or choose a new one.
A fixed seed repeats the starting composition, not the current animation frame.
Invalid input shows a message and leaves the last saved seed intact; correct it or
revert before choosing Done. In Years in Bloom, enable **Repeat composition** to
reuse a fixed seed, or choose **New Composition** to generate and keep a new one.
Fresh compositions on each launch remain the default.

Each Options sheet shows the loaded version. **Copy Support Info** copies the saver
name, loaded version, macOS version, and the size and scale of the display hosting
Options. Include this text and a description of the problem in a bug report. It
contains no account information, interests, notebook content, or filesystem paths.


City Drift's `*` marks bundled Paris, Boston or Tokyo map data. Online styles can
show cached maps or the bundled fallback while a complete online viewport is
unavailable; the star does not label cached online maps. Offline line mode always
uses the bundled cities. Opening Options never refreshes maps.

Commonplace Options reports starter-only playback when no valid local saved days
are available, or the latest valid saved day. Corrupt entries are excluded. Account,
generation and archive-management actions remain in the separate helper.

Installers print old and new bundle versions after every replacement succeeds.
A missing or malformed old version is shown as `unknown`; an unrelated bundle
identity is still rejected. Failed replacements roll back without success summaries.
The standard and AI packs retain independent destinations and user preferences.

## City Drift on mixed-scale displays

In 1.1, online vectors use one opaque image with pixel-aligned boundaries.
While a new row or column loads, City Drift keeps the camera within the last
complete map. The route can bend along an edge while the network catches up.
If you see a grid or an empty strip, include the loaded version, map style,
palette, city label, display sizes and scales. A photo with a few landmarks
helps identify the affected boundary. Traditional maps use separate raster tiles.

## Wallpaper controls or updates are missing

Install both the 1.1 collection app and the matching saver. Select Diagonals,
Dapple, Flourish or Paper Sky in the app. Use **Wallpaper… → Preview** to
check the artwork without touching the desktop. To follow screen saver
sessions, turn on pairing, quit System Settings with **⌘Q** and start a new
session. Check the panel status. The app skips automatic updates while
System Settings is running to prevent its previews from changing your desktop.
Collection Shuffle sessions won’t connect.

Pairing starts off and can pause after a display, Space or session change.
If the desktop changed, check your selection before turning it back on.
**Restore Previous** works in the original Space while the app is still
running. If a display was disconnected, reconnect it and retry.
See [Wallpaper](WALLPAPER.md) for dynamic desktops, storage and unlock timing.
