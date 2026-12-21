# Optional wallpaper in 1.1

**Diagonals, Dapple, Flourish and Paper Sky** can turn a scene into a still
desktop image. Other savers may gain support in a future release. Collection
Shuffle does not send wallpaper updates, even when it shows one of these scenes.

**Pairing starts off every time you open Screensavers for Mac.** Installing
the standard pack does not change your desktop, launch the app at login or
start a background service.

## Use one frame

1. Open **Screensavers for Mac** in Applications and select a supported saver.
   Adjust **Options…** as usual. With Flourish, give the drawing time to grow.
2. Choose **Wallpaper…**. Pick a display and check its output size. Images
   keep the display’s aspect ratio and use its backing scale up to 4096 pixels
   on the longest side. When the preview and display differ in shape the app
   adapts the composition to the display.
3. Choose **Freeze** for the current frame, or **Slow 1.5 s** (default) or
   **Slow 3 s** for a short glide to a stop. Reduce Motion and stationary
   scenes skip the slowdown.
4. Choose an action. All three work with pairing off.

| Action | Result |
| --- | --- |
| **Preview** | Watch the transition in a window shaped like the display. Your desktop stays unchanged. |
| **Save PNG…** | Export the frame from the moment you clicked Save PNG, before the file picker opened. No slowdown or desktop change. |
| **Set Wallpaper** | Apply the selected transition to the chosen display in the current Space. The final still remains after the app quits. |

## Pair future screen saver sessions

Install the 1.1 app **and** the matching 1.1 savers. In the Wallpaper panel,
turn on **Pair all four screen savers while this app runs**. Quit System
Settings with **⌘Q**, then start a new
session of a supported saver. The panel reports when a session connects and
when macOS confirms its wallpaper. macOS can flag a Settings preview as a
full screen saver. To protect your desktop the app skips automatic sessions
that start or end while System Settings is running, even in the background.
Manual actions still work. Collection previews never trigger pairing.

Pairing follows the display running each saver. The picker controls manual
actions only. Pairing covers displays with readable desktop images connected
at opt-in. Changing Spaces, changing the display configuration, sleep or a
user session change cancels pending work and turns pairing off. Check your
desktop and turn it back on when ready. Manually changing the desktop image
or its scaling also stops an automatic update. An older saver session cannot
overwrite a newer **Set Wallpaper** choice.

The app must stay open to receive a scene. You can close the main window
while pairing is on and reopen it from the Dock. Use the app menu’s
**Wallpaper…** command to manage pairing or restore a desktop at any time.
Quitting stops pairing and leaves the last static image in place.

## Get your previous desktop back

Choose **Restore Previous** **before quitting**. This turns pairing off and
restores the previous file and display options on each display where the
app’s image is still selected. It leaves newer choices alone. Reconnect a
missing display or return to the original Space and try again. The app keeps
restore records only in memory. Keep your original image file in place.

macOS may provide only a still file for an aerial, dynamic image or rotating
album. If preserving that setup matters, use **Preview** or **Save PNG…**.
You may need to reselect the dynamic source in System Settings. If macOS
doesn’t provide a readable desktop image, the app declines to replace it.

**Show Files** opens the managed images in
`~/Library/Application Support/Screensavers for Mac/Wallpaper`. The app
alternates between two PNGs per display during continuous use. New launches
and Space changes use fresh files because an inactive Space may still refer
to an old image. At 512 MiB the app stops adding images. Remove only files
you no longer use on any desktop. PNGs saved through the file picker are separate.

## Timing and privacy

The transition starts when the saver stops and the app receives the scene.
It can finish behind the lock screen. You may see the finished image on
unlock, or see the old desktop briefly while macOS changes images. The app
does not control the login screen, FileVault or unlock timing. **Freeze**
skips the animated part. Once the still is set there is no wallpaper animation
timer. The collection preview continues to run if you leave it open.

The saver sends a local session announcement and waits for a reply. A
paired handoff contains bounded artwork settings, seeds, timing, scene state
and session and display identifiers. The app recreates the artwork locally.
It needs no screenshot, Screen Recording permission, server or account.
Other local apps can observe distributed notifications. Session grants
correlate messages but cannot authenticate the sender. The app accepts only
the four supported artwork formats and chooses its own image paths.

The [project documentation](https://github.com/someone-in-texas/screensavers-for-mac#contribute)
includes implementation details and validation notes.
