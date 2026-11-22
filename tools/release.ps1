# Windows: builds the release APK, names it, checks which key signed it, writes the release notes and PRINTS the commands to
# tag and publish it. It never commits, tags, pushes or publishes anything itself (app 0.29.1).
# Run inside the adminpanel_mobile folder:   powershell -ExecutionPolicy Bypass -File tools\release.ps1
#   -SkipChecks     skip flutter analyze and flutter test (when tools\verify.ps1 just passed)
#   (default)       keeps the arm64 APK (most phones) and the armv7 one (older 32-bit phones, which cannot install the arm64 file)
#   -Arm64Only      keep only the arm64 APK
#   -AllAbis        also keep the x86_64 APK (emulators and Intel devices)
#   -AllowDebugKey  go on even without android\key.properties (the APK is then signed with the debug key and can only be
#                   replaced by an APK signed the same way)
param([switch]$SkipChecks, [switch]$AllAbis, [switch]$Arm64Only, [switch]$AllowDebugKey)
$ErrorActionPreference = "Stop"
if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) { Write-Host "Flutter is not installed or not on PATH."; exit 1 }
if (-not (Test-Path "android\app")) { Write-Host "No android folder found. Run .\setup.ps1 first."; exit 1 }
$m = Select-String -Path pubspec.yaml -Pattern '^version:\s*(\d+\.\d+\.\d+)' | Select-Object -First 1
if (-not $m) { Write-Host "Could not read the version from pubspec.yaml."; exit 1 }
$ver = $m.Matches[0].Groups[1].Value
Write-Host "Releasing AdminPanel mobile $ver"

if (-not (Test-Path "android\key.properties")) {
  if (-not $AllowDebugKey) {
    Write-Host "There is no android\key.properties, so the APK would be signed with the debug key."
    Write-Host "Make your key first (once):  powershell -ExecutionPolicy Bypass -File tools\make_release_key.ps1"
    Write-Host "(To build anyway: add -AllowDebugKey.)"
    exit 1
  }
  Write-Host "WARNING: signing with the debug key." -ForegroundColor Yellow
}
if (Test-Path "android\key.properties") {
  $have = @([IO.File]::ReadAllLines("android\key.properties") | ForEach-Object { ($_ -split '=', 2)[0] })
  $missing = @("storePassword", "keyPassword", "keyAlias", "storeFile") | Where-Object { $have -notcontains $_ }
  if ($missing) {
    Write-Host "android\key.properties is damaged (missing: $($missing -join ', ')). Run tools\make_release_key.ps1 again; it repairs it." -ForegroundColor Red
    exit 1
  }
}
$dirty = (& git status --porcelain 2>$null)
if ($dirty) { Write-Host "Note: there are uncommitted changes. Commit them before tagging." -ForegroundColor Yellow }

function Run($label, $cmd) {
  Write-Host "Running: $label ..."
  & cmd /c "$cmd 2>&1"
  if ($LASTEXITCODE -ne 0) { Write-Host "PROBLEM in $label (exit $LASTEXITCODE). Nothing was released." -ForegroundColor Red; exit 1 }
}
Run "flutter pub get" "flutter pub get"
if (-not $SkipChecks) {
  Run "flutter analyze" "flutter analyze --no-pub"
  Run "flutter test" "flutter test --no-pub"
}
Run "flutter build apk --release --split-per-abi" "flutter build apk --release --split-per-abi"

$out = "release"
New-Item -ItemType Directory -Force -Path $out | Out-Null
$abis = @(@{ n = "arm64-v8a"; s = "arm64" })
if (-not $Arm64Only) { $abis += @{ n = "armeabi-v7a"; s = "armv7" } }
if ($AllAbis) { $abis += @{ n = "x86_64"; s = "x86_64" } }
$files = @()
foreach ($a in $abis) {
  $src = "build\app\outputs\flutter-apk\app-$($a.n)-release.apk"
  if (-not (Test-Path $src)) { Write-Host "Missing $src. The build did not produce it."; exit 1 }
  $dst = "$out\adminpanel_mobile-$ver-$($a.s).apk"
  Copy-Item $src $dst -Force
  $h = (Get-FileHash $dst -Algorithm SHA256).Hash.ToLower()
  [IO.File]::WriteAllText("$dst.sha256", "$h  $(Split-Path $dst -Leaf)`n", (New-Object Text.UTF8Encoding($false)))
  $files += $dst; $files += "$dst.sha256"
  Write-Host ("  {0}  {1:N1} MB  sha256 {2}" -f $dst, ((Get-Item $dst).Length / 1MB), $h)
}

# Which key signed it? (best effort: needs the Android SDK build-tools)
try {
  $roots = @($env:ANDROID_HOME, $env:ANDROID_SDK_ROOT, (Join-Path $env:LOCALAPPDATA "Android\Sdk")) | Where-Object { $_ -and (Test-Path $_) }
  $signer = $null
  foreach ($r in $roots) {
    $signer = Get-ChildItem (Join-Path $r "build-tools") -Recurse -Filter "apksigner.bat" -ErrorAction SilentlyContinue | Sort-Object FullName -Descending | Select-Object -First 1
    if ($signer) { break }
  }
  if ($signer) {
    $info = (& $signer.FullName verify --print-certs $files[0] 2>&1) | Out-String
    $dn = ($info -split "`n" | Where-Object { $_ -match "certificate DN" } | Select-Object -First 1)
    if ($dn) { Write-Host "  Signed by: $($dn.Trim())" }
    if ($info -match "Android Debug") { Write-Host "  WARNING: this APK is signed with the DEBUG key." -ForegroundColor Yellow }
  } else { Write-Host "  (apksigner was not found, so the signing key was not checked)" }
} catch { Write-Host "  (the signing key could not be checked)" }

# Release notes: docs\release-v<ver>.md, made from the README section of this version when it does not exist yet.
$notes = "docs\release-v$ver.md"
if (-not (Test-Path $notes)) {
  New-Item -ItemType Directory -Force -Path docs | Out-Null
  $body = $null
  $readme = [IO.File]::ReadAllLines("README.md")
  for ($i = 0; $i -lt $readme.Length; $i++) {
    if ($readme[$i] -match '^##\s+.*\(' + [regex]::Escape($ver) + '[,)]') {
      $j = $i + 1
      while ($j -lt $readme.Length -and $readme[$j] -notmatch '^##\s') { $j++ }
      $body = ($readme[$i..($j - 1)] -join "`n").Trim()
      break
    }
  }
  if (-not $body) { $body = "## AdminPanel mobile $ver`n`nSee README.md for what changed." }
  $install = '**Install:** most phones need the `arm64` file; an older 32-bit phone needs the `armv7` file (if the install says NO_MATCHING_ABIS, use the other one). Open it on the phone (allow installs from this source when asked), or run `adb install -r` with it over USB. Check the file with the `.sha256` next to it.'
  $text = $body + "`n`n" + $install + "`n"
  [IO.File]::WriteAllText($notes, $text, (New-Object Text.UTF8Encoding($false)))
  Write-Host "Wrote $notes (read it, edit it if you like)."
} else { Write-Host "Using the existing $notes" }

$tag = "v$ver"
$exists = (& git tag -l $tag 2>$null)
Write-Host ""
Write-Host "Done. Files are in the $out folder."
if ($exists) { Write-Host "Note: the tag $tag already exists here. Delete it only if you are sure, or release under a new version." -ForegroundColor Yellow }
Write-Host "Release it yourself when ready (commit first):"
Write-Host "  git add -A ; git commit -m `"AdminPanel mobile $ver`""
Write-Host "  git tag -a $tag -m `"AdminPanel mobile $ver`" ; git push origin main $tag"
$list = ($files | ForEach-Object { ".\" + $_ }) -join " "
Write-Host "  gh release create $tag $list --title `"AdminPanel mobile $ver`" --notes-file $notes --verify-tag --latest"
