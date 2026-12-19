#!/usr/bin/env python3
"""Verify the public GA36-MB A33 Gecko stock prefix and script.bin identity."""
import argparse, hashlib, struct, sys
from pathlib import Path
EXPECTED_STOCK="8463153598470d306a8706a7828a75eaf1b9ba2f915a3164a6b10eb00f31d914"
EXPECTED_SCRIPT="f6b72e9705f528c42ca5bef7ee39fddfd9ddc5369d365c17324ca6d9f8770898"
SIZE=128*1024*1024
OFFSET=20340736
LENGTH=131072

def parse_length(b):
    if len(b)<16: raise ValueError("short script.bin header")
    n=struct.unpack_from("<I",b,0)[0]
    if n>256: raise ValueError(f"unreasonable section count {n}")
    end=16+n*40
    if end>len(b): raise ValueError("section table exceeds region")
    for i in range(n):
        p=16+i*40
        count=struct.unpack_from("<i",b,p+32)[0]
        off=struct.unpack_from("<i",b,p+36)[0]*4
        if count<0 or off<0: raise ValueError(f"malformed section {i}")
        table_end=off+count*40
        if table_end>len(b): raise ValueError(f"entry table {i} exceeds region")
        end=max(end,table_end)
        for j in range(count):
            q=off+j*40
            dataoff=struct.unpack_from("<i",b,q+32)[0]*4
            words=struct.unpack_from("<I",b,q+36)[0]&0xffff
            if dataoff<0 or dataoff+words*4>len(b): raise ValueError(f"entry {i}.{j} out of range")
            end=max(end,dataoff+words*4)
    return end

def main():
    p=argparse.ArgumentParser()
    p.add_argument("stock_image",type=Path)
    a=p.parse_args()
    data=a.stock_image.read_bytes()
    if len(data)!=SIZE: raise SystemExit(f"ERROR: stock image is {len(data)} bytes, expected {SIZE}")
    h=hashlib.sha256(data).hexdigest()
    if h!=EXPECTED_STOCK: raise SystemExit(f"ERROR: stock dump SHA mismatch: {h}")
    region=data[OFFSET:OFFSET+LENGTH]
    try: n=parse_length(region)
    except ValueError as e: raise SystemExit(f"ERROR: script.bin parse: {e}")
    sh=hashlib.sha256(region[:n]).hexdigest()
    if sh!=EXPECTED_SCRIPT: raise SystemExit(f"ERROR: wrong board variant; script.bin SHA={sh}")
    print(f"Stock prefix SHA-256: {h}")
    print(f"script.bin bytes: {n}; SHA-256: {sh}")
    print("Verified hardware identity: GA36-MB A33 Gecko")
if __name__=="__main__": main()
