#!/usr/bin/env bash
# Testes sem Studio. Uso: tools/test.sh [filtro no nome do arquivo]
source "$(dirname "$0")/env.sh"
cd "$ROOT" && exec lune run tools/sim/runner.luau "$@"
