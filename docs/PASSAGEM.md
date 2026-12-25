# PASSAGEM: para o Claude que está ligado ao Roblox Studio

Você vai continuar um jogo pronto em código, que **nunca foi aberto no Studio**. Foi todo construído e testado num simulador, na nuvem.
Seu trabalho é o que o simulador não prova: abrir, jogar, ver, ouvir, corrigir. A pessoa fala português, é leiga em Studio e fala pelo celular:
faça você mesmo o que puder, use passos curtos e não peça aprovação para decisão técnica comum.

## 1. Colocar o jogo no Studio
1. Abra **`NaoSaiaComAsMaosVazias.rbxl`** (*File → Open from File*). É o jogo inteiro: scripts, serviços configurados e uma prévia do mapa.
   **Não recrie o jogo do zero nem copie script por script para outro lugar**: propriedades de Lighting, StreamingEnabled e StarterPlayer vêm no arquivo.
   Se suas ferramentas só enxergam o lugar já aberto, peça à pessoa para abrir esse arquivo com dois cliques.
2. *File → Publish to Roblox* (privado), uma vez. Sem isso não há DataStore.
3. *Game Settings → Security*: ligue **Enable Studio Access to API Services** e **Allow Mesh / Image APIs** (sem a segunda, as criaturas ficam em versão simples).
4. *Play*. A janela Output deve mostrar `[Teste] bancada pronta`.

## 2. Bancada de testes (só existe no Studio)
Com o jogo rodando, no lado do **servidor**:
```lua
local T = game.ServerStorage.Teste
print(T:Invoke("ajuda"))
T:Invoke("quieto", true)                    -- nada nasce nem acontece sozinho
T:Invoke("descer", "barro_preto", 7003)     -- espere uns 8 s
T:Invoke("capturar", "surdina")             -- cena inteira; também: plantonista, observado, arquivista, acompanhante, inquilino
T:Invoke("matar")                           -- ou "resgatar"
print(T:Invoke("estado"))                   -- situação e últimos erros, em JSON
```
Também: `criatura`, `ocorrencia`, `vacancia`, `item`, `luz`, `salas`, `ir`, `terminar`. **Não use `require` dos módulos pela barra de comandos**: carrega uma
cópia separada, sem o estado do jogo. Quem morre só aparece em pedaços para **outro** jogador: teste em *Test → Clients and Servers* com 2 ou mais.

## 3. Roteiro, nesta ordem
Anote tudo; corrija primeiro o que impede jogar.
1. **Erros vermelhos** no servidor e no cliente, só entrando na base.
2. **Descer** em `barro_preto`, `morro_do_eco` e `poco_zero`: o mapa monta? Quanto tempo leva? A pessoa nasce de pé, no chão, dentro da recepção?
3. **Câmera, mãos, lanterna, interação** (E), portas, prancheta (Tab), rádio (R).
4. **Luz**: tire prints de umas dez salas. A iluminação foi calibrada no Blender e deve sair diferente. Ajuste em `client/Senses/Climate`, `shared/Config/Sectors`, `shared/Config/Balance`.
5. **As seis criaturas**: malha aparece? Anda sem deslizar? Depois `capturar` + `resgatar` e `capturar` + `matar`, em primeira pessoa e com 2 clientes.
6. **Esconderijos** (armário e leito), **quatro saídas** (`ir "saida_doca"`, `"saida_elevador"`, `"saida_trilhos"`, `"saida_escada"`), resultados e volta à base.
7. **Salvar**: jogar, sair, entrar de novo.
8. **Emulador de celular** (*Test → Device*): botões, textos cortados, *MicroProfiler* e contagem de peças.
9. **6 clientes** simultâneos.

## 4. Suspeitos: o que o simulador não consegue garantir
| Onde | O que pode dar errado |
|---|---|
| `client/Creatures/MeshLoader` | EditableMesh: permissão, limite de memória, malha virada do avesso |
| `client/Creatures/Shell`, `Victim`, `Veil` | membro arrancado com avatar real: roupa em camadas, R6, corpo com escala |
| `client/Controllers/CameraFx`, `HideView`, `CaptureView` | a câmera padrão do Roblox disputando a câmera |
| `client/Controllers/Movement`, `Input` | sensibilidade, toque, analógico |
| `client/Controllers/Detail` | mobília sumindo à vista (raios em `RADIUS` e `HOPS`) |
| `server/World` | tempo de montagem com 12 mil peças; chegada das peças pela rede (StreamingEnabled) |
| `server/Services/Guard` | acusar de trapaça quem só tem rede ruim |
| `shared/Config/Sounds` | plano B usa só clipes embutidos: volumes e distâncias |

## 5. Som
Os 180 `.ogg` em `assets/audio` ainda **não foram enviados**; o jogo toca um plano B. Passo a passo em `docs/ENVIO_DE_ASSETS.md`
(`tools/assets/upload.py`, exige uma chave que só a pessoa cria: **nunca** pedir a chave por mensagem nem gravar em arquivo). Os números vão para
`src/shared/Config/SoundIds.luau`. Nunca inventar id.

## 6. Onde está o código
`src/` é a fonte e corresponde ao Studio assim: `src/shared` → `ReplicatedStorage/Shared` · `src/server` → `ServerScriptService/Server` ·
`src/client` → `StarterPlayer/StarterPlayerScripts/Client` · `src/first` → `ReplicatedFirst/Loading`.
**Tudo que corrigir dentro do Studio, copie também para o arquivo igual em `src/`**, senão a próxima geração do `.rbxl` apaga a correção.
Para sincronizar sozinho: Rojo 7 (`rojo serve default.project.json` + plugin). Para gerar o arquivo: `tools/build.sh` (bash) ou
`rojo build default.project.json -o jogo.rbxl` em qualquer sistema. Testes sem Studio: `tools/test.sh` (precisa do Lune).

Leia, nesta ordem: `docs/ARQUITETURA.md`, `docs/GDD.md`, `docs/RELATORIO.md` (testes, limites e notas), `docs/CLASSIFICACAO.md`, `.claude/napkin.md` (armadilhas).
`PEDIDO_ORIGINAL.md`, na raiz do pacote, traz o pedido completo da pessoa.

## 7. Regras que valem
- **Mortes:** a pessoa quer membros arrancados à vista do amigo e quer o jogo liberado para todas as idades. Por isso o corpo é **casca oca de louça: nunca sangue,
  osso, órgão ou carne**; a cabeça nunca é arrancada. Falta ela decidir se isso fica ligado para todos (`Balance.Dismantle`).
- O servidor manda em tudo; todo remote é validado; nada de pay-to-win; nada de ids inventados; só recursos grátis e com licença.
- **Honestidade:** só chamar de testado o que foi visto funcionando no Studio. Nota atual 6,7 de 10; nunca 10 sem prova. Atualize `docs/RELATORIO.md`.
- Não apagar nem reescrever o que já funciona.
