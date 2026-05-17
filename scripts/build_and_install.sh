#!/usr/bin/env bash
# Rebuild tt-mlir-sglang + tt-xla against local override + install pjrt plugin
# into tt-xla-eval container. Skips toolchain build (assumes env/build is current).
#
# Usage:
#   bash scripts/build_and_install.sh [--from-scratch]
#
# --from-scratch: also re-build the toolchain (env/build). Slow (~2hr LLVM).
set -euo pipefail

TTMLIR_DIR="/home/mhnie/tt-mlir-sglang"
TTXLA_DIR="/home/mhnie/tt-xla"
CONTAINER="tt-xla-eval"
NPROC="$(nproc)"

export TTMLIR_TOOLCHAIN_DIR="${TTMLIR_TOOLCHAIN_DIR:-/opt/tt-mlir-toolchain}"

if [[ "${1:-}" == "--from-scratch" ]]; then
    echo "[0/4] Rebuilding toolchain (env/) from scratch..."
    ninja -C "$TTMLIR_DIR/env/build" -j "$NPROC"
fi

echo "[1/4] Configuring tt-mlir-sglang (top-level) if needed..."
if [[ ! -f "$TTMLIR_DIR/build/build.ninja" ]]; then
    cmake -G Ninja -B "$TTMLIR_DIR/build" -S "$TTMLIR_DIR" \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_C_COMPILER=clang-17 \
        -DCMAKE_CXX_COMPILER=clang++-17 \
        -DTTMLIR_ENABLE_PERF_TRACE=OFF
fi

echo "[2/4] Building tt-mlir-sglang..."
ninja -C "$TTMLIR_DIR/build" -j "$NPROC"

echo "[3/4] Configuring + building tt-xla against local tt-mlir-sglang..."
if [[ ! -f "$TTXLA_DIR/build-local/build.ninja" ]]; then
    cmake -G Ninja -B "$TTXLA_DIR/build-local" -S "$TTXLA_DIR" \
        -DTTMLIR_SOURCE_DIR_OVERRIDE="$TTMLIR_DIR" \
        -DCMAKE_BUILD_TYPE=Release
fi
ninja -C "$TTXLA_DIR/build-local" -j "$NPROC"

echo "[4/4] Installing pjrt_plugin_tt.so into $CONTAINER..."
PLUGIN="$(find "$TTXLA_DIR/build-local" -name "pjrt_plugin_tt.so" | head -1)"
if [[ -z "$PLUGIN" ]]; then
    echo "ERROR: pjrt_plugin_tt.so not found under $TTXLA_DIR/build-local"
    exit 1
fi
docker cp "$PLUGIN" "$CONTAINER:/usr/local/lib/python3.12/dist-packages/pjrt_plugin_tt/pjrt_plugin_tt.so"
echo "Installed: $PLUGIN -> $CONTAINER"

echo "Done."
