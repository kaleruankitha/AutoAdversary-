from __future__ import annotations
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import time
from typing import List
from flask import Flask, render_template, request, jsonify
from config import (CONFIG_MAP, optimizer_cfg, fitness_cfg, ALGORITHM_CHOICES,
    OPTIMIZATION_STRATEGIES, PIVOT_STRATEGIES, DEFAULT_INPUT_SIZE, MAX_INPUT_SIZE, MIN_INPUT_SIZE)
from algorithms import QuickSorter, MergeSorter, BST, HeapOps
from optimizer import MutationEngine, fitness_score, HillClimber, SimulatedAnnealer
from optimizer.fitness import FitnessBreakdown
from metrics.runtime import measure_runtime
from utils.input_generator import InputGenerator
from visualization.plotter import Plotter

def create_app(config_name="development"):
    app = Flask(__name__)
    app.config.from_object(CONFIG_MAP.get(config_name, CONFIG_MAP["default"]))

    @app.template_filter("format_number")
    def format_number(value):
        return f"{int(value):,}"

    def _evaluate(algorithm, pivot, data):
        runtime_ms = 0.0
        comparisons = 0
        imbalance = 0
        recursion_depth = 0
        try:
            if algorithm == "quicksort":
                sorter = QuickSorter(pivot_strategy=pivot)
                tr = measure_runtime(sorter.sort, data)
                runtime_ms = tr.elapsed_ms
                comparisons = tr.return_value.comparisons
                recursion_depth = tr.return_value.max_recursion_depth
            elif algorithm == "mergesort":
                sorter = MergeSorter()
                tr = measure_runtime(sorter.sort, data)
                runtime_ms = tr.elapsed_ms
                comparisons = tr.return_value.comparisons
                recursion_depth = tr.return_value.max_recursion_depth
            elif algorithm == "bst":
                bst = BST()
                tr = measure_runtime(bst.insert_sequence, data)
                runtime_ms = tr.elapsed_ms
                comparisons = tr.return_value.comparisons
                imbalance = tr.return_value.structural_imbalance
                recursion_depth = tr.return_value.height
            elif algorithm == "heap":
                heap = HeapOps()
                tr = measure_runtime(heap.run_sequence, data)
                runtime_ms = tr.elapsed_ms
                comparisons = tr.return_value.comparisons
        except RecursionError:
            runtime_ms = fitness_cfg.max_runtime_ms
            recursion_depth = fitness_cfg.max_recursion_depth
            comparisons = fitness_cfg.max_comparisons
        return fitness_score(runtime_ms, comparisons, imbalance, recursion_depth)

    @app.route("/")
    def index():
        return render_template("index.html", algorithms=ALGORITHM_CHOICES,
            strategies=OPTIMIZATION_STRATEGIES, pivots=PIVOT_STRATEGIES,
            default_size=DEFAULT_INPUT_SIZE, max_size=MAX_INPUT_SIZE, min_size=MIN_INPUT_SIZE)

    @app.route("/run", methods=["POST"])
    def run():
        try:
            algorithm  = request.form.get("algorithm", "quicksort").strip()
            strategy   = request.form.get("strategy", "hill_climbing").strip()
            pivot      = request.form.get("pivot", "last").strip()
            input_size = int(request.form.get("input_size", DEFAULT_INPUT_SIZE))
            init_strat = request.form.get("init_strategy", "random_uniform").strip()
            if algorithm not in ALGORITHM_CHOICES:
                raise ValueError(f"Invalid algorithm: {algorithm}")
            if strategy not in OPTIMIZATION_STRATEGIES:
                raise ValueError(f"Invalid strategy: {strategy}")
            if not (MIN_INPUT_SIZE <= input_size <= MAX_INPUT_SIZE):
                raise ValueError(f"Input size must be {MIN_INPUT_SIZE}-{MAX_INPUT_SIZE}")
        except (ValueError, TypeError) as exc:
            return render_template("index.html", error=str(exc), algorithms=ALGORITHM_CHOICES,
                strategies=OPTIMIZATION_STRATEGIES, pivots=PIVOT_STRATEGIES,
                default_size=DEFAULT_INPUT_SIZE, max_size=MAX_INPUT_SIZE, min_size=MIN_INPUT_SIZE)
        gen = InputGenerator()
        initial = gen.generate(input_size, strategy=init_strat)
        baseline_fb = _evaluate(algorithm, pivot, initial)
        eval_fn = lambda arr: _evaluate(algorithm, pivot, arr)
        wall_start = time.perf_counter()
        temperature_history = []
        if strategy == "hill_climbing":
            opt = HillClimber(eval_fn=eval_fn)
            opt_result = opt.run(initial)
            mutation_summary = opt.engine.summary()
        else:
            opt = SimulatedAnnealer(eval_fn=eval_fn)
            opt_result = opt.run(initial)
            mutation_summary = opt.engine.summary()
            temperature_history = getattr(opt_result, "temperature_history", [])
        wall_elapsed = (time.perf_counter() - wall_start) * 1000
        best_fb = _evaluate(algorithm, pivot, opt_result.best_input)
        charts = Plotter.build_dashboard(
            fitness_history=opt_result.fitness_history,
            runtime_history=opt_result.runtime_history,
            comparisons_history=opt_result.comparisons_history,
            mutation_summary=mutation_summary,
            temperature_history=temperature_history or None)
        improvement_pct = ((best_fb.raw_runtime_ms - baseline_fb.raw_runtime_ms)
            / max(baseline_fb.raw_runtime_ms, 1e-9) * 100)
        context = dict(
            algorithm=algorithm, strategy=strategy, pivot=pivot,
            input_size=input_size, init_strategy=init_strat,
            baseline_fitness=round(baseline_fb.total, 4), best_fitness=round(best_fb.total, 4),
            baseline_runtime=round(baseline_fb.raw_runtime_ms, 3), best_runtime=round(best_fb.raw_runtime_ms, 3),
            baseline_comparisons=baseline_fb.raw_comparisons, best_comparisons=best_fb.raw_comparisons,
            baseline_imbalance=baseline_fb.raw_imbalance, best_imbalance=best_fb.raw_imbalance,
            improvement_pct=round(improvement_pct, 1), iterations=opt_result.iterations_run,
            wall_elapsed_ms=round(wall_elapsed, 1),
            stagnation_events=getattr(opt_result, "stagnation_events", 0),
            accepted_worse=getattr(opt_result, "accepted_worse", 0),
            restarts=getattr(opt_result, "restarts", 0),
            best_input_preview=opt_result.best_input[:40], best_input_len=len(opt_result.best_input),
            mutation_summary=mutation_summary, charts=charts)
        return render_template("results.html", **context)

    @app.route("/api/ping")
    def ping():
        return jsonify({"status": "ok", "service": "AutoAdversary++"})

    return app

if __name__ == "__main__":
    flask_app = create_app("development")
    flask_app.run(host="0.0.0.0", port=5000, debug=True)
