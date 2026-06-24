# Redis Bench Visualizer

Десктопное GUI-приложение для анализа вывода `redis-benchmark`: парсит
Summary-блоки (throughput + латентность avg/min/p50/p95/p99/max), строит
графики по одной версии и сравнивает две версии. Графики встроены в окно
(zoom/pan/сохранение) и экспортируются в PNG одной кнопкой.

## Состав

| Файл | Назначение |
|------|------------|
| `redis_bench_gui.py` | само приложение (Tkinter + matplotlib) |
| `install.sh` | установка в систему + ярлык в меню (Manjaro/Arch) |
| `build_standalone.sh` | сборка автономного бинарника через PyInstaller |
| `redis-bench-visualizer.desktop` | шаблон ярлыка |

## Быстрый старт (Manjaro/Arch)

```bash
sudo pacman -S --needed tk python-numpy python-matplotlib
python redis_bench_gui.py
```

`tk` обязателен — в Arch это отдельный пакет, без него Python не видит tkinter.

## Установка как приложение (с ярлыком в меню)

```bash
chmod +x install.sh
./install.sh
```

Установщик поставит зависимости, скопирует приложение в
`~/.local/share/redis-bench-visualizer`, создаст команду
`redis-bench-visualizer` в `~/.local/bin` и ярлык «Redis Bench Visualizer»
в меню приложений.

## Автономный бинарник (без Python у пользователя)

```bash
chmod +x build_standalone.sh
./build_standalone.sh
# результат: dist/redis-bench-visualizer
```

## Сборка под macOS (.app, universal)

Нужен Python с **Tk 8.6** — системный из Command Line Tools несёт Tk 8.5 и
рисует **пустое окно**. Поставьте universal2-сборку с
[python.org](https://www.python.org/downloads/macos/) (Tk 8.6 + обе
архитектуры); скрипт сам её найдёт.

```bash
bash ./build_macos.sh           # → dist/Redis Bench Visualizer.app + .dmg
```

Интерпретатор выбирается автоматически (ищется Python с Tk 8.6+); переопределить —
`PYTHON=/путь/к/python3`. По умолчанию собирается **universal2** (Apple Silicon +
Intel): arm64- и x86_64-колёса зависимостей скачиваются и сливаются в universal2
через `delocate-merge`. Затем `.app` получает **ad-hoc подпись** и пакуется в
`.dmg`. Флаги: `ARCH=arm64` (только под этот Mac), `SIGN=0` / `DMG=0` (отключить
шаги). Иконку `.icns` пересобрать из SVG: `bash ./build_icns.sh`.

Подпись ad-hoc годится для локального запуска; для раздачи на чужие Mac без
предупреждений нужны Developer ID и нотаризация.

## Как пользоваться

1. Выберите режим: **Сравнение версий** или **Анализ одной версии**.
2. Кнопкой «Добавить файлы…» загрузите файлы прогонов (по одной версии —
   несколько повторов; для сравнения — две группы). Впишите подписи версий.
3. «▶ Построить графики» — графики появятся на вкладках, в сравнении сверху
   выводится текстовая сводка (медианный throughput, latency, прирост %).
4. «⤓ Экспорт всех PNG…» — сохранить все вкладки в выбранную папку (160 dpi).

## Графики

**Сравнение версий:** throughput по командам, прирост %, p99, сдвиг рабочих
точек (throughput↔латентность).

**Анализ одной версии:** throughput, p99, зависимость throughput↔латентность,
динамика по прогонам, стабильность (CV).

## Адаптация под форк

Парсер `parse_benchmark()` завязан на формат `redis-benchmark`
(`Summary:` → `throughput summary:` → строка из 6 чисел латентности).
Если форк меняет формат вывода — правьте только эту функцию, графики
работают с уже разобранными словарями `{команда: {rps, avg, p50, …}}`.

## Лицензия

Copyright (c) 2026, Ivan S. Mamchur and IMSOFT. All rights reserved.
Распространяется по лицензии BSD 3-Clause — см. [LICENSE.md](LICENSE.md).
