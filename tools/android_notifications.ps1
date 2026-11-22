# Adds what the notification plugin needs to the generated Android project: core library desugaring.
# Run inside the adminpanel_mobile folder, once after updating to 0.7.0. Safe to run again.
$ErrorActionPreference = "Stop"
$kts = "android\app\build.gradle.kts"; $grv = "android\app\build.gradle"
$lib = "com.android.tools:desugar_jdk_libs:2.1.4"
if (Test-Path $kts) {
  $t = [IO.File]::ReadAllText($kts)
  if ($t -notmatch "isCoreLibraryDesugaringEnabled") { $t = [regex]::new("compileOptions\s*\{").Replace($t, "compileOptions {`n        isCoreLibraryDesugaringEnabled = true", 1) }
  if ($t -notmatch "coreLibraryDesugaring\(") { $t = $t.TrimEnd() + "`n`ndependencies {`n    coreLibraryDesugaring(`"$lib`")`n}`n" }
  [IO.File]::WriteAllText($kts, $t, (New-Object Text.UTF8Encoding($false)))
  Write-Host "Patched $kts"
} elseif (Test-Path $grv) {
  $t = [IO.File]::ReadAllText($grv)
  if ($t -notmatch "coreLibraryDesugaringEnabled") { $t = [regex]::new("compileOptions\s*\{").Replace($t, "compileOptions {`n        coreLibraryDesugaringEnabled true", 1) }
  if ($t -notmatch "coreLibraryDesugaring ") { $t = $t.TrimEnd() + "`n`ndependencies {`n    coreLibraryDesugaring '$lib'`n}`n" }
  [IO.File]::WriteAllText($grv, $t, (New-Object Text.UTF8Encoding($false)))
  Write-Host "Patched $grv"
} else { Write-Host "No android\app\build.gradle(.kts) found. Run .\setup.ps1 first."; exit 1 }
