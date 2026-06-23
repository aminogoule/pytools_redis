#!/usr/bin/env bash
# Copyright (c) 2026, Ivan S. Mamchur and IMSOFT. All rights reserved.
# Licensed under the BSD 3-Clause License. See LICENSE.md.
#
# Сборка бинарника под glibc 2.36 (и новее).
#
# Почему так: PyInstaller НЕ вшивает glibc — бинарь линкуется с системной glibc
# машины сборки. glibc совместима только вперёд, поэтому собирать надо на системе
# с glibc <= целевой. Debian 12 "bookworm" = glibc 2.36 → собранный там бинарь
# требует glibc >= 2.36 и запустится на 2.36 и новее.
#
# Запуск:   bash ./build_glibc236.sh
# Движок:   ENGINE=podman bash ./build_glibc236.sh   (по умолчанию docker)
set -euo pipefail
SRC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENGINE="${ENGINE:-docker}"
IMAGE="debian:12"   # glibc 2.36; для запаса можно ubuntu:22.04 (glibc 2.35)

command -v "$ENGINE" >/dev/null || { echo "Нет $ENGINE. Установи: sudo pacman -S $ENGINE"; exit 1; }

echo ">> Сборка в контейнере $IMAGE (glibc 2.36)…"
"$ENGINE" run --rm \
  -e HOST_UID="$(id -u)" -e HOST_GID="$(id -g)" \
  -v "$SRC_DIR":/src -w /src "$IMAGE" bash -euxc '
    export DEBIAN_FRONTEND=noninteractive
    apt-get update
    apt-get install -y --no-install-recommends \
        python3 python3-venv python3-tk python3-dev \
        tk binutils ca-certificates
    python3 -m venv /opt/venv
    . /opt/venv/bin/activate
    pip install --upgrade pip
    pip install numpy matplotlib pillow pyinstaller
    rm -rf build dist ./*.spec
    pyinstaller --onefile --windowed \
        --name redis-bench-visualizer \
        --collect-all matplotlib \
        --hidden-import matplotlib.backends.backend_tkagg \
        --hidden-import matplotlib.backends.backend_agg \
        --hidden-import PIL._tkinter_finder \
        redis_bench_gui.py
    # вернуть права хосту (для docker; podman делает это сам)
    chown -R "$HOST_UID:$HOST_GID" dist build ./*.spec 2>/dev/null || true
'

BIN="$SRC_DIR/dist/redis-bench-visualizer"
echo
echo "Готово → $BIN"
if command -v objdump >/dev/null && [ -f "$BIN" ]; then
  MAXG=$(objdump -T "$BIN" 2>/dev/null | grep -oE "GLIBC_[0-9.]+" | sort -uV | tail -1 || true)
  echo "Максимальный требуемый символ glibc в бинарнике: ${MAXG:-не определён}"
  echo "(должно быть <= GLIBC_2.36)"
fi
