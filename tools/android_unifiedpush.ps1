# Instant alerts (0.38.0): the UnifiedPush library and the secure-storage library both bring Google's Tink, in two builds.
# If "flutter build apk" stops with "Duplicate class com.google.crypto.tink...", run this once inside the adminpanel_mobile
# folder: it makes Gradle use one Tink (tink-android) for both. Safe to run again.
$ErrorActionPreference = "Stop"
$kts = "android\app\build.gradle.kts"; $grv = "android\app\build.gradle"
$tink = "com.google.crypto.tink:tink-android:1.17.0"
if (Test-Path $kts) {
  $t = [IO.File]::ReadAllText($kts)
  if ($t -notmatch "tink-android") {
    $t = $t.TrimEnd() + "`n`nconfigurations.all {`n    val tink = `"$tink`"`n    resolutionStrategy {`n        force(tink)`n        dependencySubstitution {`n            substitute(module(`"com.google.crypto.tink:tink`")).using(module(tink))`n        }`n    }`n}`n"
    [IO.File]::WriteAllText($kts, $t, (New-Object Text.UTF8Encoding($false)))
  }
  Write-Host "Patched $kts"
} elseif (Test-Path $grv) {
  $t = [IO.File]::ReadAllText($grv)
  if ($t -notmatch "tink-android") {
    $t = $t.TrimEnd() + "`n`nconfigurations.all {`n    resolutionStrategy {`n        force '$tink'`n        dependencySubstitution {`n            substitute module('com.google.crypto.tink:tink') using module('$tink')`n        }`n    }`n}`n"
    [IO.File]::WriteAllText($grv, $t, (New-Object Text.UTF8Encoding($false)))
  }
  Write-Host "Patched $grv"
} else { Write-Host "No android\app\build.gradle(.kts) found. Run .\setup.ps1 first."; exit 1 }
