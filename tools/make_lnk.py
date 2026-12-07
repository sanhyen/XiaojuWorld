import struct, os, sys

CLSID = bytes.fromhex("0114020000000000C000000000000046")

def build_lnk(target_ascii, workdir_ascii, icon_unicode, name_unicode, desc_unicode):
    flags = 0x2 | 0x4 | 0x10 | 0x40 | 0x80   # LinkInfo | Name | WorkingDir | IconLocation | IsUnicode
    header = struct.pack("<I", 0x4C) + CLSID
    header += struct.pack("<I", flags)
    header += struct.pack("<I", 0x20)          # FILE_ATTRIBUTE_ARCHIVE
    header += struct.pack("<Q", 0) + struct.pack("<Q", 0) + struct.pack("<Q", 0)
    header += struct.pack("<I", 0)             # file size
    header += struct.pack("<i", 0)             # icon index
    header += struct.pack("<I", 1)             # SW_SHOWNORMAL
    header += struct.pack("<H", 0)             # hotkey
    header += struct.pack("<H", 0) + struct.pack("<I", 0) + struct.pack("<I", 0)
    assert len(header) == 0x4C, len(header)

    # VolumeID
    vol_label = b"\x00" * 16
    volume_id = struct.pack("<IIII", 4 * 4 + len(vol_label), 3, 0x1A2B3C4D, 0x10) + vol_label
    base = target_ascii.encode("ascii") + b"\x00"
    suffix = b"\x00"

    header_size = 0x1C
    vol_off = header_size
    lbp_off = vol_off + len(volume_id)
    cnrl_off = 0
    cps_off = lbp_off + len(base)
    total = cps_off + len(suffix)
    link_info = struct.pack("<IIIIIII", total, header_size, 0x1, vol_off, lbp_off, cnrl_off, cps_off)
    link_info += volume_id + base + suffix

    def sdata(s):
        return struct.pack("<H", len(s)) + s.encode("utf-16-le")

    out = header + link_info
    out += sdata(name_unicode)
    out += sdata(workdir_ascii)
    out += sdata(icon_unicode)
    return out

def parse(path):
    b = open(path, "rb").read()
    assert struct.unpack_from("<I", b, 0)[0] == 0x4C
    flags = struct.unpack_from("<I", b, 20)[0]
    p = 0x4C
    info = {}
    if flags & 0x2:
        li_size, li_hdr, li_flags, vol_off, lbp_off, cnrl, cps = struct.unpack_from("<IIIIIII", b, p)
        base = b[p + lbp_off: b.index(b"\x00", p + lbp_off)].decode("ascii", "replace")
        info["LinkInfoSize"] = li_size
        info["LocalBasePath"] = base
        p += li_size
    def rd():
        nonlocal p
        n = struct.unpack_from("<H", b, p)[0]; p += 2
        s = b[p:p + n * 2].decode("utf-16-le"); p += n * 2
        return s
    if flags & 0x4: info["Name"] = rd()
    if flags & 0x10: info["WorkingDir"] = rd()
    if flags & 0x40: info["IconLocation"] = rd()
    info["Flags"] = hex(flags)
    info["Size"] = len(b)
    return info

if __name__ == "__main__":
    target = r"D:\xiaojuWorld\renewal\dist\run0170.cmd"
    workdir = r"D:\xiaojuWorld\renewal\dist"
    icon = r"D:\xiaojuWorld\renewal\dist\皇家精工全图0170\XiaojuWorld.exe"
    name = "皇家精工全图 0170（山海星轮）"
    desk = os.path.join(os.path.expanduser("~"), "Desktop")
    out = os.path.join(desk, name + ".lnk")
    data = build_lnk(target, workdir, icon + ",0", name, "")
    open(out, "wb").write(data)
    print("written", out, len(data), "bytes")
    print(parse(out))
