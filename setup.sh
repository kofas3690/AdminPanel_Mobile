#!/usr/bin/env bash
# One-time: generates the android/ and ios/ folders around this code and adds the permissions the app needs.
# Run inside the adminpanel_mobile folder, with Flutter installed. Safe to run again.
set -euo pipefail
command -v flutter >/dev/null || { echo "Flutter is not installed or not on PATH."; exit 1; }
flutter create --project-name adminpanel_mobile --org gh.adminpanel --platforms android,ios .
M=android/app/src/main/AndroidManifest.xml
if ! grep -q 'android.permission.INTERNET' "$M"; then
  sed -i 's|<application|<uses-permission android:name="android.permission.INTERNET"/>\n    <uses-permission android:name="android.permission.CAMERA"/>\n    <application|' "$M"
fi
P=ios/Runner/Info.plist
if ! grep -q NSCameraUsageDescription "$P"; then
  sed -i 's|<dict>|<dict>\n\t<key>NSCameraUsageDescription</key>\n\t<string>Scan the pairing square shown by your panel.</string>|' "$P"
fi
rm -f test/widget_test.dart   # the sample test Flutter generates does not fit this app
sed -i 's/android:label="[^"]*"/android:label="AdminPanel"/' "$M"
flutter pub get
sh tools/android_notifications.sh
sh tools/android_local_auth.sh
dart run tools/android_widget.dart
dart run flutter_launcher_icons
echo "Done. Next: flutter test   then   flutter run   (phone plugged in, USB debugging on)"
