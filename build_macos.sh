#!/usr/bin/env bash
# Copyright (c) 2026, Ivan S. Mamchur and IMSOFT. All rights reserved.
# Licensed under the BSD 3-Clause License. See LICENSE.md.
#
# Сборка .app-бандла под macOS (по умолчанию universal2 — arm64 + x86_64).
#
# Почему universal2: PyInstaller с --target-arch universal2 вшивает обе
# архитектуры, поэтому одно приложение запускается и на Apple Silicon, и на
# Intel. Условие: интерпретатор Python и ВСЕ бинарные зависимости должны быть
# universal2 (содержать оба среза). Системный python3 из Command Line Tools —
# universal2, а вот numpy/matplotlib/Pillow на PyPI отдаются раздельными
# arm64- и x86_64-колёсами. Поэтому для каждого пакета с C-расширением мы
# скачиваем оба колеса и сливаем их в universal2 через delocate-merge.
#
# Интерпретатор выбирается автоматически: ищется Python с Tk 8.6+ (системный
# CLT-python несёт Tk 8.5 → пустое окно). Переопределить: PYTHON=/путь/к/python3.
#
# После сборки .app дополнительно: ad-hoc подпись (SIGN=1) и упаковка в .dmg
# (DMG=1) — оба включены по умолчанию, отключаются SIGN=0 / DMG=0.
#
# Запуск:   bash ./build_macos.sh                   # автовыбор Python с Tk 8.6
#           ARCH=arm64 bash ./build_macos.sh        # только под этот Mac (без слияния)
#           SIGN=0 DMG=0 bash ./build_macos.sh      # только .app, без подписи и образа
#           PYTHON=/opt/homebrew/bin/python3.12 bash ./build_macos.sh
set -euo pipefail
SRC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SRC_DIR"

ARCH="${ARCH:-universal2}"            # universal2 | arm64 | x86_64

# Выбор интерпретатора. Если PYTHON задан явно — берём его. Иначе ищем Python
# с Tk 8.6+ (системный CLT-python несёт Tk 8.5 → пустое окно), приоритет —
# universal2-сборкам с python.org.
_tk_ok() { [ -x "$1" ] && "$1" -c 'import sys,tkinter as t; v=t.Tcl().eval("info patchlevel").split("."); sys.exit(0 if (int(v[0]),int(v[1]))>=(8,6) else 1)' 2>/dev/null; }
if [ -z "${PYTHON:-}" ]; then
  PYTHON=""
  for cand in \
      /Library/Frameworks/Python.framework/Versions/3.13/bin/python3 \
      /Library/Frameworks/Python.framework/Versions/3.12/bin/python3 \
      /Library/Frameworks/Python.framework/Versions/3.11/bin/python3 \
      "$(command -v python3.13 || true)" \
      "$(command -v python3.12 || true)" \
      "$([ -n "${HOMEBREW_PREFIX:-}" ] && echo "$HOMEBREW_PREFIX/bin/python3" || (command -v brew >/dev/null && echo "$(brew --prefix)/bin/python3"))" \
      python3; do
    [ -n "$cand" ] || continue
    if _tk_ok "$cand"; then PYTHON="$cand"; break; fi
  done
  # ничего с Tk 8.6 не нашли — берём системный, дальше сработает гвард с подсказкой
  [ -n "$PYTHON" ] || PYTHON="python3"
  echo ">> Выбран Python: $PYTHON"
fi
APP_NAME="Redis Bench Visualizer"
BUNDLE_ID="com.imsoft.redis-bench-visualizer"
ICON="redis-bench-visualizer.icns"
DEPS=(numpy matplotlib pillow)        # рантайм-зависимости приложения
# Кандидаты платформенных тегов (pip скачает наиболее подходящее колесо).
ARM_PLATS=(macosx_11_0_arm64 macosx_12_0_arm64 macosx_13_0_arm64 macosx_14_0_arm64)
X86_PLATS=(macosx_10_9_x86_64 macosx_10_10_x86_64 macosx_10_12_x86_64 macosx_10_13_x86_64 macosx_10_15_x86_64 macosx_11_0_x86_64 macosx_12_0_x86_64)

command -v "$PYTHON" >/dev/null || { echo "Нет интерпретатора: $PYTHON"; exit 1; }
[ -f "$ICON" ] || { echo "Нет иконки $ICON — сгенерируйте: bash ./build_icns.sh"; exit 1; }

# Версия/ABI Python берём из самого интерпретатора (для скачивания колёс).
PYVER="$("$PYTHON" -c 'import sys;print(f"{sys.version_info.major}.{sys.version_info.minor}")')"
PYABI="$("$PYTHON" -c 'import sys;print(f"cp{sys.version_info.major}{sys.version_info.minor}")')"

# Проверка версии Tk: системный Tk 8.5 из Command Line Tools на современной
# macOS рисует ПУСТОЕ окно. Нужен Python с Tk 8.6 (python.org или Homebrew).
TKVER="$("$PYTHON" -c 'import tkinter; print(tkinter.Tcl().eval("info patchlevel"))' 2>/dev/null || echo "0")"
case "$TKVER" in
  8.6*|8.7*|9.*) echo ">> Tk $TKVER — ок." ;;
  *)
    echo "!! $PYTHON использует Tk $TKVER — окно приложения будет ПУСТЫМ."
    echo "   Нужен Python с Tk 8.6+:"
    echo "     • universal2 + Tk 8.6 — установщик с python.org (рекомендуется):"
    echo "         https://www.python.org/downloads/macos/  → затем"
    echo "         PYTHON=/Library/Frameworks/Python.framework/Versions/3.12/bin/python3 bash ./build_macos.sh"
    echo "     • быстрый arm64-вариант — Homebrew:"
    echo "         brew install python-tk"
    echo "         ARCH=arm64 PYTHON=\$(brew --prefix)/bin/python3 bash ./build_macos.sh"
    exit 1
    ;;
esac

if [ "$ARCH" = "universal2" ]; then
  if ! lipo -archs "$("$PYTHON" -c 'import sys;print(sys.executable)')" 2>/dev/null | grep -q x86_64; then
    echo "!! $PYTHON не universal2 — universal2-сборка невозможна."
    echo "   Возьмите universal2-Python (python.org или CLT) либо: ARCH=arm64 bash ./build_macos.sh"
    exit 1
  fi
fi

VENV=".venv-macos"
echo ">> Сборочное окружение $VENV ($PYTHON)…"
rm -rf "$VENV"
"$PYTHON" -m venv "$VENV"
PIP="$VENV/bin/pip"
"$PIP" install --upgrade pip
"$PIP" install pyinstaller          # инструмент сборки — архитектура не важна

if [ "$ARCH" = "universal2" ]; then
  "$PIP" install delocate
  WH="$SRC_DIR/.wheels-universal2"; ARM="$WH/arm64"; X86="$WH/x86_64"; UNI="$WH/universal2"
  rm -rf "$WH"; mkdir -p "$ARM" "$X86" "$UNI"

  pf() { printf -- ' --platform %s' "$@"; }   # развернуть список тегов в флаги --platform

  echo ">> Скачивание arm64-колёс (с зависимостями)…"
  # shellcheck disable=SC2046
  "$PIP" download --only-binary=:all: --implementation cp \
    --python-version "$PYVER" --abi "$PYABI" $(pf "${ARM_PLATS[@]}") \
    -d "$ARM" "${DEPS[@]}"

  echo ">> Скачивание x86_64-колёс (тех же версий)…"
  # фиксируем версии по уже скачанному arm64-набору, чтобы срезы совпали
  CONSTR="$WH/constraints.txt"; : > "$CONSTR"
  for w in "$ARM"/*.whl; do
    "$VENV/bin/python" - "$w" >> "$CONSTR" <<'PY'
import sys
from packaging.utils import parse_wheel_filename
name, ver, *_ = parse_wheel_filename(__import__("os").path.basename(sys.argv[1]))
print(f"{name}=={ver}")
PY
  done
  # shellcheck disable=SC2046
  "$PIP" download --only-binary=:all: --no-deps --implementation cp \
    --python-version "$PYVER" --abi "$PYABI" $(pf "${X86_PLATS[@]}") \
    -c "$CONSTR" -d "$X86" $(sed 's/==.*//' "$CONSTR" | sort -u)

  echo ">> Слияние arm64 + x86_64 → universal2…"
  for w in "$ARM"/*.whl; do
    fn="$(basename "$w")"
    case "$fn" in
      *-none-any.whl|*universal2.whl)
        cp "$w" "$UNI/" ;;                       # чистый python или уже universal2
      *)
        stem="${fn%-*}"                          # отрезаем платформенный тег
        x86w="$(ls "$X86/${stem}-"*x86_64.whl 2>/dev/null | head -1)"
        [ -n "$x86w" ] || { echo "!! нет x86_64-колеса для $fn — universal2 невозможен"; exit 1; }
        "$VENV/bin/delocate-merge" "$w" "$x86w" -w "$UNI"
        ;;
    esac
  done

  echo ">> Установка universal2-колёс в окружение…"
  "$PIP" install --no-index --find-links "$UNI" "${DEPS[@]}"
else
  "$PIP" install "${DEPS[@]}"
fi

echo ">> Очистка предыдущих артефактов сборки…"
rm -rf build dist

echo ">> Сборка .app ($ARCH)…"
"$VENV/bin/pyinstaller" --noconfirm --windowed \
  --name "$APP_NAME" \
  --icon "$ICON" \
  --target-arch "$ARCH" \
  --osx-bundle-identifier "$BUNDLE_ID" \
  --collect-all matplotlib \
  --hidden-import matplotlib.backends.backend_tkagg \
  --hidden-import matplotlib.backends.backend_agg \
  --hidden-import PIL._tkinter_finder \
  redis_bench_gui.py

APP="$SRC_DIR/dist/$APP_NAME.app"
[ -d "$APP" ] || { echo "!! .app не собрался"; exit 1; }
BIN="$APP/Contents/MacOS/$APP_NAME"
echo
echo "Готово → $APP"
echo "Архитектуры бинарника: $(lipo -archs "$BIN" 2>/dev/null || echo '—')"

# Ad-hoc подпись (без сертификата разработчика). Снимает «повреждено/неизвестный
# разработчик» при локальном запуске; для распространения нужна Developer ID + нотаризация.
if [ "${SIGN:-1}" = "1" ]; then
  echo ">> Ad-hoc подпись…"
  codesign --force --deep --sign - --timestamp=none "$APP"
  codesign --verify --deep --strict "$APP" && echo "   подпись OK (ad-hoc)"
fi

# Упаковка в сжатый .dmg для раздачи одним файлом.
if [ "${DMG:-1}" = "1" ]; then
  DMG_PATH="$SRC_DIR/dist/$APP_NAME.dmg"
  echo ">> Сборка ${DMG_PATH}…"
  rm -f "$DMG_PATH"
  STAGE="$(mktemp -d)"; cp -R "$APP" "$STAGE/"; ln -s /Applications "$STAGE/Applications"
  hdiutil create -volname "$APP_NAME" -srcfolder "$STAGE" -ov -format UDZO "$DMG_PATH" >/dev/null
  rm -rf "$STAGE"
  echo "   образ: $DMG_PATH ($(du -sh "$DMG_PATH" | cut -f1))"
fi

# ── Заглушка: подпись Developer ID + нотаризация (для раздачи на чужие Mac) ──
# Включается, когда заданы DEV_ID и NOTARY_PROFILE. Пока переменные пустые —
# шаг пропускается, остаётся ad-hoc выше. Чтобы активировать в будущем:
#   1) Apple Developer аккаунт ($99/год), сертификат «Developer ID Application»;
#   2) сохранить креды для notarytool один раз:
#        xcrun notarytool store-credentials NOTARY_PROFILE_NAME \
#          --apple-id you@example.com --team-id TEAMID --password APP_SPECIFIC_PW
#   3) собрать с:
#        DEV_ID="Developer ID Application: Имя (TEAMID)" \
#        NOTARY_PROFILE=NOTARY_PROFILE_NAME bash ./build_macos.sh
DEV_ID="${DEV_ID:-}"; NOTARY_PROFILE="${NOTARY_PROFILE:-}"
if [ -n "$DEV_ID" ] && [ -n "$NOTARY_PROFILE" ]; then
  echo ">> Подпись Developer ID + нотаризация…"
  codesign --force --deep --options runtime --timestamp \
    --sign "$DEV_ID" "$APP"
  # ВНИМАНИЕ при доработке: .dmg выше собран с ad-hoc .app. После Developer ID
  # подписи образ нужно пересобрать из подписанного .app, иначе внутри окажется
  # старая ad-hoc версия. Здесь это пока не сделано — заглушка.
  [ "${DMG:-1}" = "1" ] && SUBMIT="$DMG_PATH" || SUBMIT="$APP"
  xcrun notarytool submit "$SUBMIT" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$SUBMIT"
  echo "   нотаризовано и заверено (stapled): $SUBMIT"
else
  echo ">> Нотаризация пропущена (DEV_ID/NOTARY_PROFILE не заданы) — подпись ad-hoc."
fi

echo
echo "Запуск:  open \"$APP\""
echo "Примечание: подпись ad-hoc, не нотаризовано. На ДРУГОМ Mac Gatekeeper всё равно"
echo "может блокировать — снимите карантин:  xattr -dr com.apple.quarantine \"<путь>\""
