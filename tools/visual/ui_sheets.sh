#!/usr/bin/env bash
# Exporta e desenha todas as telas (PC e celular) e monta folhas. ui_sheets.sh pasta
root="$(cd "$(dirname "$0")/../.." && pwd)"; dir="$1"; mkdir -p "$dir"; cd "$root"
rm -f "$dir"/keyboard_* "$dir"/touch_*
for d in keyboard touch; do timeout 55 lune run tools/sim/screens.luau "$dir" $d 2>&1 | head -12 & done; wait
cd "$dir"; { for f in keyboard_*.json; do echo "$f 1280x720 mouse"; done; for f in touch_*.json; do echo "$f 844x390 touch"; done; } > lista
xargs -P 4 -L1 bash -c 'node '"$root"'/tools/visual/ui_render.mjs $0 ${0%.json}.png --viewport $1 --device $2 --report ${0%.json}.rep >/dev/null 2>${0%.json}.err' < lista
cat *.err | sort | uniq | head
python3 - <<'P'
import glob,json
from PIL import Image
def sheet(p,out,w,c):
    f=sorted(glob.glob(p)); im=[Image.open(x).convert("RGB") for x in f]; h=int(im[0].height*w/im[0].width)
    for part in range(0,len(im),c*4):
        g=im[part:part+c*4]; s=Image.new("RGB",(w*c,h*((len(g)+c-1)//c)))
        for i,x in enumerate(g): s.paste(x.resize((w,h),Image.LANCZOS),(w*(i%c),h*(i//c)))
        s.save(f"{out}_{part//(c*4)}.jpg",quality=88)
sheet("keyboard_*.png","pc",800,3); sheet("touch_*.png","cel",760,3)
for f in sorted(glob.glob("*.rep")):
    try: d=json.load(open(f))
    except Exception: continue
    for k,v in d.items():
        if isinstance(v,list) and v and k not in("nodes","guis","boxes"): print(f[:-4],k,len(v),json.dumps(v[0],ensure_ascii=False)[:170])
P
