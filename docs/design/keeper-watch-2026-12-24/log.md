# Keeper's watch: main screen redesign

## Brief

Power users set Service Keeper up once and rely on it. On opening it they want, in order: is everything alive, what stopped and how to fix it, and proof the app is doing its job.

## Explored

| Axis | Options considered |
|---|---|
| Concept | keeper's watch (24 h dial), logbook (editorial), roll call (icon grid), pulse trace, switchboard |
| Layout | hero and cards, hairline rows, icon grid |
| Type | Inter display size for status, editorial 44 sp headline, system defaults |
| Colour | theme roles only, so wallpaper colours keep working |
| Signature moment | a restart appearing as a spike, scrubbing the ring, ring drawing itself |

Three directions were rendered side by side: `directions.png`.

**Picked A, the watch.**

- Over B (logbook): keeps the quick mode switch and the cards, and the dial is the more distinctive object.
- Over C (roll call): C hides detail and grows badly with more apps.
- Taken from B: the status is said in plain words.

## System

- **Colour:** `ColorScheme` roles only. Restart spike `primary`, failed `error`, quiet tick `outlineVariant`, hand `onSurface`, mode switch `primaryContainer`, stopped `errorContainer`.
- **Type:** Inter (already bundled). Status 26 sp, weight 640, optical size 32. Card name 15 sp 600. Card status 12 sp. Tabular figures for counts and times.
- **Space:** 4 dp grid. 12 dp margins, 8 dp between cards, 72 dp card.
- **Radius:** 12 dp cards, unchanged.
- **Motion:** arrive `cubic(0.32, 0.72, 0, 1)`. Ring draws in 700 ms. Spike grows 450 ms with a small overshoot. Words swap in 260 ms, old out before new in. Check light turns once per 1.1 s. Reduced motion keeps fades and the progress light.

## Motion and the principle each one uses

| Motion | Purpose | Principle |
|---|---|---|
| Ring draws round to "now" | origin | staging |
| Hand lands on now | state | slow out |
| New spike overshoots and settles | feedback | follow-through |
| Light travels round while checking | feedback | arcs |
| Chevron becomes menu | state | timing |

## Assets

None generated. The dial is drawn in code so it follows wallpaper colours, and the app's own icons are the imagery.

## Behaviour that moved

- Add service moved from the floating button to the top bar.
- "Run monitor now" and "Check statuses" became one "Check now" under the dial. Pull to refresh still reads statuses.
- The green Shizuku banner became the "Shizuku up" line under the dial.
- A card's menu shows once the card is open.
- "App restart on/off" left the card header. It is still in App settings.

## Verification

Rendered with Flutter on the Mac against a faked native side and sample data. Sizes: 411x915, 360x640 at 1.3x text, 915x411. Dark, light, Chinese, reduced motion. Not run on a phone.

## Critique, round 1

Fresh critic, Apple Design Award criteria: Innovation 5, Interaction 5, Visuals and Graphics 6. Average 5.3. No "wow" moment yet. It scored the captures taken before the fixes below, and they were not scored again.

Fixed:
- A stop now tints the ring red, the Restart button is red, and the title counts stopped services.
- "Checked N ago" sits under the dial, so the verdict can't look stale.
- Stopped apps sort first.
- Failed restarts are counted in words.
- The first mode slot is always the off symbol. It showed a tick when healthy.
- The headline no longer jumps in size as it changes.
- The chevron stays put, and the card menu moved into the open card.
- The mode switch dims while nothing is watched.
- The check light is a neutral colour, idle ticks are stronger, and the hand is shorter.

Changes to the decisions above:
- Status title is now "All services running" or "N service stopped".
- The menu is a ⋯ button at the foot of an open card.

## Open issues

- The mode switch on every card outweighs the dial. Moving it into the open card is the user's call.
- Large text (1.3x on a 360 dp phone) wraps card lines badly.
- Landscape shows about two and a half cards.
- Scrubbing the dial doesn't highlight the matching card.
- The countdown rings round app icons are unexplained.
- The verdict covers services only, not the Accessibility and Notifications tabs.
- 12 h readout against a 24 h dial.
- Not run on a phone.

## 2026-12-25, after critique

- User decision: the mode switch moved from every card header into the top of the open card (all three tabs). Closed cards no longer show Monitoring vs Notifications. states.png predates this.

## 2026-12-25, swipe cards from feature/new-ui

- Services tab: apps are one connected card run, services another inside the open card. Swipe right restarts, swipe left removes after the existing confirm. No restart direction without Shizuku.
- Code copied from the branch into lib/widgets/m3e_dismissable (column variant only, with LICENSE). The published package needs Flutter 3.47. New dependency: motor.
- Lost: the open card header no longer pins. The Disabled/Monitor/Notify legend went (the mode row says it).
- Accessibility and Notifications tabs unchanged. Render: swipe-cards.png

## 2026-12-25, floating nav bar

- lib/widgets/expressive_nav_bar.dart from feature/new-ui (ported there from FilePipe/ObtainX, GPLv3). Contextual button beside it: add on Services, refresh elsewhere. Both left the app bar.
- Changed from the branch: pill and button centred together and scaled down if too wide, reduced motion, screen reader labels.
- Render: nav-bar.jpg (thick dark rings are how the test renderer draws shadows).

## 2026-12-25, Flutter 3.50.4, stripes, swipe labels, preview install

- Flutter 3.44.2 to 3.50.4, Gradle 9.5.0, AGP 9.3.1, Kotlin 2.4.20, CI pins updated.
- R8 keep rule for Room: without it the release build crashed at startup in WorkManager.
- Plugins forced to compileSdk 36 (file_picker was on 34).
- "+" button is the nine-bump cookie. Cards have a status stripe, swipe backdrops have labels.
- Preview installed as me.skln.servicekeeper.preview (temporary applicationIdSuffix, reverted).

# Round 2, 2026-12-25: the watch unrolls, Material 3 Expressive everywhere

## Brief

All three tabs and onboarding, in the language of FilePipe, Remember, ObtainX and M3E Explosion (studied on the phone and from their repos, videos and screenshots), plus ideas from the Claude onboarding design and the Stitch concept. Inspiration, not copies.

## Explored

Rendered side by side in `directions2.jpg`: A, the dial unrolls into a timeline as you scroll. B, a status card with a straight timeline. C, the dial shrinks to a badge beside the title.

**Picked A.** Nothing else does it, it keeps history on screen while browsing, and it gives sideways and small screens room. B reads as any status card. C's tiny ring is unreadable.

## System

- **Colour:** `ColorScheme` roles only. A wash of `primaryContainer` falls from the top (420 dp). Cards `surfaceContainerHigh`. Status stripe `primary`, `error`, `outlineVariant`.
- **Type:** Inter. Verdict 22 sp, weight 640, optical size 32, scaled 1.3 inside the ring. Section labels 13 sp 600.
- **Shape:** card runs 24 dp outside, 4 dp between. The nine-bump cookie for "+", selected avatars, empty states and onboarding badges. Buttons are pills that square off to 12 dp while pressed.
- **Space:** 12 dp margins, titles on x=20, card icons on x=28, arrows and the overflow button on one line.

## Motion

| Motion | Purpose | Principle | Timing |
|---|---|---|---|
| Ring unrolls into the timeline with the scroll | continuity | arcs, staging | scroll-linked, rests at either end |
| Title leads to the top, Restart follows | continuity | overlapping action | ease-out, then 20% later |
| Ticks part around the passing words | staging | staging | with the scroll |
| Red heals round to now when mended, new spike overshoots | feedback | follow-through | 600 ms, 450 ms |
| Avatar turns into a cookie tick | state | squash and stretch (scale) | 300 ms |
| + grows into the picker | origin | staging | 420 ms in, 300 ms out |
| Loader turns and changes shape | feedback | arcs | 3.25 s loop |
| Connected buttons and pills morph on press | feedback | squash | 200 ms |

Reduced motion: the header is either ring or line, transitions cut or fade, demos rest on their finished state, the loader only turns.

## Behaviour that moved

- No app bar. Each tab's verdict is its title, with refresh and the menu beside it.
- "+" adds on every tab (Android's permission screens on the other two). Refresh moved to the header.
- The three-slot switch became labelled Off, Monitor, Notify buttons. Its explainer tip is gone.
- Card and service menus are bottom sheets.
- Selection actions float in a toolbar above the bar. Back clears the selection.
- Countdown rings round app icons are gone. The open card shows the countdown.
- Banners became cards in the list, one tip at a time.
- Permission tabs group by revoked, watched and not watched, with a Fix button, swipe to manage or stop.
- Long-pressing an app's name selects. A tooltip used to swallow it.
- Onboarding: five pages, with real permission grants.

## Critic, round 2

Fresh critic, ADA criteria: Innovation 6, Interaction 5.5, Visuals 5.5, average 5.7. Scored before these fixes and not rescored.

Fixed: the dial counts revoked access and the tabs are badged. History stays neutral when something stops. Title and button fade through the unroll. Selection toolbar replaces the nav bar. A plus only adds. Failed count opens history. A restart is named under the dial. Onboarding page 1 no longer repeats pages 2 and 3. Finishing without Shizuku is the quieter button. Shorter tip, sentence case, one error button, plain ripple.

## Open

- Open card has too many controls (switch, menu, card menu, chips). Needs a one-row-per-service pass.
- Onboarding has no live dial and keeps the 3D hero.
- Landscape dial is small and leaves space unused.
- Card stripes on every card: critic says mark only stopped.
- Add-service picker, settings and history screens are still the old design.
- Up to three notice cards can stack and push apps down. Tips should wait for warnings to clear.
- An app name can show as its package ending in the "restarted" line.
- No home screen widget.

# Round 3, 2026-12-25: user feedback from the phone

- Read setproduct's Material 3 Expressive guide. Applied: bounce on size and position only, shape changes confirm an action, one accent per region, segmented runs for settings, outer radius equals inner plus padding.
- **Restart:** a light runs round the card being restarted, solid part is progress, line reads "2 of 7 services restarted". Header counts the lot. Rows turn green one by one.
- **Open card:** tinted body with lighter rows, status stripe the full height, one row per service with details in a sheet, footer of two named actions and More.
- **Nav bar:** four styles. The spring is Remember's (damping 0.5, stiffness 200) on the whole tab width. The old one never bounced because its controller clamped to 0 and 1. A tap across two tabs no longer selects the middle one. Services has a stopped count.
- **Liquid glass:** `shaders/liquid_glass.frag`, ported from FilePipe (GPLv3). Falls back to frosted without Impeller. The pill checks its screen position after each frame, because a closing page moves it without a repaint.
- **Settings:** `Look` in `lib/look.dart` holds theme, black, colour, palette, shading, size, gradient, blur, font, nav style, haptics and swipes.
- **Splash:** native flag, shown in a new process or after a swipe from recents. Back moves the app to the background.
- **Service Keeper off:** `KeeperGaps.kt` keeps a heartbeat and uses Android's exit record. The dial shows a dotted track, the line under it says how long, scrubbing says why.
- **History:** a dial with a day picker, and a history of all apps in the menu.
- **Toasts** say what a mode now does. In `lib/watch_toast.dart`.

Open: settings in Look are not in backups. Wide screens and TalkBack not rechecked.

## Services that can't be started, 2026-12-25

- `UnstartableServices.kt` records a service once a start failed, Android refuses it to the shell, and an app relaunch did not help or is off. It is cleared when the service runs again.
- Such a service gets no more automatic tries. It shows as "Can't be started" in grey, outside the stopped count, the badge and the dial's failures. History keeps every event.
- Seen on the phone: 3 services marked, in KinScreen, Life360 and Petverse.
- Real states are read on open and resume, since a relaunch is only assumed to have worked. A queued relaunch no longer counts as failed on the dial.
- Glass bars looked thicker at the bottom: the shadow left a clean strip under the pill. `_GlassShadow` cuts out the pill itself.

## Card edges, 2026-12-25

- In wallpaper colours cards matched the page: `dynamic_color` leaves out the container tones and Flutter falls back to `surface`. `_withCardTones` in `main.dart` fills them in.
- Every card also has a hairline (`cardEdge`). Shadows were tried and dropped, they muddy the 3 px gaps between cards.

## Round 4, 2026-12-25: settings that work

- **Cards:** an open card is one colour from top to bottom and ends in round corners. The hairline is 7% ink over the card, since the scheme's outline is much darker in some palettes.
- **Surface shading** did nothing, because FlexColorScheme leaves the container tones alone. Now blended as in FilePipe, 22% dark and 10% light at 100% (FilePipe uses 24 and 15, which was grey here).
- **Bottom blur:** four stacked blurs each showed their edge. Now FilePipe's shader (`edge_blur.frag`), whose radius starts at nothing.
- **Other settings that did not work:** background, blur, bar style and swipes only showed after something else redrew the shell. Turning interval checking off left the scheduled jobs running. Reset look skipped wallpaper colours and colourful cards.
- **New:** mesh backgrounds, saved colours with a hex field, info tips, values on buttons, history retention, backup folders with automatic backups, import beside restore, updates.
- **Left out from FilePipe:** separate second and third colours, exact alarms, main button action, folder access. They have no counterpart here or little use.

## Round 5, 2026-12-25: styles

- **Styles:** Expressive, Material, iOS, Frosted. One tap sets the bar, cards, buttons, corners and gaps. Cards and buttons can then be changed on their own. Glass styles switch to the mesh background, or there is nothing to see through them. Colours stay.
- **Corners:** an open card and its neighbours are fully round where they meet, with a wider gap. Only neighbouring closed cards have small corners.
- **Dial:** with coloured cards, each spike is split by app colour, with a red dot at its end for a failure. Colours are moved to a readable lightness.
- **Menus** in settings dim the screen, and blur it if blurring is on.
- **Muted colours**, **palette chips**, and one **Auto backup** switch (after changes, daily or weekly) in place of two.

## Round 6, 2026-12-25: platform styles

- **iOS was wrong:** its cards were liquid glass. Apple: "Don't use Liquid Glass in the content layer" (HIG, Materials), and WWDC25 session 219 names a table view as the example. Now: solid joined rows on grey, with glass on the bar, "+", header buttons and menus. Liquid cards stay as a separate option.
- **iOS controls:** wide switch with a capsule thumb that turns to glass when pressed, capsule slider, sliding segments, plain values with arrows, labelled tab bar, centred titles, slide transitions. The switch size (64 x 28) is from memory, Apple's pages give no numbers.
- **Material:** outlined segments, the current slider, a round loader.
- **Oreo:** Material Design 1. 2 dp cards with a shadow that split when opened, thin switches, flat capital buttons, fixed bottom bar, round "+".
- **KitKat:** Holo. Colours from AOSP `colors_holo.xml`. Rows without cards, ON/OFF switches, underlined tabs, halo sliders. Holo blue is used for marks, a darker one for text.
- **Colours:** these three use their system's own accent. The chosen colour or wallpaper is kept and returns with the other styles.
- **Status colour on cards** can be turned off. A stopped app still says so in red.

## Round 7, 2026-12-25: checked on the phone

- **Oreo** redone from 8.1 screenshots: teal, grey app bar, rows on the page with a line only after each group, values under their names. **KitKat** redone from a Settings screenshot: Holo's black to #272D33 fall, grey capital headings, #0882A9 switches. It is dark unless Light is chosen.
- **Select Service** had its own hard-coded colours. It now uses `RunCard`, `SectionLabel` and the theme, and builds its rows as they scroll in.
- All six styles looked at on the phone: settings, home, an open coloured card, Select Service.

## Relaunch countdown, 2026-12-25

Tested on the phone with two throwaway apps whose services only start with the app.

- Snooze for 1, 2, 5, 10 or 15 min. Each app has its own time. 15 is the main button and what swiping away means.
- Fixed: a snooze ended early if the service ran for a moment. A service that died soon after a relaunch was ignored for a day even once it ran again. An app that joined at the last second got one second of warning.
- Fixed: a cancel was forgotten when Android logged a stop for a service that was already dead. It now ends only once the service is seen running.
- Select Service loads the icons of the rows on screen, at 144 px, off the main thread (#10).
- Also checked: dark mode, media playing, screen off and locked. Behind the lock there is no countdown and the app is relaunched straight away.
- Fixed: switching between light and dark threw the user back to the home page. The activity had no `configChanges`.
- Fixed: uninstalling a monitored app led to a countdown to open it.

# Pass 3, 2026-12-25 evening: one watch, from launch to home

Branch `feature/watch-redesign`, on top of a9ffb3c. Nothing here is committed yet.

## Checklist

- [x] Explore: three onboarding directions rendered (`directions3.jpg`)
- [x] System: tokens moved into the theme (`titleStyle`, `dangerButton`, letter spacing)
- [x] Assets: the logo traced into `KeeperMark`, no pictures needed
- [x] Polish
- [x] Verify
- [x] Critique, one round
- [x] Final pass

## Onboarding

- **A, swipe it away:** an app is thrown off the dial and comes back, leaving a mark. **Picked.**
- **B, while you slept:** one night told by a dial larger than the screen. The best still, but it is only watched, and its story is invented.
- **C, one page:** a statement, the timeline, three permissions. Fast, but never shows what the app does. Its headline went into A.
- Five pages became three. The dial never leaves the screen. On the last page it sleeps until Shizuku is allowed, where the Services tab has it.
- Off, Monitor and Notify are learned by what happens to the app.
- **Shaun's call:** the dial replaces the shield picture asked for on 2026-12-23. The file is still in `lib/assets`, only not shipped.

## Launch

- The splash loads the app behind it and shrinks into the dial: 1.45 s, was 2.4 s and then a cut.

| Motion | Purpose | Principle | Timing |
|---|---|---|---|
| Logo's switch goes on | feedback | anticipation | 240 ms |
| Teal page shrinks into the dial | continuity | staging, arcs | 500 ms, ease in-out |
| App follows the finger, then its speed | feedback | follow-through | spring 60, damping 1 |
| App comes back | explanation | exaggeration, overlapping action | spring 200, damping 0.5, as the nav bar |
| Hop until touched | explanation | anticipation | three times, 13 dp |
| "Stopped" fades with the app's distance | state | secondary action | linked to the finger |

Later: the red tint on the dial's last hours went (it read as downtime), and a light circles while a thrown app is being looked for.

## Also changed

- History groups events into stories. Tap one for every step.
- From 720 dp wide: dial or verdict and navigation left, list right. Tablets get the day as a log under the dial.
- Badges sit off the icons. Notifications use the logo (`ic_stat_keeper.xml`).

## Critic, pass 3

Fresh critic: Innovation 7, Interaction 6, Visuals 7, average 6.7. Scored before these fixes and not rescored.

Fixed: a revoked app is red in the list too, with a Fix button. Stopped cards have Restart. The readout gives the exact time. Failures have a dot as well as a colour. Hours sit on their ticks. Shizuku setup goes get, open, allow. Shizuku missing is shown in red. History counts tries.

## Open

- The dial shows repairs, not how long something was down.
- No home screen widget.
- Adding an app still means picking a service.
- Wide History and Accessibility leave space unused.
- Hour numerals go at large text sizes.
- Not run on a phone: throw, haptics, splash, TalkBack.

## Shaun's feedback from the phone, 2026-12-25 evening

- **Splash was boring.** Now a watch being wound: the hand goes round once and drops the day's ticks into place, throws the logo's switch, and a ripple runs through the ticks. The ring then lands on the real dial. 1.68 s.
- **The line ignored touches,** because the tabs took them first. It now claims a sideways drag after 7 px. A tap shows its answer for 4 s, on the ring too.
- **Zoom:** 1, 2, 4 and 8 times. Stretched, a drag moves the line and a tap reads it. It heads for the tapped time, or else the latest hours.
- **Restarts and failed become cards** as the ring opens. They part first and then grow, so they never cross. Both open History. "All running" stays the title, since a card would repeat it.
- The pinned header is 44 dp taller for this.

## Second round of feedback, 2026-12-25 evening

- **Splash:** up to eight of the user's own apps spring out from behind the logo, turn slowly round it, and fly to their cards. 1.9 s. An app without a visible card goes into the dial.
- **Cards rise into place** one after another (`Arrive`), 55 ms apart, once.
- **Fade open cards:** setting under coloured cards, off by default.
- **Selected mode on a coloured card** is a deep or pale shade of the app's colour (`AppGroupCard.accentOn`). It was plain black or white.
- **New access** (`NewAccess.kt`): asks whether to watch an app once it is *given* accessibility or notification access, not at install. Watched access is put back when missing, so a yes at install would grant it for the user. Asked once per app and kind, again after a reinstall. Setting: Ask about new access.
- Fixed: access switched off here was watched again the next time the list loaded. Only the very first start adopts what it finds.

# Pass 4, 2026-12-25 night: how long, and why

On top of 4faaf67. Scope: what the pass 3 critic said it would take to win.

- [x] Explore: downtime on the dial, the week, the widget, adding an app (`directions4.jpg`)
- [ ] System: outage colour and arc, widget tokens
- [ ] Assets: none expected, all drawn in code
- [ ] Polish
- [ ] Verify
- [ ] Critique, one round
- [ ] Final pass

## Picked

- **Downtime: an arc of true length inside the ring** (d1). A wedge smears over the ticks, red ticks read as failed restarts. Outside the ring is what Service Keeper did, inside it is time without protection. Under a minute is not drawn.
- **The week: a spiral** (w2), one turn per day, today outermost. An app that is stopped every night becomes a spoke. It is a watch's mainspring, which suits the wound launch. Lines (w1) need reading, a summed dial (w3) loses the days.
- **Widget: the round face when small, the line when wide** (g1, g3). The cookie shape crowds the dial.
- **Adding: a grid of icons under the dial** (a2). Tap one and it flies onto the dial, which is what being watched looks like at launch and in onboarding. Services stay behind a sheet, for those who care. A list (a1) is what everyone has, one question at a time (a3) is slow with 200 apps.

Build order: downtime model, dial and cards, History week and pattern, adding, widget. The harness lives in the scratchpad and is copied to `test/_design` while working.

Progress: downtime model (`outage.dart`), arcs, "since", cards and readout done. History has Day and Week (`history_dial.dart`, `week_spiral.dart`), the ring winds up over 900 ms (anticipation, staging: the spoke lights last), `stop_pattern.dart` finds the hour an app is stopped most days. Next: adding apps, then the widget, then critic.

Progress: adding apps (`service_picker_screen.dart`, `app_choice.dart`, `services_sheet.dart`, `suggested_apps.dart`) and the widget (`KeeperWidget.kt`, `WatchFace.kt`, `WatchDay.kt`) are built. The widget was drawn with its real code on the phone through `app_process`, not installed: `scratchpad/widget.sh`. `/data/local/tmp/skw` on the phone is mine, remove at the end. Next: styles, all tests, critic, final pass.

Built and checked: all of the above.

## Critic, pass 4

Fresh critic: Innovation 8, Interaction 7.5, Visuals 7.5, average 7.7 (6.7 in pass 3, another critic). Not rescored after the fixes.

Fixed: the weekly finding is a card on Services with a link to battery settings. Ticks sit on their quarter hour. The unroll keeps its verdict readable and its words under the line. The week has day initials and a hand, its text arrives with the spoke, its hours appear once, failures never fade. The numbers follow an open card's app. One Restart button when one app is stopped. The adding ripple starts where the icon lands. Smaller dial when adding. Widget: 00 and 12, larger app name. The first tip explains the dial's marks.

Fixed on the way: `AnimatedSize` fails with animations off, so `SmoothSize` replaces it. The picker's snack bar outlived its screen.

## Glass, borders and tilt (Shaun, 22:39)

- From four reference videos and a picture: clear body, 1 px rim lit where the light enters and again where it leaves, shade just inside, a pool of light opposite, colour only at the rim. `liquid_glass.frag` for what floats, `GlassRim` for cards and buttons.
- One light, `GlassLight`, fixed in the room: `TiltSensor.kt` sends gravity, so it moves round the glass as the phone turns. Off with reduced motion or in Settings. The sensor runs only while glass is on screen.
- New settings: card opacity, card border, border colour (default or the app's), border opacity, shine follows tilt.

## Open

- No measure of "kept alive" as a share of the day. Shizuku outages don't say since when.
- No per-card strip of the day.
- Not run on a phone: the widget on a launcher, tilt, glass while scrolling (every glass card repaints as the light moves), TalkBack.

## Glass everywhere (Shaun, 22:58 to 23:06)

- A stack of cards is lit as one piece: one bright outline, faint lines between cards, one pool of light.
- Card and button edges use the floating bar's rule instead of a corner to corner fade, and the grey card line is gone under glass.
- Buttons = Liquid now reaches every style: mode and action buttons, switches, sliders, chips, pills, menus, dialogs, sheets, tips, snack bars.
- The multi-select bar is made like the navigation bar.

## Compact card buttons and performance warnings (Shaun, 23:27)

- Appearance, "Compact card buttons": mode as a menu, Restart all, and a More menu (History, Choose services, App settings, Report issue, Remove app) in one row at the top of an open card. On all three tabs.
- Warnings where the choice is made: glass cards, moving background, tilt and progressive blur say what they cost. Glass with tilt and a moving background together changes the notes and says so once as it turns on. Intervals under 15 minutes already warned.

## Settings grouped (Shaun, 23:35)

- Watching: Monitoring (notifications, ask about new access, interval checking), App relaunch.
- Look and feel: Style and colour, Cards, Glass and effects, Navigation bar, Interaction.
- App: Backup restore, Updates, General (widget, history length, dismissed banners). Language stays on top.
- "More" on the compact row is a plain dropdown.

## Help and what's new (Shaun, 23:38)

- Menu, Help: a key to the dial's marks, then topics that open. Says only what the code does.
- After an update, a sheet with six highlights, once. New installs never see it. An install with watched apps now skips the welcome, which 1.1.5 users would otherwise have been shown.
