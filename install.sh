#!/usr/bin/env bash
# Copyright (c) 2026, Ivan S. Mamchur and IMSOFT. All rights reserved.
# Licensed under the BSD 3-Clause License. See LICENSE.md.
#
# Установка Redis Bench Visualizer на Manjaro/Arch:
#  - ставит зависимости через pacman
#  - копирует приложение в ~/.local/share/redis-bench-visualizer
#  - создаёт команду ~/.local/bin/redis-bench-visualizer
#  - добавляет ярлык в меню приложений
set -euo pipefail

APP_ID="redis-bench-visualizer"
APP_DIR="$HOME/.local/share/$APP_ID"
BIN_DIR="$HOME/.local/bin"
DESKTOP_DIR="$HOME/.local/share/applications"
SRC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo ">> Зависимости (pacman)…"
sudo pacman -S --needed --noconfirm tk python-numpy python-matplotlib

echo ">> Копирование в $APP_DIR…"
mkdir -p "$APP_DIR" "$BIN_DIR" "$DESKTOP_DIR"
install -m644 "$SRC_DIR/redis_bench_gui.py" "$APP_DIR/redis_bench_gui.py"
install -m644 "$SRC_DIR/$APP_ID.png" "$APP_DIR/$APP_ID.png"

echo ">> Команда запуска $BIN_DIR/$APP_ID…"
cat > "$BIN_DIR/$APP_ID" <<EOF
#!/usr/bin/env bash
exec python "$APP_DIR/redis_bench_gui.py" "\$@"
EOF
chmod +x "$BIN_DIR/$APP_ID"

echo ">> Ярлык в меню…"
cat > "$DESKTOP_DIR/$APP_ID.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Redis Bench Visualizer
Comment=Парсер и графики redis-benchmark
Exec=$BIN_DIR/$APP_ID
Icon=$APP_DIR/$APP_ID.png
Terminal=false
Categories=Development;Utility;Profiling;
EOF
update-desktop-database "$DESKTOP_DIR" 2>/dev/null || true

echo
echo "Готово. Запуск:"
echo "  • из меню приложений → «Redis Bench Visualizer»"
echo "  • или командой: $APP_ID"
echo "(если команда не находится — добавьте ~/.local/bin в PATH)"
