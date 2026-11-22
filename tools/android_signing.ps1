# Windows: the one-time Android step that lets a release build be signed with YOUR key (app 0.29.1).
# Patches android\app\build.gradle(.kts) so that, when android\key.properties exists, the release build is signed with it;
# without that file it falls back to the debug key as before. Nothing is written unless every change can be made. Safe to run again.
# Run inside the adminpanel_mobile folder (after setup.ps1):   powershell -ExecutionPolicy Bypass -File tools\android_signing.ps1
$ErrorActionPreference = "Stop"
$kts = "android\app\build.gradle.kts"; $grv = "android\app\build.gradle"
$utf8 = New-Object Text.UTF8Encoding($false)
if (Test-Path $kts) {
  $f = $kts; $isKts = $true
} elseif (Test-Path $grv) {
  $f = $grv; $isKts = $false
} else { Write-Host "No android\app\build.gradle(.kts) found. Run .\setup.ps1 first."; exit 1 }
$t = [IO.File]::ReadAllText($f)
if ($t -match "keystoreProperties") { Write-Host "Already set up: $f"; exit 0 }

if ($isKts) {
  $loader = "val keystoreProperties = java.util.Properties()`nval keystorePropertiesFile = rootProject.file(`"key.properties`")`nif (keystorePropertiesFile.exists()) {`n    keystoreProperties.load(java.io.FileInputStream(keystorePropertiesFile))`n}`n`n"
  $signing = "signingConfigs {`n        create(`"release`") {`n            if (keystorePropertiesFile.exists()) {`n                keyAlias = keystoreProperties[`"keyAlias`"] as String`n                keyPassword = keystoreProperties[`"keyPassword`"] as String`n                storeFile = file(keystoreProperties[`"storeFile`"] as String)`n                storePassword = keystoreProperties[`"storePassword`"] as String`n            }`n        }`n    }`n`n    "
  $oldUse = 'signingConfig\s*=\s*signingConfigs\.getByName\("debug"\)'
  $newUse = 'signingConfig = if (keystorePropertiesFile.exists()) signingConfigs.getByName("release") else signingConfigs.getByName("debug")'
} else {
  $loader = "def keystoreProperties = new Properties()`ndef keystorePropertiesFile = rootProject.file('key.properties')`nif (keystorePropertiesFile.exists()) {`n    keystoreProperties.load(new FileInputStream(keystorePropertiesFile))`n}`n`n"
  $signing = "signingConfigs {`n        release {`n            if (keystorePropertiesFile.exists()) {`n                keyAlias keystoreProperties['keyAlias']`n                keyPassword keystoreProperties['keyPassword']`n                storeFile file(keystoreProperties['storeFile'])`n                storePassword keystoreProperties['storePassword']`n            }`n        }`n    }`n`n    "
  $oldUse = 'signingConfig\s+signingConfigs\.debug'
  $newUse = 'signingConfig keystorePropertiesFile.exists() ? signingConfigs.release : signingConfigs.debug'
}

$reAndroid = [regex]::new('(?m)^android\s*\{')
$reBuild = [regex]::new('(?m)^([ \t]*)buildTypes\s*\{')
$reUse = [regex]::new($oldUse)
if (-not ($reAndroid.IsMatch($t) -and $reBuild.IsMatch($t) -and $reUse.IsMatch($t))) {
  Write-Host "This build file is not in the usual shape, so nothing was changed: $f"
  Write-Host "Send me the file and I will adjust the script."
  exit 1
}
$t = $reAndroid.Replace($t, [Text.RegularExpressions.MatchEvaluator]{ param($m) $loader + $m.Value }, 1)
$t = $reBuild.Replace($t, [Text.RegularExpressions.MatchEvaluator]{ param($m) $m.Groups[1].Value + $signing.TrimEnd(" ") + $m.Groups[1].Value + "buildTypes {" }, 1)
$t = $reUse.Replace($t, [Text.RegularExpressions.MatchEvaluator]{ param($m) $newUse }, 1)
Copy-Item $f "$f.bak-signing" -Force
[IO.File]::WriteAllText($f, $t, $utf8)
Write-Host "Patched $f (a copy of the old file is $f.bak-signing)"
Write-Host "Next: make your release key once:  powershell -ExecutionPolicy Bypass -File tools\make_release_key.ps1"
