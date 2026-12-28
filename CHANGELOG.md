# Changelog

## [2.2.1] - 2026-12-28

- With app relaunch on, every scheduled check opens the app for a stopped service. Before, one relaunch that did not help paused it for a day.
- The notification no longer says "No services configured" after Android restarts the app in the background.

## [2.2.0] - 2026-12-26

- Adding apps can switch between icons and a list of every service, with a button to watch an app's running ones.
- Pull down on Add apps to refresh it.
- Add apps no longer lists an app as not running when one of its system-bound services is.
- With interval checking on, the notification shows when the last check ran.

## [2.1.1] - 2026-12-26

- The widget's Restart button restarts at once, opening the app if that is allowed. Before, it only queued a check.
- The widget no longer counts each restart twice.
- App icons in the widget's list stay with their own app.
- The widget is marked as beta, and you can send its log and a screenshot from Settings when it looks wrong.

## [2.1.0] - 2026-12-26

- The home screen widget can have its own style and background, or follow the app.
- A larger widget has a list you can scroll, with app icons.
- Tap a part of its dial or timeline to see the restarts of those hours.
- The widget can be a horizontal timeline at any size.

## [2.0.1] - 2026-12-26

- A service marked "Can't be started" is tried again after a day, after a reboot or when you restart it, if app relaunch is on. 2.0.0 gave up on it for good.
- Border opacity has a button that puts it back to its default.
- The iOS style now sets liquid glass cards and a mesh background.
- Choosing any style turns "Shine follows tilt" back on.
- Android 8 Oreo and 4.4 KitKat come with the Roboto of their day.

## [2.0.0] - 2026-12-26

A major redesign. Your watched apps, history and settings carry over.

### A new look
- **One dial for your day**: the main screen shows the last 24 hours of restarts around one dial, with how long anything was down. It unrolls into a timeline you can zoom as you scroll.
- **Six styles**: Material 3 Expressive, Material, iOS, Frosted, Android 8 Oreo and Android 4.4 KitKat, each with its own colours, controls and navigation bar.
- **Liquid glass**: for cards, controls and the navigation bar, with a shine that follows how you tilt the phone.
- **Make it yours**: your own colours and palettes, backgrounds, pure black, fonts, interface size, card opacity and borders, and compact card buttons.
- **New welcome and launch screens.**

### Added
- **Home screen widget**: the dial, a timeline or the day's log, depending on its size, with a Restart button.
- **History by week**: a spiral of seven days that finds the hour an app keeps stopping at, with a link to its battery settings.
- **Add apps in one tap**: a grid of apps instead of a list of services.
- **Help page** and a **What's new** screen after updates.
- **Ask about new access**: when an app is given accessibility or notification access, Service Keeper asks whether to watch it.
- **Snooze a relaunch** for 1 to 15 minutes, separately for each app.
- **Automatic backups** to folders you choose.
- **Update checks** against GitHub, off by default. This is why the app now has the internet permission. Nothing about you is sent.
- **Services that can't be started** are marked and left alone.

### Fixed
- Notification access is put back in a way Android accepts, and pauses when something keeps removing it.
- Access that was switched Off is no longer watched again after a reload.
- Animations no longer fail when they are turned off in Android.

## [1.1.5] - 2026-12-24

### Fixed
- **Countdown not visible**: if pop-up notifications are off, for example because another app or Do Not Disturb hides them, a short message now announces the relaunch and says where to postpone or cancel it.
- **Not returning properly after a relaunch**: Service Keeper now puts your open windows back exactly as they were. You return to the same screen instead of the app's start page, the Back button no longer leads through the relaunched apps, and an app you are already using is no longer closed to the home screen.
- **Apps opened again and again**: some services only run when needed and stay stopped after their app is opened. They no longer cause another relaunch at every check. Service Keeper tries again after a day, after a reboot, after you restart the app yourself, or once the service has run.

## [1.1.4] - 2026-12-24

### Added
- **Countdown before apps are relaunched**: automatic relaunches now show one 10-second countdown for all waiting apps, with **Now**, **Postpone 15 min** and **Cancel**. Swiping it away postpones. There is no countdown while the phone is locked or when you restart a service yourself.
- **Wait while media is playing**: a new setting under App relaunch holds back automatic relaunches while music or a video is playing.

### Changed
- **Automatic checks inside the app** now also follow the App relaunch setting, instead of relaunching apps straight away.
- **Relaunch message**: it now names the app being restarted, such as KinScreen, instead of its internal service.

## [1.1.3] - 2026-12-24

### Added
- **Message when an app is relaunched**: when Service Keeper opens an app to restart its service, a short message names the service and says it will switch back shortly.

### Fixed
- **Left in another app after a relaunch**: after Service Keeper relaunches an app, it returns to the app you were using again, also when that is Service Keeper itself. If that is not possible, it goes to the home screen.
- **Apps launched repeatedly**: an app with several stopped services is now launched once instead of once per service.

## [1.1.2] - 2026-12-24

### Added
- **Warning when another app closes Service Keeper**: the next time you open it, it names the app that force-stopped it, so you can exclude Service Keeper there. If Android no longer knows which app it was, it says so.

### Fixed
- **Monitoring stayed off after an update**: Service Keeper now starts again by itself after it is updated.
- **History dates**: yesterday's events are no longer labelled "Today".

## [1.1.1] - 2026-12-24

### Added
- **Crash reports**: after a crash, the next start shows the crash log and can open it as a pre-filled GitHub issue or an email to support. It includes the error, memory use, storage sizes, recent process exits and the app's own log.
- **Readable crash logs**: release builds keep their class and method names.

### Fixed
- **Crash on startup when stored data grew too large** (#11): waiting history is limited, app icons moved out of the settings storage, and existing oversized data is cleaned up before the app loads. Settings are kept.
- **Missing history**: restarts done in the background now appear in the history, which keeps the newest 10,000 events.

## [1.1.0] - 2026-12-23

### Changed
- **New app ID**: Service Keeper is now `me.skln.servicekeeper` instead of `com.shaunkleyn.service_keeper`. Android installs it next to the old app instead of updating it.
- **Permanent signing key**: from this version on, updates install over each other without uninstalling first. This also works between the smaller per-device APKs and the universal one.

### Added
- **More useful issue reports**: questions for the reporter, app versions, battery and background restrictions, watcher status, recent process exit reasons, and system log lines for the reported service. Long reports now lose their oldest log lines first, then whole sections, instead of being cut to 1,200 characters.
- **Welcome screen** on the first start, with a button to switch between English and Simplified Chinese. The same button is on the screens for moving from the old app.
- **Guided move from the old app**: if the old app is installed, Service Keeper shows you how to share its backup, imports your monitors, settings and history, explains the Shizuku permission it needs, and removes the old app.

### Fixed
- **Restoring a backup**: monitoring starts right away, replaced monitors stop, unusable files are refused before anything is replaced, and monitors of apps that are disabled or not installed yet are kept.
- **Dead services shown as running** (#12): a service record without a live process no longer counts as running.
- **Missed service kills** (#12): the real-time watcher now also reacts when Android kills an app's process or stops a service because its app is idle.
- **App launched when a broadcast would do** (#12): the likeliest start broadcasts are tried before launching the app.

## [1.0.5] - 2026-09-09

### Added
- **GPLv3 license** and F-Droid/IzzyOnDroid fastlane metadata for FOSS store listings.

### Changed
- **Bundled Inter font** instead of fetching it at runtime via `google_fonts`, removing the only network dependency in the app.

## [1.0.4] - 2026-09-08

### Added

#### App relaunch
- **Restore previous app after relaunch**: when a service can only be recovered by fully relaunching its app, Service Keeper now captures whatever app was in the foreground beforehand and switches back to it afterward, instead of always going to the home screen.
- **Idle-aware relaunch gating**: new Settings > App relaunch section controls when that relaunch is allowed to interrupt you:
  - **Always**: relaunch immediately, even mid-use
  - **No app open**: only when the home screen is showing
  - **No activity for a while**: only after N seconds with no taps or scrolls anywhere on the device (15s to 5min presets), detected via `PowerManager`'s own activity timer (`dumpsys power`), not `UsageEvents`, since the latter doesn't fire reliably during ongoing scrolling
  - **When locked**: only right after you unlock the phone
  - A relaunch blocked by the current setting is queued and retried automatically once idle, polled every 10s, or immediately on unlock for the locked mode, instead of waiting for the next incidental service-stop detection

#### UI / Cards
- **Reusable `AppGroupCard` widget** — sliver-based expandable card with sticky header, used across all three monitoring screens (Services, Accessibility, Notifications). Replaces three separate header delegate implementations.
- **3-state group toggle** — each app card header now has a compact toggle controlling the monitoring state for all services in the group:
  - **Off** (`block`) — not monitored
  - **Monitor** (`eye`) — watched silently, no notifications
  - **Notify** (`bell`) — watched and notified on restart
- **State-aware toggle icons** — icons reflect the current selection contextually. Off state: grey closed eye + grey mute. Monitor state: green check + green open eye + grey mute. Notify state: green check + green open eye + green bell.
- **Toggle explainer banner** — global dismissable banner at the top of the app explaining the 3-state toggle with inline icons and descriptions. Restored via Settings → Reset dismissed banners.
- ** Added **Report Issue** to easily report issues on Github
- **Multi-select Apps and Services** to enable / disable

#### Undo
- **Undo snackbar** — toggling a group state shows a 10-second snackbar with an animated countdown progress bar and an Undo button.
- **AppBar undo action** — the 3-dot menu shows "Undo: [last action]" while the snackbar is active.
- **Reliable auto-dismiss** — undo timer is managed in the shell; snackbar and AppBar action are cleared together after exactly 10 seconds regardless of Flutter's SnackBar duration behavior.

### Changed

- **Notification Monitor screen** — replaced the custom `_NotifGroupHeaderDelegate` with `AppGroupCard`. The old separate monitor switch + notification bell icon + popup are unified into the same 3-state toggle used by all other screens.

### Fixed

- **Notification screen card spacing** — extra 8 px spacers between cards removed; spacing now matches the Services and Accessibility screens.
- **Added option to restart entire app** if service fails to start
