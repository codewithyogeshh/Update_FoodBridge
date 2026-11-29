#!/usr/bin/env bash
# Builds the real Flutter app for the web inside Vercel's build container.
# Vercel has no Flutter preinstalled, so the pinned SDK is downloaded once per build.
set -euo pipefail

FLUTTER_VERSION="3.50.1"
SDK_DIR="${PWD}/.flutter-sdk"

if [ ! -x "${SDK_DIR}/bin/flutter" ]; then
  echo "> Downloading Flutter ${FLUTTER_VERSION} ..."
  curl -fsSL -o /tmp/flutter-sdk.tar.xz \
    "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${FLUTTER_VERSION}-stable.tar.xz"
  mkdir -p "${SDK_DIR}"
  tar xf /tmp/flutter-sdk.tar.xz -C "${SDK_DIR}" --strip-components=1
  rm -f /tmp/flutter-sdk.tar.xz
fi

export PATH="${SDK_DIR}/bin:${PATH}"
export PUB_CACHE="${PWD}/.pub-cache"
git config --global --add safe.directory "${SDK_DIR}" || true

flutter --version
flutter config --no-analytics >/dev/null 2>&1 || true

flutter pub get
flutter build web --release

# Keep the lightweight simulated demo reachable at /demo
if [ -d demo ]; then
  mkdir -p build/web/demo
  cp -R demo/. build/web/demo/
fi

echo "> build/web ready"
