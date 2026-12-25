# Arquitetura técnica e contratos

> **AVISO DE COORDENAÇÃO (temporário):** as tarefas `servidor-expedicao`, `blender-criaturas` e `ferramentas-visuais` já estão com agentes da
> frente 3 desde 05:50 UTC. Se você recebeu uma delas pela fila dos workflows principais (e não por instrução que cite "frente 3"), NÃO edite nada:
> encerre imediatamente com um relatório curto dizendo que a frente 3 assumiu.

Projeto **Rojo**. Um lugar só (base + expedição no mesmo servidor, 6 jogadores). Servidor manda em tudo que importa.

```
src/shared  → ReplicatedStorage.Shared      tipos, rede, configuração, gerador puro, conteúdo
src/server  → ServerScriptService.Server    serviços, IA, construtor do mundo
src/client  → StarterPlayerScripts.Client   controladores, interface, visual das criaturas
src/first   → ReplicatedFirst.Loading       tela de carregamento
tools/      motor simulado, exportadores, Blender, áudio, envio de assets
tests/      testes (rodam no Lune, sem Studio)
```

## Regras de código
1. `--!strict` em tudo. `any` só em fronteira dinâmica. Zero erro em `tools/check.sh`.
2. Identificadores em inglês; comentários e textos do jogo em **português do Brasil**, curtos, dizendo o *porquê*.
3. Nada de `wait()`, `spawn()`, `Instance.new(x, parent)`. Use `task.*`, e defina `Parent` por último.
4. Tudo que nasce na expedição entra em `exp.trove`. Nada vaza entre partidas.
5. Cliente nunca decide: pede por `Net.send`; servidor valida estado, distância e frequência.
6. Módulos em `Shared/Gen` e `Shared/Config` são **puros** (sem serviços do Roblox, sem `Random`/`math.random`; use `Util/Rng`).
   Tipos do Roblox permitidos neles: só `Vector3`.
7. Nenhum asset id inventado. Embutidos permitidos: ver `docs/EMBUTIDOS.md`.
8. Serviço acessa serviço por `S.Nome:metodo()` (`Server/Services/init.luau`, o módulo-pai dos serviços); assinaturas em `Server/Api.luau`.
   Controlador acessa controlador por `C.Nome` (`Client/Registry.luau`); assinaturas em `Client/ClientApi.luau`.
9. Cada arquivo tem um dono. Precisa de algo fora do seu? Use o contrato; se o contrato não cobre, registre no relatório final.

## Gerador (`Shared/Gen`, puro)
- `Generator.generate(seed, facilityId, { players, ownedDocs, finale }) -> Types.Layout` — determinístico; tenta sementes derivadas
  até `Validate.check` aprovar (máx. 40), senão `error`.
- `Generator.navOf(layout) -> Api.Nav`
- `Plan` planta baixa → `Furnish` chama kits → `Nav` malha → `Distribute` caso, documentos, saque, tarefas, saídas → `Validate`.
- **PropDefs** (`Shared/Gen/PropDefs/*.luau`, unidos por `Shared/Gen/PropDefs/init.luau`): `kind -> { w, d, h, solid, top?, wall? }`
  (studs; `w` ao longo do X local, `d` ao longo do Z local, frente em -Z; `solid=false` não bloqueia passagem; `top` = altura da
  superfície de apoio; `wall=true` = vai na parede, não ocupa chão).
- **Kits** (`Shared/Gen/Kits/<Arquivo>.luau`): devolve `{ [funcao] = function(k: Kit.Kit) end }`. O objeto `Kit` está em `Shared/Gen/Kit.luau`.

### Objeto Kit (coordenadas da SALA: origem no canto interno; X 0..k.W, Z 0..k.D, já descontada a parede)
```
k.W, k.D, k.H, k.rng, k.room, k.facility, k.players
k:wall(kind, side, along, opts?) -> prop?      encosta na parede. side "n"(z=0) "s" "w"(x=0) "e"; along 0..1 ou studs se opts.studs
k:place(kind, x, z, rot, opts?) -> prop?       no chão; opts { y, data, text, force, tag }
k:on(prop, kind, dx, dz, rot, opts?) -> prop?  em cima de outro (usa def.top)
k:hang(kind, side, along, y, opts?) -> prop?   pendurado na parede (def.wall)
k:spot(kind, x, y, z, rot, opts?) -> spot      opts { prop, tag }
k:spotOn(prop, kind, dx, dz, opts?) -> spot    ponto em cima do objeto, virado para a frente dele
k:light(fixture, x, z, opts?) -> light         y = teto por padrão; opts { y, mode, brightness, range, color, circuit }
k:free(x, z, w, d) -> boolean                  área livre (respeita portas e objetos já postos)
k:sideOfDoor(index?) -> side, along            onde está a porta principal
k:farSide() -> side                            parede oposta à porta principal
```
`wall/place` devolvem nil se não couber (colisão ou área de porta): kits precisam tolerar nil e tentar alternativa.
`provides` do RoomType é obrigatório: use `opts.force` só em último caso.

## Construtor 3D (`Server/World`)
- `WorldBuilder.build` = estrutura (pisos, paredes com barrado, forro, batentes, portas, luzes, placas, linhas no chão, cobogós) + objetos.
- **Construtor de objeto**: `Server/World/Props/<Arquivo>.luau` devolve `{ [kind] = function(b: Kitbash.Builder) end }`, com o ajudante
  `Shared/Models/Kitbash.luau` (`b:box/cyl/ball/wedge/collider/label/light`) em coordenadas do objeto (origem no centro da base, frente -Z).
  Um objeto típico usa 4–18 peças; só um volume simples colide (`b:collider()`).
- **Objetos de mão/saque/papéis**: `Shared/Models/ItemModels.luau` → `ItemModels.build(id, cframe) -> Model` (id de Config.Items, Config.Artifacts
  ou `doc_form|doc_memo|doc_handwritten|doc_tape|doc_photo|doc_terminal|poster_rule`). Usado no servidor (chão) e no cliente (mãos).
- Cor/material: usar `b.palette` (tintas da instalação) e desgaste por `b.rng`.

## Atributos (estado replicado)
**Player:** `Phase` ("base"|"expedition"|"spectating"), `Status` ("active"|"captured"|"absent"|"extracted"), `Presence` (0..3), `Hand` (id do item
ou ""), `HandUid`, `HandOn` (bool), `Battery` (0..1), `NameMask` (0..1 do nome apagado), `HeldBy` (id da criatura Acompanhante ou ""),
`MutedUntil` (server time), `Ready` (bool), `RoomId`, `Hidden` (bool), `Stance`, `Uniform`, `Lamp`, `Patch`, `Title`, `Threat` (0..1, 4 Hz).
**ReplicatedStorage.State:** `Phase`, `Facility`, `StartedAt`, `Vacancy` (0..100), `Band` (0..3), `Alarm`, `Circuits` ("A,B").
**Portas** (Model, tag `Porta`): `DoorId`, `Open`, `Dir` (1|-1), `Locked` ("" ou tipo), `Occupied`, `Kind`, `Wedge`. Peças: `Folha` (e `Folha2`), `Placa`.
O servidor NÃO anima folha: alterna atributos e `CanCollide/CanQuery` da folha; o cliente (`DoorView`) anima.
**Luminárias** (Model, tag `Luminaria`): `LightId`, `Mode`, `Room`, `Fixture`, peças `Difusor` + `Light` filho. O cliente (`Lights`) controla brilho.
**Criaturas** (`Workspace.Criaturas/<id>`, Part ancorada invisível, tag `Criatura`): `Kind`, `State`, `StateAt`, `Target`, `Seed`, `Data`.
**Personagem:** `Workspace.<Nome>`; item na mão visível para colegas é montado no cliente (`Crew3D`) lendo `Hand`/`HandOn`.
**Objetos soltos/saque:** Model em `Workspace.Expedicao.Itens`, atributos `ItemId`, `Uid`.

## Estados das criaturas (atributo State) usados pela animação
- comum: `spawn`, `idle`, `leave`, `capture`, `carry`, `stunned`
- surdina: `drift` `listen` `stalk` `recoil`
- plantonista: `round` `inspect` `investigate` `chase` `force` `badge` `carry` `admit`
- observado: `pose` `closer` `rush` `burned` `hidden`
- arquivista: `sort` `type` `travel` `hidden`
- acompanhante: `follow` `hold` `lead` `mimic` `hidden`
- inquilino: `settled` `tell` `reach` `travel` `hidden`

## Captura (tempo compartilhado)
Servidor manda `Net.fireAll("Capture", CaptureEvent)`; todos os clientes tocam a mesma linha do tempo a partir de `t0`
(`workspace:GetServerTimeNow()`). Vítima vê a cinemática em primeira pessoa; os outros, a cena no lugar real.
`grab` → `hold` (cativo, com `left` segundos) → `rescue` ou `death`.
`data` por criatura — plantonista: `{ route = {Vector3...}, speed, bed = CFrame }`; observado: `{ wall = CFrame }`; arquivista: `{ drawer = CFrame, initials }`;
acompanhante: `{ route = {Vector3...}, speed, corner = CFrame }`; inquilino: `{ door = CFrame, ceiling = Vector3 }`; surdina: `{}`.

## Mecanismos animados (genérico)
Model com tag `Mecanismo` e atributo `Active` (bool, alternado pelo servidor). Peças móveis dentro dele têm atributos:
`Slide` (Vector3, deslocamento local quando ativo), `Turn` (Vector3, graus quando ativo), `Spin` (Vector3, graus/s enquanto ativo),
`Time` (s, padrão 0.4), `Pivot` (Vector3, centro de giro relativo à peça). O cliente (`DoorView`) anima. Vale para válvula, disjuntor,
alavanca, portão, porta de elevador, ventilador, rolo de fita. Opcional `Level` (0..1) para posição intermediária.

## Tarefas: `TaskPlan` (gerador → servidor)
`points[i] = { role, spotId, roomId }`; o objeto físico é o prop do spot (`spot.propId`).
- `energia`: papéis `fusebox` x1, `breaker` x2; `data = { fuses = 2, window = 20 }`; 2 placements `fuse`/`fusivel` em salas acessíveis.
- `relogios`: `clock` x3; `data = { target = case.time, start = { "HH:MM" x3 }, options = { 4 horários } }`.
- `transmissao`: `console`, `meter`; `data = { period = 45 }` (frequência sorteada em tempo de jogo, "87.4" a "107.9").
- `valvulas`: `valve` x3; `data = { colors = { por ponto }, order = { cores na ordem } }`; cores: `vermelho|amarelo|azul|verde`.
- `amostra`: `deadman`, `sample`; `data = { artifact = id }`.
- `inventario`: `item` x5; `data = { items = { { tag, name } x5 }, wrong = índice }`.
Documentos de tarefa entram como `Placement` de categoria `evidence` com `ref = "task_<id>"` e texto em `data.document`.

## Prancheta (mensagem `Clipboard`)
```
{ case = { number, candidates, places, entities }, report = { who, where, what },
  evidence = { { id, kind, title, body, style, speaks } }, documents = { { id, title, style, category } }, rules = { ["3"] = true },
  tasks = { { id, name, brief, coop, progress, done } },
  exits = { { id, name, brief, state, eta, official, known, maxWeight } } }
```
Nunca enviar `case.answer`, `excludes*`, `data.wrong`, `data.order` nem a posição de coisas não achadas.

## Percepção (`Perceive`, só para um jogador)
`passos` {seconds} passos atrás · `alguem_a_mais` {cframe, seconds} silhueta no grupo · `placas` {on, radius} placas e linhas do chão mentem ·
`sussurro` {} o próprio nome · `respiro` {} · `porta` {position} batida · `relogio` {seconds} relógios ao contrário · `sombra` {position} ·
`vazio` {seconds} a cor drena.
## Efeitos (`Fx`)
`dust` `sparks` `steam` `flash` `flare` `paper` `ink` `smoke` `shock` `lightBurst` `drip` `glass` — sempre com `cframe` ou `position` em data.
## Som pelo servidor
`local Sfx = require(script.Parent.Parent.Sfx)`; `Sfx.at("porta_abrir", parte|Vector3, { volume, speed, range })`; `Sfx.to(player, nome)`.

## Base
`Server/World/BaseModel.luau` → `BaseModel.build(origin) -> { model, spawns = { CFrame }, stations = { Map, Requisition, Counter, Workshop,
Collection, Wardrobe, PunchClock, Monitor = BasePart }, setExpansion(id, on), setDecor(id), setTrophies({ids}), setNames({nomes}) }`.
Interagir numa estação faz o servidor mandar `OpenScreen(tela)` com o mesmo nome (PunchClock alterna Ready).

## Mensagens que cada serviço trata (`Net.on`)
Session: RequestState, ReturnToBase · Base: Ready, SelectFacility, SetLoadout, BaseAction · Profiles: Setting · Crew: Look, Stance, SpectatorSignal ·
Inventory: HandSelect, DropItem · Equipment: UseItem · Radio: RadioSend · Investigation: Report · Tasks: TaskInput.
Crew também tem `enlist(exp, players)` e `enlistLate(player)`.

## Conteúdo (`Shared/Content`, puro)
- `CaseMaker.make(rng, facilityId, sectors: {string}, creatures: {string}) -> Types.Case` — evidências com `excludes*` que levam a UMA resposta.
- `Documents` → `{ [id] = { id, title, body, style, category = "lore"|"recording"|"photo", facility?, sectors?, chapter, order } }`;
  documentos de sala secreta usam o id de `Config.Secrets[..].doc`.
- `TaskDocs.make(taskId, plan, rng, case) -> { title, body, style }?`
- `Rules[1..10] = { text, note }` · `Lines` (Curadoria, alto-falante, rádio falso, dicas) · `Bestiary[kind]`.

## Verificação
- `tools/check.sh` — StyLua, Selene, luau-lsp (tipos com a API real do Roblox).
- `tools/test.sh [filtro]` — testes no Lune com o motor simulado (`tools/sim`).
