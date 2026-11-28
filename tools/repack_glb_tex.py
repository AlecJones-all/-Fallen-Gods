"""GLB 贴图重打包：把内嵌贴图统一重编码为标准 PNG（可选降采样），其余数据原样保留。

为什么需要：Blender 5.3 的 glTF 导出器只支持 JPEG/WEBP/AUTO，没有 PNG 选项；
而它输出的部分 JPEG（4:1:1 采样）Godot 的 libjpeg-turbo 解不出来（Image 直接返回 null）。
用 PIL 重新编码成 baseline PNG 后可稳定读取。

用法:
  python tools/repack_glb_tex.py <in.glb> <out.glb> [tex_size]
"""

import io
import json
import struct
import sys

from PIL import Image

MAGIC = 0x46546C67  # glTF
JSON_CHUNK = 0x4E4F534A
BIN_CHUNK = 0x004E4942


def read_glb(path):
    data = open(path, "rb").read()
    magic, version, _length = struct.unpack("<III", data[:12])
    assert magic == MAGIC, "not a glb"
    off = 12
    js, bin_ = None, b""
    while off < len(data):
        clen, ctype = struct.unpack("<II", data[off:off + 8])
        chunk = data[off + 8: off + 8 + clen]
        if ctype == JSON_CHUNK:
            js = json.loads(chunk.decode("utf-8"))
        elif ctype == BIN_CHUNK:
            bin_ = chunk
        off += 8 + clen
    return js, bytearray(bin_)


def write_glb(path, js, bin_):
    js_bytes = json.dumps(js, separators=(",", ":")).encode("utf-8")
    js_bytes += b" " * ((4 - len(js_bytes) % 4) % 4)
    bin_bytes = bytes(bin_)
    bin_bytes += b"\x00" * ((4 - len(bin_bytes) % 4) % 4)
    total = 12 + 8 + len(js_bytes) + 8 + len(bin_bytes)
    out = io.BytesIO()
    out.write(struct.pack("<III", MAGIC, 2, total))
    out.write(struct.pack("<II", len(js_bytes), JSON_CHUNK))
    out.write(js_bytes)
    out.write(struct.pack("<II", len(bin_bytes), BIN_CHUNK))
    out.write(bin_bytes)
    open(path, "wb").write(out.getvalue())


def main():
    if len(sys.argv) < 3:
        print("usage: repack_glb_tex.py <in.glb> <out.glb> [tex_size]")
        return
    src, dst = sys.argv[1], sys.argv[2]
    tex = int(sys.argv[3]) if len(sys.argv) > 3 else 1024

    js, bin_ = read_glb(src)
    images = js.get("images", [])
    if not images:
        print("no images")
        write_glb(dst, js, bin_)
        return

    for i, im in enumerate(images):
        bv_idx = im.get("bufferView")
        if bv_idx is None:
            continue
        bv = js["bufferViews"][bv_idx]
        off = bv.get("byteOffset", 0)
        raw = bytes(bin_[off: off + bv["byteLength"]])
        img = Image.open(io.BytesIO(raw))
        img.load()
        before = img.size
        if max(img.size) > tex:
            img = img.resize((min(img.size[0], tex), min(img.size[1], tex)), Image.LANCZOS)
        buf = io.BytesIO()
        img.save(buf, format="PNG", optimize=True)
        blob = buf.getvalue()

        # 追加到 bin 尾部，新建 bufferView 指过去（不动网格数据的偏移）
        start = len(bin_)
        bin_ += blob
        while len(bin_) % 4:
            bin_.append(0)
        js["bufferViews"].append({
            "buffer": 0,
            "byteOffset": start,
            "byteLength": len(blob),
        })
        im["bufferView"] = len(js["bufferViews"]) - 1
        im["mimeType"] = "image/png"
        print("IMG %d %s %dx%d -> PNG %.2fMB" % (i, before, img.size[0], img.size[1], len(blob) / 1048576))

    js["buffers"][0]["byteLength"] = len(bin_)
    write_glb(dst, js, bin_)
    print("WROTE", dst)


main()
