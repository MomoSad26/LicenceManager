#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
# Generate native runner projects with the installed Flutter SDK.
# Preserve existing runners and all application sources.
if [[ -d android && -d windows ]]; then
  echo "Android y Windows ya existen."
  exit 0
fi
temporary_dir="$(mktemp -d)"
trap 'rm -rf "$temporary_dir"' EXIT
flutter create --platforms=android,windows --project-name flutter_license_demo --no-pub "$temporary_dir/runner"
for platform in android windows; do
  if [[ ! -d "$platform" ]]; then
    cp -R "$temporary_dir/runner/$platform" "$platform"
    if [[ "$platform" == android ]]; then
      manifest=android/app/src/main/AndroidManifest.xml
      sed -i.bak 's/<application/<application android:allowBackup="false"/' "$manifest"
      rm -f "$manifest.bak"
    fi
  fi
done
echo "Runners preparados. Ejecuta flutter pub get."
