#!/bin/sh
# Linux / macOS: the one-time Android step the fingerprint / screen-lock check needs (app 0.11.0).
# Makes MainActivity extend FlutterFragmentActivity and adds the USE_BIOMETRIC permission.
# Run inside the adminpanel_mobile folder. Safe to run again.
python3 - <<'PY'
import glob, os, re, sys
M = "android/app/src/main/AndroidManifest.xml"
if not os.path.exists(M):
    sys.exit("No android/ folder found. Run ./setup.sh first.")
acts = glob.glob("android/app/src/main/**/MainActivity.kt", recursive=True) + glob.glob("android/app/src/main/**/MainActivity.java", recursive=True)
if not acts:
    sys.exit("MainActivity not found under android/app/src/main.")
for p in acts:
    t = open(p).read()
    n = re.sub(r"\bFlutterActivity\b", "FlutterFragmentActivity", t)
    if n != t:
        open(p, "w").write(n); print("Patched", p)
    else:
        print("Already patched", p)
t = open(M).read()
if "android.permission.USE_BIOMETRIC" not in t:
    t = t.replace("<application", '<uses-permission android:name="android.permission.USE_BIOMETRIC"/>\n    <application', 1)
    open(M, "w").write(t); print("Patched", M)
else:
    print("Already patched", M)
PY
