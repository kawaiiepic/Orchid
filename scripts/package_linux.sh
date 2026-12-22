#!/usr/bin/env bash
# Build from a clean checkout so the in-app commit actually identifies the binary.
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ -n "$(git status --porcelain)" ]]; then
  echo "Commit changes before packaging." >&2
  exit 1
fi
version=$(awk '/^version: / {split($2,v,"+"); print v[1]}' pubspec.yaml)
commit=$(git rev-parse HEAD)
flutter pub get --enforce-lockfile
flutter build linux --release --no-pub \
  --dart-define="ORCHID_BUILD_BRANCH=$(git branch --show-current)" \
  --dart-define="ORCHID_BUILD_COMMIT=$commit" \
  --dart-define="ORCHID_BUILD_TIME=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
name="orchid-$version-linux-x64"
bundle=build/linux/x64/release/bundle
test -x "$bundle/orchid"
test -s "$bundle/lib/libminiaudio_player.so"
grep -Fq "\"version\":\"$version\"" "$bundle/data/flutter_assets/version.json"
mkdir -p build/releases
# Flutter's runtime uses data/flutter_assets/NativeAssetsManifest.json.
# The separate build manifest contains absolute paths on the build host.
tar -C "$bundle" --exclude='./lib/native_assets.json' --exclude='./lib/libdartjni.so' \
  --transform="s,^\\.,$name," -czf "build/releases/$name.tar.gz" .
cd build/releases
sha256sum "$name.tar.gz" > "$name.tar.gz.sha256"
sha256sum -c "$name.tar.gz.sha256"
