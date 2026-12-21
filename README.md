<p align="center">
  <img src="docs/icon.png" width="160" alt="PomoTrack app icon: a tomato timer ring around a usage bar chart">
</p>

<h1 align="center">PomoTrack</h1>

A simple Pomodoro timer for your Mac that shows where your focus time really went.

Start a timer. Work as usual. When you look back, PomoTrack shows which apps you used and which websites you visited during that timer.

Everything stays on your Mac. Nothing is sent anywhere.

## What it does

- Runs a 25 minute Pomodoro by default.
- Runs any countdown from 1 to 600 minutes.
- Runs a stopwatch that counts up until you stop it, with the same app and website tracking.
- Deletes one counter or several at once: select them in the sidebar and press Delete, or right click.
- Shows the time left in the menu bar.
- Records the apps you use while a timer runs.
- Records the websites you visit while a timer runs.
- Shows a clear report for each timer.
- Plays a sound and shows a notification when time is up.

## Requirements

**To use the app:** macOS 14 (Sonoma) or later. Nothing else.

**To build the app from the code:** you also need the Swift compiler. It comes with the free Xcode Command Line Tools. Install them once with:

```bash
xcode-select --install
```

Full Xcode is not needed, but it works too.

## Install

You build the app once. After that, open it from your Applications folder like any other app.

1. Open Terminal in this folder.
2. Make the installer:

   ```bash
   ./make-dmg.sh
   ```

3. Open `build/PomoTrack.dmg`.
4. Drag **PomoTrack** into **Applications**.
5. Open PomoTrack from Applications, Launchpad or Spotlight.

Tip: right click the PomoTrack icon in the Dock and choose **Options > Keep in Dock**.

### Update to a new version

1. Quit PomoTrack from the menu bar icon.
2. Run `./make-dmg.sh` again and drag the new app into Applications. Choose **Replace**.

Your timers and reports are kept. They are stored apart from the app.

### Install on another Mac

The `.dmg` file also works on other Macs with macOS 14 or later. The app is not signed with a paid Apple Developer ID, so macOS will block it the first time. To open it:

1. Try to open PomoTrack once, then click **Done**.
2. Go to **System Settings > Privacy & Security**.
3. Scroll down and click **Open Anyway** next to PomoTrack.

## How to use

### Start a timer

1. Click **+** in the sidebar, or press **Cmd + N**.
2. Give the timer a name, or keep "Pomodoro".
3. Pick a length. Use the quick buttons (5, 15, 25, 50, 90 minutes) or type your own.
4. Click **Create**, then click **Start**.

You can also start a 25 minute Pomodoro from the menu bar icon.

### While the timer runs

- Work as usual. PomoTrack records in the background.
- Click **Pause** to stop for a moment. Click **Resume** to go on.
- Only one timer runs at a time. Starting a new one pauses the old one.
- Closing the window does not stop the timer. It keeps running in the menu bar.

### See your report

Click a timer in the sidebar. You will see:

- **Active time**: time you spent using your Mac.
- **Idle / away**: time with no keyboard or mouse use for 2 minutes or more.
- **Apps used**: each app and how long you used it.
- **Websites visited**: each website and how long you spent there. Click a website to see its pages.

### Reset or delete

- **Reset Timer** sets the countdown back to the start. The report is kept.
- **Delete** removes the timer and its whole report. This cannot be undone.
- **Delete All Data...** at the bottom of the sidebar removes every timer and every report.

## Supported browsers

PomoTrack can record websites in:

- Safari
- Google Chrome
- Brave
- Microsoft Edge
- Vivaldi
- Arc
- Chromium

Firefox is not supported for websites. Firefox does not let other apps read its open tab. Time in Firefox is still counted as app time.

## Permissions

PomoTrack asks for two permissions. Both are optional.

| Permission | Why | If you say no |
|---|---|---|
| Control your browser (Automation) | To read the address of the open tab | Websites are not recorded. Apps still are. |
| Notifications | To tell you when time is up | You still hear a sound. |

You can change these at any time in **System Settings > Privacy & Security**.

Note: if you rebuild the app, macOS may ask for the browser permission again.

## Privacy

Your data never leaves your Mac. PomoTrack has no account, no cloud and no tracking.

Read the full [Privacy Policy](PRIVACY.md).

## Uninstall

1. In PomoTrack, click **Delete All Data...** at the bottom of the sidebar.
2. Quit PomoTrack from the menu bar icon.
3. Delete `PomoTrack.app`.
4. Delete the folder `~/Library/Application Support/PomoTrack`.
5. Optional: remove PomoTrack from **System Settings > Privacy & Security > Automation** and from **Notifications**.

## Known limits

- Safari and Arc do not tell other apps when a window is private. Pages in those private windows are recorded like normal pages.
- Your data is not encrypted by PomoTrack. Turn on FileVault to encrypt your whole disk.
- Each timer keeps up to 500 websites and up to 300 pages per website. More sites are added up under "(other sites)".

## Project layout

| Path | What it is |
|---|---|
| `Sources/PomoTrack/` | The app's source code (Swift and SwiftUI) |
| `Resources/` | App settings file, permission file and app icon (`AppIcon.svg` is the source) |
| `make-icon.sh` | Turns `AppIcon.svg` into the app icon. Run it only when the icon changes. |
| `docs/icon.png` | Icon picture used in this README |
| `build.sh` | Builds and signs `build/PomoTrack.app` |
| `make-dmg.sh` | Builds the app and makes the `build/PomoTrack.dmg` installer |
| `PRIVACY.md` | Privacy Policy |
