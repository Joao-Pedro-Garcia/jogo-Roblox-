--!nocheck
-- Cada criatura isolada: percebe, captura, é evitada pela contramedida certa (e não pela errada), solta quem é resgatado, mata quem não é.
local Sim = require("../tools/sim/Sim")
local roblox = require("@lune/roblox")
local Vector3 = roblox.Vector3
local ONLY = require("@lune/process").env.ONLY

local function setup(kind, seed, facility)
	local sim = Sim.new({ seed = seed or 5, quiet = true })
	sim:startServer()
	local S = sim.server.S
	local bots, players = {}, {}
	for _, n in { "Ana", "Bento", "Clara" } do
		local b = sim:addPlayer(n)
		table.insert(bots, b)
		table.insert(players, b.player)
	end
	sim:run(3)
	sim:spawnServer(function() S.Session:launch(facility or "barro_preto", players, seed or 5) end)
	sim:runUntil(function() return S.Session.phase == "expedition" end, 60)
	local exp = S.Session.exp
	-- só a criatura em teste: nada de sorteio
	S.Creatures._populate = function() end
	S.Director.grant = function() return true end
	S.Director._happen = function() end
	return { sim = sim, S = S, bots = bots, exp = exp, kind = kind }
end
local function errors(t, w)
	local e = w.sim:errors()
	t.eq(#e, 0, e[1] and e[1].text or "")
end
local function room(w, test, skip)
	for id, r in w.exp.layout.rooms do
		if test(r, id) then
			if (skip or 0) == 0 then return id end
			skip -= 1
		end
	end
end
local function center(w, id)
	local r = w.exp.layout.rooms[id].rect
	local x, z = w.exp.nav:nearestWalkable((r.x0 - 1 + r.x1) * 2.5, (r.z0 - 1 + r.z1) * 2.5, 14)
	return w.exp.world:toWorld(Vector3.new(x, w.exp.nav:floorAt(x, z), z))
end
local function put(w, bot, position)
	w.sim:spawnServer(function() w.S.Crew:teleport(bot.player, roblox.CFrame.new(position)) end)
	w.sim:run(0.6)
end
local function status(w, bot) return w.S.Crew:member(bot.player).status end
local function captured(w, bot, limit)
	return w.sim:runUntil(function() return status(w, bot) == "captured" end, limit)
end
local function held(w, bot)
	return w.sim:runUntil(function() local s = w.S.Capture:of(bot.player) return s ~= nil and s.phase == "hold" end, 30)
end
local function useAll(w, bot, verb)
	for _, prompt in w.sim:allPrompts() do
		if prompt.__root and prompt.Enabled and prompt.ActionText == verb then
			local at = w.sim.K.promptPosition(prompt)
			local lx = w.exp.world:toLocal(at)
			local x, z = w.exp.nav:nearestWalkable(lx.X, lx.Z, 8)
			if x then
				put(w, bot, w.exp.world:toWorld(Vector3.new(x, w.exp.nav:floorAt(x, z), z)))
				local ok, why = bot:hold(prompt, prompt.HoldDuration + 0.2)
				w.sim:run(prompt.HoldDuration + 0.6)
				if ok == false then print("      recusado: " .. tostring(why)) end
			end
		end
	end
end
local big = function(r) return r.kind == "room" and r.sector ~= "saida" and r.sector ~= "entrada" end

return function(outer)
	local t = setmetatable({ test = function(name, fn) if not ONLY or name:find(ONLY, 1, true) then outer.test(name, fn) end end }, { __index = outer })

	-- ===== SURDINA =====
	local function surdina()
		local w = setup("surdina")
		local here = center(w, room(w, big))
		for i, b in w.bots do put(w, b, center(w, room(w, big, i * 3))) end
		put(w, w.bots[1], here)
		w.S.Power:set("A", true)
		w.sim:spawnServer(function() w.S.Creatures:spawn("surdina", here + Vector3.new(6, 0, 0)) end)
		return w, here
	end
	t.test("surdina: silêncio captura; três ruídos resgatam", function()
		local w = surdina()
		for i = 2, 3 do w.S.Noise:continuous(function() return w.bots[i]:position() end, 40, "teste", nil) end
		t.ok(captured(w, w.bots[1], 60), "não capturou quem ficou quieto")
		t.ok(held(w, w.bots[1]))
		put(w, w.bots[2], w.S.Capture:of(w.bots[1].player).cframe.Position + Vector3.new(4, 0, 0))
		for _ = 1, 3 do
			w.sim:spawnServer(function() w.S.Noise:emit(w.bots[2]:position(), 60, "teste", w.bots[2].player) end)
			w.sim:run(2)
		end
		t.eq(status(w, w.bots[1]), "active", "não soltou")
		errors(t, w)
	end)
	t.test("surdina: quem faz barulho não é capturado", function()
		local w = surdina()
		for i = 1, 3 do w.S.Noise:continuous(function() return w.bots[i]:position() end, 30, "teste", w.bots[i].player) end
		t.ok(not captured(w, w.bots[1], 60), "capturou quem fazia barulho")
		errors(t, w)
	end)
	t.test("surdina: sem resgate, a pessoa fica Ausente e vira espectadora", function()
		local w = surdina()
		t.ok(captured(w, w.bots[1], 60))
		t.ok(w.sim:runUntil(function() return status(w, w.bots[1]) == "absent" end, 90), "não morreu")
		w.sim:run(8)
		t.eq(w.bots[1].player:GetAttribute("Phase"), "spectating")
		errors(t, w)
	end)

	-- ===== PLANTONISTA =====
	t.test("plantonista: persegue quem corre, interna, e as correias soltam", function()
		local w = setup("plantonista")
		local hall = room(w, function(r) return r.kind == "corridor" and math.max(r.rect.x1 - r.rect.x0, r.rect.z1 - r.rect.z0) >= 6 end)
		local r = w.exp.layout.rooms[hall].rect
		local alongX = r.x1 - r.x0 > r.z1 - r.z0
		local a = w.exp.world:toWorld(Vector3.new((r.x0 - 0.2) * 5, 0, if alongX then (r.z0 - 1 + r.z1) * 2.5 else (r.z0 - 0.2) * 5))
		local b = w.exp.world:toWorld(Vector3.new(if alongX then (r.x1 - 0.8) * 5 else (r.x0 - 1 + r.x1) * 2.5, 0, if alongX then (r.z0 - 1 + r.z1) * 2.5 else (r.z1 - 0.8) * 5))
		if not alongX then a = Vector3.new(b.X, a.Y, a.Z) end
		put(w, w.bots[1], a)
		for i = 2, 3 do put(w, w.bots[i], center(w, room(w, big, i * 4))) end
		w.sim:spawnServer(function() w.S.Creatures:spawn("plantonista", b) end)
		local n = 0
		local got = w.sim:runUntil(function()
			n += 1
			if not w.bots[1].route then w.bots[1]:followPath({ a:Lerp(b, 0.5), a }, { run = true }) end
			return status(w, w.bots[1]) == "captured"
		end, 90)
		if not got then
			local c = w.S.Creatures:list()[1]
			print("      ", c.state, c.position, w.bots[1]:position(), a, b, w.S.Crew:member(w.bots[1].player).speed)
		end
		t.ok(got, "não capturou quem corria")
		t.ok(held(w, w.bots[1]))
		t.ok(w.sim:runUntil(function() return #(function() local o = {} for _, p in w.sim:allPrompts() do if p.ActionText == "SOLTAR CORREIA" then table.insert(o, p) end end return o end)() == 2 end, 60), "não chegou ao leito")
		w.S.Creatures.tick = function() end -- ele seguiu a ronda; quem resgata não é o alvo deste teste
		useAll(w, w.bots[2], "SOLTAR CORREIA")
		w.sim:run(1)
		t.eq(status(w, w.bots[1]), "active", "correias não soltaram")
		errors(t, w)
	end)
	t.test("plantonista: crachá erguido evita a captura", function()
		local w = setup("plantonista")
		local id = room(w, big)
		local here = center(w, id)
		for i, b in w.bots do put(w, b, center(w, room(w, big, i * 4))) end
		put(w, w.bots[1], here)
		w.sim:spawnServer(function() w.S.Inventory:give(w.bots[1].player, w.S.Inventory:newStack("cracha")) end)
		for i, slot in w.S.Inventory:snapshot(w.bots[1].player).slots do if slot and slot.id == "cracha" then w.bots[1]:send("HandSelect", i) end end
		w.sim:run(0.5)
		w.bots[1]:send("UseItem", "primary")
		w.sim:run(0.5)
		t.ok(w.S.Equipment:showingBadge(w.bots[1].player), "crachá não ficou erguido")
		w.sim:spawnServer(function() w.S.Creatures:spawn("plantonista", here + Vector3.new(7, 0, 0)) end)
		t.ok(not captured(w, w.bots[1], 20), "capturou quem mostrava o crachá")
		errors(t, w)
	end)

	t.test("plantonista: avisa antes; quem se afasta andando é deixado em paz", function()
		local w = setup("plantonista")
		local hall = room(w, function(r) return r.kind == "corridor" and math.max(r.rect.x1 - r.rect.x0, r.rect.z1 - r.rect.z0) >= 8 end)
		local r = w.exp.layout.rooms[hall].rect
		local alongX = r.x1 - r.x0 > r.z1 - r.z0
		local mid = if alongX then (r.z0 - 1 + r.z1) * 2.5 else (r.x0 - 1 + r.x1) * 2.5
		local function at(u) return w.exp.world:toWorld(if alongX then Vector3.new(u, 0, mid) else Vector3.new(mid, 0, u)) end
		local base = (if alongX then r.x0 else r.z0) * 5
		for i = 2, 3 do put(w, w.bots[i], center(w, room(w, big, i * 4))) end
		put(w, w.bots[1], at(base + 11))
		w.sim:spawnServer(function() w.S.Creatures:spawn("plantonista", at(base + 4)) end)
		w.sim:run(1.2)
		local brain = w.S.Creatures._list[1].brain
		local toward = at(base + 11) - at(base + 4)
		brain.c.facing = toward.Unit
		brain.nav:place(at(base + 4), toward.Unit)
		brain:set("round")
		t.ok(w.sim:runUntil(function() return brain.c.state == "alert" end, 8), "não avisou: " .. brain.c.state)
		t.eq(status(w, w.bots[1]), "active", "agarrou sem aviso")
		w.bots[1]:followPath({ at(base + 34) }, { run = false })
		w.sim:run(6)
		t.eq(status(w, w.bots[1]), "active", "pegou quem se afastou andando")
		errors(t, w)
	end)

	-- ===== OBSERVADO =====
	local function observado()
		local w = setup("observado")
		local hall = room(w, function(r) return r.kind == "corridor" and math.max(r.rect.x1 - r.rect.x0, r.rect.z1 - r.rect.z0) >= 7 end)
		local r = w.exp.layout.rooms[hall].rect
		local alongX = r.x1 - r.x0 > r.z1 - r.z0
		local mid = if alongX then (r.z0 - 1 + r.z1) * 2.5 else (r.x0 - 1 + r.x1) * 2.5
		local from = w.exp.world:toWorld(if alongX then Vector3.new(r.x0 * 5, 0, mid) else Vector3.new(mid, 0, r.z0 * 5))
		local to = w.exp.world:toWorld(if alongX then Vector3.new(r.x1 * 5 - 5, 0, mid) else Vector3.new(mid, 0, r.z1 * 5 - 5))
		for i = 2, 3 do put(w, w.bots[i], center(w, room(w, big, i * 4))) end
		put(w, w.bots[1], from)
		w.sim:spawnServer(function() w.S.Creatures:spawn("observado", to) end)
		w.sim:run(1.5)
		local entry = w.S.Creatures._list[1]
		entry.brain.nav:place(to, from - to)
		entry.brain:set("pose")
		return w, from, to, entry.brain
	end
	t.test("observado: encarar captura; luz acesa impede e apagada permite o resgate", function()
		local w = observado()
		local got = w.sim:runUntil(function()
			local c = w.S.Creatures:list()[1]
			-- encara, pisca, encara
			local gaze = if (w.sim.clock % 3) < 2.6 then c.position - w.bots[1]:position() else w.bots[1]:position() - c.position
			if gaze.Magnitude > 0.1 then w.bots[1]:look(Vector3.new(gaze.X, 0, gaze.Z)) end
			return status(w, w.bots[1]) == "captured"
		end, 120)
		t.ok(got, "não capturou quem encarava")
		t.ok(held(w, w.bots[1]))
		w.sim:run(0.5)
		local at = w.S.Capture:of(w.bots[1].player).cframe.Position
		put(w, w.bots[2], at)
		w.sim:spawnServer(function() w.S.Inventory:give(w.bots[2].player, w.S.Inventory:newStack("lampiao")) end)
		t.eq(w.S.Equipment:lightsNear(at, 16), 0, "havia luz perto")
		useAll(w, w.bots[2], "PUXAR PARA FORA")
		t.eq(status(w, w.bots[1]), "active", "não saiu da fotografia")
		errors(t, w)
	end)
	t.test("observado: quem olha para o chão passa", function()
		local w, from, to = observado()
		w.sim:runUntil(function()
			local away = from - to
			w.bots[1]:look(Vector3.new(-away.X, -30, -away.Z)) -- de frente para ele, olhos no chão
			return status(w, w.bots[1]) == "captured"
		end, 45)
		t.eq(status(w, w.bots[1]), "active")
		errors(t, w)
	end)
	t.test("observado: flash o apaga", function()
		local w, from, to, brain = observado()
		w.sim:spawnServer(function() w.S.Creatures:event("flash", { player = w.bots[1].player, position = from, direction = (to - from).Unit }) end)
		t.eq(brain.c.state, "burned")
		errors(t, w)
	end)

	-- ===== ARQUIVISTA =====
	t.test("arquivista: apaga o nome, arquiva; a gaveta certa solta", function()
		local w = setup("arquivista", 6)
		local spot
		for _, s in w.exp.layout.spots do if s.kind == "cabinet" and not spot then spot = s end end
		local near = w.exp.world:toWorld(Vector3.new(spot.x, spot.y, spot.z))
		local lx, lz = w.exp.nav:nearestWalkable(spot.x, spot.z, 12)
		for i = 2, 3 do put(w, w.bots[i], center(w, room(w, function(r) return big(r) and (center(w, r.id) - near).Magnitude > 110 end, i - 2))) end
		put(w, w.bots[1], w.exp.world:toWorld(Vector3.new(lx, spot.y, lz)) )
		w.sim:spawnServer(function() w.S.Creatures:spawn("arquivista", near) end)
		w.bots[1]:look(Vector3.new(0, -1, 0.02))
		t.ok(w.sim:runUntil(function() return (w.bots[1].player:GetAttribute("NameMask") or 0) > 0.3 end, 90), "não datilografou")
		local before = w.bots[1].player:GetAttribute("NameMask")
		w.sim:spawnServer(function() w.S.Creatures:event("nameCalled", { target = w.bots[1].player, by = w.bots[2].player }) end)
		t.ok(w.bots[1].player:GetAttribute("NameMask") < before, "chamar não devolveu letras")
		t.ok(captured(w, w.bots[1], 120), "não arquivou")
		t.ok(held(w, w.bots[1]))
		w.sim:run(0.5)
		useAll(w, w.bots[2], "ABRIR A GAVETA")
		w.sim:run(0.5)
		t.eq(status(w, w.bots[1]), "active", "gaveta não soltou")
		errors(t, w)
	end)

	-- ===== ACOMPANHANTE =====
	local function acompanhante()
		local w = setup("acompanhante")
		local here = center(w, room(w, big))
		for i = 2, 3 do put(w, w.bots[i], center(w, room(w, big, i * 4))) end
		put(w, w.bots[1], here)
		w.bots[1]:send("HandSelect", 0)
		for i = 2, 3 do w.bots[i]:send("HandSelect", 1) end
		w.sim:spawnServer(function() w.S.Creatures:spawn("acompanhante", here + Vector3.new(5, 0, 2)) end)
		return w, here
	end
	t.test("acompanhante: segura a mão vazia, leva embora; um objeto na mão solta", function()
		local w = acompanhante()
		t.ok(w.sim:runUntil(function() return (w.bots[1].player:GetAttribute("HeldBy") or "") ~= "" end, 60), "não segurou")
		t.ok(captured(w, w.bots[1], 120), "não levou")
		t.ok(held(w, w.bots[1]))
		w.sim:run(25)
		w.bots[2]:send("HandSelect", 1)
		w.sim:run(0.3)
		useAll(w, w.bots[2], "PÔR UM OBJETO NA MÃO")
		w.sim:run(0.5)
		t.eq(status(w, w.bots[1]), "active", "não soltou")
		t.ok(not w.S.Inventory:emptyHanded(w.bots[1].player), "o objeto não ficou na mão")
		errors(t, w)
	end)
	t.test("acompanhante: segurar algo nos primeiros segundos solta", function()
		local w = acompanhante()
		t.ok(w.sim:runUntil(function() return (w.bots[1].player:GetAttribute("HeldBy") or "") ~= "" end, 60))
		w.bots[1]:send("HandSelect", 1)
		w.sim:run(1)
		t.eq(w.bots[1].player:GetAttribute("HeldBy"), "")
		errors(t, w)
	end)
	t.test("acompanhante: mão ocupada nunca é segurada", function()
		local w = acompanhante()
		w.bots[1]:send("HandSelect", 1)
		w.sim:run(60)
		t.eq(status(w, w.bots[1]), "active")
		t.eq(w.bots[1].player:GetAttribute("HeldBy"), "")
		errors(t, w)
	end)

	-- ===== INQUILINO =====
	local function inquilino()
		local w = setup("inquilino")
		local id = room(w, function(r) return big(r) and #r.doors >= 1 and w.S.Loot:remaining(r.id) >= 2 end)
		w.S.Loot._taken[id] = 3
		for i, b in w.bots do put(w, b, center(w, room(w, function(r) return big(r) and (center(w, r.id) - center(w, id)).Magnitude > 60 end, i))) end
		w.sim:spawnServer(function() w.S.Creatures:spawn("inquilino", center(w, id)) end)
		local settled = w.sim:runUntil(function() local c = w.S.Creatures:list()[1] return c and c.state == "settled" end, 90)
		return w, id, settled
	end
	t.test("inquilino: ocupa a sala saqueada, a placa avisa, pega quem entra; devolver solta", function()
		local w, id, settled = inquilino()
		t.ok(settled, "não ocupou")
		t.ok(w.S.Doors:occupied(id), "placa não virou OCUPADO")
		-- um objeto recolhido de outra sala, para devolver
		local stack = w.S.Inventory:newStack("barometro")
		w.S.Loot._origins[stack.uid] = { roomId = id, added = 1, at = 0, category = "valuable" }
		w.sim:spawnServer(function() print("      deu", w.S.Inventory:give(w.bots[2].player, stack)) end)
		w.sim:run(0.5)
		put(w, w.bots[1], center(w, id))
		t.ok(captured(w, w.bots[1], 20), "não pegou quem entrou")
		t.ok(held(w, w.bots[1]))
		w.sim:run(0.5)
		local snap = w.S.Inventory:snapshot(w.bots[2].player)
		for i, s in snap.slots do if s and w.S.Loot:returnable(s) then w.bots[2]:send("HandSelect", i) end end
		w.sim:run(0.3)
		useAll(w, w.bots[2], "DEVOLVER UM OBJETO")
		w.sim:run(0.5)
		if status(w, w.bots[1]) ~= "active" then
			for _, e in w.sim:errors() do print("      ERRO", e.text) end
			for _, e in w.bots[1].inbox.Capture do print("      cap", e[1].phase, e[1].victim, e[1].t0) end
			for _, a in w.bots[2].inbox.Toast or {} do print("      toast: " .. a[1]) end
			local h = w.S.Inventory:hand(w.bots[2].player)
			print("      mão:", h and h.id, h and h.placement)
		end
		t.eq(status(w, w.bots[1]), "active", "devolver não soltou")
		t.ok(not w.S.Doors:occupied(id), "placa continuou OCUPADO")
		errors(t, w)
	end)
	t.test("inquilino: recuar no aviso salva", function()
		local w, id, settled = inquilino()
		t.ok(settled)
		put(w, w.bots[1], center(w, id))
		w.sim:runUntil(function() return w.S.Creatures:list()[1].state == "tell" end, 5)
		put(w, w.bots[1], center(w, room(w, function(r) return big(r) and (center(w, r.id) - center(w, id)).Magnitude > 60 end)))
		w.sim:run(6)
		t.eq(status(w, w.bots[1]), "active")
		errors(t, w)
	end)

	t.test("vítima cai da conexão no meio da captura e tudo se limpa", function()
		local w = surdina()
		t.ok(captured(w, w.bots[1], 60))
		w.sim:run(2)
		w.bots[1]:leave()
		w.sim:run(10)
		t.eq(w.S.Session.phase, "expedition")
		errors(t, w)
	end)
end
