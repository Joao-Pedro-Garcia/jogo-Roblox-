#!/usr/bin/env bash
# Todos os testes, em ondas paralelas de ~1 min cada. Uso: tools/all.sh [1|2|3|4]   (sem número: todas)
cd "$(dirname "$0")/.."
run() { tools/ptest.sh "$@"; }
one() { (tools/test.sh util; tools/test.sh gen; tools/test.sh textos; tools/test.sh dados; tools/test.sh conteudo; tools/test.sh sim.spec; tools/test.sh objetos; tools/test.sh sons; tools/test.sh interface_base) 2>&1 | grep -E "✓|✗|^/home|passaram" & (tools/test.sh salas_a; tools/test.sh salas_b) 2>&1 | grep -E "✓|✗|problemas|passaram" | cut -c1-300 & tools/test.sh caos 2>&1 | grep -E "✓|✗|passaram" & wait; }
two() { run ia surdina plantonista observado arquivista acompanhante inquilino vítima; }
three() { run cliente "telas da base" surdina plantonista observado arquivista acompanhante inquilino; }
four() { run partida barro_preto morro_do_eco poco_zero; }
case "${1:-todas}" in 1) one ;; 2) two ;; 3) three ;; 4) four ;; *) one; two; three; four ;; esac
