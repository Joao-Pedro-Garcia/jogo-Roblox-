--!nocheck
-- Situações extremas: gente entrando e saindo no pior momento, cliente trapaceando, DataStore falhando.
local Sim = require("../tools/sim/Sim")
local BotBrain = require("../tools/sim/BotBrain")
local Rng = require("../tools/sim/Load").shared("Util/Rng")

local function begin(facility, seed, names)
	local sim = Sim.new({ seed = seed, quiet = true })
	sim:startServer()
	local S = sim.server.S
	local bots, players = {}, {}
	for _, name in names do
		local bot = sim:addPlayer(name)
		table.insert(bots, bot)
		table.insert(players, bot.player)
	end
	sim:run(3)
	sim:spawnServer(function()
		S.Session:launch(facility, players, seed)
	end)
	sim:runUntil(function()
		return S.Session.phase == "expedition"
	end, 60)
	return sim, S, bots
end

local function noErrors(t, sim)
	local errors = sim:errors()
	t.eq(#errors, 0, "erros: " .. (errors[1] and errors[1].text or ""))
end

return function(t)
	t.test("todo mundo cai no meio da expedição: a partida se encerra e o servidor fica limpo", function()
		local sim, S, bots = begin("barro_preto", 31, { "Ana", "Bento", "Clara" })
		sim:run(20)
		for _, bot in bots do
			bot:leave()
			sim:run(1.5)
		end
		t.ok(sim:runUntil(function()
			return S.Session.phase == "base"
		end, 40), "ficou preso em " .. S.Session.phase)
		t.eq(S.Session.exp, nil)
		noErrors(t, sim)
	end)

	t.test("entradas e saídas aleatórias durante 5 minutos", function()
		local sim, S, bots = begin("morro_do_eco", 32, { "Ana", "Bento", "Clara", "Davi" })
		local rng = Rng.new(99)
		local crew = BotBrain.crew(sim, bots, { skill = 0.6, seed = 5 })
		local serial = 0
		for step = 1, 1200 do
			sim:run(0.25)
			crew:update()
			if step % 160 == 0 and S.Session.exp then
				if rng:chance(0.5) and #sim.game:GetService("Players"):GetPlayers() > 1 then
					local victim = rng:pick(bots)
					if victim.player.Parent then
						victim:leave()
					end
				else
					serial += 1
					table.insert(bots, sim:addPlayer("Novo" .. serial))
				end
			end
		end
		noErrors(t, sim)
	end)

	t.test("cliente trapaceiro: remotes com lixo e em rajada não quebram nem dão vantagem", function()
		local sim, S, bots = begin("barro_preto", 33, { "Ana", "Hacker" })
		local cheat = bots[2]
		local Net = sim.server.Net
		local before = S.Profiles:get(cheat.player) and S.Profiles:get(cheat.player).vales or 0
		local junk = { 0 / 0, math.huge, -1, 1e18, "x", string.rep("a", 5000), true, {}, { a = 1 }, { {} } }
		for name in Net.Inbound do
			for _, value in junk do
				cheat:sendRaw(name, value)
				cheat:sendRaw(name, value, value, value)
			end
			cheat:sendRaw(name)
		end
		for _ = 1, 400 do
			cheat:sendRaw("HandSelect", 1)
			cheat:sendRaw("BaseAction", "sellAll", "")
			cheat:sendRaw("UseItem", "primary")
		end
		sim:run(3)
		local after = S.Profiles:get(cheat.player) and S.Profiles:get(cheat.player).vales or before
		t.eq(after, before, "ganhou vales trapaceando")
		noErrors(t, sim)
	end)

	t.test("prompt acionado de longe é recusado", function()
		local sim, S, bots = begin("barro_preto", 34, { "Ana", "Bento" })
		local cheat = bots[1]
		local weight = S.Inventory:weight(cheat.player)
		for _, prompt in sim:allPrompts() do
			cheat:forceTrigger(prompt)
		end
		sim:run(2)
		-- só o que estava ao alcance real pode ter funcionado: longe da entrada nada muda
		local exp = S.Session.exp
		for _, task in S.Tasks:list() do
			t.ok(not task.done, "concluiu tarefa de longe: " .. task.id)
		end
		for _, exit in S.Extraction:exits() do
			t.ok(exit.state == "locked" or exit.state == "ready", "acionou saída de longe")
		end
		t.ok(S.Inventory:weight(cheat.player) - weight < 6, "recolheu o mapa inteiro de longe")
		t.ok(exp ~= nil)
		noErrors(t, sim)
	end)

	t.test("DataStore instável: ninguém perde progresso nem recebe em dobro", function()
		local sim, S, bots = begin("barro_preto", 35, { "Ana" })
		local ana = bots[1]
		S.Profiles:update(ana.player, function(profile)
			profile.vales = 321
		end)
		sim.datastore:failNext(3)
		ana:leave()
		sim:run(40)
		local again = Sim.new({ seed = 36, quiet = true, datastores = sim.datastore })
		again:startServer()
		local back = again:addPlayer("Ana", ana.player.UserId)
		again:runUntil(function()
			return again.server.S.Profiles:get(back.player) ~= nil
		end, 60)
		local profile = again.server.S.Profiles:get(back.player)
		t.ok(profile, "perfil não carregou")
		t.eq(profile.vales, 321, "vales perdidos")
		noErrors(t, again)
	end)
end
