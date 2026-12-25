# Napkin Runbook

## Curation Rules
- Re-prioritize on every read.
- Keep recurring, high-value notes only.
- Max 10 items per category.
- Each item includes date + "Do instead".

## Execution & Validation (Highest Priority)
1. **[2026-12-25] Sem Studio neste ambiente: nada visual/físico é "testado" só por rodar no Lune**
   Do instead: rodar `tools/check.sh`, `tools/test.sh` e dizer no relatório o que só o Studio prova (física, áudio, toque real, 6 clientes reais).
2. **[2026-12-25] Arquivo `X.luau` ao lado de pasta `X/` vira dois filhos com o mesmo nome no Rojo e quebra `require`**
   Do instead: usar `X/init.luau`; `tools/check.sh` acusa duplicatas.
3. **[2026-12-25] EditableMesh/EditableImage não replicam do servidor**
   Do instead: criar no cliente, em `pcall`, com plano B em Parts; publicado exige "Allow Mesh / Image APIs".

4. **[2026-12-25] Olhar imagem acha o que teste não acha (chave infinita, móvel flutuando, legenda sobre papel)**
   Do instead: depois de mudar visual, rodar `tools/visual/batch.sh`, `tools/visual/ui_sheets.sh` e abrir a folha.
5. **[2026-12-25] Suítes grandes passam de 1 min**
   Do instead: `tools/ptest.sh suite filtro1 filtro2 …` (paralelo) e imagens em segundo plano.

## Shell & Command Reliability
1. **[2026-12-25] GitHub Releases, crates.io/api e setup.rbxcdn.com são bloqueados; index.crates.io e git clone público funcionam**
   Do instead: `cargo install --root /opt/rbxtools lune rojo selene stylua`; compilar luau-lsp do código-fonte; `source tools/env.sh`.
2. **[2026-12-25] Selene não baixa a std "roblox" aqui**
   Do instead: usar `nonada.yml` (já configurado); quem valida API do Roblox é o luau-lsp.
3. **[2026-12-25] Workflow roda no máximo 8 agentes por vez; o 9º espera na fila**
   Do instead: até 8 trabalhos por workflow; caminho crítico primeiro.

## Domain Behavior Guardrails
1. **[2026-12-25] Só 11 sons embutidos existem no cliente atual (docs/EMBUTIDOS.md)**
   Do instead: usar nomes de `Config/Sounds.luau`; som próprio entra por `SoundIds.luau` depois do envio.
2. **[2026-12-25] Geração tem de ser determinística**
   Do instead: `Util/Rng` com `fork(rotulo)`; nunca `math.random` em `Shared/Gen`.

3. **[2026-12-25] O simulador é permissivo: não pega altura de nascimento, ResetOnSpawn, câmera nem streaming**
   Do instead: imaginar o motor real, escrever o caso em `tests/critica.spec.luau` e marcar como "não testado no Studio" no relatório.

4. **[2026-12-25] Teste de cena de captura tem de olhar pelos olhos do AMIGO, quadro a quadro, inclusive depois do fim**
   Do instead: usar `visible()` em `tests/critica.spec.luau` e `tools/visual/deaths.sh`; o corpo real só se esconde por `Creatures/Veil`.
5. **[2026-12-25] Variáveis de shell não passam de uma chamada para outra: nunca `rm $VAR/*`**
   Do instead: caminho literal ou script com `set -u`.

## User Directives
1. **[2026-12-25] Usuário é leigo em Studio e fala português; quer o jogo inteiro pronto para abrir quando conectar o Studio**
   Do instead: entregar `.rbxl` pronto, passos curtos em português, sem jargão.
2. **[2026-12-25] Teto de modelo: Opus 5.6 High (última ordem); ultracode desligado**
   Do instead: trabalhar direto, sem Workflow, até nova ordem.
3. **[2026-12-25] Notas honestas com evidência; nunca 10 sem prova; não inventar teste**
   Do instead: classificar cada sistema em testado / não testado / parcial / bloqueado.
4. **[2026-12-25] Só recursos grátis; nada de geração paga; Sketchfab apenas CC0/CC-BY com crédito**
   Do instead: modelar no Blender por script e com peças nativas.
- **[2026-12-25] Quer mortes com membros arrancados à vista do amigo, mas liberado para todas as idades**: casca oca, nunca sangue, osso ou carne.
