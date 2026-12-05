# Windows: gives GitHub's build (.github/workflows/app.yml) your Android release key, so the APKs it builds and releases
# are signed like the ones you build yourself and install over them as updates (app 0.56.1).
# It reads android\key.properties and the keystore it names, and stores four secrets in this repository with the
# GitHub CLI (gh). Nothing is printed and nothing is written to disk. Run once, inside the adminpanel_mobile folder:
#   powershell -ExecutionPolicy Bypass -File tools\ci_secrets.ps1
# Needs: gh (https://cli.github.com), signed in with "gh auth login".
# To check later: gh secret list. To stop: gh secret delete ANDROID_KEYSTORE_BASE64 (and the other three).
$ErrorActionPreference = "Stop"
if (-not (Get-Command gh -ErrorAction SilentlyContinue)) { Write-Host "The GitHub CLI (gh) is not installed: https://cli.github.com"; exit 1 }
& gh auth status *> $null
if ($LASTEXITCODE -ne 0) { Write-Host "Sign in to GitHub first:  gh auth login"; exit 1 }
$props = "android\key.properties"
if (-not (Test-Path $props)) { Write-Host "There is no $props. Make your key first: powershell -ExecutionPolicy Bypass -File tools\make_release_key.ps1"; exit 1 }
$p = @{}
foreach ($line in [IO.File]::ReadAllLines($props)) {
  $kv = $line -split '=', 2
  # a properties file writes a backslash as \\ (make_release_key.ps1 does); the secrets need the real value
  if ($kv.Count -eq 2 -and -not $line.TrimStart().StartsWith("#")) { $p[$kv[0].Trim()] = $kv[1].Trim().Replace('\\', '\') }
}
foreach ($k in "storeFile", "storePassword", "keyAlias", "keyPassword") {
  if (-not $p[$k]) { Write-Host "$props has no $k."; exit 1 }
}
# storeFile is relative to android\app, as Gradle reads it
$store = $p["storeFile"]
if (-not [IO.Path]::IsPathRooted($store)) { $store = Join-Path "android\app" $store }
if (-not (Test-Path $store)) { Write-Host "The keystore $store (storeFile in $props) does not exist."; exit 1 }

$repo = (& gh repo view --json nameWithOwner -q .nameWithOwner)
if ($LASTEXITCODE -ne 0 -or -not $repo) { Write-Host "Run this inside the adminpanel_mobile folder (a clone of your GitHub repository)."; exit 1 }
Write-Host "Storing the release key's four secrets in $repo ..."
$secrets = [ordered]@{
  ANDROID_KEYSTORE_BASE64   = [Convert]::ToBase64String([IO.File]::ReadAllBytes((Resolve-Path $store)))
  ANDROID_KEYSTORE_PASSWORD = $p["storePassword"]
  ANDROID_KEY_ALIAS         = $p["keyAlias"]
  ANDROID_KEY_PASSWORD      = $p["keyPassword"]
}
foreach ($name in $secrets.Keys) {
  # through stdin, so the value never appears on a command line
  $secrets[$name] | & gh secret set $name --repo $repo
  if ($LASTEXITCODE -ne 0) { Write-Host "Storing $name failed."; exit 1 }
}
Write-Host "Done. The next push to main builds APKs signed with your key."
