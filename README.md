<div align="center">

<img width="100%" src="assets/banner.png" alt="Service Keeper, keep your Android services running">

An Android app that watches background services and restarts them when the system kills them. No root needed, it works through [Shizuku](https://shizuku.rikka.app/).

[![Release](https://img.shields.io/github/v/release/sklndev/Service-Keeper?style=flat&color=0f8f7c&labelColor=0b2f2a&include_prereleases)](https://github.com/sklndev/Service-Keeper/releases)
[![Downloads](https://img.shields.io/github/downloads/sklndev/Service-Keeper/total?style=flat&color=0f8f7c&labelColor=0b2f2a)](https://github.com/sklndev/Service-Keeper/releases)
[![Build](https://img.shields.io/github/actions/workflow/status/sklndev/Service-Keeper/build.yml?style=flat&labelColor=0b2f2a&label=build)](https://github.com/sklndev/Service-Keeper/actions/workflows/build.yml)
[![Android 8+](https://img.shields.io/badge/Android-8+-0f8f7c?style=flat&labelColor=0b2f2a&logo=android&logoColor=white)](#setup)
[![Flutter](https://img.shields.io/badge/Flutter-Kotlin-0f8f7c?style=flat&labelColor=0b2f2a&logo=flutter&logoColor=white)](#how-it-works)
[![GPL v3](https://img.shields.io/badge/license-GPLv3-0f8f7c?style=flat&labelColor=0b2f2a)](LICENSE)

<a href="https://github.com/sklndev/Service-Keeper/releases/latest"><img height="58" src="assets/download.png" alt="Download APK"></a>

[What it watches](#what-it-watches) | [Setup](#setup) | [Relaunching apps](#relaunching-apps) | [How it works](#how-it-works) | [Help](#help) | [Contributing](#contributing)

</div>

> **AI disclosure:** this project was built with significant AI assistance (Claude). All code has been reviewed and tested on a physical device (Android 16, API 36).

| Services | Per-app colors | Accessibility | Notifications |
|:---:|:---:|:---:|:---:|
| <img width="200" src="fastlane/metadata/android/en-US/images/1.jpg" alt="Monitored services grouped by app"> | <img width="200" src="fastlane/metadata/android/en-US/images/5.jpg" alt="Service list in dark mode with app colors"> | <img width="200" src="fastlane/metadata/android/en-US/images/8.jpg" alt="Accessibility services tab"> | <img width="200" src="fastlane/metadata/android/en-US/images/7.jpg" alt="Notification listeners tab"> |
| **All apps at a glance** | **Colors in light mode** | **Menu of an app** | **Dark without colors** |
| <img width="200" src="fastlane/metadata/android/en-US/images/2.jpg" alt="Collapsed list of all monitored apps"> | <img width="200" src="fastlane/metadata/android/en-US/images/3.jpg" alt="Service list in light mode with app colors"> | <img width="200" src="fastlane/metadata/android/en-US/images/4.jpg" alt="App menu with settings, add services, restart all and history"> | <img width="200" src="fastlane/metadata/android/en-US/images/6.jpg" alt="Service list in dark mode without app colors"> |

## What it watches

| | When something goes wrong |
|---|---|
| Background services | Restarts a service that was killed |
| Accessibility services | Turns them back on when Android revokes access |
| Notification listeners | Turns them back on when the system disables them |

- Check every 5 minutes up to every 4 hours, set per service
- Turn restart alerts on or off per service
- An audit log with the time of every stop, restart attempt and result
- Monitoring continues after a reboot and after app updates
- Back up your monitors, settings and history as a file and restore them
- English and Simplified Chinese
- No internet permission, no analytics, no ads

## Setup

You need Android 8.0 or later (tested on Android 16) and Shizuku. Service Keeper cannot restart anything without it.

1. Install [Shizuku](https://play.google.com/store/apps/details?id=moe.shizuku.privileged.api) from the Play Store
2. Turn on **Developer Options** and **Wireless Debugging**
3. In Shizuku, tap **Pair using Wireless Debugging** and follow the steps until it says **Running**
4. Install the APK from the [latest release](https://github.com/sklndev/Service-Keeper/releases/latest). `app-release.apk` works on every phone, the others are smaller versions for one processor type
5. Open Service Keeper and allow Shizuku access
6. Tap **+**, choose an app and select the services to keep alive

For updates, add this address in [Obtainium](https://github.com/ImranR98/Obtainium):

```
https://github.com/sklndev/Service-Keeper
```

## Relaunching apps

Some services only come back when their whole app is opened. Service Keeper then opens the app, waits briefly and returns to the one you were using. You choose when it may do that:

| Mode | Opens the app |
|---|---|
| Always | Immediately, even while you are using the phone |
| No app open | Only while the home screen is showing |
| No activity for a while | Only after you stopped tapping and scrolling |
| When locked | Only right after you unlock the phone |

Before an automatic relaunch you see a 10-second countdown with **Now**, **Postpone 15 min** and **Cancel**. It can also wait while music or a video is playing. If a relaunch is not allowed yet, it is kept and tried again later.

## How it works

```mermaid
flowchart LR
    W[WorkManager<br>timer per service] --> D[dumpsys activity<br>services]
    D --> Q{Still running?}
    Q -- yes --> W
    Q -- no --> R[am start-foreground-service<br>through Shizuku]
    R --> C{Back?}
    C -- yes --> L[(History)]
    C -- no --> A[Relaunch the app,<br>then switch back]
    A --> L
```

<details>
<summary>Technical details</summary>

**Shizuku bridge:** all privileged calls go through one `MethodChannel` (`me.skln.servicekeeper/shizuku`). Kotlin starts a Shizuku process, runs the shell command and returns the output to Dart.

| Command | Used to |
|---|---|
| `dumpsys activity services [pkg]` | Find running services |
| `am start-foreground-service -n pkg/.Class` | Restart a service |
| `am force-stop pkg` | Stop an app completely before a restart |

**Scheduling:** intervals of 15 minutes or more run as a periodic `WorkManager` task. Shorter ones are single tasks that schedule the next one. `BootReceiver` restores all of them after `BOOT_COMPLETED`.

**Service detection:** the output of `dumpsys activity services` is read with a regex that handles the standard format and the one of Android 16, which adds ` c:<caller>` before `}`.

**Relaunch and idle detection:** the app in the foreground is remembered first, then the target is opened, and after a short wait you are switched back. For "No app open" the foreground app is compared with the launcher. For "No activity for a while" the activity timer of `PowerManager` is read from `dumpsys power`, because taps and scrolls reset it directly. `UsageEvents` does not fire reliably during longer scrolling. The lock state comes from `KeyguardManager.isKeyguardLocked`, and waiting relaunches run on the next `ACTION_USER_PRESENT`.

**Libraries:** Flutter, Kotlin, Shizuku, WorkManager, sqflite (history), flutter_local_notifications and palette_generator (app colors).

</details>

<details>
<summary>Permissions</summary>

| Permission | Reason |
|---|---|
| `FOREGROUND_SERVICE` | Background monitoring |
| `QUERY_ALL_PACKAGES` | List the installed services to choose from |
| `POST_NOTIFICATIONS` | Restart alerts |
| `RECEIVE_BOOT_COMPLETED` | Continue after a reboot |
| `WAKE_LOCK` and `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` | Keep Doze from delaying checks |

</details>

## Help

<details>
<summary>A service is not restarted</summary>

1. Check that the banner at the top says Shizuku is active
2. Open the history, it shows why a restart failed
3. Look under Settings, Developer Options, Running Services if the service has really stopped
4. Tap the refresh button to check right now
5. Try a longer interval, some services need time to settle

Apps that protect themselves strongly may ignore the restart command.

</details>

<details>
<summary>Shizuku stops or wireless debugging disconnects</summary>

- Turn on **Start on boot** in Shizuku and exclude it from battery optimization
- Some phones turn wireless debugging off with the screen. Start Shizuku over USB instead (you need the cable after every reboot), or turn on **Stay awake** in Developer Options while you start it
- On a rooted phone, Shizuku can run in root mode

Service Keeper shows a banner while Shizuku is down. The checks keep running and restarts work again once it is back.

</details>

<details>
<summary>The phone closes Service Keeper itself</summary>

1. Turn off battery optimization for Service Keeper
2. Add it to the auto-start list, the place depends on the manufacturer
3. Lock it in the recent apps, if your phone can do that

</details>

<details>
<summary>The app crashes</summary>

Update to the [latest version](https://github.com/sklndev/Service-Keeper/releases) first. After a crash, the next start shows the crash log and can open it as a prepared [GitHub issue](https://github.com/sklndev/Service-Keeper/issues). If it keeps crashing, clear the app data in the Android settings. The app needs Android 8.0 (API 26) or newer.

</details>

<details>
<summary>Root, Shizuku and privacy</summary>

- **Root is not needed.** Shizuku can be started through wireless debugging on any Android device.
- **Why Shizuku:** Android does not let normal apps restart services or turn accessibility services back on. Shizuku runs these commands without root.
- **No data is collected.** The app has no network permission and works fully offline. You can check that in the source code or in the app's permissions.

</details>

<details>
<summary>Battery use and system services</summary>

Checks are short and run through WorkManager at the interval you set, so battery use is small. The app respects Doze, and wake locks keep checks from being delayed. Service Keeper is made for services of installed apps. Android manages its own system services.

</details>

## Roadmap

- F-Droid and IzzyOnDroid, the [metadata](fastlane/metadata/android/en-US) is ready
- Success and failure numbers per service
- Custom restart commands
- Tasker and other automation
- Home screen widget
- AMOLED themes
- Grouped notifications
- More filters in the history
- Restart dependent services in order

Missing something? [Open an issue](https://github.com/sklndev/Service-Keeper/issues) with the `enhancement` label.

## Contributing

Bug reports, translations and pull requests are welcome, the steps are in [CONTRIBUTING.md](CONTRIBUTING.md). Please test on a real phone, emulators don't support Shizuku. Follow the existing Dart and Kotlin style, comment complex logic and update the docs if needed.

```bash
git clone https://github.com/sklndev/Service-Keeper.git
cd Service-Keeper
flutter pub get
flutter run                          # debug on connected device
flutter build apk --release          # release APK
flutter build appbundle --release    # Play Store bundle
```

The app was prototyped and developed with heavy use of Claude as an AI pair programmer, an approach often called vibe coding. If you find bugs, [open an issue](https://github.com/sklndev/Service-Keeper/issues). Thanks to [Shizuku](https://github.com/RikkaApps/Shizuku), which makes this possible without root, and to the Flutter and Kotlin communities.

If Service Keeper helps you, a ⭐ helps others find it.

<div align="center"><sub>

[Report a bug](https://github.com/sklndev/Service-Keeper/issues/new?labels=bug) | [Request a feature](https://github.com/sklndev/Service-Keeper/issues/new?labels=enhancement) | [GPL v3 or later](LICENSE) | Copyright © 2025 Shaun Kleyn

</sub></div>
