#!/usr/bin/env bash
# Готовит минимальный набор инструментов для сборки APK без Android Studio и Gradle.
# Всё берётся из PyPI и GitHub (удобно там, где недоступны dl.google.com и Maven):
#   - Java-рантайм ........ PyPI-пакет jdk4py (Temurin JRE)
#   - aapt2 ............... PyPI-пакет aapt2
#   - android.jar (API 34)  github.com/Sable/android-platforms
#   - компилятор ECJ ...... github.com/processing/processing (org.eclipse.jdt.core.jar)
#   - D8 (dex-компилятор) . github.com/LineageOS/android_prebuilts_r8 (сборка AOSP)
#   - apksigner ........... собирается из исходников AOSP (LineageOS/android_tools_apksig)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TOOLS="${PCH_TOOLS:-$ROOT/.toolchain}"
mkdir -p "$TOOLS/jars"
cd "$TOOLS"

auth=()
if [ -n "${GH_TOKEN:-}" ]; then auth=(-H "Authorization: Bearer $GH_TOKEN"); fi

blob() { # blob <owner/repo> <git blob sha> <файл> <sha256>
  if [ ! -f "$3" ] || ! echo "$4  $3" | sha256sum -c --status; then
    echo ">> скачиваю $3"
    curl -fsSL "${auth[@]}" -H "Accept: application/vnd.github.raw" \
      "https://api.github.com/repos/$1/git/blobs/$2" -o "$3"
  fi
  echo "$4  $3" | sha256sum -c --status || { echo "!! контрольная сумма не сошлась: $3" >&2; exit 1; }
}

# 1. Python-окружение: JRE + aapt2
if [ ! -x venv/bin/python ]; then python3 -m venv venv; fi
venv/bin/pip -q install "jdk4py==25.0.2.1" "aapt2==0.2.1"
JAVA="$(venv/bin/python -c 'import jdk4py; print(jdk4py.JAVA)')"
AAPT2="$(venv/bin/python -c 'import aapt2, os; print(os.path.join(os.path.dirname(aapt2.__file__), "bin", "Linux", "aapt2"))')"
chmod +x "$AAPT2"

# 2. Jar-файлы
blob Sable/android-platforms          923bafccf73aef996495c559e919ad8be3cabd58 jars/android.jar 6cea1df3efb77103ac3e2beb9bf4718964b0e0869ab16d39d29d5cbae1c147ad
blob processing/processing            2b675bc844a96bd5ed968d73bbb2a8502e292681 jars/ecj.jar     34c8befa030343a93a2658cff45e79fd4b4742845281c87da5f65144b38bade0
blob LineageOS/android_prebuilts_r8   b47cc7413ff8e2b9e915f620792ed7d96d45bbf7 jars/d8.jar      d9e6acde0cb6f2453d6835b52c31d2066054394fb79e91115dd4978bde6afd16

ecj() { "$JAVA" -cp jars/ecj.jar org.eclipse.jdt.internal.compiler.batch.Main -nowarn -source 1.8 -target 1.8 "$@"; }

# 3. apksigner из исходников AOSP
if [ ! -f apksigner/com/android/apksigner/ApkSignerTool.class ]; then
  echo ">> собираю apksigner из исходников"
  APKSIG_REV=ca83134c76fc0dddad7e799f300a980a34fa91f4   # ветка lineage-18.1
  rm -rf apksig-src apksigner stub && mkdir -p apksig-src apksigner stub/src/java/lang/invoke stub/cls
  curl -fsSL "https://codeload.github.com/LineageOS/android_tools_apksig/tar.gz/$APKSIG_REV" | tar xz -C apksig-src --strip-components=1
  # conscrypt нужен только для экзотических алгоритмов подписи — выключаем
  T=apksig-src/src/apksigner/java/com/android/apksigner/ApkSignerTool.java
  sed -i '/import org.conscrypt.OpenSSLProvider;/d; s/^\(\s*\)Security.addProvider(new OpenSSLProvider());/\1\/\/ conscrypt provider is not bundled/' "$T"
  # в android.jar нет LambdaMetafactory — даём компилятору заглушку (в рантайме берётся настоящая из JRE)
  cat > stub/src/java/lang/invoke/LambdaMetafactory.java <<'JAVA'
package java.lang.invoke;
public class LambdaMetafactory {
  public static CallSite metafactory(MethodHandles.Lookup caller, String invokedName, MethodType invokedType, MethodType samMethodType, MethodHandle implMethod, MethodType instantiatedMethodType) { return null; }
  public static CallSite altMetafactory(MethodHandles.Lookup caller, String invokedName, MethodType invokedType, Object... args) { return null; }
}
JAVA
  ecj -bootclasspath jars/android.jar -d stub/cls stub/src >/dev/null
  ecj -bootclasspath jars/android.jar:stub/cls -d apksigner apksig-src/src/main/java apksig-src/src/apksigner/java >/dev/null
  (cd apksig-src/src/apksigner/java && find . -type f ! -name '*.java' -exec cp --parents {} "$TOOLS/apksigner/" \;)
fi

echo "java:      $("$JAVA" -version 2>&1 | head -1)"
echo "aapt2:     $("$AAPT2" version 2>&1)"
echo "d8:        $("$JAVA" -cp jars/d8.jar com.android.tools.r8.D8 --version | head -1)"
echo "apksigner: $("$JAVA" -cp apksigner com.android.apksigner.ApkSignerTool --version)"
echo "Готово: $TOOLS"
