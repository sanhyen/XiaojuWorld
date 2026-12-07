import struct, json, sys
b=open(sys.argv[1],'rb').read()
p=4
cnt=struct.unpack_from("<I",b,p)[0]; p+=4
def rs():
    global p
    n=struct.unpack_from("<I",b,p)[0]; p+=4
    s=b[p:p+n].decode('utf-8'); p+=n
    return s
def rstr():
    global p
    n=struct.unpack_from("<I",b,p)[0]; p+=4
    s=b[p:p+n].decode('utf-8'); p+=n
    if p<len(b) and b[p]==0: p+=1
    return s
def rv():
    global p
    t=struct.unpack_from("<I",b,p)[0]; p+=4
    if t==0: return None
    if t==1: v=bool(struct.unpack_from("<I",b,p)[0]); p+=4; return v
    if t==2: v=struct.unpack_from("<i",b,p)[0]; p+=4; return v
    if t==3: v=struct.unpack_from("<d",b,p)[0]; p+=8; return v
    if t==4: return rstr()
    if t==5: v=list(struct.unpack_from("<2f",b,p)); p+=8; return v
    if t==6: v=list(struct.unpack_from("<2i",b,p)); p+=8; return v
    if t==7: v=list(struct.unpack_from("<4f",b,p)); p+=16; return v
    if t==8: v=list(struct.unpack_from("<4i",b,p)); p+=16; return v
    if t==9: v=list(struct.unpack_from("<3f",b,p)); p+=12; return v
    if t==10: v=list(struct.unpack_from("<3i",b,p)); p+=12; return v
    if t==11: v=list(struct.unpack_from("<6f",b,p)); p+=24; return v
    if t==12: v=list(struct.unpack_from("<4f",b,p)); p+=16; return v
    if t==13: v=list(struct.unpack_from("<4i",b,p)); p+=16; return v
    if t==14: v=list(struct.unpack_from("<4f",b,p)); p+=16; return v
    if t==15: v=list(struct.unpack_from("<4f",b,p)); p+=16; return v
    if t==16: v=list(struct.unpack_from("<6f",b,p)); p+=24; return v
    if t==17: v=list(struct.unpack_from("<9f",b,p)); p+=36; return v
    if t==18: v=list(struct.unpack_from("<12f",b,p)); p+=48; return v
    if t==19: v=list(struct.unpack_from("<16f",b,p)); p+=64; return v
    if t==20: v=list(struct.unpack_from("<4f",b,p)); p+=16; return v
    if t==21: return rstr()
    if t==22: return rstr()
    if t==23: return None
    if t==24: return None
    if t==27:
        n=struct.unpack_from("<I",b,p)[0]; p+=4
        d={}
        for _ in range(n):
            k=rv(); v=rv(); d[str(k)]=v
        return d
    if t==28:
        n=struct.unpack_from("<I",b,p)[0]; p+=4
        return [rv() for _ in range(n)]
    if t==29:
        n=struct.unpack_from("<I",b,p)[0]; p+=4; v=list(b[p:p+n]); p+=n; return v
    if t==30:
        n=struct.unpack_from("<I",b,p)[0]; p+=4; v=list(struct.unpack_from("<%di"%n,b,p)); p+=4*n; return v
    if t==31:
        n=struct.unpack_from("<I",b,p)[0]; p+=4; v=list(struct.unpack_from("<%dq"%n,b,p)); p+=8*n; return v
    if t==32:
        n=struct.unpack_from("<I",b,p)[0]; p+=4; v=list(struct.unpack_from("<%df"%n,b,p)); p+=4*n; return v
    if t==33:
        n=struct.unpack_from("<I",b,p)[0]; p+=4; v=list(struct.unpack_from("<%dd"%n,b,p)); p+=8*n; return v
    if t==34:
        n=struct.unpack_from("<I",b,p)[0]; p+=4; return [rstr() for _ in range(n)]
    if t==35:
        n=struct.unpack_from("<I",b,p)[0]; p+=4; v=list(struct.unpack_from("<%df"%(2*n),b,p)); p+=8*n; return v
    if t==36:
        n=struct.unpack_from("<I",b,p)[0]; p+=4; v=list(struct.unpack_from("<%df"%(3*n),b,p)); p+=12*n; return v
    if t==37:
        n=struct.unpack_from("<I",b,p)[0]; p+=4; v=list(struct.unpack_from("<%df"%(4*n),b,p)); p+=16*n; return v
    raise SystemExit(f"unknown type {t} at {p}")
out={}
for i in range(cnt):
    name=rs()
    vlen=struct.unpack_from("<I",b,p)[0]; p+=4
    end=p+vlen
    val=rv()
    p=end
    out[name]=val
json.dump(out, open(sys.argv[2],"w",encoding="utf-8"), ensure_ascii=False, indent=1)
print("entries:",len(out))
