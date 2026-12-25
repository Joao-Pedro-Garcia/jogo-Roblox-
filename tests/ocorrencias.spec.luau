--!nocheck
-- A ocorrência do dia: cada uma muda mesmo a partida, avisa antes e não quebra nada.
local Sim = require("../tools/sim/Sim")
local Load = require("../tools/sim/Load")
local roblox = require("@lune/roblox")
local Config = Load.shared("Config/Occurrences")
local ONLY = require("@lune/process").env.ONLY
local function open(id, n)
	local sim = Sim.new({ seed = 2, quiet = true })
	sim:startServer()
	local bots = {}
	for i = 1, n or 2 do table.insert(bots, sim:addPlayer(({ "Ana", "Bento", "Clara" })[i])) end
	sim:run(1)
	sim:startClient(bots[1], { device = "keyboard", viewport = roblox.Vector2.new(1280, 720) })
	sim:run(1)
	local S = sim.server.S
	S.Occurrence.seasoned = function() return true end
	S.Occurrence.pick = function() return if id then Config.List[id] else nil end
	local pl = {}
	for _, b in bots do table.insert(pl, b.player) end
	sim:spawnServer(function() S.Session:launch("barro_preto", pl, 5) end)
	sim:runUntil(function() return S.Session.phase == "expedition" end, 60)
	S.Creatures._populate = function() end
	S.Director._happen = function() end
	sim:run(2)
	return sim, S, bots, S.Session.exp
end
local function clean(t, sim)
	for _, e in sim.log do if e.level == "error" or (e.level == "warn" and not e.text:find("construtor")) then t.ok(false, e.text:sub(1, 400)) end end
end
local function soon(sim, S) S.Occurrence._at = S.Session.exp:elapsed() + 9.5 S.Occurrence._warned = false sim:run(1) return #sim.log end
return function(outer)
	local t = setmetatable({ test = function(name, fn) if not ONLY or name:find(ONLY, 1, true) then outer.test(name, fn) end end }, { __index = outer })
	t.test("sorteio: mesma semente repete, todas aparecem, nem toda partida tem", function()
		local sim = Sim.new({ seed = 2, quiet = true })
		sim:startServer()
		local pick, seen, none = sim.server.S.Occurrence.pick, {}, 0
		for seed = 1, 600 do
			local a, b = pick(nil, seed), pick(nil, seed)
			t.ok(a == b)
			if a then seen[a.id] = (seen[a.id] or 0) + 1 else none += 1 end
		end
		for _, id in Config.Order do t.ok((seen[id] or 0) > 35, id .. " raro: " .. tostring(seen[id])) end
		t.ok(none > 120 and none < 240, "sem ocorrência: " .. none)
	end)
	t.test("chamada: parados baixam a Vacância, quem anda falta", function()
		local sim, S, bots = open("chamada")
		S.Vacancy:add(30, "teste")
		soon(sim, S)
		sim:run(9)
		local before = S.Vacancy.value
		sim:run(8)
		t.ok(S.Vacancy.value < before, "todos parados devia aliviar")
		soon(sim, S)
		sim:run(9)
		before = S.Vacancy.value
		local exp = S.Session.exp
		local from = bots[2]:position()
		local steps = {}
		for i = 1, 8 do table.insert(steps, from + roblox.Vector3.new(if i % 2 == 1 then 5 else 0, 0, 0)) end
		bots[2]:followPath(steps, { run = false })
		sim:run(8)
		t.ok(S.Vacancy.value > before + 2, `quem andou devia custar: {before} -> {S.Vacancy.value}`)
		clean(t, sim)
	end)
	t.test("racionamento: avisa, apaga tudo, volta", function()
		local sim, S, bots = open("racionamento")
		local room = S.Crew:member(bots[1].player).roomId
		for _, c in { "A", "B", "C" } do S.Power:set(c, true) end
		sim:run(1)
		t.ok(S.Power:roomLit(room), "devia começar aceso")
		soon(sim, S)
		sim:run(9.5)
		t.ok(not S.Power:roomLit(room), "não apagou")
		sim:run(24)
		t.ok(S.Power:roomLit(room), "não voltou")
		clean(t, sim)
	end)
	t.test("corrente de ar: fecha as abertas, respeita calço", function()
		local sim, S, _, exp = open("corrente_de_ar")
		local opened = {}
		for id, door in exp.layout.doors do
			if (door.kind == "swing" or door.kind == "double") and not S.Doors:isLocked(id) and #opened < 6 then S.Doors:open(id) table.insert(opened, id) end
		end
		sim:run(1)
		S.Doors._doors[opened[1]].wedged = true
		soon(sim, S)
		sim:run(10)
		for i, id in opened do t.eq(S.Doors:isOpen(id), i == 1, "porta " .. id) end
		clean(t, sim)
	end)
	t.test("linha cruzada e visita: percepções sem erro", function()
		for _, id in { "linha_cruzada", "visita" } do
			local sim, S = open(id)
			for _ = 1, 4 do soon(sim, S) sim:run(10) end
			t.ok(S.Occurrence.happened >= 4, id .. " não agiu")
			clean(t, sim)
		end
	end)
	t.test("inventário em curso: pesa em dobro", function()
		local cost = {}
		for i, id in { "nenhuma", "inventario_vivo" } do
			local sim, S = open(if i == 1 then nil else id)
			cost[i] = S.Loot:_vacancyOf({ id = "relogio_bolso", uid = "x" }, "valuable")
		end
		t.near(cost[2], cost[1] * 2, 0.001)
	end)
end
