#!/usr/bin/env bash
# Builds the REAL Flutter app for the web.
#
# This script lives in demo/ because the Vercel project's Root Directory is demo/,
# but the Flutter project itself sits one level up in the repository root.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${REPO_ROOT}"

echo "> repository root: ${REPO_ROOT}"

FLUTTER_VERSION="3.50.1"
SDK_DIR="${REPO_ROOT}/.flutter-sdk"

if [ ! -x "${SDK_DIR}/bin/flutter" ]; then
  echo "> Downloading Flutter ${FLUTTER_VERSION} ..."
  curl -fsSL -o /tmp/flutter-sdk.tar.xz \
    "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${FLUTTER_VERSION}-stable.tar.xz"
  mkdir -p "${SDK_DIR}"
  tar xf /tmp/flutter-sdk.tar.xz -C "${SDK_DIR}" --strip-components=1
  rm -f /tmp/flutter-sdk.tar.xz
fi

export PATH="${SDK_DIR}/bin:${PATH}"
export PUB_CACHE="${REPO_ROOT}/.pub-cache"
git config --global --add safe.directory "${SDK_DIR}" || true

flutter --version
flutter config --no-analytics >/dev/null 2>&1 || true

flutter pub get
flutter build web --release

APP_OUT="${REPO_ROOT}/build/web"
DEPLOY_OUT="${SCRIPT_DIR}/build/web"
mkdir -p "${DEPLOY_OUT}"
cp -R "${APP_OUT}/." "${DEPLOY_OUT}/"

# Keep the lightweight simulated demo reachable at /demo
mkdir -p "${APP_OUT}/demo" "${DEPLOY_OUT}/demo"
for f in index.html app.css app.js manifest.json; do
  if [ -f "${SCRIPT_DIR}/${f}" ]; then
    cp "${SCRIPT_DIR}/${f}" "${APP_OUT}/demo/${f}"
    cp "${SCRIPT_DIR}/${f}" "${DEPLOY_OUT}/demo/${f}"
  fi
done

echo "> deploying the Flutter web build from ${DEPLOY_OUT}"
