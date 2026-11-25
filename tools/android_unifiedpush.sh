#!/bin/sh
# Instant alerts (0.38.0): if "flutter build apk" stops with "Duplicate class com.google.crypto.tink...", run this once
# inside the adminpanel_mobile folder. It makes Gradle use one Tink (tink-android) for both libraries. Safe to run again.
set -e
TINK="com.google.crypto.tink:tink-android:1.17.0"
if [ -f android/app/build.gradle.kts ]; then
  f=android/app/build.gradle.kts
  grep -q tink-android "$f" || cat >> "$f" <<EOT

configurations.all {
    val tink = "$TINK"
    resolutionStrategy {
        force(tink)
        dependencySubstitution {
            substitute(module("com.google.crypto.tink:tink")).using(module(tink))
        }
    }
}
EOT
elif [ -f android/app/build.gradle ]; then
  f=android/app/build.gradle
  grep -q tink-android "$f" || cat >> "$f" <<EOT

configurations.all {
    resolutionStrategy {
        force '$TINK'
        dependencySubstitution {
            substitute module('com.google.crypto.tink:tink') using module('$TINK')
        }
    }
}
EOT
else
  echo "No android/app/build.gradle(.kts) found. Run setup.sh first."; exit 1
fi
echo "Patched $f"
