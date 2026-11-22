# Windows: the one-time Android step the fingerprint / screen-lock check needs (app 0.11.0).
# Makes MainActivity extend FlutterFragmentActivity and adds the USE_BIOMETRIC permission.
# Run inside the adminpanel_mobile folder. Safe to run again.
$ErrorActionPreference = "Stop"
$m = "android\app\src\main\AndroidManifest.xml"
if (-not (Test-Path $m)) { Write-Host "No android folder found. Run .\setup.ps1 first."; exit 1 }
$acts = @(Get-ChildItem "android\app\src\main" -Recurse -Include "MainActivity.kt","MainActivity.java" -ErrorAction SilentlyContinue)
if ($acts.Count -eq 0) { Write-Host "MainActivity not found under android\app\src\main."; exit 1 }
foreach ($a in $acts) {
  $t = [IO.File]::ReadAllText($a.FullName)
  $n = [regex]::Replace($t, "\bFlutterActivity\b", "FlutterFragmentActivity")
  if ($n -ne $t) { [IO.File]::WriteAllText($a.FullName, $n, (New-Object Text.UTF8Encoding($false))); Write-Host "Patched $($a.FullName)" } else { Write-Host "Already patched $($a.FullName)" }
}
$t = [IO.File]::ReadAllText($m)
if ($t -notmatch "android.permission.USE_BIOMETRIC") {
  $t = [regex]::new("<application").Replace($t, "<uses-permission android:name=`"android.permission.USE_BIOMETRIC`"/>`n    <application", 1)
  [IO.File]::WriteAllText($m, $t, (New-Object Text.UTF8Encoding($false)))
  Write-Host "Patched $m"
} else { Write-Host "Already patched $m" }
