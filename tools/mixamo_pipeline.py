#!/usr/bin/env python3
"""Mixamo 回件处理管线（P0 绑定批次用）

把 Mixamo 网页绑定后下载的 FBX / 本地动作库 FBX 统一成项目骨架约定并移植动画。

用法（在仓库根目录）:
  py tools/mixamo_pipeline.py convert    <fbx路径> <输出glb>     # FBX2glTF 转 GLB（需 TEMP/p0_tools/FBX2glTF.exe 或 FBX2GLTF 环境变量）
  py tools/mixamo_pipeline.py rename     <glb> <输出glb>          # 骨骼名对齐项目约定（去前缀 + Spine1→Spine01 等）
  py tools/mixamo_pipeline.py transplant <骨架glb> <动作glb> <输出glb> [--inplace]
                                                                  # 把动作 GLB 里的动画按骨骼名移植进骨架 GLB
  py tools/mixamo_pipeline.py inspect    <glb>                    # 报告骨架/网格/动画概要

自检口径沿 docs/18：轨道数、时长、循环接缝（外部）、原地化（--inplace 置零 Hips XZ）、NaN。
"""

import struct
import json
import os
import sys
import math
import subprocess

# Mixamo 通用名 → 项目约定名（其余同名保留；手指骨按原名保留）
RENAME_MAP = {
    "Spine1": "Spine01",
    "Spine2": "Spine02",
    "Neck": "neck",
    "HeadTop_End": "head_end",
}

NCOMP = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
COMP_FMT = {5120: "b", 5121: "B", 5122: "h", 5123: "H", 5125: "I", 5126: "f"}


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
    if js is None:
        raise ValueError(f"no JSON chunk: {path}")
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
    return total


def accessor_bytes(js, binc, idx):
    acc = js["accessors"][idx]
    bv = js["bufferViews"][acc["bufferView"]]
    base = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
    length = acc["count"] * NCOMP[acc["type"]] * struct.calcsize("<" + COMP_FMT[acc["componentType"]])
    if bv.get("byteStride"):
        # 有 stride 的动画源件罕见；按紧排列重新展开
        nc = NCOMP[acc["type"]]
        fmt = COMP_FMT[acc["componentType"]]
        sz = struct.calcsize("<" + fmt)
        out = bytearray()
        for i in range(acc["count"]):
            out += struct.unpack_from("<" + fmt * nc, binc, base + i * bv["byteStride"])
        return bytes(out)
    return binc[base:base + length]


def accessor_meta(js, idx):
    acc = js["accessors"][idx]
    return {"componentType": acc["componentType"], "type": acc["type"], "count": acc["count"]}


class BinBuilder:
    """往 GLB BIN 块追加数据并登记 bufferView/accessor。"""

    def __init__(self, js, binc):
        self.js = js
        self.binc = bytearray(binc)

    def add_view(self, blob):
        off = len(self.binc)
        align = (4 - off % 4) % 4
        self.binc += b"\x00" * align + blob
        self.js.setdefault("bufferViews", []).append({"buffer": 0, "byteOffset": off + align, "byteLength": len(blob)})
        return len(self.js["bufferViews"]) - 1

    def add_accessor(self, blob, comp_type, acc_type, count):
        vi = self.add_view(blob)
        self.js.setdefault("accessors", []).append({
            "bufferView": vi, "byteOffset": 0, "componentType": comp_type, "count": count, "type": acc_type,
        })
        return len(self.js["accessors"]) - 1


def strip_prefix(name):
    for pre in ("mixamorig:", "mixamorig"):
        if name.startswith(pre):
            return name[len(pre):]
    return name


def renamed(name):
    n = strip_prefix(name)
    return RENAME_MAP.get(n, n)


def cmd_convert(fbx, out_glb):
    exe = os.environ.get("FBX2GLTF") or os.path.join(os.environ.get("TEMP", "."), "p0_tools", "FBX2glTF.exe")
    cmd = [exe, "-b", "-i", fbx, "-o", out_glb[:-4] if out_glb.lower().endswith(".glb") else out_glb]
    r = subprocess.run(cmd, capture_output=True, text=True)
    sys.stdout.write(r.stdout[-800:])
    sys.stderr.write(r.stderr[-800:])
    if r.returncode != 0:
        sys.exit(r.returncode)
    print("convert OK ->", out_glb)


def cmd_rename(glb, out_glb):
    js, binc = read_glb(glb)
    changed = {}
    for n in js.get("nodes", []):
        old = n.get("name", "")
        new = renamed(old)
        if new != old:
            n["name"] = new
            changed[old] = new
    # skins/animation 的 target 走节点索引，改名不影响索引，无需其它处理
    write_glb(out_glb, js, binc)
    print(f"rename OK -> {out_glb}  改名 {len(changed)} 个节点: {dict(list(changed.items())[:12])}")


def cmd_transplant(rig_glb, anim_glb, out_glb, inplace=False, anim_name=None):
    rjs, rbinc = read_glb(rig_glb)
    ajs, abinc = read_glb(anim_glb)
    rig_names = {n.get("name", ""): i for i, n in enumerate(rjs.get("nodes", []))}
    if anim_name is None:
        anim_name = os.path.splitext(os.path.basename(anim_glb))[0]
    binb = BinBuilder(rjs, rbinc)
    for src_anim in ajs.get("animations", []):
        name = anim_name if len(ajs["animations"]) == 1 else f"{anim_name}_{src_anim.get('name', 'clip')}"
        # 重名避开
        existing = {a.get("name", "") for a in rjs.get("animations", [])}
        base, k = name, 2
        while name in existing:
            name = f"{base}_{k}"
            k += 1
        samplers = []
        new_channels = []
        dropped = 0
        for ch in src_anim.get("channels", []):
            tgt = ch.get("target", {})
            src_node = tgt.get("node")
            path = tgt.get("path")
            if src_node is None or path == "weights":
                dropped += 1
                continue
            bone = renamed(ajs["nodes"][src_node].get("name", ""))
            ni = rig_names.get(bone)
            if ni is None:
                dropped += 1
                continue
            src_s = src_anim["samplers"][ch["sampler"]]
            in_blob = accessor_bytes(ajs, abinc, src_s["input"])
            out_blob = accessor_bytes(ajs, abinc, src_s["output"])
            in_meta = accessor_meta(ajs, src_s["input"])
            out_meta = accessor_meta(ajs, src_s["output"])
            if inplace and bone == "Hips" and path == "translation" and in_meta["type"] == "SCALAR":
                blob = bytearray(out_blob)
                fmt = COMP_FMT[out_meta["componentType"]]
                for i in range(out_meta["count"]):
                    o = i * 3 * struct.calcsize("<" + fmt)
                    x, y, z = struct.unpack_from("<3f", blob, o)
                    if not (math.isnan(x) or math.isnan(y) or math.isnan(z)):
                        struct.pack_into("<3f", blob, o, 0.0, y, 0.0)
                out_blob = bytes(blob)
            ai = binb.add_accessor(in_blob, in_meta["componentType"], in_meta["type"], in_meta["count"])
            ao = binb.add_accessor(out_blob, out_meta["componentType"], out_meta["type"], out_meta["count"])
            samplers.append({"input": ai, "output": ao, "interpolation": src_s.get("interpolation", "LINEAR")})
            new_channels.append({"sampler": len(samplers) - 1, "target": {"node": ni, "path": path}})
        if new_channels:
            rjs.setdefault("animations", []).append({
                "name": name, "samplers": samplers, "channels": new_channels,
            })
            print(f"  + 动画 '{name}': {len(new_channels)} 通道, 丢弃 {dropped} (无对应骨骼/weights)")
        else:
            print(f"  - 动画 '{src_anim.get('name')}' 无可映射通道，跳过")
    # 追加数据后必须同步 buffer 0 声明长度，否则 Godot 校验 bufferView 越界
    if rjs.get("buffers"):
        rjs["buffers"][0]["byteLength"] = len(binb.binc)
    write_glb(out_glb, rjs, binb.binc)
    print(f"transplant OK -> {out_glb}")


def cmd_inspect(glb):
    js, binc = read_glb(glb)
    names = [n.get("name", "?") for n in js.get("nodes", [])]
    print(f"== {os.path.basename(glb)}")
    print(f"   nodes={len(names)} meshes={len(js.get('meshes', []))} skins={len(js.get('skins', []))} anims={len(js.get('animations', []))}")
    for s in js.get("skins", []):
        joints = [names[j] for j in s.get("joints", [])]
        print(f"   skin joints({len(joints)}): {joints[:16]}{'...' if len(joints) > 16 else ''}")
    for a in js.get("animations", []):
        paths = {}
        for c in a.get("channels", []):
            p = c.get("target", {}).get("path")
            paths[p] = paths.get(p, 0) + 1
        print(f"   anim '{a.get('name')}': channels={len(a.get('channels', []))} by-path={paths}")


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    flags = {a for a in sys.argv[1:] if a.startswith("--")}
    if not args:
        print(__doc__)
        sys.exit(2)
    cmd = args[0]
    if cmd == "convert":
        cmd_convert(args[1], args[2])
    elif cmd == "rename":
        cmd_rename(args[1], args[2])
    elif cmd == "transplant":
        anim_name = args[4] if len(args) > 4 else None
        cmd_transplant(args[1], args[2], args[3], inplace="--inplace" in flags, anim_name=anim_name)
    elif cmd == "inspect":
        cmd_inspect(args[1])
    else:
        print(f"unknown cmd: {cmd}")
        sys.exit(2)


if __name__ == "__main__":
    main()
