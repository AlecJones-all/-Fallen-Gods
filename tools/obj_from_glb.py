#!/usr/bin/env python3
"""GLB → OBJ(+MTL+albedo 贴图) 并打包 ZIP，供 Mixamo 上传。

用法:
  py tools/obj_from_glb.py <glb路径> <tag> <输出目录>   # 单件转换 + zip
不带参数时运行内置默认作业（P0/P1 全部）。

要点: 脚底自动归零；UV v 翻转；只导 albedo 贴图（Mixamo 只要漫反射）。
"""

import struct
import json
import sys
import os
import zipfile

REPO = "D:/github/qoder高校创造力大赛"


def read_glb(path):
    data = open(path, "rb").read()
    assert data[:4] == b"glTF", f"not a glb: {path}"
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


COMP = {5120: "b", 5121: "B", 5122: "h", 5123: "H", 5125: "I", 5126: "f"}
NCOMP = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def read_accessor(js, binc, idx):
    acc = js["accessors"][idx]
    bv = js["bufferViews"][acc["bufferView"]]
    base = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
    nc = NCOMP[acc["type"]]
    fmt = COMP[acc["componentType"]]
    sz = struct.calcsize("<" + fmt)
    stride = bv.get("byteStride") or nc * sz
    return [struct.unpack_from("<" + fmt * nc, binc, base + i * stride) for i in range(acc["count"])]


def node_mat(g, ni):
    n = g["nodes"][ni]
    if "matrix" in n:
        m = n["matrix"]
        return [[m[0], m[4], m[8], m[12]], [m[1], m[5], m[9], m[13]],
                [m[2], m[6], m[10], m[14]], [m[3], m[7], m[11], m[15]]]
    t = n.get("translation", [0, 0, 0])
    r = n.get("rotation", [0, 0, 0, 1])
    s = n.get("scale", [1, 1, 1])
    x, y, z, w = r
    R = [[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
         [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
         [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]]
    return [[R[i][j] * s[j] for j in range(3)] + [t[i]] for i in range(3)] + [[0, 0, 0, 1]]


def mat_mul(a, b):
    return [[sum(a[i][k] * b[k][j] for k in range(4)) for j in range(4)] for i in range(4)]


def xform(M, v):
    return (M[0][0] * v[0] + M[0][1] * v[1] + M[0][2] * v[2] + M[0][3],
            M[1][0] * v[0] + M[1][1] * v[1] + M[1][2] * v[2] + M[1][3],
            M[2][0] * v[0] + M[2][1] * v[1] + M[2][2] * v[2] + M[2][3])


def norm3(v):
    l = (v[0] ** 2 + v[1] ** 2 + v[2] ** 2) ** 0.5 or 1.0
    return (v[0] / l, v[1] / l, v[2] / l)


def walk(g, binc, ni, parent, prims, yref):
    M = mat_mul(parent, node_mat(g, ni))
    n = g["nodes"][ni]
    if "mesh" in n:
        for pi, prim in enumerate(g["meshes"][n["mesh"]].get("primitives", [])):
            pos = read_accessor(g, binc, prim["attributes"]["POSITION"])
            uv = read_accessor(g, binc, prim["attributes"]["TEXCOORD_0"]) if "TEXCOORD_0" in prim.get("attributes", {}) else None
            idx = read_accessor(g, binc, prim["indices"]) if "indices" in prim else None
            prims.append({"M": M, "pos": pos, "uv": uv, "idx": idx, "mat": prim.get("material", 0)})
            for p in pos:
                w = xform(M, p)
                yref[0] = min(yref[0], w[1])
    for ch in n.get("children", []):
        walk(g, binc, ch, M, prims, yref)


def tex_image_name(g, binc, mat_idx, out_dir, used):
    m = g["materials"][mat_idx]
    pbr = m.get("pbrMetallicRoughness", {})
    bt = pbr.get("baseColorTexture")
    if not bt:
        return None, pbr.get("baseColorFactor", [1, 1, 1])
    tex = bt if isinstance(bt, int) else bt.get("index", 0)
    t = g["textures"][tex]
    src = t if isinstance(t, int) else t.get("source", 0)
    im = g["images"][src]
    bv = g["bufferViews"][im["bufferView"]]
    blob = binc[bv.get("byteOffset", 0): bv.get("byteOffset", 0) + bv["byteLength"]]
    mime = im.get("mimeType") or ("image/png" if blob[:4] == b"\x89PNG" else "image/jpeg")
    ext = ".png" if "png" in mime else ".jpg"
    raw_name = (im.get("name") or f"texture_{src}").replace("/", "_")
    name = "".join(c if c not in '<>:"\\|?*' else "_" for c in raw_name)
    fname = name if name not in used else f"{name}_{src}"
    used.add(fname)
    open(os.path.join(out_dir, fname + ext), "wb").write(blob)
    return fname + ext, pbr.get("baseColorFactor", [1, 1, 1])


def convert(glb_path, out_dir, tag):
    g, binc = read_glb(glb_path)
    os.makedirs(out_dir, exist_ok=True)
    prims = []
    yref = [1e9]
    scene = g.get("scenes", [{}])[g.get("scene", 0)]
    ident = [[1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0], [0, 0, 0, 1]]
    for ni in scene.get("nodes", []):
        walk(g, binc, ni, ident, prims, yref)
    yshift = -yref[0]
    obj_name = f"{tag}.obj"
    mtl_name = f"{tag}.mtl"
    used_names = set()
    tex_files = []
    with open(os.path.join(out_dir, obj_name), "w") as fo, open(os.path.join(out_dir, mtl_name), "w") as fm:
        fo.write(f"mtllib {mtl_name}\n")
        fo.write(f"# converted from {os.path.basename(glb_path)} for Mixamo upload\n")
        fm.write("# generated material lib\n")
        voff = 1
        mats_done = set()
        tri_total = 0
        for pi, pr in enumerate(prims):
            M = pr["M"]
            pos = [xform(M, p) for p in pr["pos"]]
            if yshift:
                pos = [(p[0], p[1] + yshift, p[2]) for p in pos]
            fo.write(f"o {tag}_p{pi}\n")
            for p in pos:
                fo.write(f"v {p[0]:.6f} {p[1]:.6f} {p[2]:.6f}\n")
            if pr["uv"]:
                for u, v in pr["uv"]:
                    fo.write(f"vt {u:.6f} {1.0 - v:.6f}\n")  # glTF 顶左原点 -> OBJ 底左
            mat_i = pr["mat"]
            if mat_i not in mats_done:
                mats_done.add(mat_i)
                texf, bcf = tex_image_name(g, binc, mat_i, out_dir, used_names)
                kd = " ".join(f"{c:.4f}" for c in bcf[:3])
                fm.write(f"newmtl mat_{mat_i}\nKd {kd}\nKa 0 0 0\nKs 0 0 0\n")
                if texf:
                    fm.write(f"map_Kd {texf}\n")
                    tex_files.append(texf)
            fo.write(f"usemtl mat_{mat_i}\n")
            tris = pr["idx"] or [(i, i + 1, i + 2) for i in range(0, len(pr["pos"]), 3)]
            for k in range(0, len(tris), 3):
                a, b, c = tris[k][0], tris[k + 1][0], tris[k + 2][0]

                def fv(i):
                    return f"{voff + i}/{voff + i}" if pr["uv"] else f"{voff + i}"

                fo.write(f"f {fv(a)} {fv(b)} {fv(c)}\n")
            voff += len(pr["pos"])
            tri_total += len(tris) // 3
    print(f"{tag}: {len(prims)} prim(s), {tri_total} tris, yshift={yshift:.3f}")
    return [obj_name, mtl_name] + tex_files


def package(glb, tag, base):
    out_dir = os.path.join(base, tag)
    files = convert(glb, out_dir, tag)
    zip_path = os.path.join(base, f"{tag}_mixamo_upload.zip")
    with zipfile.ZipFile(zip_path, "w", zipfile.ZIP_DEFLATED) as z:
        for f in files:
            z.write(os.path.join(out_dir, f), f)
    print(f"   -> {zip_path} ({os.path.getsize(zip_path) // 1024 // 1024} MB)")


DEFAULT_JOBS = [
    (f"{REPO}/art/characters/阿舍尔/阿舍尔-游戏候选.glb", "asher"),
    (f"{REPO}/art/characters/克莱门斯/克莱门斯.glb", "clemens"),
    (f"{REPO}/art/characters/莉薇娅/莉薇娅-游戏候选.glb", "livia"),
    (f"{REPO}/art/characters/欧玻洛斯/欧玻洛斯.glb", "ouroboros"),
    (f"{REPO}/art/characters/蓟相/蓟相.glb", "jixiang"),
    (f"{REPO}/art/characters/赫恩/赫恩.glb", "hearn"),
    (f"{REPO}/art/characters/领唱人/领唱人.glb", "chanter"),
    (f"{REPO}/art/characters/眠者之影/眠者之影.glb", "sleepers_shadow"),
]


def main():
    base = f"{REPO}/dist/mixamo_upload"
    if len(sys.argv) >= 4:
        package(sys.argv[1], sys.argv[2], sys.argv[3])
    else:
        for glb, tag in DEFAULT_JOBS:
            package(glb, tag, base)


if __name__ == "__main__":
    main()
