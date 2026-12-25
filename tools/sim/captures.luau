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
if kind == "acompanhante" then brain.corner = brain:_corner(here) end
local method = ({ surdina = "_seize", plantonista = "_admit", observado = "_develop", arquivista = "_file", acompanhante = "_lead", inquilino = "_pull" })[kind]
local function round(x) return math.floor(x * 1000 + 0.5) / 1000 end
local number = 0
local ONLY_END = process.env.ONLY_END ~= nil -- só o desfecho, quadro a quadro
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
	for _, p in data.parts do if not (ONLY_END and (p.path or ""):find("Camera")) and (Vector3.new(p.cf[1], p.cf[2], p.cf[3]) - e).Magnitude < 60 + math.max(p.size[1], p.size[3]) / 2 then table.insert(parts, p) end end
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
if not ONLY_END then
for i, t in TIMES[kind] do
	sim:run(t - clock) clock = t
	shot("vitima", bots[1])
	witness("testemunha", here)
end
end
sim:runUntil(function() local s = S.Capture:of(bots[1].player) return s and s.phase == "hold" end, 12)
sim:run(3)
if ONLY_END and (kind == "plantonista" or kind == "acompanhante") then sim:runUntil(function() local st = S.Capture:of(bots[1].player) return not st or st.eventData == nil or st.eventData.route == nil end, 40) sim:run(1) end
if not ONLY_END then shot("espera", bots[1]) end
local c = S.Capture:of(bots[1].player).cframe.Position
local d = c - watch
if d.Magnitude > 26 then watch = c - d.Unit * 13 end
if ONLY_END then
	-- de onde a cena se vê melhor: perto, com piso livre e sem parede no meio
	local best, spot = -1, watch
	for i = 0, 15 do
		for _, r in { 9, 12 } do
			local a = i * math.pi / 8
			local l = exp.world:toLocal(c + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r))
			local room = exp.nav:roomAt(l.X, l.Z)
			local cl = exp.world:toLocal(c)
			if room ~= 0 and room == exp.nav:roomAt(cl.X, cl.Z) then
				local x, z = exp.nav:nearestWalkable(l.X, l.Z, 1.5)
				if x then
					local p = exp.world:toWorld(Vector3.new(x, exp.nav:floorAt(x, z), z))
					local side = if tonumber(process.env.SIDE or "") then S.Capture:of(bots[1].player).cframe.RightVector:Dot((p - c).Unit) * tonumber(process.env.SIDE) else 0
					local front = S.Capture:of(bots[1].player).cframe.LookVector:Dot((p - c).Unit)
					local score = 10 + front * (if kind == "observado" or kind == "arquivista" then 6 else 0.5) + side * 4 + math.sin(i * 3) * 0.1
					local params = sim.K.services.Workspace and nil
					local from, to = p + Vector3.new(0, 5, 0), c + Vector3.new(0, 2.5, 0)
					local hit = sim.K.workspace:Raycast(from, (to - from) * 0.8, params)
					if hit then score -= 5 end
					if score > best then best, spot = score, p end
				end
			end
		end
	end
	watch = spot
	sim:spawnServer(function() S.Crew:teleport(bots[2].player, CFrame.lookAt(watch, Vector3.new(c.X, watch.Y, c.Z))) end)
	sim:run(1)
else
	witness("espera_fora", c)
end
sim:spawnServer(function() S.Capture[if ending == "death" then "kill" else "rescue"](S.Capture, bots[1].player, { bots[2].player }) end)
if ONLY_END then
	local at = 0
	local aim = c - Vector3.new(0, 1.6, 0)
	for _, t in { 1.05, 2.2, 3.35, 5.9 } do
		sim:run(t - at) at = t
		witness("fim", aim)
		if process.env.DEBUG then sim:asClient(bots[2], function()
			for _, run in bots[2].C.CaptureView._runs do for i, piece in (run.ctx.victim and run.ctx.victim.pieces) or {} do print(t, i, piece.at and piece.at.Position, piece.hold ~= nil, "mão", run.ctx.joint("handR").Position, "corpo", run.ctx.victim.root.Position) end end
		end) end
	end
else
	sim:run(if ending == "death" then 2.4 else 1)
	witness("fim", c)
end
for i, e in sim:errors() do if i < 4 then print(e.text:sub(1, 400)) end end
print(kind, number, "quadros")
