#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
source ci/lib.sh
write_bundled_version
flutter config --enable-windows-desktop

# 先单独编一遍 Rust，失败时把 cargo 原文打到 CI 日志里。
cargo build --manifest-path rust/Cargo.toml --release --target x86_64-pc-windows-msvc
export CARGOKIT_VERBOSE=1
flutter build windows --release -v
rm -f build/build.zip
root="$(pwd -W 2>/dev/null || pwd)"
powershell.exe -NoProfile -Command "Compress-Archive -Path '${root}\\build\\windows\\x64\\runner\\Release\\*' -DestinationPath '${root}\\build\\build.zip' -Force"
