--!nocheck
--[[ Exporta o mapa e pontos de vista REAIS de um jogador (com as luzes que o cliente decidiu acender) para tools/visual/world_render.py.
	lune run tools/sim/views.luau <instalacao> <seed> <saida.json> [filtro de setor/tipo, "a,b"] [max] ]]
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Sim = require("./Sim")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame
local a = process.args
local out = a[3] or "/tmp/mapa.json"
local sim = Sim.new({ seed = 1, quiet = true })
sim:startServer()
local S = sim.server.S
local bot = sim:addPlayer("Ana")
sim:run(1)
sim:startClient(bot, { device = "keyboard", viewport = roblox.Vector2.new(1280, 720) })
sim:run(1)
sim:spawnServer(function() S.Session:launch(a[1] or "barro_preto", { bot.player }, tonumber(a[2]) or 8) end)
sim:runUntil(function() return S.Session.phase == "expedition" end, 60)
sim:run(1)
local exp = S.Session.exp
S.Creatures._populate = function() end
S.Director._happen = function() end
S.Director.grant = function() return false end
for _, c in { "A", "B", "C", "D" } do S.Power:set(c, true) end
local wanted = {}
for w in (a[4] or ""):gmatch("[^,]+") do table.insert(wanted, w) end
local function match(room)
	if #wanted == 0 then return room.kind == "room" end
	for _, w in wanted do if room.sector == w or room.typeId == w or room.kind == w then return true end end
	return false
end
local rooms, seen = {}, {}
for _, r in exp.layout.rooms do
	if match(r) and not seen[r.typeId] then seen[r.typeId] = true table.insert(rooms, r) end
end
local function round(x) return math.floor(x * 1000 + 0.5) / 1000 end
local function comps(cf) local o = {} for i, v in { cf:GetComponents() } do o[i] = round(v) end return o end
local function lights()
	local path = "/tmp/_luzes_" .. tostring(os.clock()):gsub("%.", "") .. ".json"
	sim:exportWorld(exp.world.root, path, bot.ctx)
	local data = serde.decode("json", fs.readFile(path))
	fs.removeFile(path)
	return data
end
local views, base = {}, nil
for i = 1, math.min(#rooms, tonumber(a[5]) or 6) do
	local r = rooms[i]
	local x0, z0, x1, z1 = (r.rect.x0 - 1) * 5, (r.rect.z0 - 1) * 5, r.rect.x1 * 5, r.rect.z1 * 5
	local cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
	-- do canto andável que enxerga mais longe, na altura dos olhos
	local best, bx, bz = -1, cx, cz
	for _, c in { { x0 + 2.5, z0 + 2.5 }, { x1 - 2.5, z0 + 2.5 }, { x0 + 2.5, z1 - 2.5 }, { x1 - 2.5, z1 - 2.5 }, { cx, z0 + 2 }, { cx, z1 - 2 }, { x0 + 2, cz }, { x1 - 2, cz } } do
		local x, z = exp.nav:nearestWalkable(c[1], c[2], 6)
		if x and exp.nav:roomAt(x, z) == r.id then
			local d = (Vector3.new(x - cx, 0, z - cz)).Magnitude
			if d > best then best, bx, bz = d, x, z end
		end
	end
	local eye = exp.world:toWorld(Vector3.new(bx, r.floorY + 5, bz))
	local target = exp.world:toWorld(Vector3.new(cx * 1.15 - bx * 0.15, r.floorY + 3.4, cz * 1.15 - bz * 0.15))
	sim:spawnServer(function() S.Crew:teleport(bot.player, CFrame.new(eye - Vector3.new(0, 5, 0))) end)
	sim:run(2.5)
	local data = lights()
	if not base then base = data end
	local near = {}
	for _, l in data.lights do
		if l.enabled and l.brightness > 0.01 and (Vector3.new(l.cf[1], l.cf[2], l.cf[3]) - eye).Magnitude < 75 then table.insert(near, l) end
	end
	local L = sim.K.services.Lighting
	local amb, exposure = sim:asClient(bot, function() local c = L.Ambient return { c.R, c.G, c.B } end), sim:asClient(bot, function() return L.ExposureCompensation end)
	table.insert(views, { name = r.typeId, label = r.label, sector = r.sector, eye = { eye.X, eye.Y, eye.Z }, target = { target.X, target.Y, target.Z }, lights = near, ambient = amb, exposure = exposure or 0 })
	print(r.id, r.sector, r.typeId, #near .. " luzes", "ambiente", amb and string.format("%.2f %.2f %.2f", amb[1], amb[2], amb[3]), "exp", exposure)
end
fs.writeFile(out, serde.encode("json", { parts = base.parts, texts = base.texts, views = views, width = exp.layout.width * 5, depth = exp.layout.depth * 5 }))
print(#base.parts .. " peças em " .. out)
