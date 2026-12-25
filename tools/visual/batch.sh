#!/usr/bin/env bash
# Várias vistas, 4 por vez (1 núcleo cada), e uma folha de contato. batch.sh folha.png "mapa.json:indice" ...
sheet="$1"; shift; dir=$(mktemp -d)
printf '%s\n' "$@" | xargs -P 4 -I{} bash -c 'IFS=: read j i <<< "{}"; n=$(basename $j .json); mkdir -p '$dir'/$n; timeout 170 blender -b -t 1 -P "$(dirname "$0")/world_render.py" -- $j '$dir'/$n $i --samples ${SAMPLES:-12} > '$dir'/$n/$i.log 2>&1' "$0"
python3 - "$sheet" "$dir" <<'P'
import sys, glob
from PIL import Image
f = sorted(glob.glob(sys.argv[2] + "/*/*.png")); im = [Image.open(x).convert("RGB") for x in f]; w, h = im[0].size; c = int(__import__("os").environ.get("COLS", "2"))
s = Image.new("RGB", (w * c, h * ((len(im) + c - 1) // c)))
for i, x in enumerate(im): s.paste(x, (w * (i % c), h * (i // c)))
s.save(sys.argv[1], quality=90); print("\n".join(f))
P
