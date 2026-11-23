#!/usr/bin/env bash
# Prepares the ios/ folder (runs on a Mac or on the GitHub macOS runner, never on Windows).
# Creates ios/ when missing, then sets the app name, the texts iOS shows when asking permission, and the minimum
# iOS version the camera scanner needs. Safe to run again.
set -euo pipefail
command -v flutter >/dev/null || { echo "Flutter is not installed or not on PATH."; exit 1; }
[ -d ios/Runner ] || flutter create --project-name adminpanel_mobile --org gh.adminpanel --platforms ios .
rm -f test/widget_test.dart
P=ios/Runner/Info.plist
PB=/usr/libexec/PlistBuddy
setkey() { # key, type, value
  if "$PB" -c "Print :$1" "$P" >/dev/null 2>&1; then "$PB" -c "Set :$1 $3" "$P"; else "$PB" -c "Add :$1 $2 $3" "$P"; fi
}
setkey CFBundleDisplayName string "AdminPanel"
setkey NSCameraUsageDescription string "Scan the pairing square shown by your panel."
setkey NSFaceIDUsageDescription string "Unlock AdminPanel and confirm risky actions with Face ID."
setkey NSLocalNetworkUsageDescription string "Reach your AdminPanel server on your network."
# The scanner (Google ML Kit) needs iOS 15.5 or newer.
MIN=15.5
if grep -qE "^\s*#?\s*platform :ios" ios/Podfile; then
  sed -i.bak -E "s|^\s*#?\s*platform :ios.*|platform :ios, '$MIN'|" ios/Podfile
else
  sed -i.bak "1i\\
platform :ios, '$MIN'
" ios/Podfile
fi
rm -f ios/Podfile.bak
sed -i.bak -E "s|IPHONEOS_DEPLOYMENT_TARGET = [0-9.]+;|IPHONEOS_DEPLOYMENT_TARGET = $MIN;|g" ios/Runner.xcodeproj/project.pbxproj
rm -f ios/Runner.xcodeproj/project.pbxproj.bak
# The home-screen widget (a WidgetKit extension with an App Group). If this step fails the app still builds, without widgets.
ruby -e "require 'xcodeproj'" 2>/dev/null || sudo gem install xcodeproj --no-document >/dev/null 2>&1 || true
ruby tools/ios_widget/add_widget.rb || echo "WARNING: the widget could not be added; the app is built without it."
flutter pub get
rm -f flutter_launcher_icons-ios.yaml   # the old name: the tool takes it for a build flavour
dart run flutter_launcher_icons -f tools/icons_ios.yaml   # replaces the Flutter logo with the AdminPanel icon
echo "iOS folder ready."
