#!/bin/bash
# Выкладка APK: два последних коммита ветки загрузки (сам файл, затем version_android.json со ссылкой
# на этот коммит: кэш GitHub не подсунет старый файл). Перед слиянием в main их снимают.
# tools/publish_android.sh "Что нового" — только коммиты; отправка вручную: git push --force-with-lease
set -e
cd "$(dirname "$0")/.."
NOTES=${1:?что нового}
BUILD=$(sed -n 's/^const ANDROID_BUILD := \([0-9]*\).*/\1/p' scripts/profile.gd)
VER=$(sed -n 's/^const GAME_VERSION := "\(.*\)"/\1/p' scripts/profile.gd)
APK=build/android/Rcft.apk
BADGE=$(aapt dump badging $APK | head -1)
echo "$BADGE"
echo "$BADGE" | grep -q "versionName='$VER'" || { echo "версия APK не $VER"; exit 1; }
[ $(( $(sed -n "s/.*versionCode='\([0-9]*\)'.*/\1/p" <<<"$BADGE") % 1000 )) = "$BUILD" ] || { echo "version/code должен кончаться на ANDROID_BUILD=$BUILD"; exit 1; }
[ "$(stat -c %s $APK)" -lt 100000000 ] || { echo "больше 100 МБ GitHub не примет"; exit 1; }
[ -z "$(git status --porcelain)" ] || { echo "есть незакоммиченные правки"; exit 1; }
TRAILER="${GIT_TRAILER:-}"
cp $APK Rcft.apk
git add -f Rcft.apk
git commit -qm "APK: v$VER, проба $BUILD" ${TRAILER:+-m "$TRAILER"}
SHA=$(git rev-parse HEAD)
python3 - "$VER" "$BUILD" "$NOTES" "$SHA" <<'PY'
import sys, json, hashlib
ver, build, notes, sha = sys.argv[1:]
d = open("Rcft.apk", "rb").read()
json.dump({"version": ver, "build": int(build), "url": f"https://github.com/Sell6ix/Rcft-game/raw/{sha}/Rcft.apk",
	"notes": notes, "size": len(d), "sha256": hashlib.sha256(d).hexdigest()}, open("version_android.json", "w"), ensure_ascii=False, indent=1)
PY
git add -f version_android.json
git commit -qm "Телефон: version_android.json, проба $BUILD" ${TRAILER:+-m "$TRAILER"}
cat version_android.json
