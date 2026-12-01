#!/usr/bin/env bash
# Papatya — tek komutla yayın: APK + web derler, APK'yı GitHub Releases'a yükler
# (Firebase ücretsiz planı Hosting'de APK'ya izin vermez), android.json güncelleme
# bilgisini üretip web ile birlikte Firebase Hosting'e yayınlar.
# Gerekenler: herkese açık GitHub deposu. `gh` girişi varsa APK otomatik yüklenir, yoksa
# GitHub sayfası açılır ve APK elle sürüklenir.
#
#   tool/release.sh "Sürüm notu"            → isteğe bağlı güncelleme ("Yeni sürüm var" penceresi)
#   tool/release.sh --zorunlu "Sürüm notu"  → zorunlu güncelleme (eski APK açılmaz, önce güncellenir)
#
# Önce pubspec.yaml'daki version satırını artırın (ör. 1.0.12+13 → 1.0.13+14).
set -euo pipefail
cd "$(dirname "$0")/.."

FORCE=0
if [[ "${1:-}" == "--zorunlu" ]]; then FORCE=1; shift; fi
NOTES="${1:-}"

VER_LINE=$(grep -E '^version:' pubspec.yaml | awk '{print $2}')
VERSION="${VER_LINE%%+*}"
BUILD="${VER_LINE##*+}"
SITE="https://papatya-apt.web.app"
REPO="hllshn/papatya-apartment"
APK_URL="https://github.com/$REPO/releases/latest/download/papatya.apk"

# Şu an yayındaki minBuild korunur; --zorunlu ise yeni sürüme yükseltilir
LIVE_MIN=$(curl -fsS "$SITE/android.json" 2>/dev/null | python3 -c 'import sys,json; print(json.load(sys.stdin).get("minBuild",0))' 2>/dev/null || echo 0)
MIN_BUILD=$([[ $FORCE == 1 ]] && echo "$BUILD" || echo "$LIVE_MIN")

echo "→ Sürüm $VERSION (build $BUILD), minBuild $MIN_BUILD"
flutter test
flutter build apk --release
flutter build web --release

APK_NAME="papatya-apt-$VERSION.apk"
cp build/app/outputs/flutter-apk/app-release.apk "build/$APK_NAME"
cp build/app/outputs/flutter-apk/app-release.apk build/papatya.apk

# Önce APK yayınlanır, sonra android.json — uygulama güncelleme isterken link hazır olsun
if command -v gh >/dev/null && gh auth status >/dev/null 2>&1; then
  gh release create "v$VERSION" build/papatya.apk --repo "$REPO" --title "Papatya $VERSION" --notes "${NOTES:-Papatya $VERSION}" --latest
else
  # gh girişi yoksa: GitHub sayfası tarayıcıda açılır, APK elle sürüklenir
  open "https://github.com/$REPO/releases/new?tag=v$VERSION&title=Papatya%20$VERSION"
  open -R build/papatya.apk
  echo "→ Tarayıcıda açılan sayfaya build/papatya.apk dosyasını sürükleyip 'Publish release' deyin."
  read -r -p "  Yayınladıktan sonra Enter'a basın… " _
  curl -fsIL "$APK_URL" >/dev/null || { echo "✗ APK linki çalışmıyor: $APK_URL"; exit 1; }
fi

python3 - "$VERSION" "$BUILD" "$MIN_BUILD" "$APK_URL" "$NOTES" > build/web/android.json <<'PY'
import json, sys
v, b, m, url, notes = sys.argv[1:]
print(json.dumps({"version": v, "build": int(b), "minBuild": int(m), "apkUrl": url, "notes": notes}, ensure_ascii=False))
PY

firebase deploy --only hosting --project papatya-apt
echo "✓ Yayında: $SITE  •  APK: $APK_URL  •  Yerel kopya: build/$APK_NAME"
