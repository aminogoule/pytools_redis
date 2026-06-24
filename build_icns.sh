#!/usr/bin/env bash
# Copyright (c) 2026, Ivan S. Mamchur and IMSOFT. All rights reserved.
# Licensed under the BSD 3-Clause License. See LICENSE.md.
#
# Генерация redis-bench-visualizer.icns из SVG родными утилитами macOS
# (qlmanage рендерит SVG → PNG, iconutil собирает .icns). Запуск только на macOS.
#
# Запуск:   bash ./build_icns.sh
set -euo pipefail
SRC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SRC_DIR"

SVG="redis-bench-visualizer.svg"
OUT="redis-bench-visualizer.icns"
[ -f "$SVG" ] || { echo "Нет $SVG"; exit 1; }
command -v iconutil >/dev/null || { echo "iconutil есть только на macOS"; exit 1; }

WORK="$(mktemp -d)"; SET="$WORK/icon.iconset"; mkdir -p "$SET"
render() {  # size filename
  qlmanage -t -s "$1" -o "$WORK" "$SVG" >/dev/null 2>&1
  mv "$WORK/$SVG.png" "$SET/$2"
}
render 16   icon_16x16.png
render 32   icon_16x16@2x.png
render 32   icon_32x32.png
render 64   icon_32x32@2x.png
render 128  icon_128x128.png
render 256  icon_128x128@2x.png
render 256  icon_256x256.png
render 512  icon_256x256@2x.png
render 512  icon_512x512.png
render 1024 icon_512x512@2x.png

iconutil -c icns "$SET" -o "$OUT"
rm -rf "$WORK"
echo "Готово → $SRC_DIR/$OUT"
