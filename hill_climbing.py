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
