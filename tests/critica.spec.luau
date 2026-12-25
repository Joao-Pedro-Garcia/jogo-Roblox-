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
			if fights then for _ = 1, 9 do bots[1]:send("Struggle") sim:run(0.85) end else sim:run(19) end
			sim:run(1)
			t.eq(S.Crew:member(bots[1].player).status, "active")
			t.ok(S.Capture:of(bots[1].player) == nil, "continua preso")
			t.eq(bots[1].player:GetAttribute("Presence"), 2)
			t.ok(not exp.over)
			clean(t, sim)
		end
	end)
	t.test("seis jeitos de se soltar: o gesto certo solta, o errado não", function()
		local Struggle = require("../tools/sim/Load").shared("Config/Struggle")
		local step = 0.05
		-- cada jogador: devolve true quando aperta
		local ways = {
			mash = function(t, last) return t - last >= 0.15 end,
			slow = function(t, last) return t - last >= 0.85 end,
			dark = function(t, last, rule) return Struggle.dark(rule, t) and t - last >= 0.2 end,
			three = function(t) return t % 1.6 < 0.42 and math.floor(t / 0.14) ~= math.floor((t - step) / 0.14) end,
			still = function() return false end,
		}
		local right = { surdina = "slow", plantonista = "mash", observado = "dark", arquivista = "three", acompanhante = "still", inquilino = "mash" }
		for kind, rule in Struggle.Of do
			for way, press in ways do
				local state, last, freed = { value = 0 }, -10, nil
				for i = 1, math.floor(Struggle.Time / step) do
					local t = i * step
					if press(t, last, rule) then Struggle.pull(rule, state, t) last = t end
					if state.value >= rule.need then freed = t break end -- o servidor confere logo após cada puxão
					Struggle.rest(rule, state, step)
					if state.value >= rule.need then freed = t break end
				end
				if way == right[kind] then t.ok(freed ~= nil, `{kind}: o gesto certo não soltou`) end
				if freed and way ~= right[kind] and way ~= "dark" and not (way == "slow" and rule.mode == "tres") and rule.mode ~= "puxar" and rule.mode ~= "peso" then t.ok(false, `{kind}: soltou com "{way}" em {freed} s`) end
				if freed and way == right[kind] then print(string.format("      %s: %.1f s", kind, freed)) end
			end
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
	t.test("miudezas somem de longe, voltam de perto; ajuste Automática vale", function()
		local sim, S, bots = base(1, 1)
		descend(sim, S, bots, 5)
		sim:run(6)
		local C = bots[1].C
		t.eq(C.State.settings.quality, "auto")
		local function count() return sim:asClient(bots[1], function()
			local hidden, shown = 0, 0
			for _, e in C.Detail._entries do if e.level > 0 then hidden += 1 else shown += 1 end end
			return { hidden, shown }
		end) end
		local c = count()
		local seen, all = sim:asClient(bots[1], function()
			local a, b = 0, 0
			for _, e in C.Detail._entries do b += #e.parts + #e.rest a += (if e.level < 1 then #e.parts else 0) + (if e.level < 2 then #e.rest else 0) end
			return { a, b }
		end), nil
		print(string.format("      peças de mobília desenhadas: %d de %d", seen[1], seen[2]))
		t.ok(c[1] > 30 and c[2] > 5, `escondidos {c[1]}, visíveis {c[2]}`)
		local far
		for _, e in C.Detail._entries do if e.level > 0 then far = e break end end
		local l = S.Session.exp.world:toLocal(far.at)
		local x, z = S.Session.exp.nav:nearestWalkable(l.X, l.Z, 20)
		local spot = S.Session.exp.world:toWorld(Vector3.new(x, S.Session.exp.nav:floorAt(x, z), z))
		sim:spawnServer(function() S.Crew:teleport(bots[1].player, CFrame.new(spot)) end)
		sim:run(4)
		t.ok(far.level == 0, "não voltou de perto")
		clean(t, sim)
	end)
	t.test("soltar-se com reflexo e rede de gente", function()
		local Struggle = require("../tools/sim/Load").shared("Config/Struggle")
		local rng = require("@lune/roblox") and math.random
		math.randomseed(7)
		for kind, rule in Struggle.Of do
			local won, total = 0, 300
			for _ = 1, total do
				local react, lag, rate = 0.2 + rng() * 0.2, 0.06 + rng() * 0.12, 3.5 + rng() * 2
				local state, queue, last, batch = { value = 0 }, {}, -10, 0
				local free = false
				for step = 1, math.floor(Struggle.Time / 0.05) do
					local t = step * 0.05
					local seen = t - react
					local press = false
					if rule.mode == "calma" then press = t - last >= rule.gap + rng() * 0.25
					elseif rule.mode == "escuro" then press = seen > 0 and Struggle.dark(rule, seen) and t - last >= 1 / rate
					elseif rule.mode == "tres" then
						if batch >= 3 and t - last >= rule.gap + rng() * 0.2 then batch = 0 end
						press = batch < 3 and t - last >= 1 / rate
					elseif rule.mode ~= "parado" then press = t - last >= 1 / rate end
					if press then last = t batch += 1 table.insert(queue, t + lag * (0.8 + rng() * 0.4)) end
					while queue[1] and queue[1] <= t do table.remove(queue, 1) Struggle.pull(rule, state, t) if state.value >= rule.need then free = true end end
					Struggle.rest(rule, state, 0.05)
					if free or state.value >= rule.need then free = true break end
				end
				if free then won += 1 end
			end
			print(string.format("      %s: %d%% se soltam", kind, won * 100 / total))
			t.ok(won / total >= 0.85, kind .. " exige reflexo de robô")
		end
	end)
	-- o que o AMIGO vê, quadro a quadro
	local METHOD = { surdina = "_seize", plantonista = "_admit", observado = "_develop", arquivista = "_file", acompanhante = "_lead", inquilino = "_pull" }
	local function taken(kind, setup)
		local sim, S, bots = base(2, 2)
		descend(sim, S, bots, 5)
		local me, friend = bots[1], bots[2]
		sim:spawnServer(function() local d = sim.env.Instance.new("Decal") d.Name = "face" d.Parent = me.player.Character.Head end)
		if setup then setup(sim, S, me, friend) end
		local at = me:position()
		sim:spawnServer(function() S.Creatures:spawn(kind, at + Vector3.new(5, -3, 0)) end)
		sim:run(1)
		local brain, member = S.Creatures._list[1].brain, S.Crew:member(me.player)
		if kind == "inquilino" then brain.room = member.roomId end
		sim:spawnServer(function() brain[METHOD[kind]](brain, member) end)
		return sim, S, me, friend
	end
	local function visible(sim, bot, me) return sim:asClient(bot, function()
		local head = me.player.Character and me.player.Character:FindFirstChild("Head")
		if not head then return 0 end
		return math.max(1 - head.LocalTransparencyModifier, head:FindFirstChild("face") and 1 - head.face.LocalTransparencyModifier or 0)
	end) end
	for _, kind in { "surdina", "observado", "plantonista" } do
		t.test("corpo único " .. kind .. ": o morto nunca reaparece, o resgatado volta", function()
			for _, ending in { "kill", "rescue" } do
				local sim, S, me, friend = taken(kind)
				t.ok(sim:runUntil(function() local s = S.Capture:of(me.player) return s and s.phase == "hold" end, 14))
				sim:run(1)
				t.eq(visible(sim, friend, me), 0, "corpo ou rosto à mostra na espera")
				local body = me.player.Character
				sim:spawnServer(function() S.Capture[ending](S.Capture, me.player, { friend.player }) end)
				for _ = 1, 70 do
					sim:run(0.1)
					if ending == "kill" and me.player.Character == body then t.eq(visible(sim, friend, me), 0, "o morto reapareceu") end
				end
				if ending == "rescue" then t.eq(visible(sim, friend, me), 1, "resgatado continua invisível") end
				clean(t, sim)
			end
		end)
	end
	t.test("corpo trocado e corpo que chega tarde: cena refeita, sem duplicata", function()
		local sim, S, me, friend = taken("surdina")
		sim:runUntil(function() local s = S.Capture:of(me.player) return s and s.phase == "hold" end, 14)
		sim:run(1)
		sim:spawnServer(function() me.player.Character.Humanoid.Health = 0 end)
		sim:run(5)
		t.ok(S.Capture:of(me.player), "escapou caindo")
		t.eq(visible(sim, friend, me), 0, "o corpo novo aparece de pé")
		t.ok(sim:asClient(friend, function() return friend.C.CaptureView._runs[me.player.UserId].ctx.victim ~= nil end), "sem cópia")
		t.ok(sim:asClient(me, function() return me.C.CameraFx:active() end), "a vítima perdeu a cena")
		clean(t, sim)
	end)
	t.test("a seta segue a maca", function()
		local sim, S, me, friend = taken("plantonista")
		sim:runUntil(function() local s = S.Capture:of(me.player) return s and s.phase == "hold" end, 14)
		for _ = 1, 10 do
			sim:run(1)
			local state = S.Capture:of(me.player)
			if not state then break end
			local shown = sim:asClient(friend, function() local l = friend.C.CaptureView:list()[1] return l and l.position end)
			if shown then t.ok((shown - state.cframe.Position).Magnitude < 12, "seta longe: " .. (shown - state.cframe.Position).Magnitude) end
		end
		clean(t, sim)
	end)
	t.test("chamada: parar com reflexo de gente não é falta; novatos não têm ocorrência", function()
		local sim, S, bots = base(1)
		t.eq(S.Occurrence:seasoned(), true, "sem equipe")
		local exp = descend(sim, S, bots, 5)
		t.eq(S.Occurrence:seasoned(), false)
		t.ok(S.Occurrence.current == nil, "novato com ocorrência")
		S.Occurrence.current = { id = "chamada", bonus = 0, first = 0, every = { 999, 999 } }
		S.Occurrence._at, S.Occurrence._warned, S.Occurrence.happened = 1e9, true, 0
		local from, steps = bots[1]:position(), {}
		for i = 1, 12 do table.insert(steps, from + Vector3.new(if i % 2 == 1 then 6 else 0, 0, 0)) end
		bots[1]:followPath(steps, { run = true })
		sim:run(2)
		S.Vacancy.value = 40
		sim:spawnServer(function() S.Occurrence._at = 0 end)
		sim:run(0.6)
		bots[1]:followPath({}, {})
		local root = bots[1]:root() root.CFrame = root.CFrame
		sim:run(9)
		t.ok(S.Vacancy.value < 38, "quem parou em 0,6 s levou falta: " .. S.Vacancy.value)
		local _ = exp
		clean(t, sim)
	end)
	-- ===== casca: o que o amigo vê quando alguém não volta =====
	for _, kind in { "surdina", "plantonista", "observado", "arquivista", "acompanhante", "inquilino" } do
		t.test("casca " .. kind .. ": membros ocos caem, ficam no chão e a vítima original não reaparece", function()
			local sim, S, bots = base(2, 2)
			local exp = descend(sim, S, bots, 5)
			local me, friend = bots[1], bots[2]
			sim:asClient(friend, function() friend.C.State:setSetting("lightScenes", false) end)
			sim:asClient(me, function() me.C.State:setSetting("lightScenes", true) end) -- cada um vê do seu jeito
			local at = me:position()
			sim:spawnServer(function() S.Creatures:spawn(kind, at + Vector3.new(5, -3, 0)) end)
			sim:run(1)
			local brain = S.Creatures._list[1].brain
			local member = S.Crew:member(me.player)
			if kind == "inquilino" then brain.room = member.roomId end
			local method = ({ surdina = "_seize", plantonista = "_admit", observado = "_develop", arquivista = "_file", acompanhante = "_lead", inquilino = "_pull" })[kind]
			sim:spawnServer(function() brain[method](brain, member) end)
			t.ok(sim:runUntil(function() local s = S.Capture:of(me.player) return s and s.phase == "hold" end, 14), "não segurou")
			sim:run(1)
			sim:spawnServer(function() S.Capture:kill(me.player) end)
			sim:run(8)
			t.eq(S.Crew:member(me.player).status, "absent")
			local function remains(bot)
				return sim:asClient(bot, function()
					local shells, sockets, low = 0, 0, 0
					for _, item in sim.K.workspace:GetDescendants() do
						if item.Name == "Casca" then shells += 1 end
						if item.Name == "Oco" then
							sockets += 1
							local c = item.Color
							local red = c.R > 0.35 and c.R > c.G * 1.6 and c.R > c.B * 1.6
							t.ok(not red, "nada de vermelho por dentro")
							if item.Position.Y < exp.world:toWorld(Vector3.new(0, 0, 0)).Y - 20 then low += 1 end
						end
					end
					return { shells, sockets, low }
				end)
			end
			local seen, light = remains(friend), remains(me)
			t.ok(seen[1] == 1 and seen[2] >= 6, `o amigo devia ver os membros: {seen[1]} corpos, {seen[2]} vãos`)
			t.eq(seen[3], 0, "peça caiu para fora do mundo")
			t.eq(light[2], 0, "cenas leves não podem ter membro solto")
			clean(t, sim)
		end)
	end
end
