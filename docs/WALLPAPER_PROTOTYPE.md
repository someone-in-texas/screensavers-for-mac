# Diagonals wallpaper prototype

This local 1.1 prototype builds from source. The public 1.0.1 release and its
installer are unchanged. No login item is registered.

## Try it locally

1. Run `make build`. Open `build/products/Screensavers for Mac.app`.
2. Select Diagonals, adjust its usual Options, and choose **Wallpaper…**.
3. Choose a display. The picker shows the output resolution, capped at 4096
   pixels on the longest side. Choose **Freeze**, **Slow 1.5 s** (default), or
   **Slow 3 s**. System or scene Reduce Motion and stationary artwork use Freeze.
4. **Preview** shows the selected transition in a window with the display's
   aspect ratio. **Save PNG…** exports the current Diagonals frame at the
   selected resolution. It captures the frame when you click Save PNG, before
   choosing a destination, with no extra motion. Neither changes the desktop.
5. **Set Wallpaper** applies the transition on the selected display in the
   current Space. The controls stay available. **Restore Previous** turns off
   pairing and restores the earlier images and scaling options on displays
   where the app still owns the wallpaper. A disconnected display or failed
   restore remains available for another attempt in the same app session.
6. To test real saver handoff on a test account, install the freshly built
   Diagonals saver explicitly, enable **Pair Diagonals with wallpaper while
   this app runs**, and start a new Diagonals screen-saver session. Pairing
   follows each saver’s own display independently of the picker. A 1.0 saver
   cannot send handoffs. System Settings and collection previews never send them.

Pairing is off each time the app launches. Closing its main window keeps the app
running when pairing is enabled. Reopen it from the Dock to access controls.
Quit stops transitions and pairing, leaving the last static wallpaper in place.
Restore records last only for the current app run. Restore before quitting if you
want your old wallpaper back. Restoring an Apple aerial/dynamic selection is best
effort because the public desktop-image API omits part of the animation setup.
Pairing records the selected image URL for each connected display at opt-in.
A changed URL or newly attached display pauses the next automatic update.
Restore to clear old ownership, then enable pairing again to include new
displays. A change to the contents or scaling of the same URL cannot be
distinguished by this check.

## Implementation

- `WallpaperSource` exports immutable, versioned scene state before `stop()`.
  Diagonals exports its sanitized settings and active animation time. The saver
  stops immediately and does no image IO, desktop mutation, or post-stop animation.
- `WallpaperPublisher` sends begin/grant/finish notifications only from a real
  non-preview view hosted by `legacyScreenSaver` or `ScreenSaverEngine`.
  The app issues a distinct grant per session only while pairing is enabled.
  Notification `userInfo` is nil for sandbox compatibility. Bounded JSON travels
  in the object string.
- `WallpaperPairing` rejects stale, duplicate, unsupported and superseded state.
  Disable, sleep, session changes, display changes and Space changes invalidate
  outstanding grants and cancel transitions. Missing handoffs leave wallpaper alone.
  Notifications are observable local broadcasts. A grant correlates messages
  but cannot authenticate another local app. The payload contains artwork
  settings, time and session/display identifiers. No paths are accepted.
- `WallpaperRenderer` is the extension point for more scenes. Diagonals reuses its
  production Metal renderer at explicit animation times, with its existing CPU
  fallback. No screenshots, Screen Recording permission or network access is needed.
- The collection app briefly creates a click-through window between the desktop
  and icons. Velocity follows `(1 - t / duration)^2`, with an analytic integral so
  dropped frames cannot change the final composition. The exact final image is
  encoded on a serial background queue. Cancellation discards late results.
  The app checks the desktop URL again before applying the image. It writes
  the file atomically and passes the URL to `NSWorkspace.setDesktopImageURL`. The overlay
  is removed after a short settling interval. No desktop animation timer survives.
- Direct freeze uses offset zero. Scene or system Reduce Motion also selects it.
  Images retain aspect ratio and use the existing 4096-pixel rendering cap. Two PNG
  slots plus one restoration copy per display under `~/Library/Application Support/Screensavers for Mac/Wallpaper Prototype`
  bound storage and alternate file URLs. These files remain after quitting because
  macOS may still reference them.

Additional scenes need a checkpoint validator and renderer adapter. The transport,
acceptance policy, transition, desktop API and storage should not need rewriting.
Diagonals follows its normal startup sequence on the next launch. This prototype tests the outgoing animation-to-still handoff.

## Limits to establish with manual testing

The slowdown begins when the app receives the saver completion. `stopAnimation()`
can occur before authentication finishes. A
slowdown that finishes behind the lock screen will reveal a static wallpaper on
unlock. This prototype does not use private unlock notifications, replace the
login window, or guarantee Apple's seamless transition. Direct freeze remains an
explicit fallback. Check the status text for whether a real session connected.

Desktop-window ordering, wallpaper API refresh latency, actual sandboxed host
notification delivery and behavior across macOS versions need physical testing.
The overlay settling interval is a heuristic, not an OS wallpaper-render completion
signal. A brief old-wallpaper flash may occur. Spaces are intentionally limited to
the active Space; there is no private all-Spaces database editing. Do not use this
prototype to manage different paired compositions on different Spaces: the two
image slots are shared per display. Initial login/FileVault is outside its scope.

## Validation

On December 11, 2026 the local arm64 build passed 77 wallpaper checks and
2,598,143 offline suite checks, both 78-cycle lifecycle passes, 12 collection
previews, 455 helper checks, 27 installer fixtures and the standalone scaffold.
The Diagonals and collection app signatures verified. An isolated native check
opened and closed all three preview modes with pairing off. Real wallpaper
changes, installed saver handoff and authenticated unlock remain untested.

Run `make test-wallpaper` to exercise the renderer, temporary PNG files, a mock
desktop API and a separate publisher process on a unique notification channel.
Checks cover timing, pixel reconstruction, Reduce Motion, distinct grants,
pre-opt-in messages, malformed payloads, superseded sessions, timer cleanup,
background PNG cancellation, manual replacement, setter failure, retry and
per-display restore. Inspect `build/smoke/wallpaper/` for wide, portrait and
small samples. Frozen and later samples should be byte-identical.

Run `make build` followed by `Scripts/test.sh` for the full offline suite.
The collection smoke test exercises panel layout with desktop actions disabled
and writes a panel capture alongside the samples. These checks do not install
a saver or change the real desktop.

Before accepting this for 1.1, manually test ordinary saver dismissal, password
and Touch ID unlock; sleep/wake; fast user switching; two displays with different
scales; display disconnect; Space changes; disabled pairing; quitting mid-slowdown;
manual wallpaper replacement; all three transition modes; and restoration. Verify the
app has no active transition timer or ongoing rendering after freeze.

API references: [desktop image setter](https://developer.apple.com/documentation/appkit/nsworkspace/setdesktopimageurl(_:for:options:)),
[screen saver lifecycle](https://developer.apple.com/documentation/screensaver),
[sandboxed distributed notifications](https://developer.apple.com/documentation/foundation/distributednotificationcenter/post(name:object:userinfo:)).
