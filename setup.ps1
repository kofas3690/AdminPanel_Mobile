# One-time setup on Windows (PowerShell). Run inside the adminpanel_mobile folder.
# Generates the android folder around this code and adds the camera + internet permissions. Safe to run again.
$ErrorActionPreference = "Stop"
if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) { Write-Host "Flutter is not installed or not on PATH."; exit 1 }
flutter create --project-name adminpanel_mobile --org gh.adminpanel --platforms android .
if ($LASTEXITCODE -ne 0) { exit 1 }
$m = "android\app\src\main\AndroidManifest.xml"
$t = [IO.File]::ReadAllText($m)
if ($t -notmatch "android.permission.INTERNET") {
  $add = "<uses-permission android:name=`"android.permission.INTERNET`"/>`n    <uses-permission android:name=`"android.permission.CAMERA`"/>`n    <application"
  $t = $t.Replace("<application", $add)
  [IO.File]::WriteAllText($m, $t, (New-Object Text.UTF8Encoding($false)))
}
flutter pub get
Write-Host "Done. Next: flutter test   then   flutter run   (phone plugged in, USB debugging on)"
