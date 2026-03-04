import base64, io
from typing import List, Dict
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import matplotlib.ticker as ticker

PALETTE = {"fitness":"#00d4ff","runtime":"#ff6b6b","comparisons":"#ffd166",
           "temperature":"#a78bfa","grid":"#2a2a3e","bg":"#0d0d1a","text":"#e0e0f0"}
MUTATION_COLORS = ["#ff6b6b","#ffd166","#06d6a0","#118ab2","#a78bfa"]

def _fig_to_b64(fig):
    buf = io.BytesIO()
    fig.savefig(buf, format="png", bbox_inches="tight", dpi=120)
    buf.seek(0)
    encoded = base64.b64encode(buf.read()).decode("utf-8")
    plt.close(fig)
    return encoded

def _style_axes(ax, title, xlabel, ylabel):
    ax.set_facecolor(PALETTE["bg"])
    ax.set_title(title, color=PALETTE["text"], fontsize=13, fontweight="bold", pad=10)
    ax.set_xlabel(xlabel, color=PALETTE["text"], fontsize=10)
    ax.set_ylabel(ylabel, color=PALETTE["text"], fontsize=10)
    ax.tick_params(colors=PALETTE["text"], labelsize=8)
    ax.spines[:].set_color("#3a3a5c")
    ax.grid(True, color=PALETTE["grid"], linewidth=0.5, linestyle="--", alpha=0.7)

class Plotter:
    @staticmethod
    def plot_fitness_over_generations(fitness_history):
        fig, ax = plt.subplots(figsize=(8, 3.5))
        fig.patch.set_facecolor(PALETTE["bg"])
        iters = list(range(len(fitness_history)))
        ax.plot(iters, fitness_history, color=PALETTE["fitness"], linewidth=1.5)
        ax.fill_between(iters, fitness_history, alpha=0.15, color=PALETTE["fitness"])
        _style_axes(ax, "Fitness Score vs Generation", "Generation", "Fitness (0-1)")
        return _fig_to_b64(fig)

    @staticmethod
    def plot_runtime_over_generations(runtime_history):
        fig, ax = plt.subplots(figsize=(8, 3.5))
        fig.patch.set_facecolor(PALETTE["bg"])
        iters = list(range(len(runtime_history)))
        ax.plot(iters, runtime_history, color=PALETTE["runtime"], linewidth=1.5)
        ax.fill_between(iters, runtime_history, alpha=0.15, color=PALETTE["runtime"])
        _style_axes(ax, "Execution Time vs Generation", "Generation", "Runtime (ms)")
        return _fig_to_b64(fig)

    @staticmethod
    def plot_mutation_effectiveness(mutation_summary):
        fig, ax = plt.subplots(figsize=(7, 3.5))
        fig.patch.set_facecolor(PALETTE["bg"])
        names = [m["name"].replace("_"," ") for m in mutation_summary]
        rates = [m["success_rate"] for m in mutation_summary]
        bars = ax.barh(names, rates, color=MUTATION_COLORS[:len(names)], alpha=0.85, height=0.55)
        for bar, rate in zip(bars, rates):
            ax.text(bar.get_width()+0.5, bar.get_y()+bar.get_height()/2,
                f"{rate:.1f}%", va="center", color=PALETTE["text"], fontsize=8)
        ax.set_xlim(0, max(rates+[10])*1.25)
        _style_axes(ax, "Mutation Operator Success Rate", "Success Rate (%)", "")
        return _fig_to_b64(fig)

    @staticmethod
    def plot_comparisons_over_generations(comparisons_history):
        fig, ax = plt.subplots(figsize=(8, 3.5))
        fig.patch.set_facecolor(PALETTE["bg"])
        iters = list(range(len(comparisons_history)))
        ax.plot(iters, comparisons_history, color=PALETTE["comparisons"], linewidth=1.5)
        ax.fill_between(iters, comparisons_history, alpha=0.12, color=PALETTE["comparisons"])
        ax.yaxis.set_major_formatter(ticker.FuncFormatter(lambda x,_: f"{int(x):,}"))
        _style_axes(ax, "Comparison Count vs Generation", "Generation", "Comparisons")
        return _fig_to_b64(fig)

    @staticmethod
    def plot_temperature_schedule(temperature_history):
        if not temperature_history: return ""
        fig, ax = plt.subplots(figsize=(8, 3))
        fig.patch.set_facecolor(PALETTE["bg"])
        ax.semilogy(range(len(temperature_history)), temperature_history, color=PALETTE["temperature"], linewidth=1.5)
        _style_axes(ax, "SA Temperature Schedule", "Iteration", "Temperature (log)")
        return _fig_to_b64(fig)

    @staticmethod
    def build_dashboard(fitness_history, runtime_history, comparisons_history, mutation_summary, temperature_history=None):
        charts = {
            "fitness": Plotter.plot_fitness_over_generations(fitness_history),
            "runtime": Plotter.plot_runtime_over_generations(runtime_history),
            "comparisons": Plotter.plot_comparisons_over_generations(comparisons_history),
            "mutations": Plotter.plot_mutation_effectiveness(mutation_summary),
        }
        if temperature_history:
            charts["temperature"] = Plotter.plot_temperature_schedule(temperature_history)
        return charts
