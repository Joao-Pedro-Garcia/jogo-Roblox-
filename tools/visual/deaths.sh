#!/usr/bin/env bash
# Desfecho das capturas, quadro a quadro, visto por um colega. Uso: tools/visual/deaths.sh folha.jpg criatura[:lado] ...
set -eu
cd "$(dirname "$0")/../.."
sheet="$1"; shift; dir="$(mktemp -d)"
for item in "$@"; do
  IFS=: read -r kind side <<< "$item"
  (SIDE="${side:-}" ONLY_END=1 timeout 58 lune run tools/sim/captures.luau "$kind" "$dir" death 2>&1 | tail -"${LINES_OUT:-3}" | cut -c1-260) &
done
wait
list=(); for f in "$dir"/*.json; do list+=("$f:0"); done
COLS=4 RES="${RES:-480x300}" SAMPLES="${SAMPLES:-4}" tools/visual/batch.sh "$sheet" "${list[@]}" > /dev/null
rm -r "$dir"
