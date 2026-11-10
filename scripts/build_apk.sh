#!/usr/bin/env bash
# Сборка apk/PoleChudeses.apk из game/ и android/. Сначала один раз: scripts/setup_toolchain.sh
set -euo pipefail

VERSION_NAME="1.0.0"
VERSION_CODE=1
MIN_SDK=21
TARGET_SDK=34

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TOOLS="${PCH_TOOLS:-$ROOT/.toolchain}"
OUT="$ROOT/apk/PoleChudeses.apk"
B="$ROOT/.build"

[ -x "$TOOLS/venv/bin/python" ] || { echo "Нет инструментов. Запустите scripts/setup_toolchain.sh" >&2; exit 1; }
PY="$TOOLS/venv/bin/python"
JAVA="$("$PY" -c 'import jdk4py; print(jdk4py.JAVA)')"
AAPT2="$("$PY" -c 'import aapt2, os; print(os.path.join(os.path.dirname(aapt2.__file__), "bin", "Linux", "aapt2"))')"
ANDROID_JAR="$TOOLS/jars/android.jar"

rm -rf "$B" && mkdir -p "$B/classes" "$B/dex" "$B/assets" "$ROOT/apk"

echo "[1/5] Java -> classes.dex"
"$JAVA" -cp "$TOOLS/jars/ecj.jar" org.eclipse.jdt.internal.compiler.batch.Main \
  -nowarn -source 1.8 -target 1.8 -bootclasspath "$ANDROID_JAR" -d "$B/classes" "$ROOT/android/src" 2>&1 | grep -v "Annotation processing got disabled" || true
"$JAVA" -cp "$TOOLS/jars/d8.jar" com.android.tools.r8.D8 --release --min-api "$MIN_SDK" \
  --lib "$ANDROID_JAR" --output "$B/dex" $(find "$B/classes" -name '*.class')

echo "[2/5] ресурсы и манифест (aapt2)"
cp -r "$ROOT/game" "$B/assets/game"
"$AAPT2" compile --dir "$ROOT/android/res" -o "$B/res.zip"
"$AAPT2" link -o "$B/base.apk" -I "$ANDROID_JAR" --manifest "$ROOT/android/AndroidManifest.xml" \
  -A "$B/assets" --min-sdk-version "$MIN_SDK" --target-sdk-version "$TARGET_SDK" \
  --version-code "$VERSION_CODE" --version-name "$VERSION_NAME" "$B/res.zip"

echo "[3/5] упаковка и выравнивание"
"$PY" "$ROOT/scripts/apkpack.py" "$B/base.apk" "$B/dex/classes.dex" "$B/unsigned.apk"

echo "[4/5] подпись"
KEYS="${PCH_KEYS:-$TOOLS/keys}"
if [ ! -f "$KEYS/release.pk8" ]; then
  echo "    создаю новый ключ подписи в $KEYS (храните его — им подписываются обновления)"
  mkdir -p "$KEYS"
  openssl req -x509 -newkey rsa:2048 -nodes -days 10950 -sha256 \
    -subj "/CN=Pole Chudeses/O=CHUD-TV/C=RU" -keyout "$KEYS/release.pem" -out "$KEYS/release.x509.pem" 2>/dev/null
  openssl pkcs8 -topk8 -nocrypt -inform PEM -outform DER -in "$KEYS/release.pem" -out "$KEYS/release.pk8"
  chmod 600 "$KEYS/release.pem" "$KEYS/release.pk8"
fi
APKSIGNER=("$JAVA" -cp "$TOOLS/apksigner" com.android.apksigner.ApkSignerTool)
"${APKSIGNER[@]}" sign --key "$KEYS/release.pk8" --cert "$KEYS/release.x509.pem" \
  --v1-signing-enabled true --v2-signing-enabled true --v3-signing-enabled true \
  --out "$OUT" "$B/unsigned.apk"

echo "[5/5] проверка"
"${APKSIGNER[@]}" verify --verbose "$OUT" | grep -E "^Verif"
"$AAPT2" dump badging "$OUT" | grep -E "^(package|sdkVersion|targetSdkVersion|application-label:|launchable-activity)"
ls -la "$OUT"
