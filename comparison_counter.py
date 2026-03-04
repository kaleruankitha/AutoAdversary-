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
