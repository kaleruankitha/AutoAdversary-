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
