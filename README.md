<div align="center">

<img width="100%" src="assets/banner.png" alt="Service Keeper, keep your Android services running">

An Android app that watches background services and restarts them when the system kills them. No root needed, it works through [Shizuku](https://shizuku.rikka.app/).

**2.0 is a major redesign:** one dial for your whole day, a home screen widget, a week view that finds why an app keeps stopping, and six styles with liquid glass.

[![Release](https://img.shields.io/github/v/release/sklndev/Service-Keeper?style=flat&color=0f8f7c&labelColor=0b2f2a)](https://github.com/sklndev/Service-Keeper/releases)
[![Downloads](https://img.shields.io/github/downloads/sklndev/Service-Keeper/total?style=flat&color=0f8f7c&labelColor=0b2f2a)](https://github.com/sklndev/Service-Keeper/releases)
[![Build](https://img.shields.io/github/actions/workflow/status/sklndev/Service-Keeper/build.yml?style=flat&labelColor=0b2f2a&label=build)](https://github.com/sklndev/Service-Keeper/actions/workflows/build.yml)
[![Android 8+](https://img.shields.io/badge/Android-8+-0f8f7c?style=flat&labelColor=0b2f2a&logo=android&logoColor=white)](#setup)
[![Flutter](https://img.shields.io/badge/Flutter-Kotlin-0f8f7c?style=flat&labelColor=0b2f2a&logo=flutter&logoColor=white)](#how-it-works)
[![GPL v3](https://img.shields.io/badge/license-GPLv3-0f8f7c?style=flat&labelColor=0b2f2a)](LICENSE)

<a href="https://github.com/sklndev/Service-Keeper/releases/latest"><img height="58" src="assets/download.png" alt="Download APK"></a>

[What it watches](#what-it-watches) | [Themes](#themes) | [Setup](#setup) | [Relaunching apps](#relaunching-apps) | [How it works](#how-it-works) | [Help](#help) | [Contributing](#contributing)

</div>

> **AI disclosure:** this project was built with significant AI assistance (Claude). All code has been reviewed and tested on physical devices (Android 16 and 17).

| <img width="180" src="fastlane/metadata/android/en-US/images/phoneScreenshots/1.jpg" alt="The dial with everything running"> | <img width="180" src="fastlane/metadata/android/en-US/images/phoneScreenshots/2.jpg" alt="A stopped app and how long it was down"> | <img width="180" src="fastlane/metadata/android/en-US/images/phoneScreenshots/3.jpg" alt="The week view"> | <img width="180" src="fastlane/metadata/android/en-US/images/phoneScreenshots/4.jpg" alt="Adding apps"> | <img width="180" src="fastlane/metadata/android/en-US/images/phoneScreenshots/5.jpg" alt="Choosing what an app gets"> |
|:---:|:---:|:---:|:---:|:---:|
| **The dial** | **Downtime** | **Week view** | **Adding apps** | **Per app** |

| <img width="180" src="fastlane/metadata/android/en-US/images/phoneScreenshots/6.jpg" alt="Accessibility access"> | <img width="180" src="fastlane/metadata/android/en-US/images/phoneScreenshots/7.jpg" alt="Home screen widget"> | <img width="180" src="fastlane/metadata/android/en-US/images/phoneScreenshots/8.jpg" alt="The timeline"> | <img width="180" src="fastlane/metadata/android/en-US/images/phoneScreenshots/9.jpg" alt="Liquid glass"> | <img width="180" src="fastlane/metadata/android/en-US/images/phoneScreenshots/10.jpg" alt="Other styles"> |
|:---:|:---:|:---:|:---:|:---:|
| **Accessibility** | **Widget** | **Timeline** | **Liquid glass** | **Styles** |

<sub>The apps shown are made-up samples.</sub>

## What it watches

| | When something goes wrong |
|---|---|
| Background services | Restarts a service the moment Android kills it |
| Accessibility services | Turns them back on when Android revokes access |
| Notification listeners | Turns them back on when the system disables them |

- One dial for the last 24 hours, with how long anything was down, which unrolls into a timeline
- A week view that shows the hour an app keeps stopping at
- Asks whether to watch a new app when it gets accessibility or notification access
- A home screen widget (beta) with a Restart button. If it looks wrong, send its log from Settings, Home screen widget
- Scheduled checks as a safety net, from every 5 minutes to every 4 hours, set per service
- Monitoring continues after a reboot and after app updates
- Automatic backups to folders you choose
- English and Simplified Chinese
- No analytics and no ads. The internet is only used to check for updates, which is off by default

## Themes

| Style | What you get |
|---|---|
| Material 3 Expressive | The default, with wallpaper colours and a floating bar |
| Material | Material's own segments, sliders and a bar with every name |
| iOS | Liquid glass over a soft mesh, and Apple's switches |
| Frosted | Frosted glass cards over a soft mesh |
| Android 8 Oreo | Flat rows, raised switches and the bar fixed to the bottom |
| Android 4.4 KitKat | Holo blue, ON and OFF blocks and underlined tabs |

On top of any of them: liquid glass for cards and controls with a shine that follows your phone's tilt, your own colours and palettes, plain, gradient or moving backgrounds, pure black, fonts, interface size, card opacity and borders, and compact card buttons.

## Setup

You need Android 8.0 or later (tested on Android 16 and 17) and Shizuku. Service Keeper cannot restart anything without it.

1. Install [Shizuku](https://play.google.com/store/apps/details?id=moe.shizuku.privileged.api) from the Play Store
2. Turn on **Developer Options** and **Wireless Debugging**
3. In Shizuku, tap **Pair using Wireless Debugging** and follow the steps until it says **Running**
4. Install the APK from the [latest release](https://github.com/sklndev/Service-Keeper/releases/latest). `app-release.apk` works on every phone, the others are smaller versions for one processor type
5. Open Service Keeper and allow Shizuku access
6. Tap **+** and tap the apps that should keep running. Hold an app to pick its services

The three dots open **History**, **Settings** and **Help**. Help explains every screen and the marks on the dial.

Also listed in [CoreFetch](https://github.com/elhizazi1/ShizuCoreFetch) and [awesome-shizuku](https://github.com/timschneeb/awesome-shizuku).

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

Before an automatic relaunch you see a 10-second countdown with **Now**, **Snooze 15 min** and **Cancel**, with shorter snoozes in the notification. It can also wait while music or a video is playing. If a relaunch is not allowed yet, it is kept and tried again later.

## How it works

```mermaid
flowchart LR
    E[logcat<br>ActivityManager] -- service stopped --> D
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

**Live watching:** a foreground service reads `logcat`, so a stopped service is restarted at once.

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
| `INTERNET` | Only to check GitHub for updates, off by default |
| `REQUEST_INSTALL_PACKAGES` | Install an update you chose to download |
| `RECEIVE_BOOT_COMPLETED` | Continue after a reboot |
| `WAKE_LOCK` and `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` | Keep Doze from delaying checks |

</details>

## Help

<details>
<summary>A service is not restarted</summary>

1. Check that the dial does not say "Not watching", which means Shizuku is off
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

The dial says "Not watching" while Shizuku is down. The checks keep running and restarts work again once it is back.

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
- **No data is collected.** The internet permission is only used to check GitHub for updates, which is off by default. All your data stays on your device.

</details>

<details>
<summary>Battery use and system services</summary>

Checks are short and run through WorkManager at the interval you set, so battery use is small. The app respects Doze, and wake locks keep checks from being delayed. Service Keeper is made for services of installed apps. Android manages its own system services.

</details>

## Roadmap

- F-Droid listing, the [build recipe](docs/fdroid) is ready
- A "kept alive" share of the day per app
- Tasker triggers
- More languages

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
