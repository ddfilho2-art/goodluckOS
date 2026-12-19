#!/usr/bin/env python3
"""Validate stock bootloader splice, Panel 1 kernel, MBR and formatted filesystems."""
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
        for b in iter(lambda:f.read(8*1024*1024),b""):
            h.update(b)
    return h.hexdigest()

def read_exact(f,n):
    b=f.read(n)
    if len(b)!=n:
        raise SystemExit("ERROR: short read during image verification")
    return b

def partitions(mbr):
    out=[]
    for i in range(4):
        e=mbr[446+i*16:446+(i+1)*16]
        typ=e[4]
        start,count=struct.unpack_from("<II",e,8)
        if typ:
            out.append((i+1,typ,start,count))
    return out

def main():
    p=argparse.ArgumentParser()
    for arg in ("image","base","stock","kernel"):
        p.add_argument("--"+arg,required=True,type=Path)
    a=p.parse_args()
    size=a.image.stat().st_size
    if size!=a.base.stat().st_size:
        raise SystemExit("ERROR: output and base image sizes differ")
    if size < (HOME+1)*SECTOR:
        raise SystemExit("ERROR: image is too small for the HOME partition")
    sh=hash_file(a.stock)
    if sh!=STOCK_SHA:
        raise SystemExit("ERROR: stock prefix SHA-256 mismatch")
    ks=a.kernel.stat().st_size
    off=END*SECTOR
    if ks<=8 or ks>(ROOTFS-END)*SECTOR:
        raise SystemExit(f"ERROR: kernel length invalid: {ks}")
    with a.kernel.open("rb") as fk:
        if read_exact(fk,8)!=b"ANDROID!":
            raise SystemExit("ERROR: Android boot magic missing")
    with a.image.open("rb") as fi,a.base.open("rb") as fb,a.stock.open("rb") as fs,a.kernel.open("rb") as fk:
        # The official base owns sector zero and therefore the MBR/partition map.
        if read_exact(fi,SECTOR)!=read_exact(fb,SECTOR):
            raise SystemExit("ERROR: MBR sector 0 differs from official GoodLuckOS base")
        # Preserve the stock bootloader area byte-for-byte, excluding the MBR.
        fi.seek(SECTOR)
        fs.seek(SECTOR)
        n=(END-1)*SECTOR
        if read_exact(fi,n)!=read_exact(fs,n):
            raise SystemExit("ERROR: stock bootloader sectors 1..172031 not preserved")
        # The custom Panel 1 Android boot image must start at 84 MiB.
        fi.seek(off)
        if read_exact(fi,ks)!=read_exact(fk,ks):
            raise SystemExit("ERROR: Panel 1 kernel not written at sector 172032")
        fi.seek(0)
        mbr=read_exact(fi,SECTOR)
        # Filesystems are deliberately reformatted and populated in the image.
        # Validate their on-disk signatures instead of comparing formatted
        # partition bytes to the unformatted base image.
        fi.seek(ROOTFS*SECTOR+1024+0x38)
        ext4_magic=read_exact(fi,2)
        fi.seek(HOME*SECTOR+510)
        fat_boot_signature=read_exact(fi,2)
    if mbr[510:512]!=b"\x55\xaa":
        raise SystemExit("ERROR: MBR signature missing")
    ps=partitions(mbr)
    if len(ps)!=2:
        raise SystemExit(f"ERROR: expected 2 primary partitions, got {ps}")
    if ps[0][1]!=0x83 or ps[0][2]!=ROOTFS:
        raise SystemExit(f"ERROR: Linux partition unexpected: {ps[0]}")
    if ps[1][1] not in (0x0b,0x0c) or ps[1][2]!=HOME:
        raise SystemExit(f"ERROR: HOME partition unexpected: {ps[1]}")
    if int.from_bytes(ext4_magic,"little")!=0xEF53:
        raise SystemExit(f"ERROR: ext4 superblock magic missing at Linux partition (got {ext4_magic.hex()})")
    if fat_boot_signature!=b"\x55\xaa":
        raise SystemExit(f"ERROR: FAT boot sector signature missing (got {fat_boot_signature.hex()})")
    if ps[0][2]+ps[0][3] > ps[1][2]:
        raise SystemExit("ERROR: Linux and HOME partitions overlap")
    if ps[1][2]+ps[1][3] > size//SECTOR:
        raise SystemExit("ERROR: HOME partition extends beyond image size")
    print(f"Image bytes: {size}; partitions: {ps}")
    print(f"Stock prefix SHA-256: {sh}")
    print(f"Kernel SHA-256: {hash_file(a.kernel)}")
    print(f"Linux ext4 magic: {ext4_magic.hex()}")
    print(f"HOME FAT boot signature: {fat_boot_signature.hex()}")
    print("PASS: MBR, stock bootloader, A33 Panel 1 kernel, partition geometry, ext4 and FAT filesystems")

if __name__=="__main__":
    main()
