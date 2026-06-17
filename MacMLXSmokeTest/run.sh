#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MLX_SWIFT_DIR="$SCRIPT_DIR/.build/checkouts/mlx-swift"
MLX_CMAKE_DIR="$SCRIPT_DIR/.build/mlx-cmake"

swift build --package-path "$SCRIPT_DIR"

cmake \
  -S "$MLX_SWIFT_DIR/Source/Cmlx/mlx" \
  -B "$MLX_CMAKE_DIR" \
  -DMLX_BUILD_TESTS=OFF \
  -DMLX_BUILD_EXAMPLES=OFF \
  -DMLX_BUILD_PYTHON_BINDINGS=OFF \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_OSX_DEPLOYMENT_TARGET=14.0

cmake --build "$MLX_CMAKE_DIR" --target mlx-metallib -j 8

BIN_DIR="$(swift build --package-path "$SCRIPT_DIR" --show-bin-path)"
cp "$MLX_CMAKE_DIR/mlx/backend/metal/kernels/mlx.metallib" "$BIN_DIR/mlx.metallib"

"$BIN_DIR/MacMLXSmokeTest"
