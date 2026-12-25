#!/usr/bin/env bash
# Ritmo: seis partidas de robôs com equipes diferentes. SKILL (0..1) = atenção; STAY = segundos mínimos lá dentro
cd "$(dirname "$0")/../.."
n=0
for c in "barro_preto 41 1" "morro_do_eco 42 3" "poco_zero 43 6" "barro_preto 44 6" "poco_zero 45 2" "morro_do_eco 46 6"; do set -- $c
(LOG=1 STAY=${STAY:-540} SKILL=${SKILL:-0.45} timeout 57 lune run tools/sim/watch.luau $1 $2 $3 1300 60 > /tmp/bal_$2.txt 2>&1) & n=$((n+1)); [ $n -ge 4 ] && wait -n; done; wait
for s in 41 42 43 44 45 46; do
	f=/tmp/bal_$s.txt
	echo "$s: $(grep -oE '^fim [a-z]+' $f) aos $(grep -E '^ *[0-9]+ vac' $f | tail -1 | awk '{print $1" s, vacância "$3}') | $(grep -c 'surgiu' $f) criaturas | $(grep -c resgatou $f) resgates | $(grep -oE 'absen|capt p' $f | sort | uniq -c | tr '\n' ' ')$(grep -E '^ERRO' $f | head -1 | cut -c1-200)"
done
