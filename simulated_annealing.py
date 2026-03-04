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
