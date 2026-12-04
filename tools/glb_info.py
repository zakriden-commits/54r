#!/usr/bin/env python3
"""Print bounding-box info for .glb files (no dependencies).

Usage: python3 tools/glb_info.py assets/models/*.glb
Helps to choose scale/orientation when placing GLB props into the 3D house.
"""
import json
import struct
import sys


def read_glb(path):
    data = open(path, 'rb').read()
    magic, ver, length = struct.unpack('<III', data[:12])
    off = 12
    js = None
    while off < length:
        clen, ctype = struct.unpack('<II', data[off:off + 8])
        chunk = data[off + 8:off + 8 + clen]
        if ctype == 0x4E4F534A:
            js = json.loads(chunk.decode('utf-8').rstrip('\x00'))
        off += 8 + clen
    return js


def node_matrix(n):
    if 'matrix' in n:
        m = n['matrix']
        return [[m[0], m[4], m[8], m[12]],
                [m[1], m[5], m[9], m[13]],
                [m[2], m[6], m[10], m[14]],
                [m[3], m[7], m[11], m[15]]]
    t = n.get('translation', [0, 0, 0])
    r = n.get('rotation', [0, 0, 0, 1])
    s = n.get('scale', [1, 1, 1])
    x, y, z, w = r
    rot = [
        [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
        [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
        [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)],
    ]
    return [[rot[i][j] * s[j] for j in range(3)] + [t[i]] for i in range(3)] + [[0, 0, 0, 1]]


def mul(a, b):
    return [[sum(a[i][k] * b[k][j] for k in range(4)) for j in range(4)] for i in range(4)]


def apply(m, v):
    return [sum(m[i][j] * v[j] for j in range(3)) + m[i][3] for i in range(3)]


def bbox(js):
    lo = [1e9] * 3
    hi = [-1e9] * 3
    nodes = js.get('nodes', [])
    mesh_nodes = [i for i, n in enumerate(nodes) if 'mesh' in n]
    stack = [(i, [[1 if i == j else 0 for j in range(4)] for i in range(4)]) for i in mesh_nodes]
    visited = 0
    while stack:
        idx, parent = stack.pop()
        n = nodes[idx]
        world = mul(parent, node_matrix(n))
        if 'mesh' in n:
            visited += 1
            mesh = js['meshes'][n['mesh']]
            for prim in mesh['primitives']:
                acc = js['accessors'][prim['attributes']['POSITION']]
                if 'min' not in acc:
                    continue
                mn, mx = acc['min'], acc['max']
                for cx in (mn[0], mx[0]):
                    for cy in (mn[1], mx[1]):
                        for cz in (mn[2], mx[2]):
                            p = apply(world, [cx, cy, cz])
                            for k in range(3):
                                lo[k] = min(lo[k], p[k])
                                hi[k] = max(hi[k], p[k])
        for c in n.get('children', []):
            stack.append((c, world))
    return lo, hi


def main():
    for path in sys.argv[1:]:
        try:
            js = read_glb(path)
            lo, hi = bbox(js)
        except Exception as exc:  # noqa: BLE001
            print(f'{path}: ERROR {exc}')
            continue
        size = [round(hi[i] - lo[i], 3) for i in range(3)]
        name = path.rsplit('/', 1)[-1]
        print(f'{name:24s} size XYZ={size}  min={[round(v,2) for v in lo]}  '
              f'meshes={len(js.get("meshes", []))} mats={len(js.get("materials", []))}')


if __name__ == '__main__':
    main()
