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
