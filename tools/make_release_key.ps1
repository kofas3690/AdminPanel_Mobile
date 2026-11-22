# Windows: makes YOUR release signing key, once (app 0.29.1). Every release APK must be signed with the same key,
# or Android refuses to update the installed app (you would have to uninstall it, which loses the phone's pairing).
# The key file goes in your home folder (not in the project, so it is never committed or zipped). BACK IT UP somewhere safe:
# if you lose adminpanel-release.jks or its password, future releases cannot update installed apps.
# Run inside the adminpanel_mobile folder:   powershell -ExecutionPolicy Bypass -File tools\make_release_key.ps1
$ErrorActionPreference = "Stop"
$ks = Join-Path $HOME "adminpanel-release.jks"
$props = "android\key.properties"
$alias = "adminpanel"
if (-not (Test-Path "android\app")) { Write-Host "No android folder found. Run .\setup.ps1 first."; exit 1 }

function Find-Keytool {
  $c = Get-Command keytool -ErrorAction SilentlyContinue
  if ($c) { return $c.Source }
  $cands = @()
  if ($env:JAVA_HOME) { $cands += (Join-Path $env:JAVA_HOME "bin\keytool.exe") }
  $cands += (Join-Path $env:ProgramFiles "Android\Android Studio\jbr\bin\keytool.exe")
  $cands += (Join-Path $env:LOCALAPPDATA "Programs\Android Studio\jbr\bin\keytool.exe")
  foreach ($p in $cands) { if (Test-Path $p) { return $p } }
  $doc = (& cmd /c "flutter doctor -v 2>&1") | Out-String
  if ($doc -match 'Java binary at:\s*(.+)') {
    $j = $Matches[1].Trim()
    $k = Join-Path (Split-Path $j -Parent) "keytool.exe"
    if (Test-Path $k) { return $k }
  }
  return $null
}
function Plain($sec) { [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec)) }
$keytool = Find-Keytool
if (-not $keytool) { Write-Host "keytool (part of Java) was not found. Install Android Studio, or set JAVA_HOME, and run this again."; exit 1 }

if (Test-Path $ks) {
  Write-Host "A release key already exists: $ks (it will NOT be replaced)."
  $okProps = $false
  if (Test-Path $props) {
    $have = @([IO.File]::ReadAllLines($props) | ForEach-Object { ($_ -split '=', 2)[0] })
    $okProps = (@("storePassword", "keyPassword", "keyAlias", "storeFile") | Where-Object { $have -notcontains $_ }).Count -eq 0
  }
  if ($okProps) { Write-Host "android\key.properties exists too. Nothing to do."; exit 0 }
  Write-Host "android\key.properties is missing or damaged, so it will be written again for the existing key."
  $pw = Plain (Read-Host "Password of the existing key" -AsSecureString)
  & $keytool -list -keystore $ks -storepass $pw -alias $alias *> $null
  if ($LASTEXITCODE -ne 0) { Write-Host "That password (or the alias '$alias') does not match the key. Nothing was written."; exit 1 }
} else {
  $p1 = Plain (Read-Host "Choose a password for the new key (at least 6 characters)" -AsSecureString)
  $p2 = Plain (Read-Host "Type it again" -AsSecureString)
  if ($p1 -ne $p2) { Write-Host "The two passwords differ. Nothing was made."; exit 1 }
  if ($p1.Length -lt 6) { Write-Host "Too short. Nothing was made."; exit 1 }
  $pw = $p1
  & $keytool -genkeypair -keystore $ks -alias $alias -keyalg RSA -keysize 2048 -validity 10000 -storepass $pw -keypass $pw -dname "CN=AdminPanel, O=Kofi, C=GH"
  if ($LASTEXITCODE -ne 0) { Write-Host "keytool failed. Nothing was written."; exit 1 }
}
$esc = { param($s) $s.Replace('\', '\\') }
$escPw = & $esc $pw
$escKs = & $esc ($ks.Replace('\', '/'))
$lines = @("storePassword=$escPw", "keyPassword=$escPw", "keyAlias=$alias", "storeFile=$escKs")      # (a comma binds tighter than +, so no + inside the list)
[IO.File]::WriteAllText($props, ($lines -join "`n") + "`n", (New-Object Text.UTF8Encoding($false)))
Write-Host ""
Write-Host "Done. Key: $ks"
Write-Host "Written: $props (it holds the password; it is ignored by git, never share or commit it)."
Write-Host "BACK UP $ks now (a USB stick or a private cloud folder), and keep the password."
Write-Host "Next: powershell -ExecutionPolicy Bypass -File tools\release.ps1"
