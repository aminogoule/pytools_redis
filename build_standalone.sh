#!/usr/bin/env bash
# Copyright (c) 2026, Ivan S. Mamchur and IMSOFT. All rights reserved.
# Licensed under the BSD 3-Clause License. See LICENSE.md.
#
# Сборка автономного одиночного бинарника (Python у конечного пользователя не нужен).
# Manjaro/Arch.
#
# Почему venv: в офиц. репозиториях Arch пакета pyinstaller нет (он в AUR),
# а системный pip заблокирован политикой PEP 668 (externally-managed-environment).
# Поэтому ставим PyInstaller в изолированный venv, но с --system-site-packages,
# чтобы он видел установленные через pacman numpy/matplotlib/tk и вшил их в бинарь.
set -euo pipefail
SRC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SRC_DIR"

echo ">> Системные зависимости (pacman)…"
sudo pacman -S --needed --noconfirm tk python-numpy python-matplotlib

VENV=".venv-build"
echo ">> Сборочное окружение $VENV (видит системные numpy/matplotlib)…"
python -m venv --system-site-packages "$VENV"
"$VENV/bin/pip" install --upgrade pip pyinstaller

echo ">> Сборка…"
"$VENV/bin/pyinstaller" --onefile --windowed \
  --name redis-bench-visualizer \
  --collect-all matplotlib \
  --hidden-import matplotlib.backends.backend_tkagg \
  --hidden-import matplotlib.backends.backend_agg \
  --hidden-import PIL._tkinter_finder \
  redis_bench_gui.py

echo
echo "Готово → $SRC_DIR/dist/redis-bench-visualizer"
echo "Запуск:  ./dist/redis-bench-visualizer"
echo "Очистка артефактов сборки:  rm -rf $VENV build *.spec"
echo
echo "Альтернатива через AUR (если есть yay):"
echo "  yay -S pyinstaller && pyinstaller --onefile --windowed \\"
echo "    --name redis-bench-visualizer --collect-all matplotlib \\"
echo "    --hidden-import matplotlib.backends.backend_tkagg \\"
echo "    --hidden-import PIL._tkinter_finder redis_bench_gui.py"
