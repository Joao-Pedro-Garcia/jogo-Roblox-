--!nocheck
-- Cliente de verdade ligado ao servidor de verdade: base, todas as telas, expedição, e as seis capturas (vítima e testemunha).
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Sim = require("../tools/sim/Sim")
local Vector3, CFrame, Vector2 = roblox.Vector3, roblox.CFrame, roblox.Vector2
local ONLY = process.env.ONLY

local function problems(sim)
	local seen, out = {}, {}
	for _, e in sim.log do
		if (e.level == "error" or e.level == "warn") and not e.text:find("construtor") and not seen[e.text] then
			seen[e.text] = true
			table.insert(out, e.text:sub(1, 700))
		end
	end
	return out
end
local function clean(t, sim)
	local list = problems(sim)
	for i = 2, math.min(#list, 6) do print("      + " .. list[i]) end
	t.eq(#list, 0, list[1] or "")
end
local function start(device, viewport, names)
	local sim = Sim.new({ seed = 3, quiet = true })
	sim:startServer()
	local bots = {}
	for _, n in names or { "Ana", "Bento" } do table.insert(bots, sim:addPlayer(n, nil, device)) end
	sim:run(2)
	for i = 1, 2 do sim:startClient(bots[i], { device = device or "keyboard", viewport = viewport }) end
	sim:run(2)
	return sim, sim.server.S, bots
end
local SCREENS = { "Map", "Requisition", "Counter", "Workshop", "Collection", "Wardrobe", "Monitor", "Settings", "Menu" }

return function(outer)
	local t = setmetatable({ test = function(name, fn) if not ONLY or name:find(ONLY, 1, true) then outer.test(name, fn) end end }, { __index = outer })
	for _, d in { { "keyboard", Vector2.new(1280, 720) }, { "touch", Vector2.new(844, 390) } } do
		t.test("telas da base em " .. d[1], function()
			local sim, S, bots = start(d[1], d[2])
			local C = bots[1].C
			for _, name in SCREENS do
				sim:asClient(bots[1], function() C.UI:open(name, { crew = {}, active = false }) end)
				sim:run(0.8)
				t.ok(sim:asClient(bots[1], function() return C.UI:isOpen(name) end), name .. " não abriu")
				sim:asClient(bots[1], function() C.UI:close(name) end)
				sim:run(0.4)
			end
			for _, tab in { "dossies", "normas", "criaturas", "objetos", "trofeus" } do
				sim:asClient(bots[1], function() C.UI:open("Collection", { tab = tab }) end)
				sim:run(0.3)
				sim:asClient(bots[1], function() C.UI:close("Collection") end)
				sim:run(0.3)
			end
			clean(t, sim)
		end)
	end

	for _, kind in { "surdina", "plantonista", "observado", "arquivista", "acompanhante", "inquilino" } do
		for _, ending in { "rescue", "death" } do
			t.test(`captura {kind} ({ending})`, function()
				local sim, S, bots = start("keyboard", Vector2.new(1280, 720), { "Ana", "Bento", "Clara" })
				sim:spawnServer(function() S.Session:launch("barro_preto", { bots[1].player, bots[2].player, bots[3].player }, 5) end)
				sim:runUntil(function() return S.Session.phase == "expedition" end, 60)
				sim:run(2)
				local exp = S.Session.exp
				S.Creatures._populate = function() end
				S.Director._happen = function() end
				local room
				for _, r in exp.layout.rooms do
					if not room and r.kind == "room" and #r.doors >= 1 and r.sector ~= "saida" and r.sector ~= "entrada" then room = r end
				end
				local function at(dx)
					local x, z = exp.nav:nearestWalkable((room.rect.x0 - 1 + room.rect.x1) * 2.5 + dx, (room.rect.z0 - 1 + room.rect.z1) * 2.5, 14)
					return exp.world:toWorld(Vector3.new(x, exp.nav:floorAt(x, z), z))
				end
				sim:spawnServer(function()
					S.Crew:teleport(bots[1].player, CFrame.new(at(0)))
					S.Crew:teleport(bots[2].player, CFrame.new(at(6)))
					S.Creatures:spawn(kind, at(-5))
				end)
				sim:run(1)
				local brain = S.Creatures._list[1].brain
				local method = ({ surdina = "_seize", plantonista = "_admit", observado = "_develop", arquivista = "_file", acompanhante = "_lead", inquilino = "_pull" })[kind]
				if kind == "inquilino" then brain.room = room.id end
				sim:spawnServer(function() brain[method](brain, S.Crew:member(bots[1].player)) end)
				sim:run(0.5)
				local victim, witness = bots[1].C, bots[2].C
				t.ok(S.Capture:of(bots[1].player) ~= nil, "servidor não capturou")
				t.ok(sim:asClient(bots[1], function() return victim.CaptureView:victim() end), "a vítima não vê a cena")
				t.ok(sim:asClient(bots[2], function() return witness.CaptureView:active() end), "a testemunha não vê a cena")
				t.ok(sim:asClient(bots[1], function() return victim.CameraFx:active() end), "câmera não tomada")
				sim:runUntil(function() local s = S.Capture:of(bots[1].player) return s and s.phase == "hold" end, 12)
				sim:run(if kind == "plantonista" or kind == "acompanhante" then 14 else 5)
				sim:spawnServer(function() S.Capture[if ending == "rescue" then "rescue" else "kill"](S.Capture, bots[1].player, { bots[2].player }) end)
				sim:run(9)
				if ending == "rescue" then
					t.ok(not sim:asClient(bots[1], function() return victim.CameraFx:active() end), "câmera presa depois do resgate")
					t.ok(not sim:asClient(bots[1], function() return victim.CaptureView:active() end), "cena não terminou")
				else
					t.ok(sim:asClient(bots[1], function() return victim.UI:isOpen("Spectator") end), "não virou plateia")
				end
				clean(t, sim)
			end)
		end
	end
end
