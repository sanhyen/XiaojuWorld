import struct, sys, json

class R:
    def __init__(self, b): self.b=b; self.p=0
    def u32(self):
        v=struct.unpack_from("<I",self.b,self.p)[0]; self.p+=4; return v
    def u64(self):
        v=struct.unpack_from("<Q",self.b,self.p)[0]; self.p+=8; return v
    def f32(self):
        v=struct.unpack_from("<f",self.b,self.p)[0]; self.p+=4; return v
    def f64(self):
        v=struct.unpack_from("<d",self.b,self.p)[0]; self.p+=8; return v
    def s(self):
        n=self.u32(); s=self.b[self.p:self.p+n].decode("utf-8", "replace"); self.p+=n; return s
    def pad(self):
        self.p += (-self.p) % 4

def variant(r, t=None):
    if t is None: t=r.u32()
    if t==0: return None
    if t==1: return bool(r.u32())
    if t==2: return r.u32()  # int (int32)
    if t==3: return r.u32()  # uint? 
    if t==4:  # float
        return r.f32()
    if t==5: return r.f64()
    if t==6:  # string
        return r.s()
    if t==7:  # vector2
        return [r.f32(), r.f32()]
    if t==8:  # vector2i
        return [struct.unpack_from("<i",r.b,r.p+4*i)[0] for i in range(2)] or None
    if t==9:  # rect2
        return [r.f32() for _ in range(4)]
    if t==10: return [r.u32() for _ in range(4)]  # rect2i
    if t==11: return [r.f32() for _ in range(3)]  # vector3
    if t==12: return [struct.unpack_from("<i",r.b,r.p+4*i)[0] for i in range(3)]
    if t==13: return [r.f32() for _ in range(2)]  # transform2d
    if t==14: return [r.f32() for _ in range(4)]  # plane
    if t==15: return [r.f32() for _ in range(3)]  # quat
    if t==16: return [r.f32() for _ in range(3)]  # aabb
    if t==17: return [r.f32() for _ in range(6)]  # basis
    if t==18: return [r.f32() for _ in range(12)] # transform3d
    if t==19:  # color
        return [r.f32() for _ in range(4)]
    if t==20:  # nodepath
        return r.s()
    if t==21:  # rid
        return None
    if t==22:  # object
        return None
    if t==23:  # dict
        n=r.u32(); d={}
        for _ in range(n):
            k=variant(r); v=variant(r); d[str(k)]=v
        return d
    if t==24:  # array
        n=r.u32(); return [variant(r) for _ in range(n)]
    if t==25:  # raw array
        n=r.u32(); return [variant(r) for _ in range(n)]
    if t==26: return r.u32()  # int32
    if t==27: return r.u64()  # int64
    if t==28: return r.f64()
    if t==29: return r.f32()
    if t==30: return r.s()  # stringname
    if t==31:  # vector4
        return [r.f32() for _ in range(4)]
    if t==32:  # vector4i
        return [struct.unpack_from("<i",r.b,r.p+4*i)[0] for i in range(4)]
    if t==33: return r.s()  # projection (skip, unlikely)
    if t>=34:  # packed arrays
        n=r.u32()
        if t==34: return list(r.b[r.p:r.p+n]); 
        if t in (35,):  # packed int32
            v=list(struct.unpack_from("<%di"%n, r.b, r.p)); r.p+=4*n; return v
        if t==36:  # packed int64
            v=list(struct.unpack_from("<%dq"%n, r.b, r.p)); r.p+=8*n; return v
        if t==37:  # packed float32
            v=list(struct.unpack_from("<%df"%n, r.b, r.p)); r.p+=4*n; return v
        if t==38:  # packed float64
            v=list(struct.unpack_from("<%dd"%n, r.b, r.p)); r.p+=8*n; return v
        if t==39:  # packed string
            v=[r.s() for _ in range(n)]; return v
        if t==40:  # packed vector2
            v=[struct.unpack_from("<2f",r.b,r.p+8*i) for i in range(n)]; r.p+=8*n; return v
        if t==41:
            v=[struct.unpack_from("<3f",r.b,r.p+12*i) for i in range(n)]; r.p+=12*n; return v
        if t==42:
            v=[struct.unpack_from("<4f",r.b,r.p+16*i) for i in range(n)]; r.p+=16*n; return v
        if t==43:
            v=[struct.unpack_from("<2i",r.b,r.p+8*i) for i in range(n)]; r.p+=8*n; return v
        if t==44:
            v=[struct.unpack_from("<3i",r.b,r.p+12*i) for i in range(n)]; r.p+=12*n; return v
        return None
    return None

b=open(sys.argv[1],'rb').read()
r=R(b)
assert b[:4]==b'ECFG', b[:4]
r.p=4
count=r.u32()
print("entries", count, file=sys.stderr)
out={}
for i in range(count):
    sect=r.s(); key=r.s(); val=variant(r)
    out.setdefault(sect,{})[key]=val
print(json.dumps(out, ensure_ascii=False, indent=1))
