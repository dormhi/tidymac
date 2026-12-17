#!/bin/bash
# Downloads the prebuilt llama.cpp runtime (macOS arm64, Metal) that Tidymac's model brain loads with dlopen.
# The archive is pinned by release tag and SHA-256; only the dylibs the app needs are kept, in build/llama/.
set -euo pipefail
cd "$(dirname "$0")/.."

TAG=b13364
SHA=2fe610dcea4c9e5541032509f256a9b1aca9c6b328d386813867a47461f2eff7
OUT=build/llama
LIBS=(libllama.1.dylib libggml.1.dylib libggml-base.1.dylib libggml-cpu.1.dylib libggml-blas.1.dylib libggml-metal.1.dylib libggml-rpc.1.dylib)

if [[ -f "$OUT/.tag" && "$(cat "$OUT/.tag")" == "$TAG" ]]; then exit 0; fi

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
echo "↓ llama.cpp $TAG (macOS arm64)"
curl -sfL -o "$TMP/llama.tar.gz" "https://github.com/ggml-org/llama.cpp/releases/download/$TAG/llama-$TAG-bin-macos-arm64.tar.gz"
echo "$SHA  $TMP/llama.tar.gz" | shasum -a 256 -c - >/dev/null || { echo "✗ llama.cpp archive checksum mismatch"; exit 1; }
mkdir -p "$TMP/x"
tar -xzf "$TMP/llama.tar.gz" -C "$TMP/x"
SRC=$(dirname "$(find "$TMP/x" -name libllama.1.dylib | head -1)")

rm -rf "$OUT"
mkdir -p "$OUT"
for lib in "${LIBS[@]}"; do
    cp -L "$SRC/$lib" "$OUT/$lib"
done
cp -L "$SRC/LICENSE" "$OUT/LICENSE" 2>/dev/null || true
echo "$TAG" > "$OUT/.tag"
echo "✓ llama.cpp runtime in $OUT"
