--!nocheck
--[[
	Partidas completas no motor simulado: servidor real + robôs que jogam por prompts e remotes.
	Rápido por padrão (1 semente por instalação). Mais: SEEDS=5 CREW=1,2,4,6 tools/test.sh partida
]]
local process = require("@lune/process")
local Sim = require("../tools/sim/Sim")
local BotBrain = require("../tools/sim/BotBrain")

local NAMES = { "Ana", "Bento", "Clara", "Davi", "Elis", "Fábio" }
local FACILITIES = if process.env.ONLY then { process.env.ONLY } else { "barro_preto", "morro_do_eco", "poco_zero" }
local LIMIT = 1500 -- segundos virtuais: além do limite rígido da expedição

local function play(facility, seed, crewSize, skill)
	local sim = Sim.new({ seed = seed, quiet = true })
	sim:startServer()
	local S = sim.server.S
	local bots = {}
	for index = 1, crewSize do
		table.insert(bots, sim:addPlayer(NAMES[index]))
	end
	sim:run(3)
	local players = {}
	for _, bot in bots do
		table.insert(players, bot.player)
	end
	sim:spawnServer(function()
		S.Session:launch(facility, players, seed)
	end)
	local began = sim:runUntil(function()
		return S.Session.phase == "expedition"
	end, 60)
	local exp = S.Session.exp
	local crew = BotBrain.crew(sim, bots, { skill = skill or 0.85, seed = seed })
	local started = sim.clock
	while began and not crew:finished() and sim.clock - started < LIMIT do
		sim:run(0.25)
		crew:update()
	end
	local duration = sim.clock - started
	sim:runUntil(function()
		return S.Session.phase == "base"
	end, 40)
	return { sim = sim, S = S, bots = bots, exp = exp, crew = crew, began = began, duration = duration }
end

local function describe(run)
	local out = {}
	for key, value in run.crew.counters do
		table.insert(out, key .. "=" .. value)
	end
	table.sort(out)
	return table.concat(out, " ")
end

return function(t)
	local seeds = tonumber(process.env.SEEDS or "1")
	local sizes = string.split(process.env.CREW or "6", ",")
	for _, facility in FACILITIES do
		for _, size in sizes do
			for index = 1, seeds do
				local seed = 1000 * index + 7
				t.test(`{facility}: partida inteira com {size} (seed {seed})`, function()
					local run = play(facility, seed, tonumber(size))
					local errors = run.sim:errors()
					for index = 1, math.min(#errors, tonumber(process.env.SHOW or "3")) do
						print("      ERRO " .. errors[index].text:sub(1, 600))
					end
					print(string.format("      %.0f s virtuais, fim: %s, %s", run.duration, tostring(run.exp and run.exp.reason), describe(run)))
					if process.env.VERBOSE then
						for _, line in run.crew.log do
							print("      " .. line)
						end
					end
					t.ok(run.began, "a expedição não começou: " .. (errors[1] and errors[1].text or "sem erro registrado"))
					t.eq(#errors, 0, "erros no servidor: " .. (errors[1] and errors[1].text or ""))
					t.ok(run.exp.over, "a expedição não terminou")
					t.eq(run.S.Session.phase, "base", "não voltou à base")
					t.ok(run.crew.counters.documents >= 3, "quase nenhum documento lido")
					for _, bot in run.bots do
						t.ok(bot:last("Results"), bot.name .. " não recebeu resultados")
					end
					local workspace = run.sim.game:GetService("Workspace")
					t.eq(workspace:FindFirstChild("Expedicao"), nil, "a instalação não foi limpa")
					t.eq(#workspace.Criaturas:GetChildren(), 0, "criatura esquecida")
				end)
			end
		end
	end
end
