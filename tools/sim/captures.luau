--!nocheck
-- Encena uma captura com dois clientes reais e exporta quadros da vítima e da testemunha. lune run tools/sim/captures.luau surdina pasta [fim: rescue|death]
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Sim = require("./Sim")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame
local kind, folder, ending = process.args[1], process.args[2], process.args[3] or "death"
local TIMES = { surdina = { 1.6, 3.4 }, plantonista = { 0.9, 3.4 }, observado = { 0.8, 3 }, arquivista = { 1.6, 3.2 }, acompanhante = { 1.4, 4.5 }, inquilino = { 1.1, 2.8 } }
local sim = Sim.new({ seed = 3, quiet = true })
sim:startServer()
local S = sim.server.S
local bots = {}
for _, n in { "Ana", "Bento" } do table.insert(bots, sim:addPlayer(n)) end
sim:run(1)
for i = 1, 2 do sim:startClient(bots[i], { device = "keyboard", viewport = roblox.Vector2.new(1280, 720) }) end
sim:run(1)
sim:spawnServer(function() S.Session:launch("barro_preto", { bots[1].player, bots[2].player }, 5) end)
sim:runUntil(function() return S.Session.phase == "expedition" end, 60)
sim:run(1)
local exp = S.Session.exp
S.Creatures._populate = function() end
S.Director._happen = function() end
for _, c in { "A", "B", "C" } do S.Power:set(c, true) end
local room, best = nil, 0
for _, r in exp.layout.rooms do
	local area = (r.rect.x1 - r.rect.x0 + 1) * (r.rect.z1 - r.rect.z0 + 1)
	if (if kind == "inquilino" then r.sector == "enfermaria" and #r.doors >= 1 elseif kind == "arquivista" then r.typeId == "arq_leitura" or r.typeId == "arq_microfilme" or r.typeId == "esc_sala" else r.sector == "entrada") and area > best then room, best = r, area end
end
local function at(dx, dz)
	local x, z = exp.nav:nearestWalkable((room.rect.x0 - 1 + room.rect.x1) * 2.5 + dx, (room.rect.z0 - 1 + room.rect.z1) * 2.5 + dz, 14)
	return exp.world:toWorld(Vector3.new(x, exp.nav:floorAt(x, z), z))
end
local here, watch = at(3, 5), at(9, 13)
sim:spawnServer(function()
	S.Crew:teleport(bots[1].player, CFrame.new(here))
	S.Crew:teleport(bots[2].player, CFrame.lookAt(watch, Vector3.new(here.X, watch.Y, here.Z)))
	S.Creatures:spawn(kind, at(-2, 5))
end)
sim:run(1.5)
local brain = S.Creatures._list[1].brain
if kind == "inquilino" then brain.room = room.id end
local method = ({ surdina = "_seize", plantonista = "_admit", observado = "_develop", arquivista = "_file", acompanhante = "_lead", inquilino = "_pull" })[kind]
local function round(x) return math.floor(x * 1000 + 0.5) / 1000 end
local number = 0
local function shot(label, bot, eye, target)
	number += 1
	local path = string.format("%s/%s_%02d.json", folder, kind, number)
	sim:exportWorld(sim.K.workspace, path, bot.ctx)
	local data = serde.decode("json", fs.readFile(path))
	local L = sim.K.services.Lighting
	local cam = sim:asClient(bot, function() return bot.ctx.camera.CFrame end)
	local amb = sim:asClient(bot, function() local c = L.Ambient return { c.R, c.G, c.B } end)
	local e = eye or cam.Position
	local parts, lights = {}, {}
	for _, p in data.parts do if (Vector3.new(p.cf[1], p.cf[2], p.cf[3]) - e).Magnitude < 60 + math.max(p.size[1], p.size[3]) / 2 then table.insert(parts, p) end end
	for _, l in data.lights do if l.enabled and l.brightness > 0.01 and (Vector3.new(l.cf[1], l.cf[2], l.cf[3]) - e).Magnitude < 60 then table.insert(lights, l) end end
	local view = { name = string.format("%s_%02d_%s", kind, number, label), eye = { e.X, e.Y, e.Z }, lights = lights, ambient = amb, exposure = 0.5 }
	if target then view.target = { target.X, target.Y, target.Z } else view.cam = {} for i, v in { cam:GetComponents() } do view.cam[i] = round(v) end end
	fs.writeFile(path, serde.encode("json", { parts = parts, texts = {}, views = { view } }))
end
local function witness(label, spot)
	shot(label, bots[2], watch + Vector3.new(0, 5.2, 0), spot + Vector3.new(0, 4, 0))
end
sim:spawnServer(function() brain[method](brain, S.Crew:member(bots[1].player)) end)
local clock = 0
for i, t in TIMES[kind] do
	sim:run(t - clock) clock = t
	shot("vitima", bots[1])
	witness("testemunha", here)
end
sim:runUntil(function() local s = S.Capture:of(bots[1].player) return s and s.phase == "hold" end, 12)
sim:run(3)
shot("espera", bots[1])
local c = S.Capture:of(bots[1].player).cframe.Position
local d = c - watch
if d.Magnitude > 26 then watch = c - d.Unit * 13 end
witness("espera_fora", c)
sim:spawnServer(function() S.Capture[if ending == "death" then "kill" else "rescue"](S.Capture, bots[1].player, { bots[2].player }) end)
sim:run(if ending == "death" then 2.4 else 1)
witness("fim", c)
for i, e in sim:errors() do if i < 4 then print(e.text:sub(1, 400)) end end
print(kind, number, "quadros")
