--!nocheck
-- Exporta todas as telas com dados de verdade. lune run tools/sim/screens.luau pasta keyboard|touch
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Sim = require("./Sim")
local folder, device = process.args[1], process.args[2] or "keyboard"
local vp = if device == "touch" then roblox.Vector2.new(844, 390) else roblox.Vector2.new(1280, 720)
local sim = Sim.new({ seed = 3, quiet = true })
sim:startServer()
local S = sim.server.S
local a, b = sim:addPlayer("Mariana", nil, device), sim:addPlayer("Joaquim")
sim:run(2)
sim:spawnServer(function()
	S.Profiles:update(a.player, function(p)
		p.vales, p.xp = 412, 640
		local n = 0
		for id in sim:_require(sim.K.services.ReplicatedStorage.Shared.Content.Documents, sim.K.server) do n += 1 if n % 3 ~= 0 then p.docs[id] = 1 end end
		for _, r in { "1", "2", "4", "7" } do p.rules[r] = true end
		p.creatures.surdina = { seen = 4, escaped = 2, captured = 1 }
		p.creatures.plantonista = { seen = 2, escaped = 1, captured = 0 }
		p.creatures.observado = { seen = 1, escaped = 0, captured = 0 }
		p.collection.barometro, p.collection.microscopio = 2, 1
		p.stash = { { uid = "a1", id = "barometro" }, { uid = "a2", id = "maquina_escrever" }, { uid = "a3", id = "microscopio" } }
		p.upgrades.mochila, p.upgrades.folego = 2, 1
		p.secrets.quarto44 = true
		p.fragments.a = true
		p.stats.expeditions, p.stats.extracted, p.stats.rescues = 9, 6, 4
		return true
	end)
end)
sim:startClient(a, { device = device, viewport = vp })
sim:run(3)
local C = a.C
local function shot(name) sim:exportGui(a, folder .. "/" .. device .. "_" .. name .. ".json") end
local function screen(name, data, label)
	sim:asClient(a, function() C.UI:open(name, data) end)
	sim:run(1)
	shot(label or name)
	sim:asClient(a, function() C.UI:close(name) end)
	sim:run(0.6)
end
for _, n in { "Menu", "Map", "Requisition", "Counter", "Workshop", "Wardrobe", "Settings" } do screen(n, {}) end
screen("Monitor", { active = true, facility = "poco_zero", startedAt = 0, crew = { { name = "Joaquim", status = "active" }, { name = "Tereza", status = "captured" } } })
for _, tab in { "dossies", "normas", "criaturas", "objetos", "trofeus" } do screen("Collection", { tab = tab }, "Collection_" .. tab) end
sim:spawnServer(function() S.Session:launch("barro_preto", { a.player, b.player }, 1007) end)
sim:run(2)
shot("Deploy")
sim:runUntil(function() return S.Session.phase == "expedition" end, 60)
sim:run(2)
shot("Chegada")
sim:run(9)
shot("Hud")
local exp = S.Session.exp
-- alguns documentos na prancheta
local n = 0
for _, p in exp.layout.placements do
	if n < 6 and (p.category == "evidence" or p.category == "lore" or p.category == "rule") then n += 1 sim:spawnServer(function() S.Investigation:collect(a.player, p) end) sim:run(0.3) if n == 1 then sim:run(1) shot("Reader") end sim:asClient(a, function() C.UI:close() end) sim:run(0.4) end
end
screen("Clipboard", nil)
screen("Radio", nil)
sim:spawnServer(function() S.Creatures:spawn("surdina", b:position() + roblox.Vector3.new(6, 0, 0)) end)
sim:run(1)
sim:spawnServer(function() local brain = S.Creatures._list[1].brain brain:_seize(S.Crew:member(b.player)) end)
sim:run(8)
shot("Hud_resgate")
sim:spawnServer(function() S.Session:finish("extracted") end)
sim:run(3)
shot("Results")
local seen = {}
for _, e in sim.log do if (e.level == "error" or e.level == "warn") and not seen[e.text] then seen[e.text] = true print(e.text:sub(1, 300)) end end
