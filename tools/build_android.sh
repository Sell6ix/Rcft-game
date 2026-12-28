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
# ссылки приглашений: фильтры в манифест, затем подпись заново (см. tools/apk_links.py)
HOST=$(sed -n 's#^const RELAY_URL := "wss://\(.*\)"#\1#p' scripts/net.gd)
if [ -n "$HOST" ]; then
	python3 tools/apk_links.py build/android/Rcft.apk build/android/links.apk "$HOST"
	mv build/android/links.apk build/android/Rcft.apk
	export KSPASS=$GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD
	apksigner sign --ks "$GODOT_ANDROID_KEYSTORE_RELEASE_PATH" --ks-key-alias rcft --ks-pass env:KSPASS --min-sdk-version 24 build/android/Rcft.apk
	rm -f build/android/Rcft.apk.idsig
fi
apksigner verify --print-certs build/android/Rcft.apk | head -3
