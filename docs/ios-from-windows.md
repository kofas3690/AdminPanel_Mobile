# AdminPanel on an iPhone, from a Windows PC (no Apple Developer account)

Apple only lets Xcode build iPhone apps, and Xcode only runs on a Mac. So the app is built on GitHub's free Mac in the cloud, and you put the result on your iPhone from Windows. Nothing here costs money.

## 1. Build the app (about 15 minutes, once per version)
1. Push the project to your GitHub repository (the folder `.github\workflows` must be included).
2. On GitHub open the repository, then **Actions**, then **iOS unsigned build**, then **Run workflow**.
3. When the run turns green, open it and download **adminpanel-ios-unsigned** at the bottom. Unzip it: you get `adminpanel_mobile-<version>-unsigned.ipa`.

If the run is red, open it, copy the red lines and send them to me.

## 2. Put it on the iPhone
You need: a free Apple ID (use a spare one if you prefer), a USB cable, iTunes and iCloud installed from apple.com (not the Microsoft Store versions).

**Sideloadly (simplest):**
1. Install Sideloadly from sideloadly.io, plug in the iPhone, tap **Trust** on the phone.
2. Drag the `.ipa` into Sideloadly, type your Apple ID, press **Start**.
3. On the iPhone: Settings, General, VPN & Device Management, tap your Apple ID, **Trust**.
4. Settings, Privacy & Security, **Developer Mode**, switch on, the phone restarts.

**AltStore** works too (altstore.io). It can refresh the app by itself over Wi-Fi while AltServer runs on the PC.

## 3. Limits of the free route
- The app stops opening after **7 days**. Run Sideloadly again (or let AltStore refresh it); your pairing stays.
- About 3 sideloaded apps at a time.
- No push alerts and no checks while the app is closed. Alerts show while the app is open.
- Home-screen widgets (0.32.0) are experimental: they need an App Group, which a free Apple ID may not allow (see below).
- No TestFlight or App Store. Those need the paid Apple Developer account ($99 a year).

## 4. Reaching your panel from the iPhone
Android used a USB tunnel. An iPhone has none, so the phone must reach the panel over the network:
- Same Wi-Fi: pair with the panel's LAN address (for example `https://192.168.1.20:8443`).
- Away from home: put the server and the iPhone on Tailscale or WireGuard and use the server's VPN address.
The first time, iOS asks to allow **Local Network** access. Say Allow, or the app cannot see the panel.

## 5. Widgets on the iPhone (experimental)
Since 0.32.0 the build contains three widgets (server health, resources, fleet). In the app open More, Home-screen widget and switch it on, then press and hold the home screen, tap **+** and search for AdminPanel.
- The widgets read their numbers from an App Group shared with the app. Free Apple IDs often cannot create App Groups. If the widget shows only "Open AdminPanel" after you opened the app and tapped *Update now*, your signing did not give it the group. The app itself still works.
- If Sideloadly refuses to install because of the widget, open *Advanced Options* and choose to remove app extensions, then install again. You keep the app and lose only the widget.
- A widget only gets new numbers when the app is opened, and says how long ago that was.
