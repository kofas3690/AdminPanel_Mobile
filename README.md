# AdminPanel mobile (companion app, 0.28.1)

Monitor your AdminPanel server from your phone. It can pair, show the dashboard (CPU, memory, disk, alerts, backup, restart-needed), unpair, and has a **Services** screen: search, Failed filter, recent log lines, and Start / Stop / Restart with a confirmation (extra warning for nginx, ssh, the panel itself and network services). Look-only phones and viewers see the same screen without the buttons. An **Updates and restart** screen shows pending updates (security ones marked), checks for and installs updates with live progress, says whether a restart is needed, and books or cancels a restart (in 30 minutes, 1 hour, at 03:00, or a picked time).

An **Alerts** screen (the bell on the dashboard, with an unread count) lists what went wrong on the server, newest first, with filters, read marks and links to the right screen. Optionally the phone also checks for new alerts while the app is closed and shows a notification.

Needs **AdminPanel 6.3.0 or newer** on the server (**6.5.0** for alerts). With **6.4.0 or newer** the app asks the panel what this phone may do (the *Mobile API v1* contract, `docs/server-contract-v1.md`) and shows buttons only for what is allowed; on 6.3.x it falls back to the old role-based behaviour. Features from later roadmap phases (alerts, history, backups, audit) appear only when the panel says it has them.

## Look
Light and dark themes. The app follows the phone by default; the **three-dot menu** on the dashboard has *Theme: Match phone / Light / Dark*, and the choice is remembered (it survives unpairing). All colours live in `lib/ui.dart` (`AppColors.light`, `AppColors.dark` and `buildTheme()`); widgets read them with `context.c.ink`, `context.c.brand` and so on, so a theme change repaints everything. To retune the look, change those two palettes.

## Alerts and notifications (0.7.0)
- **Alert center:** needs panel 6.5.0. The panel keeps the log; read marks and filters are per phone.
- **While the app is closed:** *Alerts, Notification settings, Alerts while the app is closed*. Android runs a check about every 15 minutes (it chooses the exact time to save battery, so allow up to 15 to 30 minutes of delay), asks the panel what is new for this phone and shows a notification with the title only. It needs notification permission (Android asks) and the pinned connection to the panel to be reachable from the phone at that moment (for an SSH tunnel plus `adb reverse` setup, that means only while the tunnel is up, so for real use pair over Wi-Fi or a VPN). Unpairing stops the checks.
- **Updating from 0.6.0:** this version uses newer plugins, so the project needs Flutter 3.38.1 or newer (`flutter upgrade`; `flutter pub get` will say if it is too old). Then, once, run `.\tools\android_notifications.ps1` (Windows) or `sh tools/android_notifications.sh` (Linux/macOS). It enables Android *core library desugaring* in `android/app/build.gradle(.kts)`, which the notification plugin requires. `setup.ps1` and `setup.sh` do this for you on a fresh project.
- Push delivery (instant) is not built yet; the panel already records a provider for each phone, so it can be added without changing the screens.

## Checking everything at once
Run `powershell -ExecutionPolicy Bypass -File tools\verify.ps1` (Windows) or `bash tools/verify.sh` inside the project. It runs pub get, the widget setup, `flutter analyze` and `flutter test`, prints OK or PROBLEM for each, and writes `verify-report.txt`. It does not change your code. Send that one file if anything fails.

## A new look (0.73.0)
Purple, teal and ember colours, see-through glass cards over soft coloured lights, light by day and dark by night, and a floating bottom bar. Home shows the server's logo, a big health ring and three small gauges. Details: `docs/release-v0.73.0.md`. Part 2 (0.74.0): the server list with logos and health rings, a big gauge on Performance, and alerts grouped by day (`docs/release-v0.74.0.md`).

## Help for new users (0.72.0; the setup list needs panel 7.9.66)
Three welcome slides the first time the app opens; a short tip the first time you open the main screens; and **Set up this server** on the home screen, with a tick for each thing that is done. **More, Tips and setup list** turns them off, or shows them all again. Details: `docs/release-v0.72.0.md`.

## 0.71.1
Fixes the build: 0.69.0's disk and container graphs had two Dart syntax errors (`lib/performance_page.dart`). Details: `docs/release-v0.71.1.md`.

## Maintenance during updates (0.71.0, needs panel 7.9.59)
**Maintenance** gains **During updates**: switches for which updates start a maintenance window by themselves (the daily container updates, the automatic system updates, and updates an administrator starts). A window started by an update says so. Details: `docs/release-v0.71.0.md`.

## Hang guard (0.70.0, needs panel 7.9.57)
**More, Hang guard** says how the server's last boot ended. After one that stopped without shutting down, it shows what the log says and opens the logs of its last minutes. Administrators on a full phone turn on the three protections: free memory before the server freezes (earlyoom), restart by itself after a kernel crash, and keep the log across restarts. Details: `docs/release-v0.70.0.md`.

## Disks and containers (0.69.0, needs panel 7.9.54)
**Performance** gains disk reads and writes, and each container's CPU and memory (the 8 busiest), with the same touch line and zoom as the other graphs. Details: `docs/release-v0.69.0.md`.

## Maintenance windows (0.68.0, needs panel 7.9.50)
On **Uptime**, monitors in a maintenance window show **Maintenance** (not checked, no alerts), and the windows are listed above them. Administrators start one now (from the list or a monitor's screen, for 15 minutes to a day, for all or chosen monitors) and end one early. Details: `docs/release-v0.68.0.md`.

## Logs (0.67.0, needs panel 7.9.46)
**More, Logs** shows the server's system journal: a chart of errors, warnings and the rest over time (tap a bar to zoom in), filters by priority, source and text, live updates, and each entry's details with **Everything around this time**. A monitor's screen opens the logs around its last failure. Details: `docs/release-v0.67.0.md`.

## The Dashboard on the phone (0.66.0, needs panel 7.9.45)
**Performance** gains 30 days, network down and up, and the Uptime monitors' response times with failed checks in red. Touch a chart to read every chart at that moment; double-tap to zoom all of them in, then Zoom out or Back. Details: `docs/release-v0.66.0.md`.

## Uptime (0.65.0, needs panel 7.9.42)
**More, Uptime** shows the server's uptime monitors (websites, ports, ping, containers and services): which are up, down or failing, each one's uptime over 24 hours and its last checks as a bar. Tap one for its uptime over 7 and 30 days, its response time over 1 hour to 30 days, and its certificate. Administrators on a full phone can check now, pause and resume. A notification that a monitor is down opens it. Details: `docs/release-v0.65.0.md`.

## Recreate says what blocks it (0.64.0, needs panel 7.9.38)
When a container cannot be recreated from the panel (it has devices, or uses the host's processes, say), its screen says so in place of the Recreate button, before anything is pressed. Details: `docs/release-v0.64.0.md`.

## Time limit and retries (0.63.0, needs panel 7.9.37)
A container on a schedule shows its time limit and retries in its Schedule section, says **Timed out** when a run was stopped for taking too long (there and in its Runs), and says when a booked retry starts. An administrator on a full phone can change them with **Time limit and retries**. Details: `docs/release-v0.63.0.md`.

## Time servers (0.62.0, needs panel 7.9.36)
The Clock screen lists the server's time servers (with chrony), each with how it is doing. When none is reached, usually because the network blocks the secure NTS servers (TCP port 4460), an administrator on a full phone can press **Add pool.ntp.org** or choose up to 5 time servers of their own, used beside the system's own, and later go **Back to the system's own**. Details: `docs/release-v0.62.0.md`.

## Update all (0.61.0, needs panel 7.9.33)
When containers have a newer image, an administrator on a full phone has **Update all (N)** on the Containers screen: every container and stack with a newer image is updated, one after another, each watched and put back as it was if it does not stay up, followed live. Details: `docs/release-v0.61.0.md`.

## A job's runs (0.60.0, needs panel 7.9.30)
A container that runs on a schedule has a **Runs** section on its screen: each run of the last 31 days with when it began, how long it took and how it ended (ended well, failed with its exit code, running now). Tap one to see what it wrote. The notification of a failed run opens the job's screen. Details: `docs/release-v0.60.0.md`.

## Recreate a container from the phone (0.59.0, needs panel 7.9.28)
When a container's image has a newer version, an administrator on a full phone can **Recreate** it on its screen, as on the web panel: the newest image is downloaded and the container is made again with the same settings, followed live until it ends. Others see where to do it. A container of a stack is updated with its stack's **Update**. Details: `docs/release-v0.59.0.md`.

## A container's history and schedule (0.58.0, needs panel 7.9.27)
A container's screen has a **History** section: its CPU, memory (with its limit) and network over the last hour, 6 hours, 24 hours or 7 days, as on the web panel's History tab; a break in a line means nothing was recorded then. A container that runs on a schedule shows **Waiting** between runs, its schedule in words, its next run and how the last one ended; an administrator on a full phone can **Change** or **End** the schedule. Details: `docs/release-v0.58.0.md`.

## Open a container in the browser (0.57.0, needs panel 7.9.25)
A running container's published ports have **Open** buttons: small ones under its name on the Containers screen, and an **Open** section on its own screen (tap to open, or copy). A port on all addresses opens at the address the phone reaches the panel at; a port on the Quick VPN only opens at the VPN address, marked (VPN). The panel says which ports and whether https or http (`open`, contract section 35). Details: `docs/release-v0.57.0.md`.

## Built and released by GitHub (0.56.1, no panel change)
Every push to `main` now runs `.github/workflows/app.yml` on GitHub:
- **Checks:** `flutter analyze` and `flutter test`.
- **Android:** the release APKs (`arm64` and `armv7`), signed with your own release key, with a `.sha256` each.
- **iPhone:** the unsigned `.ipa`, on GitHub's Mac, for Sideloadly or AltStore (`docs/ios-from-windows.md`).
- **Release:** when `pubspec.yaml` has a version with no release yet, it publishes the release `v<version>` with those files and `docs/release-v<version>.md` as its text. A push that keeps the version only builds; the files stay on the run for 30 days.

Once, before the first release: give GitHub your release key with `powershell -ExecutionPolicy Bypass -File tools\ci_secrets.ps1` (or `sh tools/ci_secrets.sh`). It stores four secrets in the repository with the GitHub CLI. Without them the APKs get a throwaway key and nothing is released, because phones would refuse them as an update to the app you installed.

`tools/release.ps1` still builds and checks a release on your PC, if you prefer that.

## Fedora, AlmaLinux and Rocky Linux servers (0.56.0, needs panel 7.3.1)
On a server where packages come from dnf (Fedora and the RHEL family), the app says dnf instead of apt: on the Updates screen ("dnf is free", or which program holds the rpm database and what to do), and in the commands it suggests (`sudo dnf install smartmontools`, `sudo dnf install -y wireguard-tools`). The panel says which tool its server uses in `/capabilities` (`system.package_tool`); an older panel means apt, as before.

Code: `Capabilities.packageTool`, `PanelClient.packageTool`, `AptBusy.tool`. Tests: `test/fedora_test.dart`, with 2 answers recorded from the panel's own code (`*_731`), and a line in `test/vpn_test.dart`.

## Copy to another server (0.55.0, needs panel 7.0.0)
**Backups** has a new row, **Copy to another server**. It shows only for **an administrator on a full (not read-only) phone**, as the copy (panel 6.99.0) is for administrators in the web panel. An alert that a copy failed opens this screen.
- **The state:** copied, the last copy failed (and why, in plain words), no good copy for two days, or a copy runs now; and when the last good copy was.
- **Copy now:** sends the finished backups that are not there yet, after a confirmation. It is followed line by line until it ends, and then says what was sent.
- **Where to:** the user, server, port and folder there, the hour of the daily copy (or that it is off), whether copies there are removed with their backup, a speed limit, and the other server's key fingerprint.
- **Last copies:** the last ten, newest first: when, what was sent and removed there, how long it took, who started it (or the daily copy), and why one failed.
- **Stays on the web:** setting it up (the server, trusting its key, the key line for the other server, the hour), and turning it on or off. The phone never receives the key.

Code: `lib/offsite.dart` (`OffsiteOverview`, `OffsiteCopy`, `OffsiteJob`), `lib/offsite_page.dart`, API calls in `lib/api.dart`, `Capabilities.offsite`, the row in `lib/backups_page.dart` and the alert in `lib/dashboard_page.dart`. Tests: `test/offsite_test.dart`, with 9 answers recorded from the panel's own code (`*_700`).

## Container and stack backups (0.54.0, needs panel 6.95.0)
A container's screen and a stack's screen have a **Backups** button. It shows only for **an administrator on a full (not read-only) phone**, as backups are for administrators in the web panel.
- **The list:** its backups, newest first, with their sizes. A note shows when the backup place (a share or a disk) can't be reached.
- **Back up now:** saves its folders and volumes into the backup place set on the web's Backups page. You choose whether it stops while it is copied (on by default, so a database is saved in one piece). It is followed until done, and then says the size.
- **Put back:** first you type the container's or stack's name. What is there now is moved aside on the server, not deleted. If putting it back fails, everything goes back as it was.
- **Schedule:** says whether this one is backed up by itself (panel 6.94.0), when, and how many are kept. If the last scheduled backup failed, it says why.
- **Stays on the web:** deleting a backup, and changing the schedule.

Code: `lib/cbackups.dart` (`CBackup`, `CBackupOverview`, `CBackupSchedule`, `CBackupResult`, `CBackupJob`), `lib/cbackups_page.dart`, API calls in `lib/api.dart`, `Capabilities.containerBackups`, and the Backups buttons in `lib/containers_page.dart` and `lib/stacks_page.dart`. Tests: `test/cbackups_test.dart`, with 9 answers recorded from the panel's own code (`*_695`).

## Restart and shut down (0.53.0, needs panel 6.93.0)
**More, Restart or shut down** restarts or shuts down the server.
- **Directly**, on an administrator's full (not read-only) phone, when an administrator has switched it on in the web panel (**Updates, Scheduled reboot, Phone**; off by default). You type the server's own name first, and the fingerprint or PIN check runs when it is switched on in Safety.
- **Otherwise**, the screen offers **Ask to restart** and **Ask to shut down**: a different administrator approves in **Approvals**. Shut down is now on the Approvals list too.
- **Shut down warns** that the server does not come back by itself: it needs the provider's console or its power button.
- **Refused while a software update runs.** A retry after a lost connection never restarts twice.

Code: `lib/power.dart` (`PowerState`, `PowerStarted`, `powerWord`, `powerImpacts`), `lib/power_page.dart`, API calls in `lib/api.dart`, `Capabilities.powerNow`, `lib/approvals.dart` and `lib/approvals_page.dart` (`poweroff`), `lib/dashboard_page.dart`. Tests: `test/power_test.dart`, with 9 answers recorded from the panel's own code (`*_693`).

## App templates (0.52.0, needs panel 6.90.0)
**More, App templates** brings the web panel's **Containers, From a template** to the phone: the panel's own templates, the ready app + database stacks, and the LinuxServer.io catalog (about 200 apps). Starting containers and writing stacks are for administrators, so the entry appears only for **an administrator on a full (not read-only) phone**.
- **The list:** search, or choose a kind of app (Media Servers, Programming...). An app that runs here already says so; one that needs what the server does not give a container (the host's network, a device...) says what.
- **One app** comes filled in for this server, as on the web:
  - **Name:** a free one is suggested.
  - **Ports:** each one's number (moved off numbers in use) and who can reach it: all addresses, this server only, or VPN only (when Quick VPN is set up). The page warns when an app's page is on all addresses.
  - **Variables:** PUID, PGID and TZ come filled in. A password the app wants is made on the phone, with **Copy** and **Another one**: copy it first, as only its name is shown later.
  - **Folders** under `/srv/apps/NAME`, shared memory, and what its instructions also mention.
- **Start:** after a confirmation that says what will happen, the panel downloads the image and starts it, with the same checks as the web's New container. The job is followed until it runs; then **Open the container**.
- **Make it a stack:** the stack file is written, checked and saved on the server as the web's "Make it a stack" does, then deployed. This is the way for the app + database pairs, and for apps that need a capability stacks allow (WireGuard, SWAG...). Its passwords are made on the server and kept in the stack's file (see them in the Stacks editor on the web). A stack name in use is refused: a phone never replaces a stack.

Code: `lib/templates.dart` (`TemplateList`, `TemplateRow`, `TemplateDetail`, `TemplateStarted`, `TemplateJob`, `newAppPassword`, `listenWords`), `lib/templates_page.dart`, API calls in `lib/api.dart`, `Capabilities.templates`, `lib/dashboard_page.dart`. Tests: `test/templates_test.dart`, with 6 answers recorded from the panel's own code (`*_690`).

## Stacks (0.51.0, needs panel 6.89.0)
**More, Stacks** shows the server's stacks: the Compose projects written in the web panel's Stacks editor. Stacks are for administrators (their files can hold passwords), so the entry appears only for **an administrator on a full (not read-only) phone**.
- **The list:** each stack with its logo, whether it runs (*Running*, *2 of 3 running*, *Not deployed*), its services, how many newer images it has, whether it is updated automatically (panel 6.88.0) or its last automatic update was rolled back, and its Quick VPN addresses.
- **One stack:**
  - **Deploy**, **Update** (the newest images, then the containers they belong to are made again) and **Take down** (its volumes and folders stay). Each asks first, with what will happen, and then follows the job on the server until it is done or failed, showing its last lines.
  - **Open over the VPN** for its ports on the Quick VPN (panel 6.87.0): open with https or http, or copy.
  - **Its containers**, each opening its own screen (details, log, start and stop as before), and the services in its file.
  - **Its log**, all services together, each line with its service, followed every 3 seconds.
- **Not on the phone:** writing, changing and deleting a stack, and its file: those stay on the web panel (Services, Compose).
- **Alerts:** the container alerts of panel 6.84.0 (unhealthy, restarting, out of memory...) and the automatic updates of 6.88.0 now have the containers icon, and open the Containers screen.

Code: `lib/stacks.dart` (`StackList`, `StackRow`, `StackLog`, `newerStackLines`, `StackJob`, `isContainerEvent`), `lib/stacks_page.dart`, API calls in `lib/api.dart`, `Capabilities.stacksView` and `.stackActions`, `lib/dashboard_page.dart`, `lib/notifications_page.dart`. Tests: `test/stacks_test.dart`, with 5 answers recorded from the panel's own code (`*_689`).

## Containers: updates and the VPN (0.50.0, needs panel 6.80.0 and 6.82.0)
- **A newer image:**
  - a container whose image has a newer version shows **Update available** in the list, or **Newer image here** when it is downloaded already but not used yet;
  - a count at the top shows how many; tap it to show only those;
  - the container's page says what to do: **Recreate** it on the web panel, or **Update** its stack there. The phone does not recreate containers.
  - Needs panel 6.80.0.
- **The alert:** the panel's `image_update` alert (a container's image has a newer version) has its own icon and opens the Containers screen.
- **The VPN:**
  - a container whose port is **VPN only** (panel 6.81.0) shows *On the VPN: 10.77.0.130:3001* in the list;
  - its page has **Open over the VPN**: open it in the browser with https or http (apps differ), or copy the address;
  - the phone must be on the Quick VPN.
  - Needs panel 6.82.0.
- **Ports in words:** a port published on this server only says *this server only*.

Code: `lib/containers.dart` (`ContainerRow.update`, `.vpn`, `ContainerUpdate`, `ContainerPort.vpn`, `updateHint`, `isImageUpdateEvent`), `lib/containers_page.dart`, `lib/notifications_page.dart`, `lib/dashboard_page.dart`. Tests: 4 more in `test/containers_test.dart`, with 2 answers recorded from the panel's own code (`*_682`).

## Containers (0.49.0, needs panel 6.79.0)
**More, Containers** shows the server's Docker containers, like the Containers page of the web panel:
- **The list:**
  - each container with its app's logo (Jellyfin, nginx, PostgreSQL... when the panel has the logo), whether it runs, is unhealthy or stopped, its image and its Compose project;
  - its CPU and memory, refreshed every 15 seconds while the screen is open;
  - counts of running and stopped containers (tap Stopped to show only those), and a search by name, image or project.
- **One container:**
  - since when it runs or how it ended (exit code, out of memory), its health, restart policy, ports, limits, command, storage and networks;
  - the **names** of its variables, never their values, because a value can be a password;
  - **its log**: the last 100, 300 or 1000 lines, with **Follow** (new lines every 3 seconds) and **Times**.
- **Start, Stop and Restart**, for operators and administrators on a full phone. They go through the usual confirmation sheet, then fingerprint or screen lock when that is switched on. A retry after a lost connection never acts twice.
- **Not on the phone:** new containers, removing, recreating and the console stay on the web panel.

The screen appears only when the panel has it (6.79.0 or newer, `features.containers`).

Code: `lib/containers.dart`, `lib/containers_page.dart`, the container calls in `lib/api.dart`, `Capabilities.containerActions`. Tests: `test/containers_test.dart`, with 8 answers recorded from the panel's own code (`test/fixtures/*_679.json`).

## Clocks in Fleet overview (0.48.0, needs panel 6.66.0)
Each server card in **Fleet overview** says when that server's clock is wrong. That is either its own verdict ("The clock is 5.1 hours behind the hardware clock..."), or more than 2 minutes from this phone's clock: "Its clock is 5 min behind this phone's". A line at the top counts such servers. Open the server, then **More, Clock** to fix it.

The comparison takes the middle of the request as the moment the server answered, and is not made when a request took over 10 seconds.

The extras of each card (its AdminPanel version, its schedule and its clock) are now asked at the same time, so a slow server costs 8 seconds at most, not 8 for each.

The panel's `fleet_clock` alert (6.67.0: a server on that panel's Servers page has a clock that is off) shows a clock icon and opens Fleet overview.

Code: `lib/fleet.dart`, `lib/health.dart` (`FleetEntry.clockLine`), `lib/fleet_page.dart`, `clockSkewFrom` in `lib/clock.dart`. Tests: `test/fleet_clock_test.dart`.

## Clock (0.47.0, needs panel 6.66.0)
**More, Clock** shows whether the server's clock is right. Sign-in codes (two-step verification) fail while it is wrong:
- whether network time has synchronized it, and with which service;
- how many of chrony's time servers are usable;
- how far it is from the hardware clock;
- what is wrong, with the fix.

Operators and administrators on a full phone get **Restart network time** and, while the clock is not synchronized, **Set the clock from the hardware clock**. Both go through the usual confirmation sheet, then fingerprint or screen lock when that is switched on. The clock alerts (`clock_wrong`, `clock_ntp_off`, `clock_unsynced`, panel 6.65.0) show a clock icon and open this screen.

Code: `lib/clock.dart`, `lib/clock_page.dart`. Tests: `test/clock_test.dart`, with the fixtures `clock_far_666`, `clock_fix_666` and `clock_ok_666` from the panel's own code.

## Scheduled updates in Fleet overview (0.46.0, needs panel 6.64.0)
A server that manages others (servers on its remote list) or has a schedule switched on shows a line under its card: *Scheduled updates of its servers: Sunday at 03:00 (GMT)*, the next run in the phone's own time, *Updating 2 of 3: hub* while a run goes on, or how the last run went. Tap it: an administrator on a full phone can switch it on or off and pick the day and time (24-hour); anyone else is told only an administrator can. The change carries an Idempotency-Key and is in that server's audit log. Code: `lib/fleet_schedule.dart`, `lib/fleet_page.dart`; tests in `test/fleet_schedule_test.dart` (fixture `fleet_schedule_664`).

## Update all behind (0.45.1, needs panel 6.62.0)
With two or more servers that are behind and that this phone may update, Fleet overview shows **Update all behind (N)**. One confirmation (type *update all*, then fingerprint or screen lock when switched on) lists them; then they are updated one after another, each by itself as with Update now. A card says *Updating 2 of 4: name*; **Stop after this server** ends the run once the current one is done. It stops at the first server that fails and says why; the others are not started. Keep the screen open: leaving it lets the server being updated finish by itself, but no further one starts. No panel change: each server's own `POST /panel-update/run`.

## Update a server from Fleet overview (0.45.0, needs panel 6.62.0)
A server that runs an older AdminPanel gets **Update now** in Fleet overview: the usual confirmation sheet (type the server's host name, then fingerprint or screen lock when switched on), then that server refreshes its package lists and installs its updates by itself, AdminPanel included. The card shows *Refreshing the package lists...*, *Installing the updates...*, then *Updated to X* or why it failed (with the last lines). The panel restarts during the install, so a failed look is simply tried again a few seconds later; the server goes on if the app is closed. Operators and administrators on a full phone; when that server makes installing updates approval-only for phones, the button is **Ask for approval to update** instead. Code: `lib/fleet_page.dart`, `SelfRun` in `lib/panel_update.dart`; tests in `test/panel_update_run_test.dart` (fixture `panel_update_run_662`).

## Formatted release notes (0.44.1)
The release notes are drawn with their headings, lists, tables, bold, italic and code (`lib/md_lite.dart`, the same rules as the panel's `mdlite.js` from 6.60.1). It only draws text: no HTML, no images, nothing fetched; a link shows as underlined text. Works with panel 6.60.0 and later. Tests in `test/md_lite_test.dart`.

## Release notes (0.44.0, needs panel 6.60.0)
When a newer AdminPanel is out, the card at the top of **Updates** also lists *What is new since X*: each newer version (at most 5), newest first and open, with its date; tap one to open or close its notes, and **Release page** opens it on GitHub. The notes are plain text (selectable), never HTML. A version only apt offers says its notes are on the release page. An older panel shows the card without notes. Code: `lib/release_notes.dart`, `lib/updates_page.dart`; tests in `test/release_notes_test.dart` (fixture `release_notes_660` from the panel's own code).

## Alerts about apt (0.43.1, needs panel 6.58.0)
The panel sends one *warning* alert when a program has held apt for 30 minutes while it needs a person (paused with Ctrl+Z, or waiting for an answer in a terminal), and one *ok* alert when it has ended. Both open the Updates screen. Since 0.43.1 they show a lock (closed while held, open when free) instead of the general bell; older app versions show them with the bell. Code: `lib/notifications_page.dart`, `isAptEvent` in `lib/apt_busy.dart`.

## Who is holding apt (0.43.0, needs panel 6.57.0)
When another program is using apt, the **Updates** screen starts with a box saying which one: the program and its command, its terminal (such as `pts/2`), who started it, how long it has run, which locks it holds, and what to do. It might be *Waiting for an answer*, *Paused (Ctrl+Z)*, *Installing*, *Downloading* or *Automatic updates*. It shows when the screen opens and after an update finishes or fails, and it refreshes every 5 seconds until apt is free. Everyone who may view sees it. Looking only: the phone can stop nothing. An older panel shows no box. Code: `lib/apt_busy.dart`, `lib/updates_page.dart`; tests in `test/apt_busy_test.dart` (fixture `apt_busy_657` from the panel's own code).

## Disk health (0.42.0, needs panel 6.55.0)
**More, Disk health** shows each disk's SMART health from the panel's hourly reading, worst first: *Healthy*, *Warning signs*, *Failing*, *Asleep* or *No SMART*, with temperature, power-on time, power cycles, NVMe wear and the reasons in plain sentences. Everyone who may view sees it. Looking only: the phone never starts a reading. A *disk is failing* alert opens this screen. Code: `lib/disks.dart`, `lib/disks_page.dart`; tests in `test/disks_test.dart` (fixture `disks_655` from the panel's own code).

## Snippets (0.41.0, needs panel 6.54.0)
Under **More, Snippets** an administrator on a full phone sees their saved Terminal snippets from the web panel (6.53.0) and taps one to copy the command, for example into an SSH app. Look and copy only: the phone cannot add, change or delete them, and it has no Terminal, so nothing runs from it. Read-only phones and other roles do not see the item. Code: `lib/snippets.dart`, `lib/snippets_page.dart`; tests in `test/snippets_test.dart`.

## Servers behind (0.40.0 and 0.40.1, needs panel 6.51.0)
**Fleet overview** shows each paired server's AdminPanel version, and a note when some run an older one than the newest any of them runs or knows is out: *2 servers run an older AdminPanel than 6.52.0*. An older server's line says *behind* in the warning colour; open it and go to **Updates** for the exact command. A server with an older panel (before 6.51.0) shows no version and is never marked. The phone asks each server's own `GET /panel-update`, so no panel change was needed. Since 0.40.1 the home-screen **Fleet** widget (Android and iPhone) adds it to its title, *Fleet - 4 servers - 1 behind*; only that count reaches the widget (`fl_behind`), never a version number. After updating, run `tools\\verify.ps1` (it rewrites the Android widget code) before building. Code: `comparePanelVersions`, `newestPanel` and `panelBehind` in `lib/panel_update.dart`; tests in `test/panel_update_test.dart`.

## A newer AdminPanel (0.39.0, needs panel 6.51.0)
When the panel knows a newer AdminPanel is out, the **Updates** screen starts with a card: *AdminPanel X is available*, which version this server has, and the exact command to update it, with **Copy command** and **What's new** (opens only this project's release pages). When the server has the AdminPanel APT repository, **Install updates** on the same screen includes it. The phone only shows; it never starts a check or an update of the panel. An older panel shows no card. Every app version already gets the one *AdminPanel X is available* alert, which opens this screen. Code: `lib/panel_update.dart`; tests in `test/panel_update_test.dart` (fixtures `panel_update` and `panel_update_newer` from the panel's own code).

## Push alerts on an iPhone (0.38.2)
The iPhone ntfy app does not open `ntfy://` subscribe links (only the Android app does), so on an iPhone the Push alerts screen now has **Copy topic for the ntfy app**: it copies the topic and shows the steps (ntfy, +, paste, Subscribe), including "Use another server" when the panel does not use ntfy.sh. On Android the button still opens ntfy; if that fails, the same steps are shown. Code: `PushInfo.manualSteps` in `lib/push.dart`; tests in `test/push_test.dart`.

## Instant alerts (0.38.0 and 0.38.1, needs panel 6.48.0 and the ntfy app)
With the free **ntfy** app installed (Google Play or F-Droid), *Alerts while the app is closed* becomes instant: the panel wakes AdminPanel through ntfy the moment it records an alert, and AdminPanel fetches it and shows the notification, usually within half a minute. Nothing to set up: install ntfy, then open AdminPanel (or switch the alerts off and on). *Notification settings* says "On, instant" when it works. The wake-up carries no alert text, held alerts and alerts below *Tell me about* wake nothing, and the 15-minute check keeps running as a backup. The phone must reach the panel at that moment (Wi-Fi or the VPN); if it cannot, a short "New alert on ..." notice appears instead. Android only. Without ntfy, or with an older panel, nothing changes.

- New package: `unifiedpush`. Run `flutter pub get`. If `flutter build apk` then stops with *Duplicate class com.google.crypto.tink...*, run `.\tools\android_unifiedpush.ps1` (Windows) or `sh tools/android_unifiedpush.sh` once, and build again.
- 0.38.1 keeps `unifiedpush_linux` at 1.0.0 (`dependency_overrides` in `pubspec.yaml`): 1.1.0 pulls in `nativeapi`, which does not compile with this Flutter.
- Code: `lib/instant.dart` (registration, wake-ups), `pollForWake` in `lib/notify.dart`, `main(args)` in `lib/main.dart` (a background start shows no screen); tests in `test/instant_test.dart`.

## Keyboard (0.37.1 to 0.37.3, no panel change)
The keyboard now gets out of the way. Tap anywhere outside the box you are typing in (empty space, a button, the list) and it closes; tapping another box keeps it open there. Enter in a form moves to the next box, and Enter in the last box closes the keyboard; a search box searches and closes it. Code: `hideKeyboard()` in `lib/ui.dart`, used by every text field; tests in `test/keyboard_test.dart` (one of them checks that every text field in the app has it).

## Software (0.37.0, needs panel 6.47.0)
More, **Software** searches the server's packages. An administrator on a full phone can also install or remove one, once an administrator has ticked "Let administrators install and remove software from the phone app" on the web Packages page (it is off by default, and off on the phone while installing updates needs a second administrator's approval). Before anything is sent the app shows apt's own plan (what would be added or taken away) and asks for confirmation; removing, or an install that would take something away, also asks for the server's name to be typed. The job's progress shows live, and a retry never starts it twice. Code: `lib/packages.dart`, `lib/packages_page.dart`; tests in `test/packages_test.dart`.

## Panel access on the VPN screen (0.36.0, needs panel 6.44.0)
The VPN screen shows **Panel access**: *Only through the VPN* (a closed lock), *Open to everyone* with the port, or a change waiting to be kept. It is read only; closing or opening the port is done on the web panel. On an older panel the card is simply not shown. A new alert, *The panel is open to everyone again*, arrives when a server that was set to VPN only has its port opened some other way; it has the VPN icon and opens the VPN screen. Code: `VpnPanelAccess` in `lib/vpn.dart`, the card in `lib/vpn_page.dart`; tests in `test/vpn_test.dart`.

## VPN alerts (0.35.0, needs panel 6.41.0)
The panel now raises alerts when its Quick VPN has a problem: the tunnel not running, its protection rules not active, a joined server that lost its link, forwarding or the firewall rule for the servers missing, or the VPN's UDP port blocked. They arrive like any other alert (the bell, background notifications, push) with a VPN icon, and tapping one opens **More, VPN**. When one clears you get a calm entry such as "Server debian is back on the VPN". Phones and laptops going offline never raise one. Code: `isVpnEvent` in `lib/vpn.dart`, the icon in `lib/notifications_page.dart`, the route in `lib/dashboard_page.dart`; tests in `test/vpn_alerts_test.dart`.

## VPN status (0.34.0, needs panel 6.39.0)
More, **VPN** shows the server's Quick VPN: whether it is on, which phones, laptops and servers are connected right now and when each was last seen, and anything wrong with it (a closed UDP port, forwarding switched off, missing protection rules, a joined server that never connected), each with the web page that fixes it. The phone you hold is marked **This phone** when it is connected through the VPN, and the panel's VPN address can be copied. A server that joined another server's VPN shows its link to that server instead. It refreshes every 15 seconds while open; pull down to refresh at once.

It is read only, for every role. Turning the VPN on, adding a device or a server and making a join code stay on the web panel (Networking, Configuration, VPN), because each asks for your password and 2FA code again and hands out keys. The entry appears only when the panel says it has the feature (`features.vpn`). Code: `lib/vpn.dart`, `lib/vpn_page.dart`; tests in `test/vpn_test.dart` read answers made by the panel's own 6.39.0 code.

## Faster refresh (0.33.0, no panel change)
The Overview now refreshes every 5 seconds (was 15) and, while the app is open, the home-screen widgets get fresh numbers every 15 seconds (was once a minute at most). With the app closed Android still decides, about every 15 minutes; a widget cannot be refreshed every 15 seconds by the system (and an iPhone does not run the app in the background at all). Each refresh is a small request, so it uses a little more battery and data; *Pause* on the Overview stops its refresh.

## iPhone: push wording and widget switch (0.32.3)
The Push alerts page now says to install ntfy from the App Store on an iPhone (Google Play or F-Droid on Android). On an iPhone install with no App Group (free Apple ID) the widget switch is greyed out, because the widget cannot get numbers there. The app itself cannot alert you while closed on an iPhone without a paid Apple account; ntfy can.

## iPhone widget finds its App Group (0.32.2)
The widget showed "Open AdminPanel" even after *Update now*. Sideloadly and AltStore re-sign the app and may rename its App Group (or give none), so the app and the widget now read the groups their own signature really has (the provisioning profile inside the app) instead of trusting the name written at build time. *More, Home-screen widget* shows what the signing gave this install: either the shared storage name, or a note that there is no App Group (then the widget cannot work with that Apple ID; the app is not affected).

## iPhone icon fix (0.32.1, tooling only)
The iPhone build showed the Flutter logo because the icon settings file was named like a build flavour, so the icon tool wrote a side icon set instead of the real one. It is now `tools/icons_ios.yaml`. Delete `flutter_launcher_icons-ios.yaml` from your project if it is still there.

## iPhone widgets (0.32.0, no panel change, experimental)
The three home-screen widgets (server health, resources, fleet) now also exist for the iPhone. `tools/ios_widget/` holds a small SwiftUI widget; `tools/ios_widget/add_widget.rb` (run by `tools/ios_setup.sh` on the GitHub Mac) adds it to the generated Xcode project together with an App Group, `group.gh.adminpanel.adminpanelMobile`, which is how the app hands it the numbers. The workflow attaches the App Group to the unsigned build with `ldid`. The widget only draws what the app saved (a name, a score, counts, a time): no address, sign-in or alert text.
- Switch it on in the app (More, Home-screen widget), then add it from the home screen (press and hold, **+**, AdminPanel).
- An iPhone only refreshes the numbers when the app is open, so a widget can be old; it shows how long ago it was updated.
- **Experimental:** App Groups are normally part of the paid Apple Developer account. Sideloadly or AltStore with a free Apple ID may refuse the widget or give it no shared storage; then the widget shows "Open AdminPanel" and the app itself works as before. If the widget breaks the install, use the Sideloadly option to remove app extensions.
- If the widget cannot be added, the build still succeeds without it (the workflow log says WARNING).

## Delete a backup copy from the phone (0.31.0, needs panel 6.35.0)
Open a backup in the Backups history and tap **Delete this copy**. It is for removing a damaged copy or making room, and it is **off by default**: an administrator must switch on *Let administrators delete backup copies from the phone app* in the panel's Backups page (Phone). Only administrators on a full phone get the button.
- Asks for your fingerprint or PIN and for you to type the server's name, because a deleted copy is gone for good.
- The panel refuses to delete the last remaining copy, and while a backup or a check is running. The panel records who did it, with the phone's name.
- Needs panel 6.35.0; on an older panel there is no button.

## iPhone from Windows (0.30.0, no panel change)
The app now runs on an iPhone. You need no Mac and no Apple Developer account: `.github/workflows/app.yml` builds an unsigned `.ipa` on GitHub's Mac on every push (0.56.1; before, `ios-unsigned.yml` on request), and you install it from Windows with Sideloadly or AltStore using a free Apple ID. `tools/ios_setup.sh` (run by the workflow) creates the `ios` folder and adds the camera, Face ID and local-network texts and the iOS 15.5 minimum the scanner needs. Full steps in `docs/ios-from-windows.md`.
- Limits with a free Apple ID: the app must be refreshed every 7 days, no push alerts and no checks while the app is closed, no home-screen widget. Alerts show while the app is open.
- An iPhone has no USB tunnel: pair over the same Wi-Fi or over Tailscale/WireGuard, and allow *Local Network* when iOS asks.
- Android is unchanged.

## Releases with your own signing key (0.29.1, fixed in 0.29.2 and 0.29.3; tooling only)
Three Windows scripts in `tools\` (the app itself is unchanged). Run them inside this folder with `powershell -ExecutionPolicy Bypass -File tools\<name>.ps1`:
1. `android_signing.ps1` (once; `setup.ps1` runs it too) lets the release build use a key from `android\key.properties`, and changes nothing else. If the build file is not in the usual shape it stops without writing anything.
2. `make_release_key.ps1` (once) makes the key `adminpanel-release.jks` in your home folder, asks for a password and writes `android\key.properties`. Back the key up: every release must be signed with the same key, or Android will not update the installed app (you would uninstall it, which loses the pairing). The key and `key.properties` are never committed.
3. `release.ps1` checks the app, builds the arm64 and armv7 APKs (0.29.4: older 32-bit phones cannot install the arm64 file), names them `adminpanel_mobile-<version>-arm64.apk` and `-armv7.apk` in `release\` with a `.sha256` each, tells you which key signed it, writes `docs\release-v<version>.md` from this README, and prints the tag and `gh release create` commands. It never commits, tags or publishes by itself. Options: `-SkipChecks`, `-Arm64Only`, `-AllAbis` (adds x86_64), `-AllowDebugKey`.

0.29.2 fixes `android_signing.ps1`: the 0.29.1 version wrote `java.util.Properties()` in the build file, which Gradle cannot resolve; the script now uses `import` lines, and running it again repairs a file patched by 0.29.1. It also keeps the APK, `build.zip`, `verify-report.txt` and `*.bak-signing` out of git. 0.29.3 fixes `make_release_key.ps1`, which wrote a damaged `android\key.properties` (all four lines on one line); running it again rewrites the file for your existing key, and `release.ps1` now refuses to build with a damaged one.

The first APK signed with the new key cannot update a copy that was signed with the debug key: uninstall the old app once and pair again.

## Check a backup copy from the phone (0.29.0, needs panel 6.34.0)
In the run details of a good backup (Backups, tap a run), **Check this copy** reads the whole copy on the server to make sure it can still be restored. It needs the same right as *Back up now* (operators and administrators on a full phone) and asks for the usual confirmation. Nothing is changed and nothing is sent to the phone; a big copy can take a few minutes. A damaged copy is reported as an answer with the reason. The run details also show **Last check** (the panel's daily check, the web page's Check button or this one), and a damaged copy gets a *damaged* tag in the list.

## Damaged backup alert (0.28.2, works with panel 6.33.0)
A new alert type, *backup_damaged* ("A backup copy is damaged"), shows with the backup icon in Alerts and opens the Backups screen. The panel raises it when its daily check of one backup copy could not read the copy, so you find out before the day you need to restore.

## Missing backups alert (0.28.1, works with panel 6.32.0)
A new alert type, *backup_missing* ("A backup is missing" or "Some backups are missing"), shows with the backup icon in Alerts and opens the Backups screen. The panel raises it when copies that the keep rule should still hold can no longer be found in the backup folder.

## Browse and restore backups (0.28.0, needs panel 6.31.0)
On **Backups**, tap a good backup in the history and choose **Browse and restore**. You can search the names inside the copy, tick files or folders and press **Restore selected**, or press **Restore everything**. **Restored folders** lists what earlier restores copied out, and lets you delete them to free space.

It is **off until an administrator turns it on** in the web panel (Backups, "Let administrators browse and restore copies from the phone app"), and only administrators on a full phone ever see it. Every restore asks for the usual confirmation sheet (and the fingerprint check, when that is on). A restore only copies files into a protected folder on the server; it never changes live files, and the phone cannot download what it restored. To put a file back, use the server's console. A restore of a big copy can take minutes: if the phone loses the connection, look at Restored folders before trying again.

## Free up space layout fix (0.27.2)

On narrow screens with very large text the size label on each Free up space card no longer pushes past the edge: it now sits under the title. Two tests were also corrected so the disk history button is scrolled into view before it is tapped.

## Backup size alert (0.27.1, works with panel 6.30.0)
The panel's new "newest backup is much bigger than usual" warning arrives as an ordinary alert and shows the backup icon in the Alerts list; tapping it opens the Backups screen, where the size bars show the jump. Only the icon changed in the app.

## Backups: what is left out, and size (0.27.0, needs panel 6.29.0)
The Backups screen now lists what every backup leaves out (editor servers and caches, and any folders an administrator chose to leave out in the web panel) and draws the sizes of the last backups as small bars. When the newest backup is much bigger than usual (at least twice the usual size and 50 MB more) it says so in plain words and points to the web panel's "What makes a backup big". Read only. With an older panel these two cards simply do not appear.

## Free up space (0.26.0, needs panel 6.27.0)
**More, Free up space** shows how full the server's disk is and what could give space back (the package cache, unused packages and old kernels, the system journal, unused room for the main volume), the largest first, with a bar for the disk. A *disk* alert in the Alerts list opens it too, with the disk history one tap away. It is read only: the phone never removes anything. Cleaning up is done on the web panel (Storage, Free up space), by an administrator.

## Tablets and landscape (0.25.0)
On a tablet, or a phone turned sideways, the app no longer stretches across the whole screen: a page is at most 840 dp wide and centred, and the Home screen puts the CPU, memory and disk dials beside the tiles instead of in one long column. A normal phone held upright looks exactly as before. Works with any panel version.

## Test fix (0.24.1)
The Safety layout test from 0.22.5 expected a text width the screen cannot give (it measured 186 dp, the test wanted more than 200). Only the test changed; the app is the same as 0.24.0.

## Edit presets from the phone (0.24.0, needs panel 6.24.0)
Administrators on a full phone can add, change, reorder and delete command presets: Command presets, then **Edit presets**. It is **off by default** on the server, because presets are commands that run as root; an administrator turns it on in the web panel (Command presets, "Let administrators edit these presets from the phone app"). The command is typed with the full path of a program (`/usr/bin/df -h`); the app splits it into parts the way the web editor does and the panel checks every entry again, refusing shells, interpreters and anything unsafe, and saying why in words. Every save asks for the usual confirmation (and your fingerprint or screen lock when that is on) and is in the audit log with this phone. Code: `lib/preset_edit.dart`, `lib/preset_editor_page.dart`; tests in `test/preset_edit_test.dart`.

## Logo fix (0.23.1, works with panel 6.22.0)
A logo whose colours come from a CSS `<style>` block (the Ubuntu logo does) was drawn as a black square. The panel 6.22.0 now rewrites such files, and the app shows no logo rather than a black square for any SVG it cannot draw correctly.

## Distribution logo (0.23.0, needs panel 6.20.0)
The Overview shows the logo of the server's Linux distribution (Ubuntu, Debian, Mint, ...) beside the host name, when the panel has one. It comes over the same pinned connection (`GET /api/mobile/v1/distro`, contract section 19) as an SVG or PNG of at most 200 KB; anything odd means no logo, and an older panel simply shows none. New package: `flutter_svg` (run `flutter pub get`, or `tools\verify.ps1`).

## Safety screen layout (0.22.5, app only)
The text beside the fingerprint switch was squeezed into a narrow column on phones with large fonts. The row is now a plain icon, text and switch, so the text uses the whole width. If the screen shows the red box about a one-time Android step, run `tools\android_local_auth.ps1` (or `.sh`) once in this folder and rebuild with `flutter clean` then `flutter run`.

## Widgets follow the phone's light or dark setting (0.22.2, app only)
- Light phone setting: white widgets with dark text and no glow; dark setting: the charcoal look. The colours are Android resources (`values` and `values-night`, written by `tools/android_widget.dart`), and the dials are drawn in the matching colours. Run `dart run tools/android_widget.dart` again after updating; a widget redraws when the phone switches theme and the next time it updates.

## Widget fixes (0.22.1)
- The widgets can be resized: they now declare a smaller minimum size and redraw when resized, and the dials, rings and columns stretch with the widget. Press and hold a widget and drag its edge handles. If there are none, remove the widget and add it again once after installing 0.22.1.
- One value that cannot be saved no longer leaves the others unwritten (a half-written widget showed zeros and "open the app"). The Resources title says "AdminPanel" when the server has no name.
- After updating: run `dart run tools/android_widget.dart`, `flutter run`, remove and re-add the widgets, then open the app once so it pushes fresh numbers. Widgets refresh when you open the app and about every 15 to 30 minutes after that (Android decides the timing); More, Home-screen widget has Update now.

## Widgets as dials (0.22.0, no panel change, Android)
- **New: Resources widget** (4x2): CPU, memory and disk of the server you opened last as three gradient dials, with the amount used ("2.9 / 4.0 GB"). Only percentages and short amounts are sent to it, never an address, token or hostname.
- The **Health** widget now draws its score as the same dial (calm colours when well, amber when it needs a look, red when critical), and all three widgets use the dark charcoal look.
- **To get it:** run `dart run tools/android_widget.dart` once inside the project (it adds the Resources widget and keeps the others), then `flutter run`. Remove and re-add an old widget if it still shows the old look. Add the new one from the home screen: press and hold, Widgets, AdminPanel, Resources.

## Dark theme colours (0.21.2, app only)
- The dark theme is now neutral charcoal instead of navy: the page is a soft vertical gradient from #202020 (top) to #191919 (bottom), cards are #262626 with a #343434 edge. The colours are in `AppColors.dark` and `AppColors.darkTop` (lib/ui.dart); the light theme is unchanged.

## Dials (0.21.1, app only)
- The Overview rings are now the approved gradient dials: a thin 270-degree arc (cyan, green, yellow; orange and pink from 75 percent), fine dots around it, a soft glow in the dark theme, an icon, a light-weight number, and the name and amount beside it. Memory and Disk show what is used and "of total"; CPU shows a word (Low, Normal, High, Very high).

## Push alerts (0.21.0, needs panel 6.12.0)
- The panel sends alerts to an ntfy topic (set up on the panel's web Alerts page, "Push to the phone"); the free **ntfy** app shows them at once, even when AdminPanel is closed. This replaces waiting for the 15 to 30 minute background check.
- **More, Push alerts** (administrators on a full phone) shows the server and topic, opens the ntfy app already subscribed, copies the topic or server, and sends a test.
- The topic works like a password for reading alerts: it is hidden until you press Show, never stored by this app and never written to a log.
- New package: `url_launcher` (opens the ntfy app). Run `flutter pub get` once.

## Home-screen widgets (0.20.0, no panel change, Android)
Two widgets, as in the mockups: **Health** (the name and health ring of the server you opened last) and **Fleet** (how many servers are Healthy, Warning or Offline, and the number of active alerts, with the time of the last update). They show **status only**: a name, a score and four counts. The address, the sign-in, alert text and service names never reach the home screen, and tapping a widget just opens the app.
- **Set up once** (setup.sh and setup.ps1 now do it for you; on an existing project run it yourself): `flutter pub get`, then `dart run tools/android_widget.dart`. It writes the Kotlin provider, the layouts and the two receivers into `android/`, and is safe to run again. Then `flutter run`.
- **Switch on:** putting a widget on the home screen switches it on by itself (0.20.1); nothing is saved for the widgets before that. You can also use *More, Home-screen widget*: switching it off wipes what was saved and stays off even with a widget on the screen; removing the last widget switches it off again. To add one, press and hold an empty spot on the home screen, choose Widgets, AdminPanel, and drag one out. If a widget you placed with 0.20.0 still says "open the app", open *More, Home-screen widget* once and switch it on (or run `dart run tools/android_widget.dart` and rebuild).
- **Refresh:** every 15 seconds while the app is open (0.33.0), and about every 15 to 30 minutes in the background (the same Android check that looks for alerts now also refreshes the widgets while the switch is on). A widget older than 3 hours says "Not updated since HH:mm". Android may delay background work to save battery.
- If you ever turn on resource shrinking for release builds, keep the widget layouts (they are looked up by name); debug and normal release builds are not affected.

## Pushed screens like the mockups (0.19.0, no panel change)
Updates, Performance, Maintenance, Activity (the audit log and timeline), Approvals, Command presets and Temporary access now open with a large title and a one-line subtitle under a bar that only holds the back arrow, as in the approved mockups (for example "Updates - 12 packages - installing now"). The records screen is called **Activity**, the same as its tile on More. Nothing else changed: same buttons, same confirmations.

## Tab screens like the mockups (0.18.0, no panel change)
**Services**, **Alerts** and **Backups** now start the way Home does: the server chip and the alert bell on top, then a large title with a short line under it (for example "41 services - 2 failed", "3 unread", the server name), as in the approved mockups. The Services filters show counts (Services 41, Failed 2, All units 44). Alerts keeps *Mark all as read* and *Notification settings* beside the title. When one of these screens is opened from somewhere else (an alert that links to a service, for example) it still has the normal back arrow and title bar. Nothing else changed.

## Command presets (0.17.0, needs panel 6.11.0)
**More, Command presets** lists quick commands an administrator set up on the server in `/etc/adminpanel/presets.json`. The phone only picks one **by name**; there is no free text, and it can never send a command or argument. Each card shows the label, what it does, a *safe* (only reads) or *changes files* tag, and its time limit. **Run** uses the same confirmation as every risky action (fingerprint or screen lock when switched on), then shows the output (at most 4 KB, with a Copy button) and whether it finished, failed or timed out (25 seconds at most). Operators and admins can run presets; presets marked admin-only are for admins; read-only phones can only look. Every run is in the audit log. Nothing is stored on the phone.

## Temporary access (0.17.0, needs panel 6.11.0, admins on a full phone)
**More, Temporary access** makes a pairing QR that gives another phone **read-only** access for **15 minutes, 1 hour or 24 hours**. The other phone can view status, services, updates and alerts; it cannot restart, install, back up, reboot or approve. The QR works once and for 10 minutes; the access time starts when the other phone scans it. Give it a name and, if this phone reaches the panel through a tunnel (localhost), type the address the other phone should use. The screen shows the QR with an expiry countdown, waiting and active accesses with time left, and **Revoke now**. At most 3 exist at a time. The QR and code are shown only on screen and never stored; do not share a screenshot.

## New look (0.16.0, no panel change)
The app now follows the approved mockups, in light and dark. A **bottom bar** has Home, Services, Alerts, Backups and More. **Home** has the server chip (tap to switch server) and the alert bell at the top, a large "Overview" title, a live line with Pause, the health banner (tap for **Health score**: every point taken off, and what is fine), CPU, memory and disk rings, four summary tiles and quick actions. **More** holds Servers, Connection (the pinned certificate), Fleet overview, Health score, Updates, Performance, Safety settings, Maintenance mode, Approvals, Activity (records), the theme choice (phone, light or dark) and Unpair. A screen only appears when the panel and your role allow it. The Back button returns to Home before it leaves the app.

## Approvals (0.15.0, needs panel 6.10.0)
The **Approvals** tile (operators and admins on a full phone) shows requests waiting for a second person. An operator or admin asks for one of three things: **reboot**, **install updates** or **run a backup**. A *different* administrator approves it, and only then does the panel run it, under the approver's name. Nobody can approve their own request, a request lasts 10 minutes, and each one runs at most once. The approve button uses the same confirmation as every risky action (a reboot also needs the server name typed, and your fingerprint or screen lock when that is switched on in Safety settings). Admins can also make **installing updates** and **running a backup** approval-only for phones (the policy switches on the Approvals screen; the web panel is not affected). When that policy is on, the Updates and Backups screens show "Ask for approval" instead of the button. A phone can reboot only through an approval. Nothing is stored on the phone; the screen asks the panel every 15 seconds while it is open.

## Health score and fleet overview (0.14.0, no panel change)
The dashboard shows a **Health** score from 0 to 100 (Good 85 or more, Fair 60 to 84, Poor below 60) with the reasons that lowered it. It is worked out on the phone from the summary the panel already sends: critical alerts (25 points each, at most 60), warnings (8 each, at most 24), disk 85% or fuller (10) or 95% (20), memory 90% (5) or 95% (10), CPU 95% (5), restart needed (3), last backup failed (15), no backup yet (5), alerts unreadable (5). Missing data never lowers it. With two or more servers paired, the menu has **Fleet overview**: every server asked at once, worst first (unreachable, then lowest score), one card each; tap a card to open that server. Nothing is saved.

## Records (0.13.0, needs panel 6.9.0, administrators only)
The **Records** tile opens two views. **Audit log**: who did what, newest first, with range chips (hour, 24 h, 7 days, 30 days), failed/refused filter, person and action pickers, search, "Load older entries", and a detail sheet per entry. **Timeline**: alerts and actions in time order for the last 24 hours or for one incident picked from the list; sources that could not be read are named above the list so a gap is never mistaken for a quiet period. **Export** copies a CSV or a text report to the clipboard (at most 2000 entries; narrow the range for more). Addresses are shortened by default (203.0.113.7 becomes 203.0.113.x); the panel already removes secrets, paths and commands before anything reaches the phone. Nothing is written to the phone's storage.

## Maintenance mode (0.12.0, needs panel 6.8.0)
- **Maintenance** tile on the dashboard (shown when the panel has it). Everyone who can view sees the window in progress and the planned ones; **admins** can start one now or plan it for later (30 minutes to 8 hours in the app, up to 24 hours on the panel), give a reason, choose whether alerts are held, end it early or cancel a planned one. A banner on the dashboard shows while one is in progress.
- **Held alerts** are still recorded and listed (with a *Held* label) but cause no badge and no notification, in the app or in its background check. When the window ends, an alert that is still active is announced again. Nothing is hidden or deleted.
- Starting, planning and ending use the same confirmation sheet, fingerprint/screen-lock check, rights re-check and `Idempotency-Key` as the other actions (a retry never creates two windows).
- **Dependents:** stopping or restarting a service first asks the panel what depends on it and adds a line such as "2 running services depend on this: a.service, b.service". If the panel cannot answer, the action is simply not blocked.
- Alerts about a window starting or ending open the Maintenance screen.

## Safe operations (0.11.0, no panel change)
- **One confirmation for every risky action.** A sheet shows which server (nickname and real hostname), what will happen, who is affected and whether it can be undone, then asks you to go ahead. It is used for starting, stopping and restarting services, installing updates, scheduling or cancelling a restart, running or cancelling a backup, and unpairing a server.
- **Installing updates asks you to type the server's hostname** (the name the panel itself reports). The button stays off until it matches, so you cannot install on the wrong server by tapping through.
- **Fingerprint or screen lock** (menu, *Safety settings*, off until you turn it on). Turning it on tests it first; if the phone has no screen lock it stays off. With it on, every guarded action asks for the phone's own identity check right before anything is sent. A cancelled or failed check sends nothing. Turning it off also asks for the check, unless the phone cannot do one (so you are never locked out of your own settings).
- **Stale screens fail closed.** Just before sending, the app asks the panel for your current rights. If they were reduced while the screen was open, the action is refused and nothing is sent. If the panel cannot be reached for that question, the action goes ahead and the panel itself still refuses anything not allowed.
- One-time Android step (the check needs `FlutterFragmentActivity` and the `USE_BIOMETRIC` permission): `setup.ps1` / `setup.sh` do it for new projects; on an existing project run `tools\android_local_auth.ps1` (Windows) or `sh tools/android_local_auth.sh`, then `flutter pub get` and rebuild. Without it the app still works; turning the check on explains what is missing.

## Backups (0.10.0, needs panel 6.7.0)
- **Backups** tile on the dashboard (shown only when the panel says it has `backups` and you may view). It shows whether the machine is protected (the same rules as the alert center), the last good backup, the last attempt if it failed, how many copies exist, the destination and its free space, the schedule, what is backed up, and a history of recent runs (tap one for details).
- **Back up now** and **Cancel backup** appear only for roles that may run backups, always after a confirmation. Each action carries one `Idempotency-Key`; if the connection drops the same key is re-sent, so a retry can never start two backups. While a backup runs the page refreshes every 3 seconds and shows time elapsed and size written so far (no percentage: the total is not known in advance).
- Cancel only works for backups started by the panel or the timer; the panel explains when it cannot. The app never sees host paths, share passwords or what is inside a copy, and does not verify or restore from the phone.
- An alert about a failed or overdue backup opens this screen.

## Performance history (0.9.0, needs panel 6.6.0)
- **Performance** tile on the dashboard (shown only when the panel says it has `metrics_history` and you may view). Ranges 1 h, 6 h, 24 h and 7 d, one chart each for CPU, memory, disk usage, load average and temperature, with lowest / average / highest from the panel's raw one-minute readings, a summary table (the accessible alternative to the charts) and a tap or drag on any chart to read a value.
- **Honest data:** a metric the server does not have (temperature in most VMs) says *Unavailable*, never 0. A gap in the recording (panel stopped, machine off) stays a gap with no line across it. The panel's own warning levels are drawn as dashed lines, display only. Disk shows its growth per day once there are 6 hours of readings.
- **Offline:** the last good answer for each server and range is kept as a small file in the app's cache folder (no secrets, deleted with the server). When the panel can't be reached the screen shows it labelled *saved data from N min ago* and the chart is greyed after the last real reading. It never looks live when it is not.
- **Time:** timestamps come from the panel's clock; axis times are shown in your phone's time. How old something is comes from the panel's own clock, and a note appears if the two clocks differ by more than 2 minutes.
- **From an alert:** opening a *Disk high* or *Memory high* alert goes straight to that chart.
- Refreshes every minute while open, and by pulling down.

## Several servers (0.8.0)
- **Server picker:** tap the server name in the top bar. Every paired server is listed with its colour, icon and last known health (Healthy, Warning, Critical, Offline, Revoked). Opening the list checks all of them at once; a server that is offline or refuses the phone never hides or logs out the others.
- **Manage servers** (three-dot menu or the picker): rename, pick a colour and icon, **Re-pair**, or **Unpair** each server on its own. Up to 10 servers.
- **One server at a time on screen:** switching closes the other server's pages, timers and connection. Alerts, cached lists, read marks and the background-check position are kept per server.
- **A 401 clears only that server's sign-in.** It then shows a *This phone was signed out* screen with *Pair again*; its address and certificate fingerprint are kept, so re-pairing is one scan.
- **The certificate fingerprint of a server never changes by itself.** Scanning a QR for an address that is already paired with a different certificate is refused; only **Re-pair** on that server accepts a new one, after a warning.
- **Alerts while the app is closed** is now per server (Alerts, Notification settings, on each server). With more than one server on, notification titles start with the server's name.
- **Updating from 0.7.x:** nothing to do. The first start moves your existing pairing into the new list (same server, same sign-in, same alert position) and removes the old storage keys.
- **If the phone's secure storage fails or is slow,** the app waits at most 5 seconds and opens the pairing screen with an explanation instead of spinning forever.

## Server contract (Mobile API v1)
`docs/server-contract-v1.md` is the panel's contract with this app: versions, the reply and error envelope, request IDs, idempotency, paging, capabilities, the shared event model, and which action needs which right. The app never invents endpoints: each roadmap phase is built against the real panel, and `test/fixtures/` holds answers captured from a real panel 6.4.0 (not hand-written mock-ups). `tools/contract_check.py` checks a live panel against the same contract.

## How it stays safe
- **Pairing:** the panel shows a one-time QR code (Accounts, Panel access, Phones). It holds the panel address, the certificate fingerprint and a code that works once.
- **Certificate pinning:** the app does not trust any certificate authority. It connects only to a certificate whose SHA-256 equals the fingerprint from the QR, so a fake panel on the same Wi-Fi is refused. If you replace the panel's certificate, pair again.
- **No password on the phone:** only a long random token, kept in the Android Keystore / iOS Keychain. Revoke it any time from the panel, or with *Unpair this server* in the app.
- The server decides what a phone may do. A phone can never open the terminal or file manager or change people and settings.

## First run (Windows)
One-time: install Flutter (flutter.dev, Windows) and Android Studio (for the Android SDK), then run `flutter doctor` until Android shows a tick. Turn on **Developer Mode** in Windows Settings (the plugins need it), and on the phone enable Developer options, then USB debugging.

In PowerShell, inside the extracted `adminpanel_mobile` folder:
```powershell
Set-ExecutionPolicy -Scope Process Bypass   # lets setup.ps1 run in this window only
.\setup.ps1            # generates android\, adds camera + internet permissions
flutter test          # the logic tests
flutter run           # phone plugged in
```
Windows can build the **Android** app only (an iPhone build needs a Mac). `setup.sh` is for Linux and macOS.
Using the Android emulator? It reaches your PC as `10.0.2.2`, so the panel must be reachable there; a real phone on the same Wi-Fi or VPN is simpler.

The phone must reach the panel's address (same Wi-Fi, VPN, or a tunnel), and that address must pass the panel's sign-in address list if you turned it on.

## Checking the server side without a phone
`tools/contract_check.py` plays the phone with real pinned TLS against a running panel and checks every field the app reads (Linux or macOS, Python 3 with pyotp; see its header for the environment variables).

## Name and icon
`setup` already sets the app name to AdminPanel and builds the launcher icon from `assets/icon` (`dart run flutter_launcher_icons`). For a project set up earlier, run `.\tools\polish.ps1`.

## Layout
- `lib/models.dart` QR payload parsing, summary model (tolerates missing parts)
- `lib/api.dart` pinned HTTPS client, pairing, summary, unpair, service action
- `lib/store.dart` secure storage: one record per server (`srv.<id>`), the one-time migration from the single 0.7 pairing
- `lib/profiles.dart` the server profile (ID, name, colour, icon, pairing, last status), migration and parsing helpers
- `lib/servers.dart` the server list: add, switch, rename, re-pair, revoke, remove, refresh all
- `lib/servers_page.dart` server picker, manage servers, revoked screen
- `lib/history.dart` performance-history model (tolerant parsing, gaps, growth, thresholds) and the offline file cache
- `lib/performance_page.dart` the Performance screen and its chart painter
- `lib/confirm.dart` the confirmation sheet; `lib/safety.dart` the fingerprint switch and typed-name rule; `lib/device_auth.dart` the phone's identity check; `lib/safety_page.dart` Safety settings
- `lib/maintenance.dart` window and dependents models; `lib/maintenance_page.dart` the Maintenance screen
- `lib/backups.dart` backup models, idempotency keys; `lib/backups_page.dart` the Backups screen
- `lib/pair_page.dart` QR scan or typed details
- `lib/services_page.dart` the services list and the per-service sheet (logs and buttons)
- `lib/updates_page.dart` updates, install progress and the scheduled restart
- `lib/ui.dart` the light and dark themes and the shared widgets (panel, pill, ring gauge, tiles)
- `lib/vpn.dart` the Quick VPN status model; `lib/vpn_page.dart` the VPN screen (panel 6.39.0)
- `lib/dashboard_page.dart` the dashboard, refreshes every 5 s, signs out by itself if the token is revoked
- `test/models_test.dart` parsing, pinning, summary, services and updates tests
- `test/ui_test.dart` builds the shared widgets in both themes
- `test/history_test.dart` real 6.6.0 history answers: gaps, missing metrics, tolerant parsing, the offline cache
- `test/servers_test.dart` migration, three servers paired/switched/unpaired, 401 isolation, immutable fingerprint, limits, storage failures

## Not yet tested
Nothing here has been compiled or run on a device yet (no Flutter in the build sandbox). Expect to fix small typing or package-version issues on the first `flutter run`; send me the messages and I will fix them.
