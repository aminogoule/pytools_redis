#!/usr/bin/env python3
"""
Redis Bench Visualizer — десктопное GUI для анализа вывода `redis-benchmark`.

Парсит «Summary»-блоки (throughput + латентность avg/min/p50/p95/p99/max),
строит графики по одной версии и сравнивает две версии. Графики встраиваются
в окно (с панелью zoom/pan/save) и экспортируются в PNG одним нажатием.

Зависимости: python, tk, numpy, matplotlib.
  Manjaro/Arch:  sudo pacman -S --needed tk python-numpy python-matplotlib
Запуск:          python redis_bench_gui.py

Copyright (c) 2026, Ivan S. Mamchur and IMSOFT. All rights reserved.
Licensed under the BSD 3-Clause License. See LICENSE.md.
"""
import re
from pathlib import Path

import numpy as np
import matplotlib
from matplotlib.figure import Figure
from matplotlib.ticker import FuncFormatter
from matplotlib.patches import Patch

import tkinter as tk
from tkinter import ttk, filedialog, messagebox

APP_TITLE = "Redis Bench Visualizer"
RUN_COLORS = ["#2563eb", "#f59e0b", "#059669", "#dc2626", "#7c3aed"]
C_OLD, C_NEW = "#94a3b8", "#2563eb"
_KFMT = FuncFormatter(lambda v, _: f"{v/1000:.0f}k")

matplotlib.rcParams.update({
    "font.family": "DejaVu Sans", "axes.grid": True,
    "grid.color": "#e5e7eb", "grid.linewidth": 0.7,
    "axes.edgecolor": "#9ca3af", "axes.linewidth": 0.8,
    "axes.titlesize": 12, "axes.titleweight": "bold",
    "figure.facecolor": "white", "axes.facecolor": "white", "font.size": 9,
})

# ─────────────────────────── ПАРСЕР ───────────────────────────

LAT_KEYS = ["avg", "min", "p50", "p95", "p99", "max"]
_RENAME = [
    (r"\(needed to benchmark LRANGE\)", "(LRANGE prep)"),
    (r"\(first \d+ elements\)", ""),
    (r"\(10 keys\)", ""),
]


def _clean_name(name: str) -> str:
    for pat, repl in _RENAME:
        name = re.sub(pat, repl, name)
    return name.strip()


def parse_benchmark(path: str) -> dict:
    """Разобрать один файл вывода redis-benchmark."""
    text = Path(path).read_text(encoding="utf-8", errors="replace").replace("\r", "\n")
    lines = text.split("\n")
    result, current = {}, None
    for i, line in enumerate(lines):
        m = re.match(r"======\s*(.*?)\s*======", line)
        if m:
            current = _clean_name(m.group(1)); continue
        if "throughput summary:" in line and current is not None:
            rps = float(re.search(r"([\d.]+)", line).group(1))
            values = None
            for j in range(i + 1, min(i + 6, len(lines))):
                nums = re.findall(r"[\d.]+", lines[j])
                if len(nums) == 6 and "avg" not in lines[j]:
                    values = [float(x) for x in nums]; break
            if values is None:
                raise ValueError(f"Не найдена строка латентности для '{current}' в {Path(path).name}")
            result[current] = {"rps": rps, **dict(zip(LAT_KEYS, values))}
    if not result:
        raise ValueError(f"В {Path(path).name} не найдено Summary-блоков — это вывод redis-benchmark?")
    return result


def load_group(paths) -> list:
    return [parse_benchmark(p) for p in paths]


def mean_metric(runs, cmd, metric):
    return float(np.mean([r[cmd][metric] for r in runs]))


def cv_metric(runs, cmd, metric):
    vals = np.array([r[cmd][metric] for r in runs])
    return float(vals.std() / vals.mean() * 100)


# ─────────────────── ПОСТРОЕНИЕ ФИГУР (без pyplot) ───────────────────

def figs_analyze(runs, label="") -> dict:
    cmds = list(runs[0].keys()); n = len(runs)
    mean_rps = {c: mean_metric(runs, c, "rps") for c in cmds}
    mean_p99 = {c: mean_metric(runs, c, "p99") for c in cmds}
    mean_avg = {c: mean_metric(runs, c, "avg") for c in cmds}
    cv_rps = {c: cv_metric(runs, c, "rps") for c in cmds}
    h = 0.8 / max(n, 1); tag = f" — {label}" if label else ""
    out = {}

    fig = Figure(figsize=(9, 7.5)); ax = fig.add_subplot(111)
    order = sorted(cmds, key=mean_rps.get); y = np.arange(len(order))
    for i, r in enumerate(runs):
        ax.barh(y + (i - (n - 1) / 2) * h, [r[c]["rps"] for c in order], h,
                color=RUN_COLORS[i % len(RUN_COLORS)], label=f"Прогон {i+1}", zorder=3)
    ax.set_yticks(y); ax.set_yticklabels(order); ax.xaxis.set_major_formatter(_KFMT)
    ax.set_xlabel("Пропускная способность, запр./с"); ax.set_title(f"Throughput по командам{tag}")
    ax.legend(frameon=False, loc="lower right"); ax.grid(True)
    out["Throughput"] = fig

    fig = Figure(figsize=(9, 7.5)); ax = fig.add_subplot(111)
    order_l = sorted(cmds, key=mean_p99.get); y = np.arange(len(order_l))
    for i, r in enumerate(runs):
        ax.barh(y + (i - (n - 1) / 2) * h, [r[c]["p99"] for c in order_l], h,
                color=RUN_COLORS[i % len(RUN_COLORS)], label=f"Прогон {i+1}", zorder=3)
    ax.set_yticks(y); ax.set_yticklabels(order_l)
    ax.set_xlabel("Латентность p99, мс"); ax.set_title(f"Хвостовая латентность p99{tag}")
    ax.legend(frameon=False, loc="lower right"); ax.grid(True)
    out["p99"] = fig

    fig = Figure(figsize=(8.5, 6)); ax = fig.add_subplot(111)
    for i, r in enumerate(runs):
        ax.scatter([r[c]["avg"] for c in cmds], [r[c]["rps"] for c in cmds], s=45,
                   color=RUN_COLORS[i % len(RUN_COLORS)], alpha=0.8, edgecolor="white",
                   lw=0.6, label=f"Прогон {i+1}", zorder=3)
    for c in cmds:
        ax.annotate(c, (mean_avg[c], mean_rps[c]), fontsize=7, color="#374151",
                    xytext=(4, 3), textcoords="offset points", alpha=0.75)
    ax.set_xscale("log"); ax.yaxis.set_major_formatter(_KFMT)
    ax.set_xlabel("avg, мс (лог)"); ax.set_ylabel("запр./с")
    ax.set_title(f"Зависимость throughput ↔ латентность{tag}")
    ax.legend(frameon=False); ax.grid(True)
    out["Зависимость"] = fig

    if n >= 2:
        fig = Figure(figsize=(8.5, 6)); ax = fig.add_subplot(111); xr = np.arange(1, n + 1)
        for c in cmds:
            base = runs[0][c]["rps"]
            ax.plot(xr, [r[c]["rps"] / base * 100 for r in runs], "-",
                    color="#9ca3af", lw=1, alpha=0.5, zorder=2)
        agg = [np.median([r[c]["rps"] / runs[0][c]["rps"] * 100 for c in cmds]) for r in runs]
        ax.plot(xr, agg, "-o", color="#dc2626", lw=3, ms=9, zorder=4, label="медиана по командам")
        ax.axhline(100, color="#111827", lw=0.8, ls="--", zorder=1)
        ax.set_xticks(xr); ax.set_xticklabels([f"Прогон {k}" for k in xr])
        ax.set_ylabel("Throughput относительно Прогона 1, %")
        ax.set_title(f"Динамика по прогонам{tag}"); ax.legend(frameon=False); ax.grid(True)
        out["Динамика"] = fig

    fig = Figure(figsize=(8.5, 6.5)); ax = fig.add_subplot(111)
    order_cv = sorted(cmds, key=cv_rps.get); vals = [cv_rps[c] for c in order_cv]
    cols = ["#dc2626" if v > 5 else "#f59e0b" if v > 2.5 else "#059669" for v in vals]
    bars = ax.barh(np.arange(len(order_cv)), vals, color=cols, zorder=3)
    ax.bar_label(bars, fmt="%.1f%%", padding=3, fontsize=8)
    ax.set_yticks(np.arange(len(order_cv))); ax.set_yticklabels(order_cv)
    ax.set_xlabel("CV throughput, %")
    ax.set_title(f"Стабильность{tag}\n(зелёный <2.5% · жёлтый 2.5–5% · красный >5%)"); ax.grid(True)
    out["Стабильность"] = fig
    return out


def figs_compare(old, new, old_label="Версия A", new_label="Версия B"):
    cmds = [c for c in new[0].keys() if c in old[0]]
    mo = {c: mean_metric(old, c, "rps") for c in cmds}
    mn = {c: mean_metric(new, c, "rps") for c in cmds}
    po = {c: mean_metric(old, c, "p99") for c in cmds}
    pn = {c: mean_metric(new, c, "p99") for c in cmds}
    ao = {c: mean_metric(old, c, "avg") for c in cmds}
    an = {c: mean_metric(new, c, "avg") for c in cmds}
    speed = {c: (mn[c] - mo[c]) / mo[c] * 100 for c in cmds}
    hh = 0.38; out = {}

    fig = Figure(figsize=(9, 7.5)); ax = fig.add_subplot(111)
    order = sorted(cmds, key=mn.get); y = np.arange(len(order))
    ax.barh(y + hh / 2, [mo[c] for c in order], hh, color=C_OLD, label=old_label, zorder=3)
    ax.barh(y - hh / 2, [mn[c] for c in order], hh, color=C_NEW, label=new_label, zorder=3)
    ax.set_yticks(y); ax.set_yticklabels(order); ax.xaxis.set_major_formatter(_KFMT)
    ax.set_xlabel("Пропускная способность (среднее), запр./с")
    ax.set_title(f"Throughput: {old_label} vs {new_label}")
    ax.legend(frameon=False, loc="lower right"); ax.grid(True)
    out["Throughput"] = fig

    fig = Figure(figsize=(8.5, 6.5)); ax = fig.add_subplot(111)
    order_s = sorted(cmds, key=speed.get); sv = [speed[c] for c in order_s]
    cc = ["#059669" if v > 0 else "#dc2626" for v in sv]
    bars = ax.barh(np.arange(len(order_s)), sv, color=cc, zorder=3)
    ax.bar_label(bars, fmt="%+.1f%%", padding=3, fontsize=8); ax.axvline(0, color="#111827", lw=1)
    ax.set_yticks(np.arange(len(order_s))); ax.set_yticklabels(order_s)
    ax.set_xlabel(f"Прирост throughput {new_label} vs {old_label}, %")
    ax.set_title("Прирост по командам"); ax.grid(True)
    ax.legend(handles=[Patch(facecolor="#059669", label="прирост (>0)"),
                       Patch(facecolor="#dc2626", label="регресс (<0)")],
              frameon=False, loc="lower right")
    out["Прирост %"] = fig

    fig = Figure(figsize=(9, 7.5)); ax = fig.add_subplot(111)
    order_a = sorted(cmds, key=an.get); y = np.arange(len(order_a))
    ax.barh(y + hh / 2, [ao[c] for c in order_a], hh, color=C_OLD, label=old_label, zorder=3)
    ax.barh(y - hh / 2, [an[c] for c in order_a], hh, color=C_NEW, label=new_label, zorder=3)
    ax.set_yticks(y); ax.set_yticklabels(order_a); ax.set_xscale("log")
    ax.set_xlabel("Средняя латентность avg, мс (лог. шкала)")
    ax.set_title(f"Средняя латентность: {old_label} vs {new_label}")
    ax.legend(frameon=False, loc="lower right"); ax.grid(True)
    out["avg"] = fig

    fig = Figure(figsize=(9, 7.5)); ax = fig.add_subplot(111)
    order_p = sorted(cmds, key=pn.get); y = np.arange(len(order_p))
    ax.barh(y + hh / 2, [po[c] for c in order_p], hh, color=C_OLD, label=old_label, zorder=3)
    ax.barh(y - hh / 2, [pn[c] for c in order_p], hh, color=C_NEW, label=new_label, zorder=3)
    ax.set_yticks(y); ax.set_yticklabels(order_p)
    ax.set_xlabel("Латентность p99 (среднее), мс")
    ax.set_title(f"p99: {old_label} vs {new_label}")
    ax.legend(frameon=False, loc="lower right"); ax.grid(True)
    out["p99"] = fig

    fig = Figure(figsize=(8.5, 6)); ax = fig.add_subplot(111)
    ax.scatter([ao[c] for c in cmds], [mo[c] for c in cmds], s=50, color=C_OLD,
               edgecolor="white", lw=0.6, label=old_label, zorder=3)
    ax.scatter([an[c] for c in cmds], [mn[c] for c in cmds], s=50, color=C_NEW,
               edgecolor="white", lw=0.6, label=new_label, zorder=3)
    for c in cmds:
        ax.annotate("", xy=(an[c], mn[c]), xytext=(ao[c], mo[c]),
                    arrowprops=dict(arrowstyle="->", color="#cbd5e1", lw=0.9), zorder=2)
    ax.set_xscale("log"); ax.yaxis.set_major_formatter(_KFMT)
    ax.set_xlabel("avg, мс (лог)"); ax.set_ylabel("запр./с")
    ax.set_title(f"Сдвиг рабочих точек {old_label} → {new_label}\n(вверх-влево = лучше)")
    ax.legend(frameon=False); ax.grid(True)
    out["Сдвиг точек"] = fig

    summary = (
        f"Медианный throughput: {np.median(list(mo.values())):,.0f} → "
        f"{np.median(list(mn.values())):,.0f} запр./с "
        f"({(np.median(list(mn.values()))/np.median(list(mo.values()))-1)*100:+.1f}%)\n"
        f"Средний avg: {np.mean(list(ao.values())):.3f} → {np.mean(list(an.values())):.3f} мс\n"
        f"Средний p99: {np.mean(list(po.values())):.3f} → {np.mean(list(pn.values())):.3f} мс\n"
        f"Прирост: {min(speed.values()):+.1f}% .. {max(speed.values()):+.1f}% "
        f"(медиана {np.median(list(speed.values())):+.1f}%)"
    )
    return out, summary


# ─────────────────────────── GUI ───────────────────────────

class FileGroup(ttk.LabelFrame):
    """Виджет выбора группы файлов прогонов + поле подписи."""
    def __init__(self, master, title, with_label=True, default_label=""):
        super().__init__(master, text=title, padding=8)
        self.files = []
        top = ttk.Frame(self); top.pack(fill="x")
        ttk.Button(top, text="Добавить файлы…", command=self._add).pack(side="left")
        ttk.Button(top, text="Очистить", command=self._clear).pack(side="left", padx=4)
        self.lbl_entry = None
        if with_label:
            ttk.Label(top, text="Подпись:").pack(side="left", padx=(12, 2))
            self.lbl_entry = ttk.Entry(top, width=18)
            self.lbl_entry.insert(0, default_label); self.lbl_entry.pack(side="left")
        self.listbox = tk.Listbox(self, height=4, activestyle="none")
        self.listbox.pack(fill="both", expand=True, pady=(6, 0))

    def _add(self):
        paths = filedialog.askopenfilenames(
            title="Файлы вывода redis-benchmark",
            filetypes=[("Текст / лог", "*.txt *.log *.out"), ("Все файлы", "*.*")])
        for p in paths:
            if p not in self.files:
                self.files.append(p); self.listbox.insert("end", Path(p).name)

    def _clear(self):
        self.files.clear(); self.listbox.delete(0, "end")

    @property
    def label(self):
        return self.lbl_entry.get().strip() if self.lbl_entry else ""


class App(tk.Tk):
    def __init__(self):
        super().__init__()
        self.title(APP_TITLE); self.geometry("1180x820"); self.minsize(900, 640)
        # иконка окна/панели задач — встроена base64, работает и в --onefile-сборке.
        # ссылку держим на self, иначе PhotoImage соберёт сборщик мусора.
        try:
            self._icon = tk.PhotoImage(data=_ICON_B64)
            self.iconphoto(True, self._icon)
        except Exception:
            pass  # без иконки приложение работает как обычно
        self.figs = {}

        # верхняя панель: режим + входные данные
        top = ttk.Frame(self, padding=10); top.pack(fill="x")
        self.mode = tk.StringVar(value="compare")
        mode_box = ttk.Frame(top); mode_box.pack(fill="x")
        ttk.Label(mode_box, text="Режим:", font=("", 10, "bold")).pack(side="left")
        ttk.Radiobutton(mode_box, text="Сравнение версий", value="compare",
                        variable=self.mode, command=self._switch_mode).pack(side="left", padx=6)
        ttk.Radiobutton(mode_box, text="Анализ одной версии", value="single",
                        variable=self.mode, command=self._switch_mode).pack(side="left")

        self.inputs = ttk.Frame(top); self.inputs.pack(fill="x", pady=8)
        # compare-режим: две группы
        self.cmp_frame = ttk.Frame(self.inputs)
        self.grp_old = FileGroup(self.cmp_frame, "Версия A (старая)", default_label="Redis 7.2.4")
        self.grp_new = FileGroup(self.cmp_frame, "Версия B (новая)", default_label="Redis 8.6.2")
        self.grp_old.pack(side="left", fill="both", expand=True, padx=(0, 5))
        self.grp_new.pack(side="left", fill="both", expand=True, padx=(5, 0))
        # single-режим: одна группа
        self.single_frame = ttk.Frame(self.inputs)
        self.grp_single = FileGroup(self.single_frame, "Прогоны версии", default_label="")
        self.grp_single.pack(fill="both", expand=True)

        # кнопки действий
        actions = ttk.Frame(top); actions.pack(fill="x")
        ttk.Button(actions, text="▶  Построить графики", command=self._build).pack(side="left")
        ttk.Button(actions, text="⤓  Экспорт всех PNG…", command=self._export).pack(side="left", padx=6)
        self.status = ttk.Label(actions, text="Готово", foreground="#6b7280")
        self.status.pack(side="left", padx=12)

        # сводка (для compare)
        self.summary = ttk.Label(self, text="", padding=(12, 0), justify="left",
                                 foreground="#111827", font=("monospace", 9))
        self.summary.pack(fill="x")

        # вкладки с графиками
        self.nb = ttk.Notebook(self); self.nb.pack(fill="both", expand=True, padx=8, pady=8)
        self._switch_mode()

    def _switch_mode(self):
        self.cmp_frame.pack_forget(); self.single_frame.pack_forget()
        if self.mode.get() == "compare":
            self.cmp_frame.pack(fill="both", expand=True)
        else:
            self.single_frame.pack(fill="both", expand=True)

    def _clear_tabs(self):
        # только убираем старые вкладки; self.figs переназначается в _build,
        # очищать его здесь нельзя — иначе сотрём только что построенные фигуры
        for tab in self.nb.tabs():
            self.nb.forget(tab)

    def _build(self):
        try:
            if self.mode.get() == "compare":
                if not self.grp_old.files or not self.grp_new.files:
                    raise ValueError("Добавьте файлы в обе версии.")
                old = load_group(self.grp_old.files); new = load_group(self.grp_new.files)
                ol = self.grp_old.label or "Версия A"; nl = self.grp_new.label or "Версия B"
                self.figs, summary = figs_compare(old, new, ol, nl)
                self.summary.config(text=summary)
            else:
                if not self.grp_single.files:
                    raise ValueError("Добавьте хотя бы один файл прогона.")
                runs = load_group(self.grp_single.files)
                self.figs = figs_analyze(runs, self.grp_single.label)
                self.summary.config(text="")

            self._clear_tabs()
            # backend Tk для matplotlib; в PyInstaller-сборке должен быть вшит
            # явным --hidden-import matplotlib.backends.backend_tkagg
            from matplotlib.backends.backend_tkagg import FigureCanvasTkAgg, NavigationToolbar2Tk
            for name, fig in self.figs.items():
                tab = ttk.Frame(self.nb); self.nb.add(tab, text=name)
                canvas = FigureCanvasTkAgg(fig, master=tab); canvas.draw()
                try:
                    NavigationToolbar2Tk(canvas, tab).update()
                except Exception:
                    pass  # тулбар (zoom/pan/save) вторичен — график важнее
                canvas.get_tk_widget().pack(fill="both", expand=True)
            self.status.config(text=f"Построено графиков: {len(self.figs)}")
        except Exception as e:
            import traceback
            self.status.config(text="Ошибка при построении")
            messagebox.showerror("Ошибка", f"{e}\n\n{traceback.format_exc()}")

    def _export(self):
        if not self.figs:
            messagebox.showinfo("Экспорт", "Сначала постройте графики."); return
        d = filedialog.askdirectory(title="Папка для PNG")
        if not d:
            return
        d = Path(d)
        for i, (name, fig) in enumerate(self.figs.items(), 1):
            safe = re.sub(r"[^\w\-]+", "_", name).strip("_").lower()
            fig.savefig(d / f"{i:02d}_{safe}.png", dpi=160, bbox_inches="tight", facecolor="white")
        self.status.config(text=f"Сохранено в {d}")
        messagebox.showinfo("Экспорт", f"Сохранено {len(self.figs)} PNG в:\n{d}")


# Иконка приложения (PNG 64×64, буква R на фоне графиков), base64.
# Источник: redis-bench-visualizer.svg → redis-bench-visualizer.png.
_ICON_B64 = (
    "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"
    "QmCC"
)


def main():
    matplotlib.use("TkAgg")
    App().mainloop()


if __name__ == "__main__":
    main()
