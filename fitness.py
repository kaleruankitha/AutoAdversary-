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
