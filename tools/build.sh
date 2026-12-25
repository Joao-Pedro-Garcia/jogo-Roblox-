#!/usr/bin/env bash
# Gera o arquivo do jogo para abrir no Roblox Studio: NaoSaiaComAsMaosVazias.rbxl
set -euo pipefail
source "$(dirname "$0")/env.sh"
cd "$ROOT"
mkdir -p build
rojo build default.project.json --output build/base.rbxl
# coloca no lugar uma prévia da base e de uma instalação, para o mapa aparecer já no modo de edição
if ! lune run tools/sim/bake.luau build/base.rbxl NaoSaiaComAsMaosVazias.rbxl; then
	echo "[build] prévia falhou; entregando o lugar sem prévia"
	cp build/base.rbxl NaoSaiaComAsMaosVazias.rbxl
fi
ls -la NaoSaiaComAsMaosVazias.rbxl
