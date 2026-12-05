#!/usr/bin/env bash
# Linux and macOS: gives GitHub's build (.github/workflows/app.yml) your Android release key, so the APKs it builds and
# releases are signed like the ones you build yourself and install over them as updates (app 0.56.1).
# It reads android/key.properties and the keystore it names, and stores four secrets in this repository with the
# GitHub CLI (gh). Nothing is printed and nothing is written to disk. Run once, inside the adminpanel_mobile folder:
#   sh tools/ci_secrets.sh
# Needs: gh (https://cli.github.com), signed in with "gh auth login".
# To check later: gh secret list. To stop: gh secret delete ANDROID_KEYSTORE_BASE64 (and the other three).
set -eu
command -v gh >/dev/null || { echo "The GitHub CLI (gh) is not installed: https://cli.github.com"; exit 1; }
gh auth status >/dev/null 2>&1 || { echo "Sign in to GitHub first:  gh auth login"; exit 1; }
props=android/key.properties
[ -f "$props" ] || { echo "There is no $props. Make your release key first (tools/make_release_key.ps1 on Windows)."; exit 1; }
# a properties file writes a backslash as \\ (make_release_key.ps1 does); the secrets need the real value
get() { sed -n "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*//p" "$props" | head -1 | tr -d '\r' | sed 's/\\\\/\\/g'; }
store=$(get storeFile); sp=$(get storePassword); ka=$(get keyAlias); kp=$(get keyPassword)
for v in store sp ka kp; do eval "[ -n \"\$$v\" ]" || { echo "$props is missing a value (storeFile, storePassword, keyAlias, keyPassword)."; exit 1; }; done
case "$store" in /*) ;; *) store="android/app/$store" ;; esac       # relative to android/app, as Gradle reads it
[ -f "$store" ] || { echo "The keystore $store (storeFile in $props) does not exist."; exit 1; }
repo=$(gh repo view --json nameWithOwner -q .nameWithOwner) || { echo "Run this inside the adminpanel_mobile folder."; exit 1; }
echo "Storing the release key's four secrets in $repo ..."
# through stdin, so no value appears on a command line
base64 < "$store" | tr -d '\n' | gh secret set ANDROID_KEYSTORE_BASE64 --repo "$repo"
printf '%s' "$sp" | gh secret set ANDROID_KEYSTORE_PASSWORD --repo "$repo"
printf '%s' "$ka" | gh secret set ANDROID_KEY_ALIAS --repo "$repo"
printf '%s' "$kp" | gh secret set ANDROID_KEY_PASSWORD --repo "$repo"
echo "Done. The next push to main builds APKs signed with your key."
