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
