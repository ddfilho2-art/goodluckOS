#!/usr/bin/env python3
"""Validate base MBR, preserved stock bootloader sectors and A33 Panel 1 kernel."""
import argparse, hashlib, struct
from pathlib import Path
SECTOR=512
END=172032
ROOTFS=262144
HOME=1048576
STOCK_SHA="8463153598470d306a8706a7828a75eaf1b9ba2f915a3164a6b10eb00f31d914"

def hash_file(path):
    h=hashlib.sha256()
    with path.open("rb") as f:
        for b in iter(lambda:f.read(8*1024*1024),b""): h.update(b)
    return h.hexdigest()

def read_exact(f,n):
    b=f.read(n)
    if len(b)!=n: raise SystemExit("ERROR: short read during image verification")
    return b

def partitions(mbr):
    out=[]
    for i in range(4):
        e=mbr[446+i*16:446+(i+1)*16]
        typ=e[4]
        start,count=struct.unpack_from("<II",e,8)
        if typ: out.append((i+1,typ,start,count))
    return out

def main():
    p=argparse.ArgumentParser()
    for arg in ("image","base","stock","kernel"): p.add_argument("--"+arg,required=True,type=Path)
    a=p.parse_args()
    size=a.image.stat().st_size
    if size!=a.base.stat().st_size: raise SystemExit("ERROR: output and base image sizes differ")
    sh=hash_file(a.stock)
    if sh!=STOCK_SHA: raise SystemExit("ERROR: stock prefix SHA-256 mismatch")
    ks=a.kernel.stat().st_size
    off=END*SECTOR
    if ks<=8 or ks>(ROOTFS-END)*SECTOR: raise SystemExit(f"ERROR: kernel length invalid: {ks}")
    if a.kernel.open("rb").read(8)!=b"ANDROID!": raise SystemExit("ERROR: Android boot magic missing")
    with a.image.open("rb") as fi,a.base.open("rb") as fb,a.stock.open("rb") as fs,a.kernel.open("rb") as fk:
        if read_exact(fi,SECTOR)!=read_exact(fb,SECTOR): raise SystemExit("ERROR: MBR sector 0 differs from official GoodLuckOS base")
        fi.seek(SECTOR); fs.seek(SECTOR)
        n=(END-1)*SECTOR
        if read_exact(fi,n)!=read_exact(fs,n): raise SystemExit("ERROR: stock bootloader sectors 1..172031 not preserved")
        fi.seek(off)
        if read_exact(fi,ks)!=read_exact(fk,ks): raise SystemExit("ERROR: Panel 1 kernel not written at sector 172032")
        fi.seek(off+ks); fb.seek(off+ks)
        while True:
            b=fb.read(8*1024*1024)
            if not b: break
            if read_exact(fi,len(b))!=b: raise SystemExit("ERROR: unexpected changed bytes after kernel region")
        fi.seek(0); mbr=read_exact(fi,SECTOR)
    if mbr[510:512]!=b"\x55\xaa": raise SystemExit("ERROR: MBR signature missing")
    ps=partitions(mbr)
    if len(ps)!=2: raise SystemExit(f"ERROR: expected 2 primary partitions, got {ps}")
    if ps[0][1]!=0x83 or ps[0][2]!=ROOTFS: raise SystemExit(f"ERROR: Linux partition unexpected: {ps[0]}")
    if ps[1][1] not in (0x0b,0x0c) or ps[1][2]!=HOME: raise SystemExit(f"ERROR: HOME partition unexpected: {ps[1]}")
    print(f"Image bytes: {size}; partitions: {ps}")
    print(f"Stock prefix SHA-256: {sh}")
    print(f"Kernel SHA-256: {hash_file(a.kernel)}")
    print("PASS: stock bootloader, MBR, partition layout and A33 Panel 1 kernel")
if __name__=="__main__": main()
