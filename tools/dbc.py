"""Minimal WDBC reader (3.3.5). Records are accessed by dword index, like the server's ClientDBC."""
import struct
from pathlib import Path


class Dbc:
    def __init__(self, path):
        data = Path(path).read_bytes()
        magic, self.rows, self.fields, self.size, strsize = struct.unpack_from("<4s4I", data)
        if magic != b"WDBC":
            raise ValueError(f"{path}: not WDBC")
        self._data = data
        self._base = 20
        self._strings = 20 + self.rows * self.size
        self._strend = self._strings + strsize

    def u32(self, row, field):
        return struct.unpack_from("<I", self._data, self._base + row * self.size + field * 4)[0]

    def i32(self, row, field):
        return struct.unpack_from("<i", self._data, self._base + row * self.size + field * 4)[0]

    def f32(self, row, field):
        return struct.unpack_from("<f", self._data, self._base + row * self.size + field * 4)[0]

    def str(self, row, field):
        off = self.u32(row, field)
        start = self._strings + off
        if off == 0 or start >= self._strend:
            return ""
        end = self._data.index(b"\0", start)
        return self._data[start:end].decode("utf-8", "replace")

    def dwords(self, row):
        return [self.u32(row, i) for i in range(self.size // 4)]

    def index(self, key_field=0):
        return {self.u32(r, key_field): r for r in range(self.rows)}
