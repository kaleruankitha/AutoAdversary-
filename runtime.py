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
