# Diagonals wallpaper prototype

This is local 1.1 exploration, not a release or an installed feature. The current
version and public installation route are unchanged. No login item is registered.

## Try it locally

1. Run `make build`. Open `build/products/Screensavers for Mac.app`.
2. Select Diagonals, adjust its usual Options, and choose **Wallpaper…**.
3. **Preview Transition** opens an ordinary window showing a 1.5-second slowdown
   and a still frame. It does not set the desktop wallpaper.
4. **Try on This Desktop** explicitly changes the wallpaper on the collection
   window's display and current Space, and minimizes the collection window so you
   can see the transition. Uncheck **Slow to a stop** to test direct
   freeze. **Restore Previous** disables pairing and restores the earlier image
   and scaling options where the prototype still owns the wallpaper selection.
5. To test real saver handoff later, install the freshly built Diagonals saver
   explicitly, enable **Pair Diagonals with wallpaper while this app runs**, and
   start a new real Diagonals screen-saver session. An existing 1.0 saver cannot
   send handoffs. System Settings previews and collection previews never send them.

Pairing is off each time the app launches. Closing its main window keeps the app
running only when pairing is enabled; reopen from the Dock to access controls.
Quit stops transitions and pairing, leaving the last static wallpaper in place.
Restore records last only for the current app run. Restore before quitting if you
want your old wallpaper back. Restoring an Apple aerial/dynamic selection is best
effort: the public desktop-image API does not describe its entire animation setup.
An intervening manual wallpaper selection is preserved, and another automatic
update pauses pairing instead of overwriting it.

## Implementation

- `WallpaperSource` exports immutable, versioned scene state before `stop()`.
  Diagonals exports its sanitized settings and active animation time. The saver
  stops immediately and does no image IO, desktop mutation, or post-stop animation.
- `WallpaperPublisher` sends begin/grant/finish notifications only from a real
  non-preview view hosted by `legacyScreenSaver` or `ScreenSaverEngine`.
  The app issues grants only while explicitly enabled. Notification `userInfo`
  is nil for sandbox compatibility; bounded JSON travels in the object string.
- `WallpaperPairing` rejects stale, duplicate, unsupported and superseded state.
  Disable, sleep, session changes, display changes and Space changes invalidate
  outstanding grants and cancel transitions. Missing handoffs leave wallpaper alone.
  Notifications are local broadcasts, not an authenticated/private channel; the
  payload contains only artwork settings, time and session/display identifiers.
- `WallpaperRenderer` is the extension point for more scenes. Diagonals reuses its
  production Metal renderer at explicit animation times, with its existing CPU
  fallback. No screenshots, Screen Recording permission or network access is needed.
- The collection app briefly creates a click-through window between the desktop
  and icons. Velocity follows `(1 - t / duration)^2`, with an analytic integral so
  dropped frames cannot change the final composition. The exact final image is
  written atomically and passed to `NSWorkspace.setDesktopImageURL`. The overlay
  is removed after a short settling interval; no desktop animation timer survives.
- Direct freeze uses offset zero. Scene or system Reduce Motion also selects it.
  Images retain aspect ratio and use the existing 4096-pixel rendering cap. Two PNG
  slots plus one restoration copy per display under `~/Library/Application Support/Screensavers for Mac/Wallpaper Prototype`
  bound storage and alternate file URLs. These files remain after quitting because
  macOS may still reference them.

Additional scenes need a checkpoint validator and renderer adapter. The transport,
acceptance policy, transition, desktop API and storage should not need rewriting.
Exact resume on the next saver launch is not implemented: Diagonals starts using
its normal lifecycle. This prototype tests the outgoing animation-to-still handoff.

## Limits to establish with manual testing

The slowdown begins when the app receives the saver completion. `stopAnimation()`
is not an unlock notification; it can occur before authentication finishes. A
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

Local verification on 2026-11-07 passed `make build` and the full `Scripts/test.sh`:
54 wallpaper checks (including separate-process transport and native timer cleanup),
2,598,144 existing offline checks, all thirteen actual bundle loads, five rendering
aspect ratios, both 78-cycle native lifecycle passes, twelve collection-app previews,
455 helper checks, 27 installer fixtures and standalone scaffold validation.
Diagonals and the collection app passed strict signature verification. The wallpaper
panel and both preview modes were inspected in the native app, and wide, portrait
and small frozen PNGs were visually reviewed. Actual desktop mutation, installed
saver handoff and password/Touch ID unlock were not exercised. Nothing was installed,
committed, pushed or published for these checks.

`make test-wallpaper` runs focused offline tests against temporary files and an
injected desktop API, plus a genuine separate-process notification round trip on
a unique test channel. It never changes the maintainer's wallpaper. The full
`Scripts/test.sh` includes this suite and disables real handoffs for all smoke hosts.

Tests cover pixel-identical checkpoint reconstruction, active-time preservation,
analytic slowdown, exact terminal images, direct freeze, Reduce Motion eligibility,
stale/duplicate/revoked grants, invalid payloads, cancellation, setter failures,
bounded PNG storage, per-display restoration and intervening manual selections.
Build/test evidence is recorded in the task's final report. Passing these tests
does not establish native unlock integration, minimum-OS behavior or all-Spaces
support. No automated test installs a saver or writes the real desktop wallpaper.

Before accepting this for 1.1, manually test: ordinary saver dismissal; password
and Touch ID unlock; sleep/wake; fast user switching; two displays with different
scales; display disconnect; Space changes; disabled pairing; quitting mid-slowdown;
manual wallpaper replacement; both transition modes; and restoration. Verify the
app has no active transition timer or ongoing rendering after freeze.

API references: [desktop image setter](https://developer.apple.com/documentation/appkit/nsworkspace/setdesktopimageurl(_:for:options:)),
[screen saver lifecycle](https://developer.apple.com/documentation/screensaver),
[sandboxed distributed notifications](https://developer.apple.com/documentation/foundation/distributednotificationcenter/post(name:object:userinfo:)).
