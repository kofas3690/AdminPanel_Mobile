# Checks the whole app in one go and writes verify-report.txt, so any problem can be sent back as a single file.
# Run inside the adminpanel_mobile folder (PowerShell):   powershell -ExecutionPolicy Bypass -File tools\verify.ps1
# It never changes your code. It runs: flutter pub get, dart run tools/android_widget.dart (adds the widgets), flutter analyze, flutter test.
$ErrorActionPreference = "Continue"
$report = "verify-report.txt"
"AdminPanel mobile check - $(Get-Date -Format s)" | Set-Content $report
(Select-String -Path pubspec.yaml -Pattern '^version:').Line | Add-Content $report
function Step($name, $cmd) {
  "`n===== $name =====" | Add-Content $report
  Write-Host "Running: $name ..."
  $out = & cmd /c "$cmd 2>&1"
  $code = $LASTEXITCODE
  $out | Add-Content $report
  "(exit code $code)" | Add-Content $report
  if ($code -eq 0) { Write-Host "  OK" -ForegroundColor Green } else { Write-Host "  PROBLEM (exit $code), see $report" -ForegroundColor Yellow }
}
Step "flutter pub get" "flutter pub get"
Step "widgets setup" "dart run tools/android_widget.dart"
Step "flutter analyze" "flutter analyze --no-pub"
Step "flutter test" "flutter test --no-pub"
Write-Host "`nDone. Send me $report if anything says PROBLEM."
