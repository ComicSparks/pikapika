#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
source ci/lib.sh
write_bundled_version
flutter config --enable-linux-desktop

if [[ ! -f linux/pikapika.png ]]; then
  base64 -d >linux/pikapika.png <<'EOF'
iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==
EOF
fi

case "$(uname -m)" in
  x86_64)
    flutter_arch=x64
    appimage_arch=x86_64
    ;;
  aarch64|arm64)
    flutter_arch=arm64
    appimage_arch=aarch64
    ;;
  *)
    echo "unsupported linux architecture: $(uname -m)" >&2
    exit 1
    ;;
esac

FONT_FAMILY="Noto Sans CJK"
FONT_FILE="fonts/NotoSansCJK-Regular.otf"
FONT_URL="https://github.com/notofonts/noto-cjk/releases/download/Sans2.004/08_NotoSansCJKsc.zip"
PUBSPEC_BACKUP="$(mktemp)"
THEMES_BACKUP="$(mktemp)"
cp pubspec.yaml "$PUBSPEC_BACKUP"
cp lib/basic/config/Themes.dart "$THEMES_BACKUP"
cleanup_linux_font() {
  cp "$PUBSPEC_BACKUP" pubspec.yaml
  cp "$THEMES_BACKUP" lib/basic/config/Themes.dart
  rm -f "$PUBSPEC_BACKUP" "$THEMES_BACKUP"
}
trap cleanup_linux_font EXIT

mkdir -p fonts
if [[ ! -f "$FONT_FILE" ]]; then
  font_zip="$(mktemp)"
  curl -L --fail --retry 3 -o "$font_zip" "$FONT_URL"
  unzip -jo "$font_zip" "NotoSansCJKsc-Regular.otf" -d fonts
  rm -f "$font_zip"
  mv fonts/NotoSansCJKsc-Regular.otf "$FONT_FILE"
fi

cat ci/linux_font.yaml >>pubspec.yaml
python3 - "$FONT_FAMILY" <<'PY'
from pathlib import Path
import sys
family = sys.argv[1]
path = Path("lib/basic/config/Themes.dart")
text = path.read_text()
old = "    fontFamily: _fontFamily.isEmpty ? null : _fontFamily.first,"
new = f'    fontFamily: _fontFamily.isEmpty ? "{family}" : _fontFamily.first,'
if old not in text:
    raise SystemExit("Themes.dart fontFamily line not found")
path.write_text(text.replace(old, new, 1))
PY

flutter build linux --release

rm -rf build/AppDir
mkdir -p build/AppDir/usr/bin
cp -a "build/linux/${flutter_arch}/release/bundle/." build/AppDir/usr/bin/
cp linux/pikapika.desktop build/AppDir/pikapika.desktop
cp linux/pikapika.png build/AppDir/pikapika.png
cat >build/AppDir/AppRun <<'EOF'
#!/bin/bash
HERE="$(dirname "$(readlink -f "$0")")"
export LD_LIBRARY_PATH="${HERE}/usr/bin/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
exec "${HERE}/usr/bin/pikapika" "$@"
EOF
chmod +x build/AppDir/AppRun

if [[ ! -x "${GITHUB_WORKSPACE:-}/bin/appimagetool" && ! -x /usr/local/bin/appimagetool ]]; then
  mkdir -p "${HOME}/bin"
  curl -L -o "${HOME}/bin/appimagetool" \
    "https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-${appimage_arch}.AppImage"
  chmod +x "${HOME}/bin/appimagetool"
  export PATH="${HOME}/bin:${PATH}"
fi
export APPIMAGE_EXTRACT_AND_RUN=1
appimagetool build/AppDir build/build.AppImage
chmod +x build/build.AppImage
