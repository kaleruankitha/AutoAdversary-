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
