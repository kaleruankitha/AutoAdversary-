from dataclasses import dataclass
from typing import List

@dataclass
class HeapResult:
    comparisons: int
    max_heap_size: int
    final_heap_size: int

class HeapOps:
    def __init__(self):
        self._heap = []; self._comparisons = 0; self._max_size = 0

    def run_sequence(self, data, extract_all=True):
        self._heap = []; self._comparisons = 0; self._max_size = 0
        for val in data: self._push(val)
        if extract_all:
            while self._heap: self._pop()
        return HeapResult(comparisons=self._comparisons, max_heap_size=self._max_size, final_heap_size=len(self._heap))

    def _push(self, val):
        self._heap.append(val)
        self._max_size = max(self._max_size, len(self._heap))
        self._sift_up(len(self._heap) - 1)

    def _pop(self):
        if len(self._heap) == 1: return self._heap.pop()
        root = self._heap[0]; self._heap[0] = self._heap.pop(); self._sift_down(0); return root

    def _sift_up(self, idx):
        while idx > 0:
            parent = (idx - 1) // 2; self._comparisons += 1
            if self._heap[idx] < self._heap[parent]:
                self._heap[idx], self._heap[parent] = self._heap[parent], self._heap[idx]; idx = parent
            else: break

    def _sift_down(self, idx):
        n = len(self._heap)
        while True:
            smallest = idx; left = 2*idx+1; right = 2*idx+2
            if left < n:
                self._comparisons += 1
                if self._heap[left] < self._heap[smallest]: smallest = left
            if right < n:
                self._comparisons += 1
                if self._heap[right] < self._heap[smallest]: smallest = right
            if smallest != idx:
                self._heap[idx], self._heap[smallest] = self._heap[smallest], self._heap[idx]; idx = smallest
            else: break
