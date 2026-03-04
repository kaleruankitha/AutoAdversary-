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
