from dataclasses import dataclass
from typing import List, Optional

class _Node:
    __slots__ = ("key","left","right")
    def __init__(self, key):
        self.key = key; self.left = None; self.right = None

@dataclass
class BSTResult:
    comparisons: int
    height: int
    structural_imbalance: int
    node_count: int

class BST:
    def __init__(self):
        self._root = None; self._comparisons = 0; self._node_count = 0

    def insert_sequence(self, keys):
        self._root = None; self._comparisons = 0; self._node_count = 0
        for k in keys: self._insert(k)
        return BSTResult(comparisons=self._comparisons, height=self._height(self._root),
            structural_imbalance=self._max_imbalance(self._root), node_count=self._node_count)

    def _insert(self, key):
        if self._root is None: self._root = _Node(key); self._node_count += 1; return
        current = self._root
        while True:
            self._comparisons += 1
            if key < current.key:
                if current.left is None: current.left = _Node(key); self._node_count += 1; return
                current = current.left
            else:
                if current.right is None: current.right = _Node(key); self._node_count += 1; return
                current = current.right

    def _height(self, node):
        if node is None: return 0
        return 1 + max(self._height(node.left), self._height(node.right))

    def _max_imbalance(self, node):
        if node is None: return 0
        return max(abs(self._height(node.left) - self._height(node.right)),
            self._max_imbalance(node.left), self._max_imbalance(node.right))
