#!/bin/bash
# Tidymac'i Xcode ve SwiftPM olmadan, doğrudan swiftc ile derleyip .app paketi oluşturur.
#   ./scripts/build.sh            → build/app.noindex/Tidymac.app
#   ./scripts/build.sh --install  → ayrıca /Applications'a kopyalar ve başlatır
#   DEBUG=1 ./scripts/build.sh    → optimizasyonsuz, hızlı derleme
set -euo pipefail
cd "$(dirname "$0")/.."

# ".noindex" klasörü Spotlight'ın bu kopyayı bulup ikinci bir "Tidymac" olarak kaydetmesini engeller.
APP="build/app.noindex/Tidymac.app"
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
OPT="-O"
[[ "${DEBUG:-}" == "1" ]] && OPT="-Onone -g"

mkdir -p build
SOURCES=$(find Sources/Tidymac -name '*.swift' | sort)

# Bozuk CLT geçici çözümü: eski CLT'den kalan module.modulemap, yenisindeki bridging.modulemap ile
# çakışıyor ("redefinition of module 'SwiftBridging'"). Varsa VFS overlay ile gizle.
# Kalıcı çözüm: sudo rm /Library/Developer/CommandLineTools/usr/include/swift/module.modulemap
EXTRA=()
STALE=/Library/Developer/CommandLineTools/usr/include/swift/module.modulemap
if [[ -f "$STALE" && -f /Library/Developer/CommandLineTools/usr/include/swift/bridging.modulemap ]]; then
    sed "s#@EMPTY@#$PWD/scripts/toolchain-fix/empty.modulemap#" scripts/toolchain-fix/overlay.yaml.in > build/overlay.yaml
    EXTRA=(-vfsoverlay build/overlay.yaml -Xcc -ivfsoverlay -Xcc build/overlay.yaml)
    echo "! Bozuk CLT tespit edildi, overlay ile derleniyor"
fi

# Model brain: a separate helper process that runs the language model through llama.cpp.
# The dylibs are loaded with dlopen at run time (never linked); the app itself never loads them.
./scripts/fetch-llama.sh
# shellcheck disable=SC2086
swiftc $OPT ${EXTRA[@]+"${EXTRA[@]}"} -swift-version 5 \
    -target arm64-apple-macos15.0 \
    -I Vendor/llama/include \
    -module-name TidymacBrain \
    -o build/TidymacBrain.bin \
    $(find Sources/BrainWorker -name '*.swift' | sort)

# shellcheck disable=SC2086
swiftc $OPT ${EXTRA[@]+"${EXTRA[@]}"} -parse-as-library -swift-version 5 \
    -target arm64-apple-macos15.0 \
    -module-name Tidymac \
    -o build/Tidymac.bin \
    $SOURCES

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
mv build/Tidymac.bin "$APP/Contents/MacOS/Tidymac"
mv build/TidymacBrain.bin "$APP/Contents/MacOS/TidymacBrain"
cp Resources/Info.plist "$APP/Contents/Info.plist"
[ -f Resources/AppIcon.icns ] && cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
mkdir -p "$APP/Contents/Frameworks"
cp build/llama/*.dylib "$APP/Contents/Frameworks/"
cp build/llama/LICENSE "$APP/Contents/Resources/llama.cpp-LICENSE.txt" 2>/dev/null || true

# Sabit bir imza kimliği varsa onu kullan (Tam Disk Erişimi gibi izinler derlemeler arasında korunur), yoksa ad-hoc.
IDENTITY="${SIGN_IDENTITY:--}"
for lib in "$APP"/Contents/Frameworks/*.dylib; do codesign --force --sign "$IDENTITY" "$lib"; done
codesign --force --sign "$IDENTITY" "$APP/Contents/MacOS/TidymacBrain"
codesign --force --sign "$IDENTITY" "$APP"
echo "✓ $APP hazır"

if [[ "${1:-}" == "--install" ]]; then
    pkill -x Tidymac 2>/dev/null || true
    sleep 0.5
    rm -rf /Applications/Tidymac.app
    ditto "$APP" /Applications/Tidymac.app
    # Build kopyasını LaunchServices'ten çıkar: Spotlight / "Birlikte Aç" yalnızca kurulu olanı görsün.
    "$LSREGISTER" -u "$APP" 2>/dev/null || true
    open /Applications/Tidymac.app
    echo "✓ /Applications/Tidymac.app kuruldu ve başlatıldı"
fi
