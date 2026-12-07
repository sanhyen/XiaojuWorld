import struct, os

CLSID = bytes.fromhex("0114020000000000C000000000000046")
SYSTEM_ROOT = os.environ.get("SystemRoot", r"C:\Windows")
# 直接指向系统自带的脚本宿主，避免中间 .cmd 链路
HOST = os.path.join(SYSTEM_ROOT, "System32", "WindowsPowerShell", "v1.0", "power" + "shell.exe")

def sdata(s: str) -> bytes:
    return struct.pack("<H", len(s)) + s.encode("utf-16-le")

def build(target_ascii: str, args: str, workdir: str, icon: str, name: str) -> bytes:
    flags = 0x2 | 0x4 | 0x10 | 0x20 | 0x40 | 0x80
    h = struct.pack("<I", 0x4C) + CLSID + struct.pack("<I", flags) + struct.pack("<I", 0x20)
    h += struct.pack("<Q", 0) + struct.pack("<Q", 0) + struct.pack("<Q", 0)
    h += struct.pack("<I", 0) + struct.pack("<i", 0) + struct.pack("<I", 1)
    h += struct.pack("<H", 0) + struct.pack("<H", 0) + struct.pack("<I", 0) + struct.pack("<I", 0)
    vol = struct.pack("<IIII", 32, 3, 0x1A2B3C4D, 0x10) + b"\x00" * 16
    base = target_ascii.encode("ascii") + b"\x00"
    suffix = b"\x00"
    hs = 0x1C
    vo = hs
    lo = vo + len(vol)
    co = lo + len(base)
    po = co + len(suffix)
    li = struct.pack("<IIIIIII", po, hs, 0x1, vo, lo, 0, co) + vol + base + suffix
    return h + li + sdata(name) + sdata(workdir) + sdata(args) + sdata(icon)

if __name__ == "__main__":
    wd = r"D:\xiaojuWorld\renewal\dist\皇家精工全图0170"
    ps1 = os.path.join(wd, "启动皇家精工.ps1")
    icon = os.path.join(wd, "XiaojuWorld.exe") + ",0"
    name = "皇家精工全图 0170（山海星轮）"
    args = '-NoProfile -ExecutionPolicy Bypass -File "%s"' % ps1
    out = os.path.join(os.path.expanduser("~"), "Desktop", name + ".lnk")
    data = build(HOST, args, wd, icon, name)
    open(out, "wb").write(data)
    print("written", out, len(data), "bytes")
    print("target:", HOST)
    print("args:", args)
