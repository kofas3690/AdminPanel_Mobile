# Gives an existing project its name ("AdminPanel") and icon. Run inside the adminpanel_mobile folder (Windows PowerShell).
$ErrorActionPreference = "Stop"
$m = "android\app\src\main\AndroidManifest.xml"
$t = [IO.File]::ReadAllText($m)
$t = [regex]::Replace($t, 'android:label="[^"]*"', 'android:label="AdminPanel"')
[IO.File]::WriteAllText($m, $t, (New-Object Text.UTF8Encoding($false)))
flutter pub get
dart run flutter_launcher_icons
Write-Host "Done. Stop the app and run it again (flutter run)."
