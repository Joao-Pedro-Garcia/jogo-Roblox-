#!/usr/bin/env bash
# Roda uma suíte repartida por filtro (ONLY), em paralelo. Uso: tools/ptest.sh cliente "telas da base" surdina plantonista
# Mostra só o que importa: uma linha por teste e os erros resumidos.
cd "$(dirname "$0")/.."
suite="$1"; shift
dir="$(mktemp -d)"
i=0
for only in "$@"; do i=$((i + 1)); (ONLY="$only" timeout "${LIMIT:-100}" tools/test.sh "$suite" > "$dir/$(printf %02d $i).txt" 2>&1 || true) & done
wait
cat "$dir"/*.txt | grep -vE '^■|^$|passaram|sim/runner|function test$|spec:[0-9]+$|\[C\]|^stack traceback|sim/Kernel' | cut -c1-"${WIDTH:-360}"
echo "TOTAL: $(cat "$dir"/*.txt | grep -c '✓') passaram, $(cat "$dir"/*.txt | grep -cE '^  ✗') falharam"
rm -r "$dir"
