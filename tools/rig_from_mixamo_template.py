#!/usr/bin/env python3
"""异形模型本地绑定：克隆 Mixamo 标准骨架 + 高斯平滑权重（无需 Blender / 无需外发）。

适用：眠者之影、苏醒之心等非人形/碎块模型（Mixamo 自动绑定不可用时的后备路线）。
骨架从本地动作库 FBX 转出的 GLB 模板克隆（先经 tools/mixamo_pipeline.py convert+rename），
骨长按目标模型身高缩放，动作沿用模板所属动作库（同名骨骼直接适用，transplant 移植）。

用法:
  py tools/rig_from_mixamo_template.py <目标glb> <模板glb> <输出glb> [--sigma 0.26]

要点:
- 支持多网格节点/多 primitive（眠者之影 41 块碎块）。
- 每个网格节点烘焙到世界空间并整体脚底归零，节点置 identity，保证静止姿态零形变。
- 权重对 24 核心骨（剔除指骨/头顶标记骨）按高斯衰减取 top4 归一。
- morph targets / 已有动画 / 材质一律保留不动；新节点只追加，不改动既有节点索引。
"""

import struct
import json
import sys
import os
import math

COMP_FMT = {5120: "b", 5121: "B", 5122: "h", 5123: "H", 5125: "I", 5126: "f"}

EXCLUDE_BONES = {"head_end", "headfront", "RootNode"}
EXCLUDE_MARKS = ("Thumb", "Index", "Middle", "Ring", "Pinky")


def read_glb(path):
    data = open(path, "rb").read()
    off = 12
    js = None
    binc = b""
    while off < len(data) - 8:
        clen, ctype = struct.unpack("<I4s", data[off:off + 8])
        off += 8
        if ctype == b"JSON":
            js = json.loads(data[off:off + clen].decode("utf-8"))
        elif ctype[:3] == b"BIN":
            binc = data[off:off + clen]
        off += clen
    return js, binc


def write_glb(path, js, binc):
    js_str = json.dumps(js, separators=(",", ":")).encode("utf-8")
    pad = (4 - len(js_str) % 4) % 4
    js_str += b" " * pad
    binpad = (4 - len(binc) % 4) % 4
    binc += b"\x00" * binpad
    total = 12 + 8 + len(js_str) + 8 + len(binc)
    out = b"glTF" + struct.pack("<II", 2, total)
    out += struct.pack("<I4s", len(js_str), b"JSON") + js_str
    out += struct.pack("<I4s", len(binc), b"BIN\x00") + binc
    open(path, "wb").write(out)


def quat_to_mat(r):
    x, y, z, w = r
    return [[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
            [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
            [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]]


def trs_to_mat(t, r, s):
    R = quat_to_mat(r)
    return [[R[i][j] * s[j] for j in range(3)] + [t[i]] for i in range(3)] + [[0, 0, 0, 1]]


def mat_mul(a, b):
    return [[sum(a[i][k] * b[k][j] for k in range(4)) for j in range(4)] for i in range(4)]


def mat4_inverse(m):
    a = m

    def minor(r, c):
        return [[a[i][j] for j in range(4) if j != c] for i in range(4) if i != r]

    def det3(m3):
        return (m3[0][0] * (m3[1][1] * m3[2][2] - m3[1][2] * m3[2][1])
                - m3[0][1] * (m3[1][0] * m3[2][2] - m3[1][2] * m3[2][0])
                + m3[0][2] * (m3[1][0] * m3[2][1] - m3[1][1] * m3[2][0]))

    cof = [[((-1) ** (r + c)) * det3(minor(r, c)) for c in range(4)] for r in range(4)]
    det = sum(a[0][c] * cof[0][c] for c in range(4))
    if abs(det) < 1e-12:
        raise ValueError("singular matrix")
    return [[cof[c][r] / det for c in range(4)] for r in range(4)]


def xform(M, v):
    return (M[0][0] * v[0] + M[0][1] * v[1] + M[0][2] * v[2] + M[0][3],
            M[1][0] * v[0] + M[1][1] * v[1] + M[1][2] * v[2] + M[1][3],
            M[2][0] * v[0] + M[2][1] * v[1] + M[2][2] * v[2] + M[2][3])


def node_mat(g, ni):
    n = g["nodes"][ni]
    if "matrix" in n:
        m = n["matrix"]
        return [[m[0], m[4], m[8], m[12]], [m[1], m[5], m[9], m[13]],
                [m[2], m[6], m[10], m[14]], [m[3], m[7], m[11], m[15]]]
    return trs_to_mat(n.get("translation", [0, 0, 0]), n.get("rotation", [0, 0, 0, 1]), n.get("scale", [1, 1, 1]))


def read_pos(js, binc, acc_idx):
    acc = js["accessors"][acc_idx]
    bv = js["bufferViews"][acc["bufferView"]]
    base = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
    stride = bv.get("byteStride") or 12
    return base, stride, acc["count"]


def main():
    argv = sys.argv[1:]
    args = [a for a in argv if not a.startswith("--")]
    sigma = 0.26
    if "--sigma" in argv:
        sigma = float(argv[argv.index("--sigma") + 1])
    target_path, template_path, out_path = args[0], args[1], args[2]

    tjs, tbinc = read_glb(target_path)
    mjs, _ = read_glb(template_path)

    class Bin:
        def __init__(self):
            self.buf = bytearray()

        def view(self, blob):
            o = len(self.buf)
            align = (4 - o % 4) % 4
            self.buf += b"\x00" * align + blob
            tjs.setdefault("bufferViews", []).append({"buffer": 0, "byteOffset": o + align, "byteLength": len(blob)})
            return len(tjs["bufferViews"]) - 1

        def acc(self, blob, comp, typ, cnt):
            vi = self.view(blob)
            tjs.setdefault("accessors", []).append({"bufferView": vi, "byteOffset": 0, "componentType": comp, "count": cnt, "type": typ})
            return len(tjs["accessors"]) - 1

    binb = Bin()
    binb.buf = bytearray(tbinc)

    # ---- 1. 模板骨架世界静止变换 ----
    mscene = mjs["scenes"][mjs.get("scene", 0)]
    mnodes = mjs["nodes"]
    ident = [[1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0], [0, 0, 0, 1]]
    mworld = {}

    def walk_world(ni, parent):
        M = mat_mul(parent, node_mat(mjs, ni))
        mworld[ni] = M
        for c in mnodes[ni].get("children", []):
            walk_world(c, M)

    for ni in mscene.get("nodes", []):
        walk_world(ni, ident)

    core = [ni for ni in mworld
            if mnodes[ni].get("name", "") not in EXCLUDE_BONES
            and not any(mk in mnodes[ni].get("name", "") for mk in EXCLUDE_MARKS)]
    print(f"模板核心骨 {len(core)} 根")

    jpos = {ni: xform(M, (0, 0, 0)) for ni, M in mworld.items()}
    t_h = max(p[1] for p in jpos.values()) - min(p[1] for p in jpos.values())
    t_ymin = min(p[1] for p in jpos.values())
    t_cx = sum(p[0] for p in jpos.values()) / len(jpos)
    t_cz = sum(p[2] for p in jpos.values()) / len(jpos)
    print(f"模板身高 {t_h:.3f}m")

    # ---- 2. 目标网格逐节点烘焙世界空间（收集后再统一归零） ----
    tscene = tjs["scenes"][tjs.get("scene", 0)]
    tnodes = tjs["nodes"]

    def find_mesh_nodes():
        out = []
        stack = list(tscene.get("nodes", []))
        while stack:
            i = stack.pop()
            if "mesh" in tnodes[i]:
                out.append(i)
            stack.extend(tnodes[i].get("children", []))
        return out

    mesh_nodes = find_mesh_nodes()
    baked = []  # (mesh_ni, prim, [世界顶点])
    ymin_all = 1e9
    ymax_all = -1e9
    for ni in mesh_nodes:
        W = node_mat(tjs, ni)
        for prim in tjs["meshes"][tnodes[ni]["mesh"]].get("primitives", []):
            pos_i = prim["attributes"]["POSITION"]
            base, stride, count = read_pos(tjs, tbinc, pos_i)
            verts = [xform(W, struct.unpack_from("<3f", tbinc, base + i * stride)) for i in range(count)]
            baked.append((ni, prim, verts))
            for v in verts:
                ymin_all = min(ymin_all, v[1])
                ymax_all = max(ymax_all, v[1])
    shift = -ymin_all
    t_height = ymax_all - ymin_all
    xs = [v[0] for _, _, vs in baked for v in vs]
    zs = [v[2] for _, _, vs in baked for v in vs]
    center_x = (min(xs) + max(xs)) / 2
    center_z = (min(zs) + max(zs)) / 2
    print(f"目标: {len(mesh_nodes)} 网格节点, 身高 {t_height:.3f}m, 脚底归零 shift={shift:.3f}")

    # 逐顶点烘焙归零坐标并写回（新 bufferView + 更新 accessor，不动既有 view）
    for ni, prim, verts in baked:
        gverts = [(v[0], v[1] + shift, v[2]) for v in verts]
        blob = b"".join(struct.pack("<3f", *v) for v in gverts)
        pos_i = prim["attributes"]["POSITION"]
        old_acc = tjs["accessors"][pos_i]
        old_acc_type = old_acc["type"]
        new_acc_i = binb.acc(blob, 5126, "VEC3", len(gverts))
        # 保留原 accessor 的 min/max 语义，替换其 bufferView 指向
        old_acc["bufferView"] = tjs["accessors"][new_acc_i]["bufferView"]
        old_acc.pop("byteOffset", None)
        old_acc.pop("max", None)
        old_acc.pop("min", None)
        _ = old_acc_type
        # 网格节点置 identity
        for k in ("matrix", "translation", "rotation", "scale"):
            tnodes[ni].pop(k, None)
        prim["verts_world"] = gverts  # 临时挂在内存对象上，写 JSON 前清除
    print("网格已烘焙为世界空间（节点 identity）")

    # ---- 3. 骨架缩放 + 对齐 + 克隆 ----
    s = t_height / t_h
    off = (center_x - t_cx * s, -t_ymin * s, center_z - t_cz * s)
    print(f"骨架缩放 x{s:.4f}, 平移 {tuple(round(o, 3) for o in off)}")

    hips_ni = next(i for i, n in enumerate(mnodes) if n.get("name") == "Hips")
    next_idx = len(tnodes)
    armature_i = next_idx
    next_idx += 1
    tjs["nodes"].append({"name": "Armature"})
    new_index = {}

    def clone(ni):
        nonlocal next_idx
        src = mnodes[ni]
        node = {"name": src.get("name", "bone")}
        if "rotation" in src:
            node["rotation"] = src["rotation"]
        if "scale" in src:
            node["scale"] = src["scale"]
        t = src.get("translation", [0, 0, 0])
        nt = [t[0] * s, t[1] * s, t[2] * s]
        if node["name"] == "Hips":
            nt = [nt[0] + off[0], nt[1] + off[1], nt[2] + off[2]]
        node["translation"] = nt
        my_i = next_idx
        next_idx += 1
        tjs["nodes"].append(node)
        kids = [clone(c) for c in src.get("children", [])]
        if kids:
            node["children"] = kids
        new_index[ni] = my_i
        return my_i

    hips_new = clone(hips_ni)
    tjs["nodes"][armature_i]["children"] = [hips_new]
    tscene.setdefault("nodes", []).append(armature_i)

    rworld = {}

    def walk_new(ni, parent):
        M = mat_mul(parent, node_mat(tjs, ni))
        rworld[ni] = M
        for c in tnodes[ni].get("children", []):
            walk_new(c, M)

    walk_new(armature_i, ident)

    skin_joints = [new_index[ni] for ni in core]
    print(f"克隆骨 {len(new_index)} 根（含指骨），skin 核心骨 {len(skin_joints)} 根")

    # ---- 4. 权重 ----
    sig2 = 2 * sigma * sigma
    bone_pos = {ji: xform(rworld[ji], (0, 0, 0)) for ji in skin_joints}
    total_v = 0
    for ni, prim, _ in baked:
        verts = prim.pop("verts_world")
        total_v += len(verts)
        jblob = bytearray()
        wblob = bytearray()
        for v in verts:
            scored = []
            for k, ji in enumerate(skin_joints):
                p = bone_pos[ji]
                d2 = (v[0] - p[0]) ** 2 + (v[1] - p[1]) ** 2 + (v[2] - p[2]) ** 2
                scored.append((math.exp(-d2 / sig2), k))
            scored.sort(reverse=True)
            top = scored[:4]
            tw = sum(w for w, _ in top) or 1.0
            ws = [0.0, 0.0, 0.0, 0.0]
            js_ = [0, 0, 0, 0]
            for i, (w, k) in enumerate(top):
                ws[i] = w / tw
                js_[i] = k
            jblob += struct.pack("<4B", *js_)
            wblob += struct.pack("<4f", *ws)
        prim["attributes"]["JOINTS_0"] = binb.acc(bytes(jblob), 5121, "VEC4", len(verts))
        prim["attributes"]["WEIGHTS_0"] = binb.acc(bytes(wblob), 5126, "VEC4", len(verts))
    print(f"权重完成 sigma={sigma} 顶点 {total_v}")

    # ---- 5. skin + IBM ----
    ibm_blob = b""
    for ji in skin_joints:
        inv = mat4_inverse(rworld[ji])
        ibm_blob += b"".join(struct.pack("<f", inv[r][c]) for c in range(4) for r in range(4))
    ibm_acc = binb.acc(ibm_blob, 5126, "MAT4", len(skin_joints))
    tjs.setdefault("skins", []).append({"joints": skin_joints, "inverseBindMatrices": ibm_acc})
    skin_i = len(tjs["skins"]) - 1
    for ni in mesh_nodes:
        tnodes[ni]["skin"] = skin_i

    if tjs.get("buffers"):
        tjs["buffers"][0]["byteLength"] = len(binb.buf)
    write_glb(out_path, tjs, bytes(binb.buf))
    print(f"绑定 OK -> {out_path} ({os.path.getsize(out_path) // 1024 // 1024} MB)")
    print("下一步: py tools/mixamo_pipeline.py transplant <输出> <模板glb> <输出> 动画名")


if __name__ == "__main__":
    main()
