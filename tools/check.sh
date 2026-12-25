#!/usr/bin/env bash
# Análise estática. Uso: tools/check.sh [arquivos ou pastas] (padrão: src). Mostra só problemas.
set -uo pipefail
source "$(dirname "$0")/env.sh"
cd "$ROOT"
targets=("$@"); [ ${#targets[@]} -eq 0 ] && targets=(src)
status=0
map="$(mktemp -t sourcemap.XXXXXX.json)"
trap 'rm -f "$map"' EXIT
rojo sourcemap default.project.json --include-non-scripts --output "$map" >/dev/null || exit 1
if command -v stylua >/dev/null; then stylua --check "${targets[@]}" >/dev/null 2>&1 || { stylua "${targets[@]}" || status=1; echo "[stylua] formatado"; }; fi
if command -v selene >/dev/null; then selene --quiet "${targets[@]}" || status=1; fi
luau-lsp analyze --flag:LuauSolverV2=false --definitions=@roblox="$GLOBAL_TYPES" --sourcemap="$map" --base-luaurc=.luaurc --ignore="tools/**" --ignore="tests/**" "${targets[@]}" 2>&1 \
	| grep -vE '^\[INFO\]|^\[WARN\]' || true
exit $status
