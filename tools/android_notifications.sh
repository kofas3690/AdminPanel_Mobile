#!/bin/sh
# Linux / macOS version of tools/android_notifications.ps1. Run inside the adminpanel_mobile folder. Safe to run again.
python3 - <<'PY'
import os, re, sys
lib = "com.android.tools:desugar_jdk_libs:2.1.4"
kts, grv = "android/app/build.gradle.kts", "android/app/build.gradle"
if os.path.exists(kts):
    p, flag, dep, add = kts, "isCoreLibraryDesugaringEnabled", "coreLibraryDesugaring(", f'\n\ndependencies {{\n    coreLibraryDesugaring("{lib}")\n}}\n'
    on = "isCoreLibraryDesugaringEnabled = true"
elif os.path.exists(grv):
    p, flag, dep, add = grv, "coreLibraryDesugaringEnabled", "coreLibraryDesugaring ", f"\n\ndependencies {{\n    coreLibraryDesugaring '{lib}'\n}}\n"
    on = "coreLibraryDesugaringEnabled true"
else:
    sys.exit("No android/app/build.gradle(.kts) found. Run ./setup.sh first.")
t = open(p).read()
if flag not in t: t = re.sub(r"compileOptions\s*\{", "compileOptions {\n        " + on, t, count=1)
if dep not in t: t = t.rstrip() + add
open(p, "w").write(t); print("Patched", p)
PY
