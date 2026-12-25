--!nocheck
-- Cenários levantados pelo crítico independente: cada defeito apontado vira uma prova permanente.
local Sim = require("../tools/sim/Sim")
local roblox = require("@lune/roblox")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame
local ONLY = require("@lune/process").env.ONLY
local function base(n, client)
	local sim = Sim.new({ seed = 2, quiet = true })
	sim:startServer()
	local bots = {}
	for i = 1, n do table.insert(bots, sim:addPlayer(({ "Ana", "Bento", "Clara", "Davi" })[i])) end
	sim:run(2)
	for i = 1, client or 0 do sim:startClient(bots[i], { device = "keyboard", viewport = roblox.Vector2.new(1280, 720) }) end
	sim:run(1)
	return sim, sim.server.S, bots
end
local function descend(sim, S, bots, seed)
	local pl = {}
	for _, b in bots do table.insert(pl, b.player) end
	sim:spawnServer(function() S.Session:launch("barro_preto", pl, seed or 5) end)
	sim:runUntil(function() return S.Session.phase == "expedition" end, 60)
	sim:run(2)
	S.Creatures._populate = function() end
	S.Director._happen = function() end
	S.Director.grant = function() return true end
	return S.Session.exp
end
local function clean(t, sim)
	for _, e in sim.log do if e.level == "error" or (e.level == "warn" and not e.text:find("construtor")) then t.ok(false, e.text:sub(1, 400)) end end
end
return function(outer)
	local t = setmetatable({ test = function(name, fn) if not ONLY or name:find(ONLY, 1, true) then outer.test(name, fn) end end }, { __index = outer })
	t.test("ausente do teclado não prende a equipe", function()
		local sim, S, bots = base(3)
		bots[1]:send("Ready", true)
		sim:run(2)
		t.eq(S.Session.phase, "base")
		bots[2]:send("Ready", true)
		t.ok(sim:runUntil(function() return S.Session.phase ~= "base" end, 40), "não desceu com a maioria")
		sim:runUntil(function() return S.Session.phase == "expedition" end, 30)
		t.ok(S.Crew:member(bots[1].player) and S.Crew:member(bots[2].player) and not S.Crew:member(bots[3].player), "equipe errada")
		clean(t, sim)
	end)
	t.test("sozinho: debater-se solta; desistir devolve à recepção", function()
		for _, fights in { true, false } do
			local sim, S, bots = base(1, 1)
			local exp = descend(sim, S, bots)
			local at = bots[1]:position()
			sim:spawnServer(function() S.Creatures:spawn("surdina", at + Vector3.new(5, -3, 0)) S.Creatures._list[1].brain:_seize(S.Crew:member(bots[1].player)) end)
			t.ok(sim:runUntil(function() local s = S.Capture:of(bots[1].player) return s and s.phase == "hold" end, 10), "não segurou")
			t.eq(S.Session.phase, "expedition")
			if fights then for _ = 1, 50 do bots[1]:send("Struggle") sim:run(0.15) end else sim:run(16) end
			sim:run(1)
			t.eq(S.Crew:member(bots[1].player).status, "active")
			t.ok(S.Capture:of(bots[1].player) == nil, "continua preso")
			t.eq(bots[1].player:GetAttribute("Presence"), 2)
			t.ok(not exp.over)
			clean(t, sim)
		end
	end)
	t.test("esconderijos: deitado embaixo do leito, câmera na fresta, sair andando", function()
		local sim, S, bots = base(1, 1)
		local exp = descend(sim, S, bots, 5)
		local kinds = {}
		for id, s in exp.layout.spots do
			if s.kind == "hide" and s.propId then
				local lying = exp.layout.props[s.propId].kind:find("leito") ~= nil
				if not kinds[lying] then
					kinds[lying] = true
					sim:spawnServer(function() S.Crew:enterHide(bots[1].player, id) end)
					sim:run(1.2)
					t.eq(bots[1].player:GetAttribute("HideKind"), if lying then "leito" else "armario")
					local floor = exp.world:toWorld(Vector3.new(0, exp.nav:floorAt(s.x, s.z), 0)).Y
					local height = bots[1]:position().Y - floor
					t.ok(if lying then height < 1.2 else height > 2, "altura do corpo " .. height)
					t.ok(sim:asClient(bots[1], function() return bots[1].C.CameraFx:active() end), "sem câmera de esconderijo")
					sim:spawnServer(function() S.Crew:leaveHide(bots[1].player) end)
					sim:run(1)
					t.ok(not sim:asClient(bots[1], function() return bots[1].C.CameraFx:active() end), "câmera presa")
				end
			end
		end
		t.ok(kinds[false] or kinds[true], "nenhum esconderijo")
		clean(t, sim)
	end)
	t.test("saída oficial exige formulário; emergência não", function()
		local sim, S, bots = base(2)
		local exp = descend(sim, S, bots, 1007)
		local official, other
		for _, e in S.Extraction._exits do if e.plan.official then official = e else other = e end end
		t.ok(S.Extraction:_owed(official) ~= nil, "liberou de graça")
		t.ok(S.Extraction:_owed(other) == nil)
		bots[1]:send("Report", "who", exp.layout.case.candidates[1].id)
		sim:run(0.5)
		t.ok(S.Extraction:_owed(official) == nil, "não aceitou a lacuna")
		clean(t, sim)
	end)
	t.test("plateia: trocar de colega leva o servidor junto", function()
		local sim, S, bots = base(3, 1)
		descend(sim, S, bots)
		sim:spawnServer(function() S.Crew:setStatus(bots[1].player, "absent") end)
		sim:run(3)
		local first = S.Crew._watch[bots[1].player].focus
		sim:asClient(bots[1], function() bots[1].C.Spectator:cycle(1) end)
		sim:run(1)
		t.ok(S.Crew._watch[bots[1].player].focus ~= first, "servidor ficou no primeiro")
		clean(t, sim)
	end)
	t.test("atravessar parede para sala trancada é desfeito", function()
		local sim, S, bots = base(1)
		local exp
		local target
		for seed = 5, 30 do
			exp = descend(sim, S, bots, seed)
			for _, r in exp.layout.rooms do
				local doors, locked = exp.nav:doorsOf(r.id), true
				for _, id in doors do locked = locked and S.Doors:isLocked(id) end
				if #doors > 0 and locked then target = r end
			end
			break
		end
		if not target then return end
		local before = bots[1]:position()
		sim:run(3)
		local x, z = exp.nav:nearestWalkable((target.rect.x0 - 1 + target.rect.x1) * 2.5, (target.rect.z0 - 1 + target.rect.z1) * 2.5, 14)
		local goal = exp.world:toWorld(Vector3.new(x, exp.nav:floorAt(x, z) + 3, z))
		bots[1]:root().CFrame = CFrame.new(goal)
		sim:run(2)
		t.ok((bots[1]:position() - goal).Magnitude > 5, "ficou na sala trancada")
		local _ = before
	end)
end
