# CLAUDE.md

<!-- Copyright (c) 2026, Ivan S. Mamchur and IMSOFT. All rights reserved. -->
<!-- Licensed under the BSD 3-Clause License. See LICENSE.md. -->

Этот файл даёт указания Claude Code (claude.ai/code) при работе с кодом в этом репозитории.

## Что это

Десктопное GUI-приложение из одного файла (Tkinter + matplotlib), которое парсит
вывод `redis-benchmark` и строит графики throughput/латентности — либо анализирует
прогоны одной версии, либо сравнивает две версии. Вся логика приложения находится в
`redis_bench_gui.py`; всё остальное — скрипты упаковки/распространения. README и все
комментарии в коде / строки интерфейса — на русском.

## Команды

```bash
# Запуск из исходников (нужны системные tk, numpy, matplotlib)
python redis_bench_gui.py

# Установка как десктоп-приложение с ярлыком в меню (только Manjaro/Arch — через pacman)
./install.sh

# Сборка автономного одиночного бинарника (PyInstaller, Manjaro/Arch)
./build_standalone.sh                 # → dist/redis-bench-visualizer

# Сборка переносимого бинарника под glibc 2.36 (внутри контейнера debian:12)
bash ./build_glibc236.sh              # ENGINE=podman — использовать podman вместо docker

# Сборка .app под macOS (по умолчанию universal2: arm64 + x86_64)
bash ./build_macos.sh                 # ARCH=arm64 — только под этот Mac
bash ./build_icns.sh                  # пересобрать redis-bench-visualizer.icns из SVG
```

Тестов, линтеров и манифеста пакета нет. Зависимости ставятся на системном уровне
через pacman (`tk python-numpy python-matplotlib`), а не через pip.

## Архитектура

Три слоя внутри `redis_bench_gui.py`, по порядку:

1. **Парсер** — `parse_benchmark(path)` читает один файл вывода redis-benchmark и
   возвращает `{имя_команды: {rps, avg, min, p50, p95, p99, max}}`. Он ищет
   заголовки `====== name ======`, затем строку `throughput summary:`, затем
   следующую строку ровно с 6 числами (строка латентности). `load_group()` парсит
   список файлов в список таких словарей (по одному на прогон). Это **единственный**
   код, завязанный на текстовый формат redis-benchmark — если форк меняет вывод,
   правьте только здесь.

2. **Построители фигур** — `figs_analyze(runs, label)` и
   `figs_compare(old, new, ...)` принимают разобранные словари и возвращают
   упорядоченный `{имя_вкладки: matplotlib.Figure}`. `figs_compare` дополнительно
   возвращает строку текстовой сводки. Используется `matplotlib.figure.Figure`
   напрямую (без pyplot), поэтому фигуры принадлежат GUI и не привязаны к глобальному
   состоянию pyplot.

3. **GUI** — `FileGroup` (виджет выбора файлов для одной группы прогонов) и `App`
   (окно Tk). У `App` два режима (`compare` / `single`), переключаемые радиокнопками;
   `_build()` вызывает нужный построитель фигур, рендерит каждую Figure во вкладку
   notebook через `FigureCanvasTkAgg`, а `_export()` сохраняет все фигуры в PNG
   (160 dpi).

Ключевые ограничения при правках:

- Бэкенд принудительно устанавливается в `TkAgg` в `main()`; бэкенд tkagg

  импортируется лениво внутри `_build()` и должен оставаться явным
  `--hidden-import` для PyInstaller.
- `_clear_tabs()` не должен очищать `self.figs` — он переназначается в `_build()`, и
  очистка там стёрла бы только что созданные фигуры.

## Заметки по упаковке

- Сборки PyInstaller используют `--collect-all matplotlib` плюс hidden-import'ы для
  бэкендов tkagg и agg и `PIL._tkinter_finder`. Закоммиченный
  `redis-bench-visualizer.spec` кодирует то же самое.
- `build_standalone.sh` создаёт `.venv-build` с `--system-site-packages`, чтобы
  установленный в venv PyInstaller видел установленные через pacman numpy/matplotlib/tk.
- glibc не вшивается PyInstaller'ом; бинарнику нужна glibc >= той, что на машине
  сборки. `build_glibc236.sh` собирает внутри debian:12 (glibc 2.36) для
  переносимости.
- macOS: `build_macos.sh` собирает `.app` через PyInstaller `--windowed` с
  `--icon redis-bench-visualizer.icns` и `--target-arch` (по умолчанию
  universal2). Системный Python universal2, но numpy/matplotlib/Pillow на PyPI —
  раздельные arm64/x86_64 колёса, поэтому скрипт скачивает оба набора и сливает
  их в universal2 через `delocate-merge` (иначе COLLECT падает на не-fat .so).
  `ARCH=arm64` пропускает слияние. Интерпретатор выбирается автоматически — ищется
  Python с **Tk 8.6+** (`PYTHON=…` переопределяет): системный CLT-python несёт
  Tk 8.5, из-за которого окно приложения остаётся ПУСТЫМ, поэтому нужен python.org
  (Tk 8.6 + universal2). PYVER/PYABI для скачивания колёс берутся из выбранного
  интерпретатора. После сборки — ad-hoc подпись (`SIGN=0` отключает) и упаковка в
  `.dmg` (`DMG=0` отключает). `.icns` генерируется из SVG скриптом `build_icns.sh`
  (qlmanage + iconutil, только macOS). Ad-hoc-подпись не нотаризована — для чужих
  Mac нужны Developer ID + нотаризация (заглушка в скрипте).

---

# CLAUDE.md (English)

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

Single-file desktop GUI (Tkinter + matplotlib) that parses `redis-benchmark` output
and plots throughput/latency — either analyzing one version's runs or comparing two
versions. All application logic lives in `redis_bench_gui.py`; everything else is
packaging/distribution scripting. The README and all in-code comments/UI strings are
in Russian.

## Commands

```bash
# Run from source (needs system tk, numpy, matplotlib)
python redis_bench_gui.py

# Install as a desktop app with menu launcher (Manjaro/Arch only — uses pacman)
./install.sh

# Build a standalone single-file binary (PyInstaller, Manjaro/Arch)
./build_standalone.sh                 # → dist/redis-bench-visualizer

# Build a portable binary linked against glibc 2.36 (runs in a debian:12 container)
bash ./build_glibc236.sh              # ENGINE=podman to use podman instead of docker

# Build a macOS .app (universal2 by default: arm64 + x86_64)
bash ./build_macos.sh                 # ARCH=arm64 to build for this Mac only
bash ./build_icns.sh                  # regenerate redis-bench-visualizer.icns from the SVG
```

There are no tests, linters, or a package manifest. Dependencies are installed at the
system level via pacman (`tk python-numpy python-matplotlib`), not pip.

## Architecture

Three layers inside `redis_bench_gui.py`, in order:

1. **Parser** — `parse_benchmark(path)` reads one redis-benchmark output file and
   returns `{command_name: {rps, avg, min, p50, p95, p99, max}}`. It scans for
   `====== name ======` headers, then a `throughput summary:` line, then the next
   line containing exactly 6 numbers (the latency row). `load_group()` parses a list
   of files into a list of these dicts (one per run). This is the **only** code tied
   to the redis-benchmark text format — if a fork changes the output, edit here only.

2. **Figure builders** — `figs_analyze(runs, label)` and
   `figs_compare(old, new, ...)` consume the parsed dicts and return an ordered
   `{tab_name: matplotlib.Figure}`. `figs_compare` also returns a text summary
   string. These use `matplotlib.figure.Figure` directly (no pyplot) so figures are
   GUI-owned, not tied to a global pyplot state.

3. **GUI** — `FileGroup` (a file-picker widget for one group of run files) and `App`
   (the Tk window). `App` has two modes (`compare` / `single`) toggled by radio
   buttons; `_build()` dispatches to the right figure builder, renders each Figure
   into a notebook tab via `FigureCanvasTkAgg`, and `_export()` saves all figures as
   PNG (160 dpi).

Key constraints when editing:

- Backend is forced to `TkAgg` in `main()`; the tkagg backend is imported lazily

  inside `_build()` and must stay an explicit `--hidden-import` for PyInstaller.
- `_clear_tabs()` must not clear `self.figs` — it's reassigned in `_build()` and
  clearing it there would wipe the figures just created.

## Packaging notes

- PyInstaller builds use `--collect-all matplotlib` plus hidden imports for the tkagg
  and agg backends and `PIL._tkinter_finder`. The committed
  `redis-bench-visualizer.spec` encodes the same.
- `build_standalone.sh` creates `.venv-build` with `--system-site-packages` so the
  venv-installed PyInstaller can see the pacman-installed numpy/matplotlib/tk.
- glibc is not bundled by PyInstaller; a binary requires glibc >= that of the build
  machine. `build_glibc236.sh` builds inside debian:12 (glibc 2.36) for portability.
- macOS: `build_macos.sh` builds a `.app` via PyInstaller `--windowed` with
  `--icon redis-bench-visualizer.icns` and `--target-arch` (universal2 by
  default). The system Python is universal2, but numpy/matplotlib/Pillow ship as
  separate arm64/x86_64 wheels on PyPI, so the script downloads both and fuses
  them into universal2 via `delocate-merge` (otherwise COLLECT fails on a non-fat
  .so). `ARCH=arm64` skips the fusing. The interpreter is auto-detected — it picks
  a Python with **Tk 8.6+** (`PYTHON=…` overrides): the system CLT python ships
  Tk 8.5, which makes the app window render EMPTY, so a python.org build (Tk 8.6 +
  universal2) is required. PYVER/PYABI for the wheel downloads are derived from the
  chosen interpreter. After the build it ad-hoc signs (`SIGN=0` to skip) and
  packages a `.dmg` (`DMG=0` to skip). The `.icns` is generated from the SVG by
  `build_icns.sh` (qlmanage + iconutil, macOS only). The ad-hoc signature is not
  notarized — other Macs need a Developer ID + notarization (stub in the script).
