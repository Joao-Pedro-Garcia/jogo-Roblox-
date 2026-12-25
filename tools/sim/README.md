# Motor simulado (`tools/sim`)

Roda o código real do jogo no Lune, sem Studio: instâncias com propriedades validadas pela API do Roblox, serviços, remotes, tempo virtual,
jogadores-robô e clientes. Não simula física de corpo rígido nem renderização.

```lua
local Sim = require("../tools/sim/Sim")
local sim = Sim.new({ seed = 1, quiet = true, datastores = antigos? })
sim:startServer()                       -- monta o DataModel de default.project.json e executa Main.server.luau
local ana = sim:addPlayer("Ana")        -- Bot; PlayerAdded dispara
sim:run(5)                              -- avança 5 s virtuais (passos de 1/30)
sim:runUntil(function() return cond end, 60) -> bool
ana:send("Ready", true)                 -- como o cliente faria (passa pelo Net de verdade)
ana:last("Results")                     -- últimos argumentos recebidos; ana.inbox["Toast"] = lista
ana:walkTo(Vector3, { speed = 10 })     -- anda reto; ana:followPath({Vector3}); ana:look(Vector3)
ana:prompts(radius) ; ana:trigger(prompt) ; ana:hold(prompt, segundos)
ana:leave()
sim:startClient(ana)                    -- executa o cliente de verdade no contexto da Ana (LocalPlayer, GUI, Input)
ana:key(Enum.KeyCode.E, true) ; ana:tap(guiButton)
sim.server.S                            -- registro de serviços do servidor (inspeção em testes)
sim.log                                 -- { {level, text} } ; sim:errors() -> só erros
sim:exportWorld(instance, "tmp/x.json") ; sim:exportGui(ana, "tmp/x.json")
sim.datastore:failNext(n) ; sim.datastore.latency
```

## Formatos de exportação
**Mundo:** `{ parts = [{ c, s, size:[3], cf:[12], col:[3], mat, tr, refl, mesh, name, path, shadow }], lights = [{ type, cf:[12], col, brightness,
range, angle, face, shadows, enabled }], texts = [{ cf:[12], size:[3], face, text, col, bg, font, scale }] }`
(`s`: Block|Cylinder|Ball|Wedge; `mesh`: Sphere se tiver SpecialMesh esfera; `cf` = GetComponents: x,y,z,R00..R22.)
**GUI:** árvore `{ class, name, props = {...}, children = [...] }` com UDim2 `[xs,xo,ys,yo]`, Color3 `[r,g,b]`, enums pelo nome.
