#!/usr/bin/env bash
# Três partidas em paralelo (uma por instalação). Uso: SKILL=0.25 STAY=560 tools/sim/trio.sh seed [pessoas]
cd "$(dirname "$0")/../.."
for f in barro_preto morro_do_eco poco_zero; do (LOG=1 timeout 57 lune run tools/sim/watch.luau $f ${1:-1} ${2:-6} 1300 120 > /tmp/w_$f.txt 2>&1) & done; wait
for f in barro_preto morro_do_eco poco_zero; do echo "=== $f"; grep -vE "^      |não chegou|World\]" /tmp/w_$f.txt | cut -c1-${WIDTH:-400}; done
