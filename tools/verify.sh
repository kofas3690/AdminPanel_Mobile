#!/usr/bin/env bash
# Checks the whole app in one go and writes verify-report.txt. Run inside the adminpanel_mobile folder:  bash tools/verify.sh
# It never changes your code. It runs: flutter pub get, dart run tools/android_widget.dart, flutter analyze, flutter test.
R=verify-report.txt
{ echo "AdminPanel mobile check - $(date -Is)"; grep '^version:' pubspec.yaml; } > "$R"
step() { echo; echo "===== $1 =====" >> "$R"; echo "Running: $1 ..."; shift; "$@" >> "$R" 2>&1; c=$?; echo "(exit code $c)" >> "$R"; [ $c -eq 0 ] && echo "  OK" || echo "  PROBLEM (exit $c), see $R"; }
step "flutter pub get" flutter pub get
step "widgets setup" dart run tools/android_widget.dart
step "flutter analyze" flutter analyze --no-pub
step "flutter test" flutter test --no-pub
echo; echo "Done. Send me $R if anything says PROBLEM."
