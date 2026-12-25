--!nocheck
-- As seis tarefas podem ser cumpridas de ponta a ponta por gente que sabe a resposta, com 1 e com 3 pessoas.
local process = require("@lune/process")
local Sim = require("../tools/sim/Sim")
local BotBrain = require("../tools/sim/BotBrain")
local ONLY = process.env.ONLY
local IDS = { "energia", "relogios", "transmissao", "valvulas", "amostra", "inventario" }
local PLACES = { "barro_preto", "morro_do_eco", "poco_zero" }
return function(t)
	for _, id in IDS do
		for _, people in { 1, 3 } do
			local name = `tarefa {id} com {people}`
			if ONLY and not name:find(ONLY, 1, true) then continue end
			t.test(name, function()
				local sim = Sim.new({ seed = 1, quiet = true })
				sim:startServer()
				local S = sim.server.S
				local bots, players = {}, {}
				for i = 1, people do local b = sim:addPlayer(({ "Ana", "Bento", "Clara" })[i]) table.insert(bots, b) table.insert(players, b.player) end
				sim:run(2)
				-- procura uma semente que tenha a tarefa
				local Generator = sim:_require(sim.K.services.ReplicatedStorage.Shared.Gen.Generator, sim.K.server)
				local place, seed
				for s = 1, 40 do
					local f = PLACES[s % 3 + 1]
					local ok, layout = pcall(Generator.generate, s, f, { players = people, ownedDocs = {}, finale = false })
					if ok then for _, p in layout.tasks do if p.id == id then place, seed = f, s end end end
					if place then break end
				end
				t.ok(place, "nenhum mapa com a tarefa")
				sim:spawnServer(function() S.Session:launch(place, players, seed) end)
				sim:runUntil(function() return S.Session.phase == "expedition" end, 60)
				S.Creatures._populate = function() end
				S.Director._happen = function() end
				local crew = BotBrain.crew(sim, bots, { skill = 1, seed = 4, minStay = 9999, leaveAt = 9999, focus = process.env.NOFOCUS == nil and id or nil })
				local t0 = sim.clock
				while sim.clock - t0 < 700 and not S.Tasks:isDone(id) do sim:run(0.25) crew:update() end
				if not S.Tasks:isDone(id) then for i = math.max(1, #crew.log - 6), #crew.log do print("      " .. tostring(crew.log[i]):sub(1, 200)) end for _, x in S.Tasks:list() do print("      ", x.id, x.progress, x.done) end end
				print(string.format("      %s/%d em %d s", place, seed, sim.clock - t0))
				t.ok(S.Tasks:isDone(id), "não concluiu")
				local e = sim:errors()
				t.eq(#e, 0, e[1] and e[1].text or "")
			end)
		end
	end
end
