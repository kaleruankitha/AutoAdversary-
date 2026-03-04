# AutoAdversary++ Complete Setup Script
# Run: powershell -ExecutionPolicy Bypass -File setup_autoadversary.ps1

Write-Host "AutoAdversary++ Setup Starting..." -ForegroundColor Cyan

# Clean and create folders
Remove-Item -Recurse -Force "algorithms","optimizer","metrics","visualization","utils","templates","static","__pycache__" -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path "algorithms","optimizer","metrics","visualization","utils","templates","static" | Out-Null
Write-Host "Folders created." -ForegroundColor Green

# ============================================================
# config.py
# ============================================================
Set-Content "config.py" @'
from dataclasses import dataclass
from typing import Dict, List

@dataclass
class OptimizerConfig:
    max_iterations: int = 300
    stagnation_threshold: int = 25
    stagnation_intensity_boost: float = 1.5
    sa_initial_temp: float = 100.0
    sa_cooling_rate: float = 0.97
    sa_min_temp: float = 1e-3
    sa_restarts: int = 2

@dataclass
class MutationConfig:
    base_mutation_count: int = 3
    max_mutation_count: int = 10
    duplicate_inject_fraction: float = 0.15

@dataclass
class FitnessConfig:
    runtime_weight: float = 0.50
    comparisons_weight: float = 0.30
    imbalance_weight: float = 0.10
    recursion_depth_weight: float = 0.10
    max_runtime_ms: float = 5000.0
    max_comparisons: int = 2000000
    max_imbalance: int = 10000
    max_recursion_depth: int = 10000

PIVOT_STRATEGIES = ["first", "last", "random", "median_of_three"]
ALGORITHM_CHOICES = ["quicksort", "mergesort", "bst", "heap"]
OPTIMIZATION_STRATEGIES = ["hill_climbing", "simulated_annealing"]
DEFAULT_INPUT_SIZE = 512
MAX_INPUT_SIZE = 5000
MIN_INPUT_SIZE = 8
INPUT_RANGE_LOW = 0
INPUT_RANGE_HIGH = 10000

class AppConfig:
    SECRET_KEY = "autoadversary-secret-2024"
    DEBUG = False

class DevelopmentConfig(AppConfig):
    DEBUG = True

class ProductionConfig(AppConfig):
    DEBUG = False

CONFIG_MAP = {"development": DevelopmentConfig, "production": ProductionConfig, "default": DevelopmentConfig}
optimizer_cfg = OptimizerConfig()
mutation_cfg = MutationConfig()
fitness_cfg = FitnessConfig()
'@

# ============================================================
# app.py
# ============================================================
Set-Content "app.py" @'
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
'@

# ============================================================
# algorithms/
# ============================================================
Set-Content "algorithms\__init__.py" @'
from algorithms.quicksort import QuickSorter
from algorithms.mergesort import MergeSorter
from algorithms.bst import BST
from algorithms.heap_ops import HeapOps
__all__ = ["QuickSorter", "MergeSorter", "BST", "HeapOps"]
'@

Set-Content "algorithms\quicksort.py" @'
import random, sys
from dataclasses import dataclass
from typing import List

@dataclass
class QuickSortResult:
    sorted_array: List[int]
    comparisons: int
    recursion_depth: int
    max_recursion_depth: int

class QuickSorter:
    def __init__(self, pivot_strategy="last"):
        if pivot_strategy not in ("first","last","random","median_of_three"):
            raise ValueError(f"Unknown pivot strategy: {pivot_strategy!r}")
        self.pivot_strategy = pivot_strategy

    def sort(self, data):
        arr = data[:]
        self._comparisons = 0
        self._max_depth = 0
        old_limit = sys.getrecursionlimit()
        sys.setrecursionlimit(max(old_limit, len(arr) + 500))
        try:
            self._quicksort(arr, 0, len(arr) - 1, depth=0)
        finally:
            sys.setrecursionlimit(old_limit)
        return QuickSortResult(sorted_array=arr, comparisons=self._comparisons,
            recursion_depth=self._max_depth, max_recursion_depth=self._max_depth)

    def _choose_pivot(self, arr, low, high):
        if self.pivot_strategy == "first": return low
        if self.pivot_strategy == "last": return high
        if self.pivot_strategy == "random": return random.randint(low, high)
        mid = (low + high) // 2
        triple = sorted([(arr[low],low),(arr[mid],mid),(arr[high],high)])
        return triple[1][1]

    def _partition(self, arr, low, high):
        pivot_idx = self._choose_pivot(arr, low, high)
        arr[pivot_idx], arr[high] = arr[high], arr[pivot_idx]
        pivot_val = arr[high]
        store = low
        for j in range(low, high):
            self._comparisons += 1
            if arr[j] <= pivot_val:
                arr[store], arr[j] = arr[j], arr[store]
                store += 1
        arr[store], arr[high] = arr[high], arr[store]
        return store

    def _quicksort(self, arr, low, high, depth):
        self._max_depth = max(self._max_depth, depth)
        if low < high:
            pivot = self._partition(arr, low, high)
            self._quicksort(arr, low, pivot - 1, depth + 1)
            self._quicksort(arr, pivot + 1, high, depth + 1)
'@

Set-Content "algorithms\mergesort.py" @'
import sys
from dataclasses import dataclass
from typing import List

@dataclass
class MergeSortResult:
    sorted_array: List[int]
    comparisons: int
    recursion_depth: int
    max_recursion_depth: int

class MergeSorter:
    def sort(self, data):
        arr = data[:]
        self._comparisons = 0
        self._max_depth = 0
        old_limit = sys.getrecursionlimit()
        sys.setrecursionlimit(max(old_limit, len(arr) * 2 + 500))
        try:
            self._mergesort(arr, 0, len(arr) - 1, depth=0)
        finally:
            sys.setrecursionlimit(old_limit)
        return MergeSortResult(sorted_array=arr, comparisons=self._comparisons,
            recursion_depth=self._max_depth, max_recursion_depth=self._max_depth)

    def _mergesort(self, arr, left, right, depth):
        self._max_depth = max(self._max_depth, depth)
        if left >= right: return
        mid = (left + right) // 2
        self._mergesort(arr, left, mid, depth + 1)
        self._mergesort(arr, mid + 1, right, depth + 1)
        self._merge(arr, left, mid, right)

    def _merge(self, arr, left, mid, right):
        lp = arr[left:mid+1]
        rp = arr[mid+1:right+1]
        i = j = 0
        k = left
        while i < len(lp) and j < len(rp):
            self._comparisons += 1
            if lp[i] <= rp[j]: arr[k] = lp[i]; i += 1
            else: arr[k] = rp[j]; j += 1
            k += 1
        while i < len(lp): arr[k] = lp[i]; i += 1; k += 1
        while j < len(rp): arr[k] = rp[j]; j += 1; k += 1
'@

Set-Content "algorithms\bst.py" @'
from dataclasses import dataclass
from typing import List, Optional

class _Node:
    __slots__ = ("key","left","right")
    def __init__(self, key):
        self.key = key; self.left = None; self.right = None

@dataclass
class BSTResult:
    comparisons: int
    height: int
    structural_imbalance: int
    node_count: int

class BST:
    def __init__(self):
        self._root = None; self._comparisons = 0; self._node_count = 0

    def insert_sequence(self, keys):
        self._root = None; self._comparisons = 0; self._node_count = 0
        for k in keys: self._insert(k)
        return BSTResult(comparisons=self._comparisons, height=self._height(self._root),
            structural_imbalance=self._max_imbalance(self._root), node_count=self._node_count)

    def _insert(self, key):
        if self._root is None: self._root = _Node(key); self._node_count += 1; return
        current = self._root
        while True:
            self._comparisons += 1
            if key < current.key:
                if current.left is None: current.left = _Node(key); self._node_count += 1; return
                current = current.left
            else:
                if current.right is None: current.right = _Node(key); self._node_count += 1; return
                current = current.right

    def _height(self, node):
        if node is None: return 0
        return 1 + max(self._height(node.left), self._height(node.right))

    def _max_imbalance(self, node):
        if node is None: return 0
        return max(abs(self._height(node.left) - self._height(node.right)),
            self._max_imbalance(node.left), self._max_imbalance(node.right))
'@

Set-Content "algorithms\heap_ops.py" @'
from dataclasses import dataclass
from typing import List

@dataclass
class HeapResult:
    comparisons: int
    max_heap_size: int
    final_heap_size: int

class HeapOps:
    def __init__(self):
        self._heap = []; self._comparisons = 0; self._max_size = 0

    def run_sequence(self, data, extract_all=True):
        self._heap = []; self._comparisons = 0; self._max_size = 0
        for val in data: self._push(val)
        if extract_all:
            while self._heap: self._pop()
        return HeapResult(comparisons=self._comparisons, max_heap_size=self._max_size, final_heap_size=len(self._heap))

    def _push(self, val):
        self._heap.append(val)
        self._max_size = max(self._max_size, len(self._heap))
        self._sift_up(len(self._heap) - 1)

    def _pop(self):
        if len(self._heap) == 1: return self._heap.pop()
        root = self._heap[0]; self._heap[0] = self._heap.pop(); self._sift_down(0); return root

    def _sift_up(self, idx):
        while idx > 0:
            parent = (idx - 1) // 2; self._comparisons += 1
            if self._heap[idx] < self._heap[parent]:
                self._heap[idx], self._heap[parent] = self._heap[parent], self._heap[idx]; idx = parent
            else: break

    def _sift_down(self, idx):
        n = len(self._heap)
        while True:
            smallest = idx; left = 2*idx+1; right = 2*idx+2
            if left < n:
                self._comparisons += 1
                if self._heap[left] < self._heap[smallest]: smallest = left
            if right < n:
                self._comparisons += 1
                if self._heap[right] < self._heap[smallest]: smallest = right
            if smallest != idx:
                self._heap[idx], self._heap[smallest] = self._heap[smallest], self._heap[idx]; idx = smallest
            else: break
'@

# ============================================================
# optimizer/
# ============================================================
Set-Content "optimizer\__init__.py" @'
from optimizer.mutation_engine import MutationEngine
from optimizer.fitness import fitness_score
from optimizer.hill_climbing import HillClimber
from optimizer.simulated_annealing import SimulatedAnnealer
__all__ = ["MutationEngine", "fitness_score", "HillClimber", "SimulatedAnnealer"]
'@

Set-Content "optimizer\fitness.py" @'
from dataclasses import dataclass
from config import fitness_cfg

@dataclass
class FitnessBreakdown:
    total: float
    runtime_contribution: float
    comparisons_contribution: float
    imbalance_contribution: float
    depth_contribution: float
    raw_runtime_ms: float
    raw_comparisons: int
    raw_imbalance: int
    raw_recursion_depth: int

def fitness_score(runtime_ms, comparisons, imbalance, recursion_depth):
    cfg = fitness_cfg
    r_norm  = min(runtime_ms      / cfg.max_runtime_ms,     1.0)
    c_norm  = min(comparisons     / cfg.max_comparisons,     1.0)
    i_norm  = min(imbalance       / cfg.max_imbalance,       1.0)
    d_norm  = min(recursion_depth / cfg.max_recursion_depth, 1.0)
    r_contrib = cfg.runtime_weight         * r_norm
    c_contrib = cfg.comparisons_weight     * c_norm
    i_contrib = cfg.imbalance_weight       * i_norm
    d_contrib = cfg.recursion_depth_weight * d_norm
    total = r_contrib + c_contrib + i_contrib + d_contrib
    return FitnessBreakdown(total=round(total,6),
        runtime_contribution=round(r_contrib,6), comparisons_contribution=round(c_contrib,6),
        imbalance_contribution=round(i_contrib,6), depth_contribution=round(d_contrib,6),
        raw_runtime_ms=runtime_ms, raw_comparisons=comparisons,
        raw_imbalance=imbalance, raw_recursion_depth=recursion_depth)
'@

Set-Content "optimizer\mutation_engine.py" @'
import random
from dataclasses import dataclass
from typing import List, Dict, Tuple
from config import mutation_cfg, optimizer_cfg

MUTATION_OPS = ["random_swap","reverse_segment","inject_duplicates","partial_sort","entropy_modify"]

@dataclass
class MutationRecord:
    name: str
    attempts: int = 0
    successes: int = 0

    @property
    def success_rate(self):
        return self.successes / self.attempts if self.attempts else 0.0

class MutationEngine:
    def __init__(self, seed=None):
        self._rng = random.Random(seed)
        self._records = {op: MutationRecord(name=op) for op in MUTATION_OPS}
        self._mutation_count = mutation_cfg.base_mutation_count

    def mutate(self, arr):
        op = self._sample_operator()
        mutant = arr[:]
        getattr(self, f"_op_{op}")(mutant)
        return mutant, op

    def multi_mutate(self, arr):
        current = arr[:]
        ops_used = []
        for _ in range(self._mutation_count):
            current, op = self.mutate(current)
            ops_used.append(op)
        return current, ops_used

    def record_outcome(self, op, improved):
        rec = self._records[op]
        rec.attempts += 1
        if improved: rec.successes += 1

    def boost_intensity(self):
        self._mutation_count = min(
            int(self._mutation_count * optimizer_cfg.stagnation_intensity_boost),
            mutation_cfg.max_mutation_count)

    def reset_intensity(self):
        self._mutation_count = mutation_cfg.base_mutation_count

    def summary(self):
        return [{"name": r.name, "attempts": r.attempts, "successes": r.successes,
                 "success_rate": round(r.success_rate * 100, 1)} for r in self._records.values()]

    def _op_random_swap(self, arr):
        if len(arr) < 2: return
        i, j = self._rng.sample(range(len(arr)), 2)
        arr[i], arr[j] = arr[j], arr[i]

    def _op_reverse_segment(self, arr):
        n = len(arr)
        if n < 2: return
        i = self._rng.randint(0, n-2); j = self._rng.randint(i+1, n-1)
        arr[i:j+1] = arr[i:j+1][::-1]

    def _op_inject_duplicates(self, arr):
        n = len(arr)
        k = max(1, int(n * mutation_cfg.duplicate_inject_fraction))
        val = self._rng.choice(arr)
        for p in self._rng.sample(range(n), k): arr[p] = val

    def _op_partial_sort(self, arr):
        n = len(arr)
        if n < 2: return
        i = self._rng.randint(0, n-2); j = self._rng.randint(i+1, n-1)
        arr[i:j+1] = sorted(arr[i:j+1])

    def _op_entropy_modify(self, arr):
        n = len(arr)
        if n < 2: return
        i = self._rng.randint(0, n-2); j = self._rng.randint(i+1, n-1)
        lo = min(arr[i:j+1]); spread = max(1, (j-i)//4)
        for idx in range(i, j+1): arr[idx] = lo + self._rng.randint(0, spread)

    def _sample_operator(self):
        weights = [(self._records[op].successes + 1.0) / (self._records[op].attempts + 2.0) for op in MUTATION_OPS]
        return self._rng.choices(MUTATION_OPS, weights=weights, k=1)[0]
'@

Set-Content "optimizer\hill_climbing.py" @'
from dataclasses import dataclass, field
from typing import Callable, List
from optimizer.mutation_engine import MutationEngine
from config import optimizer_cfg

@dataclass
class HillClimbResult:
    best_input: List[int]
    best_fitness: float
    fitness_history: List[float] = field(default_factory=list)
    runtime_history: List[float] = field(default_factory=list)
    comparisons_history: List[int] = field(default_factory=list)
    mutation_log: List[str] = field(default_factory=list)
    iterations_run: int = 0
    stagnation_events: int = 0

class HillClimber:
    def __init__(self, eval_fn, seed=None):
        self.eval_fn = eval_fn
        self.engine = MutationEngine(seed=seed)

    def run(self, initial_input):
        current = initial_input[:]
        current_fb = self.eval_fn(current)
        current_fit = current_fb.total
        result = HillClimbResult(best_input=current[:], best_fitness=current_fit)
        result.fitness_history.append(current_fit)
        result.runtime_history.append(current_fb.raw_runtime_ms)
        result.comparisons_history.append(current_fb.raw_comparisons)
        stagnation = 0
        for i in range(optimizer_cfg.max_iterations):
            candidate, ops = self.engine.multi_mutate(current)
            fb = self.eval_fn(candidate)
            fit = fb.total
            improved = fit > current_fit
            for op in ops: self.engine.record_outcome(op, improved)
            if improved:
                current = candidate; current_fit = fit; stagnation = 0
                self.engine.reset_intensity()
                if fit > result.best_fitness:
                    result.best_fitness = fit; result.best_input = candidate[:]
            else:
                stagnation += 1
                if stagnation >= optimizer_cfg.stagnation_threshold:
                    self.engine.boost_intensity(); result.stagnation_events += 1; stagnation = 0
            result.fitness_history.append(current_fit)
            result.runtime_history.append(fb.raw_runtime_ms)
            result.comparisons_history.append(fb.raw_comparisons)
            result.mutation_log.extend(ops)
        result.iterations_run = optimizer_cfg.max_iterations
        return result
'@

Set-Content "optimizer\simulated_annealing.py" @'
import math, random
from dataclasses import dataclass, field
from typing import Callable, List
from optimizer.mutation_engine import MutationEngine
from config import optimizer_cfg

@dataclass
class SAResult:
    best_input: List[int]
    best_fitness: float
    fitness_history: List[float] = field(default_factory=list)
    runtime_history: List[float] = field(default_factory=list)
    comparisons_history: List[int] = field(default_factory=list)
    temperature_history: List[float] = field(default_factory=list)
    mutation_log: List[str] = field(default_factory=list)
    iterations_run: int = 0
    accepted_worse: int = 0
    restarts: int = 0

class SimulatedAnnealer:
    def __init__(self, eval_fn, seed=None):
        self.eval_fn = eval_fn
        self.engine = MutationEngine(seed=seed)
        self._rng = random.Random(seed)

    def run(self, initial_input):
        cfg = optimizer_cfg
        current = initial_input[:]
        current_fb = self.eval_fn(current)
        current_fit = current_fb.total
        best_input = current[:]
        best_fit = current_fit
        result = SAResult(best_input=best_input, best_fitness=best_fit)
        result.fitness_history.append(current_fit)
        result.runtime_history.append(current_fb.raw_runtime_ms)
        result.comparisons_history.append(current_fb.raw_comparisons)
        T = cfg.sa_initial_temp
        total_iters = 0
        while total_iters < cfg.max_iterations:
            while T > cfg.sa_min_temp and total_iters < cfg.max_iterations:
                candidate, ops = self.engine.multi_mutate(current)
                fb = self.eval_fn(candidate)
                fit = fb.total
                delta = fit - current_fit
                accept = delta > 0 or self._rng.random() < math.exp(delta / T)
                if accept:
                    improved = delta > 0
                    for op in ops: self.engine.record_outcome(op, improved)
                    current = candidate; current_fit = fit
                    if not improved: result.accepted_worse += 1
                    if fit > best_fit: best_fit = fit; best_input = candidate[:]
                result.fitness_history.append(current_fit)
                result.runtime_history.append(fb.raw_runtime_ms)
                result.comparisons_history.append(fb.raw_comparisons)
                result.temperature_history.append(T)
                result.mutation_log.extend(ops)
                T *= cfg.sa_cooling_rate
                total_iters += 1
            if result.restarts < cfg.sa_restarts and total_iters < cfg.max_iterations:
                current = best_input[:]; current_fit = best_fit
                T = cfg.sa_initial_temp * 0.4; result.restarts += 1
            else: break
        result.best_input = best_input; result.best_fitness = best_fit
        result.iterations_run = total_iters
        return result
'@

# ============================================================
# metrics/
# ============================================================
Set-Content "metrics\__init__.py" @'
from metrics.runtime import measure_runtime
from metrics.structural_imbalance import compute_imbalance
__all__ = ["measure_runtime", "compute_imbalance"]
'@

Set-Content "metrics\runtime.py" @'
import time
from dataclasses import dataclass
from typing import Any, Callable

@dataclass
class TimingResult:
    elapsed_ms: float
    elapsed_us: float
    return_value: Any

def measure_runtime(fn: Callable, *args, **kwargs) -> TimingResult:
    t0 = time.perf_counter()
    ret = fn(*args, **kwargs)
    t1 = time.perf_counter()
    elapsed_s = t1 - t0
    return TimingResult(elapsed_ms=elapsed_s*1000, elapsed_us=elapsed_s*1000000, return_value=ret)
'@

Set-Content "metrics\structural_imbalance.py" @'
import math
from dataclasses import dataclass

@dataclass
class ImbalanceStats:
    max_local_imbalance: int
    tree_height: int
    node_count: int
    height_ratio: float

def compute_imbalance(result, algorithm):
    if algorithm == "bst":
        max_imb = int(getattr(result, "structural_imbalance", 0))
        height = int(getattr(result, "height", 0))
        n = int(getattr(result, "node_count", 1))
        lb = math.log2(n+1) if n > 1 else 1.0
        return ImbalanceStats(max_local_imbalance=max_imb, tree_height=height, node_count=n, height_ratio=height/lb)
    return ImbalanceStats(max_local_imbalance=0, tree_height=0, node_count=0, height_ratio=1.0)
'@

Set-Content "metrics\recursion_depth.py" @'
def track_recursion_depth(fn):
    return fn
'@

Set-Content "metrics\comparison_counter.py" @'
import math
from dataclasses import dataclass

@dataclass
class ComparisonStats:
    raw_count: int
    normalised: float
    input_size: int

class ComparisonCounter:
    @staticmethod
    def extract(result):
        return int(getattr(result, "comparisons", 0))
'@

# ============================================================
# visualization/
# ============================================================
Set-Content "visualization\__init__.py" @'
from visualization.plotter import Plotter
__all__ = ["Plotter"]
'@

Set-Content "visualization\plotter.py" @'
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
'@

# ============================================================
# utils/
# ============================================================
Set-Content "utils\__init__.py" @'
from utils.input_generator import InputGenerator
__all__ = ["InputGenerator"]
'@

Set-Content "utils\input_generator.py" @'
import random
from config import INPUT_RANGE_LOW, INPUT_RANGE_HIGH

class InputGenerator:
    def __init__(self, seed=None):
        self._rng = random.Random(seed)

    def random_uniform(self, n):
        return [self._rng.randint(INPUT_RANGE_LOW, INPUT_RANGE_HIGH) for _ in range(n)]

    def sorted_asc(self, n):
        return list(range(INPUT_RANGE_LOW, INPUT_RANGE_LOW + n))

    def sorted_desc(self, n):
        return list(range(INPUT_RANGE_LOW + n - 1, INPUT_RANGE_LOW - 1, -1))

    def nearly_sorted(self, n, swap_fraction=0.05):
        arr = self.sorted_asc(n)
        k = max(1, int(n * swap_fraction))
        for _ in range(k):
            i, j = self._rng.sample(range(n), 2)
            arr[i], arr[j] = arr[j], arr[i]
        return arr

    def all_equal(self, n):
        return [self._rng.randint(INPUT_RANGE_LOW, INPUT_RANGE_HIGH)] * n

    def organ_pipe(self, n):
        half = n // 2
        return (list(range(half)) + list(range(half - 1 + (n % 2), -1, -1)))[:n]

    def generate(self, n, strategy="random_uniform"):
        dispatch = {
            "random_uniform": self.random_uniform, "sorted_asc": self.sorted_asc,
            "sorted_desc": self.sorted_desc, "nearly_sorted": self.nearly_sorted,
            "all_equal": self.all_equal, "organ_pipe": self.organ_pipe,
        }
        if strategy not in dispatch:
            raise ValueError(f"Unknown strategy: {strategy!r}")
        return dispatch[strategy](n)
'@

# ============================================================
# templates/
# ============================================================
Set-Content "templates\index.html" @'
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8"/>
  <meta name="viewport" content="width=device-width, initial-scale=1.0"/>
  <title>AutoAdversary++</title>
  <link rel="preconnect" href="https://fonts.googleapis.com">
  <link href="https://fonts.googleapis.com/css2?family=Share+Tech+Mono&family=Rajdhani:wght@300;500;700&display=swap" rel="stylesheet">
  <link rel="stylesheet" href="{{ url_for('static', filename='styles.css') }}">
</head>
<body>
  <div class="scanlines"></div>
  <header class="site-header">
    <div class="logo-block">
      <span class="logo-tag">&lt;SYSTEM/&gt;</span>
      <h1 class="logo-title">AutoAdversary<span class="pp">++</span></h1>
      <p class="logo-sub">Adaptive Adversarial Input Generator · Algorithm Stress Testing</p>
    </div>
    <nav class="status-bar">
      <span class="dot green"></span><span>ONLINE</span>
      <span class="sep">|</span>
      <span class="dot yellow"></span><span>OPTIMIZER READY</span>
    </nav>
  </header>
  <main class="main-container">
    {% if error %}<div class="alert-error"><span>⚠</span> {{ error }}</div>{% endif %}
    <section class="hero-panel">
      <div class="hero-text">
        <h2>Discover Worst-Case Inputs</h2>
        <p>AutoAdversary++ treats adversarial input generation as an optimisation problem. It mutates candidate inputs through hill-climbing or simulated annealing to <em>maximise execution time, comparison count, and structural degradation</em>.</p>
        <div class="formula-block"><code>fitness = w_r·norm(runtime) + w_c·norm(comparisons) + w_i·norm(imbalance) + w_d·norm(depth)</code></div>
      </div>
      <div class="hero-grid">
        <div class="stat-chip">QUICKSORT<br><small>O(n²) worst case</small></div>
        <div class="stat-chip">BST<br><small>Height → n</small></div>
        <div class="stat-chip">MERGESORT<br><small>Depth stress</small></div>
        <div class="stat-chip">HEAP<br><small>Sift-down chains</small></div>
      </div>
    </section>
    <section class="config-panel">
      <div class="panel-header"><span class="panel-tag">CONFIG</span><h3>Experiment Setup</h3></div>
      <form action="/run" method="POST" class="config-form" id="mainForm">
        <div class="form-grid">
          <div class="form-group">
            <label for="algorithm">Target Algorithm</label>
            <div class="select-wrap">
              <select id="algorithm" name="algorithm">
                {% for alg in algorithms %}<option value="{{ alg }}">{{ alg | upper }}</option>{% endfor %}
              </select>
            </div>
          </div>
          <div class="form-group">
            <label for="pivot">QuickSort Pivot Strategy</label>
            <div class="select-wrap">
              <select id="pivot" name="pivot">
                {% for p in pivots %}<option value="{{ p }}">{{ p.replace('_',' ') | title }}</option>{% endfor %}
              </select>
            </div>
          </div>
          <div class="form-group">
            <label for="strategy">Optimisation Strategy</label>
            <div class="select-wrap">
              <select id="strategy" name="strategy">
                {% for s in strategies %}<option value="{{ s }}">{{ s.replace('_',' ') | title }}</option>{% endfor %}
              </select>
            </div>
          </div>
          <div class="form-group">
            <label for="init_strategy">Initial Input Pattern</label>
            <div class="select-wrap">
              <select id="init_strategy" name="init_strategy">
                <option value="random_uniform">Random Uniform</option>
                <option value="sorted_asc">Sorted Ascending</option>
                <option value="sorted_desc">Sorted Descending</option>
                <option value="nearly_sorted">Nearly Sorted</option>
                <option value="all_equal">All Equal</option>
                <option value="organ_pipe">Organ Pipe</option>
              </select>
            </div>
          </div>
          <div class="form-group full-width">
            <label for="input_size">Input Size: <span id="sizeDisplay">{{ default_size }}</span></label>
            <input type="range" id="input_size" name="input_size"
              min="{{ min_size }}" max="{{ max_size }}" value="{{ default_size }}" step="8"
              oninput="document.getElementById('sizeDisplay').textContent=this.value">
            <div class="range-labels"><span>{{ min_size }}</span><span>{{ max_size }}</span></div>
          </div>
        </div>
        <button type="submit" class="run-btn" id="runBtn">
          <span>▶</span><span>LAUNCH ADVERSARIAL SEARCH</span>
        </button>
      </form>
    </section>
    <section class="info-grid">
      <div class="info-card"><h4>Hill Climbing</h4><p>Greedy best-first search. Detects stagnation and boosts mutation intensity automatically.</p></div>
      <div class="info-card"><h4>Simulated Annealing</h4><p>Probabilistic acceptance of worse solutions. Geometric cooling with restarts to escape local maxima.</p></div>
      <div class="info-card"><h4>Mutation Operators</h4><p>Five operators with adaptive Thompson-sampling selection based on empirical success rates.</p></div>
    </section>
  </main>
  <footer class="site-footer">AutoAdversary++ &nbsp;·&nbsp; Adversarial Algorithm Research Framework</footer>
  <script>
    const algSel = document.getElementById('algorithm');
    const pivotSel = document.getElementById('pivot');
    function togglePivot() { pivotSel.disabled = algSel.value !== 'quicksort'; }
    algSel.addEventListener('change', togglePivot);
    togglePivot();
  </script>
</body>
</html>
'@

Set-Content "templates\results.html" @'
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8"/>
  <meta name="viewport" content="width=device-width, initial-scale=1.0"/>
  <title>AutoAdversary++ | Results</title>
  <link rel="preconnect" href="https://fonts.googleapis.com">
  <link href="https://fonts.googleapis.com/css2?family=Share+Tech+Mono&family=Rajdhani:wght@300;500;700&display=swap" rel="stylesheet">
  <link rel="stylesheet" href="{{ url_for('static', filename='styles.css') }}">
</head>
<body>
  <div class="scanlines"></div>
  <header class="site-header">
    <div class="logo-block">
      <span class="logo-tag">&lt;RESULTS/&gt;</span>
      <h1 class="logo-title">AutoAdversary<span class="pp">++</span></h1>
      <p class="logo-sub">Search Complete · {{ algorithm | upper }} · {{ strategy.replace('_',' ') | title }}</p>
    </div>
    <nav class="status-bar">
      <span class="dot green"></span><span>COMPLETE</span>
      <span class="sep">|</span><span>{{ iterations }} iters · {{ wall_elapsed_ms }}ms</span>
    </nav>
  </header>
  <main class="main-container">
    <section class="summary-banner">
      <div class="banner-stat"><span class="stat-val">{{ improvement_pct }}%</span><span class="stat-label">Runtime Degradation</span></div>
      <div class="banner-stat"><span class="stat-val">{{ best_fitness }}</span><span class="stat-label">Best Fitness</span></div>
      <div class="banner-stat"><span class="stat-val">{{ best_runtime }} ms</span><span class="stat-label">Adversarial Runtime</span></div>
      <div class="banner-stat"><span class="stat-val">{{ best_comparisons | format_number }}</span><span class="stat-label">Comparisons</span></div>
    </section>
    <section class="results-section">
      <div class="panel-header"><span class="panel-tag">METRICS</span><h3>Baseline vs Adversarial</h3></div>
      <table class="metrics-table">
        <thead><tr><th>Metric</th><th>Baseline</th><th>Adversarial</th><th>Delta</th></tr></thead>
        <tbody>
          <tr><td>Fitness</td><td>{{ baseline_fitness }}</td><td class="highlight">{{ best_fitness }}</td><td class="pos">{{ "+%.4f"|format(best_fitness - baseline_fitness) }}</td></tr>
          <tr><td>Runtime (ms)</td><td>{{ baseline_runtime }}</td><td class="highlight">{{ best_runtime }}</td><td class="pos">{{ "+%.3f"|format(best_runtime - baseline_runtime) }}</td></tr>
          <tr><td>Comparisons</td><td>{{ baseline_comparisons }}</td><td class="highlight">{{ best_comparisons }}</td><td class="pos">{{ best_comparisons - baseline_comparisons }}</td></tr>
          <tr><td>Imbalance</td><td>{{ baseline_imbalance }}</td><td class="highlight">{{ best_imbalance }}</td><td>{{ best_imbalance - baseline_imbalance }}</td></tr>
        </tbody>
      </table>
    </section>
    <section class="results-section">
      <div class="panel-header"><span class="panel-tag">CHARTS</span><h3>Optimisation Trajectories</h3></div>
      <div class="charts-grid">
        {% if charts.fitness %}<div class="chart-card"><h4>Fitness vs Generation</h4><img src="data:image/png;base64,{{ charts.fitness }}" alt="fitness"/></div>{% endif %}
        {% if charts.runtime %}<div class="chart-card"><h4>Runtime vs Generation</h4><img src="data:image/png;base64,{{ charts.runtime }}" alt="runtime"/></div>{% endif %}
        {% if charts.comparisons %}<div class="chart-card"><h4>Comparisons vs Generation</h4><img src="data:image/png;base64,{{ charts.comparisons }}" alt="comparisons"/></div>{% endif %}
        {% if charts.mutations %}<div class="chart-card"><h4>Mutation Effectiveness</h4><img src="data:image/png;base64,{{ charts.mutations }}" alt="mutations"/></div>{% endif %}
        {% if charts.temperature %}<div class="chart-card"><h4>SA Temperature Schedule</h4><img src="data:image/png;base64,{{ charts.temperature }}" alt="temperature"/></div>{% endif %}
      </div>
    </section>
    <section class="results-section">
      <div class="panel-header"><span class="panel-tag">MUTATIONS</span><h3>Operator Breakdown</h3></div>
      <table class="metrics-table">
        <thead><tr><th>Operator</th><th>Attempts</th><th>Successes</th><th>Success Rate</th></tr></thead>
        <tbody>
          {% for m in mutation_summary %}
          <tr><td><code>{{ m.name }}</code></td><td>{{ m.attempts }}</td><td>{{ m.successes }}</td>
          <td><div class="rate-bar-wrap"><div class="rate-bar" style="width:{{ m.success_rate }}%"></div><span>{{ m.success_rate }}%</span></div></td></tr>
          {% endfor %}
        </tbody>
      </table>
    </section>
    <section class="results-section">
      <div class="panel-header"><span class="panel-tag">INPUT</span><h3>Adversarial Input Preview (first 40 / {{ best_input_len }})</h3></div>
      <div class="input-preview">
        {% for v in best_input_preview %}<span class="input-token">{{ v }}</span>{% endfor %}
        {% if best_input_len > 40 %}<span class="input-ellipsis">… {{ best_input_len - 40 }} more</span>{% endif %}
      </div>
    </section>
    <div class="back-btn-wrap"><a href="/" class="run-btn back-btn"><span>◀</span><span>NEW EXPERIMENT</span></a></div>
  </main>
  <footer class="site-footer">AutoAdversary++ · Adversarial Algorithm Research Framework</footer>
</body>
</html>
'@

# ============================================================
# static/styles.css
# ============================================================
Set-Content "static\styles.css" @'
:root {
  --bg:#080810; --bg-panel:#0d0d1e; --bg-card:#111128; --border:#1e1e40; --border-hi:#2a2a5a;
  --accent:#00d4ff; --accent2:#06ffa5; --accent3:#ff6b6b; --warn:#ffd166;
  --text:#d0d0e8; --text-dim:#6060a0; --text-mono:#a0e8ff;
  --font-mono:"Share Tech Mono",monospace; --font-display:"Rajdhani",sans-serif;
  --radius:4px; --glow:0 0 18px rgba(0,212,255,0.18); --glow-strong:0 0 28px rgba(0,212,255,0.35);
}
*,*::before,*::after{box-sizing:border-box;margin:0;padding:0}
body{background:var(--bg);color:var(--text);font-family:var(--font-display);font-weight:300;font-size:16px;min-height:100vh;overflow-x:hidden}
.scanlines{pointer-events:none;position:fixed;inset:0;z-index:100;background:repeating-linear-gradient(0deg,transparent,transparent 2px,rgba(0,0,0,0.04) 2px,rgba(0,0,0,0.04) 4px)}
.site-header{display:flex;align-items:center;justify-content:space-between;padding:1.2rem 2.5rem;border-bottom:1px solid var(--border);background:linear-gradient(90deg,#0a0a20 60%,#0d0d2a);position:sticky;top:0;z-index:50}
.logo-tag{font-family:var(--font-mono);font-size:0.65rem;color:var(--accent2);letter-spacing:0.15em;display:block;margin-bottom:0.15rem}
.logo-title{font-family:var(--font-display);font-weight:700;font-size:1.8rem;letter-spacing:0.04em;color:#fff;line-height:1}
.logo-title .pp{color:var(--accent);text-shadow:var(--glow-strong)}
.logo-sub{font-family:var(--font-mono);font-size:0.65rem;color:var(--text-dim);margin-top:0.2rem;letter-spacing:0.1em}
.status-bar{display:flex;align-items:center;gap:0.5rem;font-family:var(--font-mono);font-size:0.7rem;color:var(--text-dim)}
.dot{width:7px;height:7px;border-radius:50%;display:inline-block}
.dot.green{background:var(--accent2);box-shadow:0 0 8px var(--accent2);animation:pulse 2s infinite}
.dot.yellow{background:var(--warn);box-shadow:0 0 8px var(--warn);animation:pulse 2.5s infinite}
@keyframes pulse{0%,100%{opacity:1}50%{opacity:0.4}}
.sep{color:var(--border-hi);margin:0 0.3rem}
.main-container{max-width:1100px;margin:0 auto;padding:2.5rem 2rem 4rem;display:flex;flex-direction:column;gap:2.5rem}
.alert-error{background:rgba(255,107,107,0.12);border:1px solid var(--accent3);border-radius:var(--radius);padding:0.8rem 1.2rem;color:var(--accent3);font-family:var(--font-mono);font-size:0.85rem}
.hero-panel{display:grid;grid-template-columns:1fr auto;gap:2rem;align-items:start}
.hero-text h2{font-weight:700;font-size:1.9rem;color:#fff;margin-bottom:0.8rem}
.hero-text p{color:var(--text-dim);font-size:0.95rem;line-height:1.7;max-width:580px}
.hero-text em{color:var(--accent);font-style:normal}
.formula-block{margin-top:1.2rem;padding:0.8rem 1rem;background:var(--bg-card);border-left:3px solid var(--accent);border-radius:0 var(--radius) var(--radius) 0;font-family:var(--font-mono);font-size:0.75rem;color:var(--text-mono);overflow-x:auto}
.hero-grid{display:grid;grid-template-columns:1fr 1fr;gap:0.6rem}
.stat-chip{background:var(--bg-card);border:1px solid var(--border);border-radius:var(--radius);padding:0.7rem 1rem;font-family:var(--font-mono);font-size:0.7rem;color:var(--accent);letter-spacing:0.1em;text-align:center;line-height:1.6}
.stat-chip small{color:var(--text-dim);font-size:0.62rem}
.panel-header{display:flex;align-items:center;gap:0.8rem;margin-bottom:1.2rem}
.panel-tag{font-family:var(--font-mono);font-size:0.6rem;letter-spacing:0.2em;color:var(--accent2);background:rgba(6,255,165,0.1);padding:0.15rem 0.5rem;border-radius:2px;border:1px solid rgba(6,255,165,0.3)}
.panel-header h3{font-size:1.1rem;font-weight:500;color:#fff}
.config-panel,.results-section{background:var(--bg-panel);border:1px solid var(--border);border-radius:6px;padding:1.8rem 2rem}
.form-grid{display:grid;grid-template-columns:1fr 1fr;gap:1.2rem 2rem;margin-bottom:1.8rem}
.full-width{grid-column:1/-1}
.form-group label{display:block;font-family:var(--font-mono);font-size:0.7rem;letter-spacing:0.12em;color:var(--text-dim);margin-bottom:0.5rem;text-transform:uppercase}
.select-wrap{position:relative}
.select-wrap::after{content:"▾";position:absolute;right:0.8rem;top:50%;transform:translateY(-50%);color:var(--accent);pointer-events:none;font-size:0.75rem}
select{width:100%;background:var(--bg-card);border:1px solid var(--border-hi);border-radius:var(--radius);color:var(--text);font-family:var(--font-mono);font-size:0.82rem;padding:0.6rem 2rem 0.6rem 0.8rem;appearance:none;cursor:pointer;transition:border-color 0.2s}
select:focus{outline:none;border-color:var(--accent);box-shadow:var(--glow)}
select:disabled{opacity:0.4;cursor:not-allowed}
input[type="range"]{width:100%;appearance:none;height:4px;border-radius:2px;background:linear-gradient(90deg,var(--accent) 0%,var(--border-hi) 100%);cursor:pointer;margin-top:0.3rem}
input[type="range"]::-webkit-slider-thumb{appearance:none;width:16px;height:16px;border-radius:50%;background:var(--accent);box-shadow:var(--glow-strong);cursor:pointer}
.range-labels{display:flex;justify-content:space-between;font-family:var(--font-mono);font-size:0.62rem;color:var(--text-dim);margin-top:0.3rem}
.run-btn{display:inline-flex;align-items:center;gap:0.7rem;background:linear-gradient(135deg,#003a5c,#001a3a);border:1px solid var(--accent);border-radius:var(--radius);color:var(--accent);font-family:var(--font-mono);font-size:0.82rem;letter-spacing:0.18em;padding:0.85rem 2.2rem;cursor:pointer;transition:all 0.25s;text-decoration:none;box-shadow:var(--glow)}
.run-btn:hover{background:linear-gradient(135deg,#004f80,#002050);box-shadow:var(--glow-strong);transform:translateY(-1px)}
.info-grid{display:grid;grid-template-columns:repeat(3,1fr);gap:1rem}
.info-card{background:var(--bg-panel);border:1px solid var(--border);border-radius:6px;padding:1.2rem 1.4rem}
.info-card h4{font-weight:700;font-size:0.9rem;color:var(--accent);margin-bottom:0.6rem}
.info-card p{font-size:0.82rem;color:var(--text-dim);line-height:1.65}
.summary-banner{display:grid;grid-template-columns:repeat(4,1fr);border:1px solid rgba(6,255,165,0.4);border-radius:6px;overflow:hidden}
.banner-stat{padding:1.4rem 1.2rem;text-align:center;border-right:1px solid var(--border);background:var(--bg-panel);display:flex;flex-direction:column;gap:0.3rem}
.banner-stat:last-child{border-right:none}
.stat-val{font-family:var(--font-mono);font-size:1.6rem;color:var(--accent2);font-weight:bold;text-shadow:0 0 15px rgba(6,255,165,0.4)}
.stat-label{font-size:0.7rem;font-family:var(--font-mono);color:var(--text-dim);letter-spacing:0.1em;text-transform:uppercase}
.metrics-table{width:100%;border-collapse:collapse;font-size:0.88rem}
.metrics-table th{background:rgba(0,212,255,0.06);color:var(--accent);font-family:var(--font-mono);font-size:0.68rem;letter-spacing:0.12em;text-transform:uppercase;padding:0.7rem 0.9rem;text-align:left;border-bottom:1px solid var(--border)}
.metrics-table td{padding:0.65rem 0.9rem;border-bottom:1px solid var(--border);color:var(--text);font-family:var(--font-mono);font-size:0.82rem}
.metrics-table tr:last-child td{border-bottom:none}
.highlight{color:var(--accent2)!important;font-weight:bold}
.pos{color:var(--accent3)!important}
.charts-grid{display:grid;grid-template-columns:1fr 1fr;gap:1.2rem}
.chart-card{background:var(--bg-card);border:1px solid var(--border);border-radius:var(--radius);padding:1rem}
.chart-card h4{font-family:var(--font-mono);font-size:0.68rem;color:var(--text-dim);letter-spacing:0.1em;text-transform:uppercase;margin-bottom:0.6rem}
.chart-card img{width:100%;border-radius:3px;display:block}
.rate-bar-wrap{display:flex;align-items:center;gap:0.6rem}
.rate-bar{height:6px;background:linear-gradient(90deg,var(--accent2),var(--accent));border-radius:3px;min-width:2px;max-width:120px}
.input-preview{display:flex;flex-wrap:wrap;gap:0.4rem;font-family:var(--font-mono)}
.input-token{background:var(--bg-card);border:1px solid var(--border);border-radius:3px;padding:0.2rem 0.45rem;font-size:0.72rem;color:var(--accent)}
.input-ellipsis{font-size:0.72rem;color:var(--text-dim);align-self:center}
.back-btn-wrap{display:flex}
.back-btn{color:var(--text-dim);border-color:var(--border-hi)}
.back-btn:hover{color:var(--accent);border-color:var(--accent)}
.site-footer{text-align:center;padding:1.5rem;border-top:1px solid var(--border);font-family:var(--font-mono);font-size:0.65rem;color:var(--text-dim);letter-spacing:0.1em}
@media(max-width:768px){.hero-panel,.form-grid,.info-grid,.charts-grid{grid-template-columns:1fr}.summary-banner{grid-template-columns:1fr 1fr}.site-header{flex-direction:column;gap:0.8rem}.main-container{padding:1.5rem 1rem 3rem}}
'@

Write-Host ""
Write-Host "All files written!" -ForegroundColor Green
Write-Host "Installing dependencies..." -ForegroundColor Cyan
py -m pip install flask matplotlib numpy scipy
Write-Host ""
Write-Host "Done! Now run:" -ForegroundColor Green
Write-Host "  py app.py" -ForegroundColor Yellow
Write-Host "Then open: http://localhost:5000" -ForegroundColor Cyan
