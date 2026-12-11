#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
hud_frame.py v4 —— 透明背景 + 任意分辨率自适应 + 多模块合成
坐标全是 0~1 比例，按 --screen WxH 换算；未画到的地方保持空（alpha 全 0 语义）。
透明要真生效，车机上那个注入库得先去 glClear、改成只叠加。
"""
import math, os, struct, sys, time

SEG = {"0":"abcdef","1":"bc","2":"abdeg","3":"abcdg","4":"bcfg",
       "5":"acdfg","6":"acdefg","7":"abc","8":"abcdefg","9":"abcdfg",":":"ag"}
LIGHTS = {"red":(255,46,46),"green":(0,210,80),"yellow":(255,196,0),"none":(130,130,130)}
WHITE=(255,255,255); GREY=(70,70,70)

class Canvas:
    def __init__(self, w, h, zone=None):
        self.w=int(w); self.h=int(h); self.z=zone or (0.0,0.0,1.0,1.0); self.rects=[]
    def px(self,x,y,w,h):
        zx0,zy0,zx1,zy1=self.z; fw=zx1-zx0; fh=zy1-zy0
        return (int(round((zx0+x*fw)*self.w)), int(round((zy0+y*fh)*self.h)),
                max(1,int(round(w*fw*self.w))), max(1,int(round(h*fh*self.h))))
    def add(self,x,y,w,h,c,a=255):
        rx,ry,rw,rh=self.px(x,y,w,h)
        if rx<0: rw+=rx; rx=0
        if ry<0: rh+=ry; ry=0
        if rx+rw>self.w: rw=self.w-rx
        if ry+rh>self.h: rh=self.h-ry
        if rw>0 and rh>0: self.rects.append((rx,ry,rw,rh,(c[0],c[1],c[2],a)))
    def num(self,text,x,y,h,c,a=255):
        s=h/7.0; t=max(0.006,s/3.0); w=4*s
        for ch in text:
            g=SEG.get(ch)
            if not g: x+=w+s; continue
            if "a" in g: self.add(x,y,w,t,c,a)
            if "d" in g: self.add(x,y+h-t,w,t,c,a)
            if "g" in g: self.add(x,y+h/2-t/2,w,t,c,a)
            if "f" in g: self.add(x,y,t,h/2,c,a)
            if "e" in g: self.add(x,y+h/2,t,h/2,c,a)
            if "b" in g: self.add(x+w-t,y,t,h/2,c,a)
            if "c" in g: self.add(x+w-t,y+h/2,t,h/2,c,a)
            x+=w+s
    def _dot(self,x,y,d,c,a):
        self.rects.append((max(0,int(round(x-d/2))), max(0,int(round(y-d/2))), int(d), int(d), (c[0],c[1],c[2],a)))
    def disc(self,cx,cy,r,c,a=255):
        zx0,zy0,zx1,zy1=self.z; fw=zx1-zx0; fh=zy1-zy0
        px=(zx0+cx*fw)*self.w; py=(zy0+cy*fh)*self.h
        R=min(r*fw*self.w, r*fh*self.h)
        d=max(3,int(R*0.05))
        n=int(2*math.pi*R/(d*1.7))
        for i0 in range(n):
            ang=2*math.pi*i0/n
            self._dot(px+R*math.cos(ang), py+R*math.sin(ang), d, tuple(int(v*0.45) for v in c), a)
        gap=R*0.135
        for iy in range(-2,3):
            for ix in range(-3,4):
                if ix*ix/10.0+iy*iy/5.0<=0.95:
                    self._dot(px+ix*gap, py+iy*gap, d, c, a)
    def bar(self,x,y,w,h,ratio,c,a=255):
        self.add(x,y,w,h,GREY,a)
        self.add(x,y,max(w*0.03, w*min(1.0,max(0.0,ratio))),h,c,a)
    def arrow(self,cx,cy,size,d,c,a=255):
        st=size/12.0
        if d in ("left","right"): self.add(cx-size/2, cy-st/2, size, st, c,a)
        else: self.add(cx-st/2, cy-size/2, st, size, c,a)

def traffic(cv,light,count,direction="straight",theme="dark"):
    c=LIGHTS.get(light,LIGHTS["none"])
    if theme=="light":
        main=(22,22,22); stroke=(255,255,255)
        c=tuple(int(v*0.75) for v in c)
    elif theme=="hud":
        main=(255,255,255); stroke=(0,0,0)
    else:
        main=WHITE; stroke=(55,55,55)
    cv.disc(0.27,0.44,0.15,c)
    txt=str(int(count)); s=0.052 if len(txt)<=2 else 0.038
    tw=len(txt)*4*s+(len(txt)-1)*s
    x=0.42+(0.52-tw)/2
    for dx,dy in ((0.004,0),(-0.004,0),(0,0.005),(0,-0.005),(0.004,0.005),(-0.004,-0.005)):
        cv.num(txt,x+dx,0.30+dy,7*s,stroke)
    cv.num(txt,x,0.30,7*s,main)
    cv.bar(0.13,0.86,0.74,0.05,int(count)/60.0,c,a=255)
    if direction in ("left","right"): cv.arrow(0.90,0.72,0.12,direction,c)

def pack(rects,seq=None):
    if seq is None: seq=int(time.time())&0xFFFFFFFF
    body=b"".join(struct.pack("<iiiiBBBB",x,y,w,h,c[0],c[1],c[2],c[3]) for (x,y,w,h,c) in rects)
    return struct.pack("<4sII",b"HUDR",seq,len(rects))+body

def write_atomic(d,path):
    t=path+".tmp"; open(t,"wb").write(d); os.rename(t,path)

def read_frame(path):
    d=open(path,"rb").read(); m,seq,n=struct.unpack("<4sII",d[:12])
    if m!=b"HUDR" or len(d)!=12+20*n: raise ValueError("坏帧:"+path)
    return [struct.unpack("<iiiiBBBB",d[12+20*i:32+20*i]) for i in range(n)]

def overlap(a,b):
    return not (a[0]+a[2]<=b[0] or b[0]+b[2]<=a[0] or a[1]+a[3]<=b[1] or b[1]+b[3]<=a[1])

def preview(rects,path,w,h,mode="grid"):
    from PIL import Image, ImageDraw
    img=Image.new("RGBA",(w,h),(0,0,0,0)); d=ImageDraw.Draw(img)
    for (x,y,rw,rh,c) in rects:
        d.rectangle([x,y,x+rw-1,y+rh-1], fill=(c[0],c[1],c[2],c[3]))
    if mode=="white": chk=Image.new("RGB",(w,h),(238,238,240))
    elif mode=="black": chk=Image.new("RGB",(w,h),(12,12,14))
    else:
        chk=Image.new("RGB",(w,h),(30,30,32)); cd=ImageDraw.Draw(chk)
        for yy in range(0,h,24):
            for xx in range(0,w,24):
                if (xx//24+yy//24)%2==0: cd.rectangle([xx,yy,xx+23,yy+23],fill=(52,52,56))
    chk.paste(img,(0,0),img); chk.save(path); print("预览 %s %dx%d"%(path,w,h))

def main(argv):
    if len(argv)<2: print(__doc__); return 2
    cmd=argv[1]; o="hud_rect.bin"; args={}; pos=[]; i=2
    while i<len(argv):
        if argv[i] in ("-o","--out") and i+1<len(argv): o=argv[i+1]; i+=2
        elif argv[i].startswith("--") and i+1<len(argv): args[argv[i][2:]]=argv[i+1]; i+=2
        else: pos.append(argv[i]); i+=1
    if cmd=="check":
        d=read_frame(pos[0] if pos else o); print("count", len(d), "ok"); return 0
    if cmd=="combine":
        groups=[]; bad=0
        for f in pos:
            groups.append([(x,y,rw,rh,(r,g,b,al)) for (x,y,rw,rh,r,g,b,al) in read_frame(f)])
        merged=[r for g in groups for r in g]
        for i1 in range(len(groups)):
            for i2 in range(i1+1,len(groups)):
                for a1 in groups[i1]:
                    for b1 in groups[i2]:
                        if overlap(a1,b1): bad+=1
        print("合并 %d 模块 / %d 条 / 互压 %d 处"%(len(pos),len(merged),bad))
        write_atomic(pack(merged),o)
        if args.get("preview"):
            sw,sh=(int(v) for v in args.get("screen","1120x780").split("x"))
            preview(merged,args["preview"],sw,sh)
        return 0
    sw,sh=(int(v) for v in args.get("screen","1120x780").split("x"))
    zone=tuple(float(v) for v in args["zone"].split(",")) if args.get("zone") else None
    cv=Canvas(sw,sh,zone); a=int(args.get("alpha","255"))
    if cmd=="traffic":
        traffic(cv,args.get("light","red"),int(args.get("count","16")),args.get("dir","straight"),args.get("theme","dark"))
    elif cmd=="box":
        cv.add(0,0,1,1,tuple(int(v) for v in args.get("color","20,20,20").split(",")),a)
    else:
        print("未知命令"); return 2
    write_atomic(pack(cv.rects),o); print("写入 %s：%d 条"%(o,len(cv.rects)))
    if args.get("preview"): preview(cv.rects,args["preview"],sw,sh,args.get("check","grid"))
    return 0

if __name__=="__main__": sys.exit(main(sys.argv))
