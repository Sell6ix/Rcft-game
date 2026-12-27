#!/bin/bash
# Сборка APK. Ключ подписи и пароль лежат вне репозитория: KEYDIR (общая папка проекта).
# Нужны: Godot 4.8 с шаблонами Android, Java 17+, apksigner и adb (apt install apksigner adb).
set -e
KEYDIR=${KEYDIR:-/mnt/project-files/rcft_android}
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH=$KEYDIR/rcft-release.keystore
export GODOT_ANDROID_KEYSTORE_RELEASE_USER=rcft
GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=$(sed -n 's/^password=//p' "$KEYDIR/rcft-release-key.txt")
export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD
cd "$(dirname "$0")/.."
mkdir -p build/android
godot --headless --import >/dev/null 2>&1
godot --headless --export-release Android build/android/Rcft.apk
apksigner verify --print-certs build/android/Rcft.apk | head -3
