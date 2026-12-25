--!nocheck
-- Assiste a uma partida de robôs em linha do tempo. lune run tools/sim/watch.luau instalacao seed pessoas ate_segundos passo
local process = require("@lune/process")
local Sim = require("./Sim")
local BotBrain = require("./BotBrain")
local a = process.args
local sim = Sim.new({ seed = 1, quiet = true })
sim:startServer()
local S = sim.server.S
local bots, players = {}, {}
for i = 1, tonumber(a[3] or 6) do local b = sim:addPlayer(({ "Ana", "Bento", "Clara", "Davi", "Elis", "Fabio" })[i]) table.insert(bots, b) table.insert(players, b.player) end
sim:run(3)
sim:spawnServer(function() S.Session:launch(a[1] or "barro_preto", players, tonumber(a[2]) or 1007) end)
sim:runUntil(function() return S.Session.phase == "expedition" end, 60)
local exp = S.Session.exp
local crew = BotBrain.crew(sim, bots, { skill = tonumber(process.env.SKILL or "0.85"), seed = 7, minStay = tonumber(process.env.STAY or "240"), leaveAt = tonumber(process.env.LEAVE or "760") })
local t0, nextAt, step = sim.clock, 0, tonumber(a[5] or 30)
print("tarefas", (function() local o = {} for _, p in exp.layout.tasks do table.insert(o, p.id) end return table.concat(o, ",") end)(), "saídas", exp.layout.exits[1].id, exp.layout.exits[2].id, "caso", exp.layout.case.answer.what)
while not crew:finished() and sim.clock - t0 < tonumber(a[4] or 300) do
	sim:run(0.25)
	crew:update()
	if sim.clock - t0 >= nextAt then
		nextAt += step
		local parts = {}
		for i, b in bots do
			local m = S.Crew:member(b.player)
			table.insert(parts, string.format("%s[%s p%d s%d %s]", b.name, m and m.status:sub(1, 4) or "-", m and m.presence or 0, m and m.roomId or 0, crew.brains[i].state))
		end
		local cs = {}
		for _, c in S.Creatures:list() do table.insert(cs, c.kind .. ":" .. c.state) end
		local ex = {}
		for _, e in S.Extraction:exits() do table.insert(ex, e.id .. "=" .. e.state) end
		print(string.format("%4d vac %.0f | %s | %s\n      %s", sim.clock - t0, S.Vacancy.value, table.concat(cs, " "), table.concat(ex, " "), table.concat(parts, " ")))
	end
end
print("fim", exp.reason)
for _, l in crew.log do print(l:sub(1, 300)) end
for i, e in sim:errors() do if i < 6 then print("ERRO", e.text:sub(1, 900)) end end
if process.env.LOG then for _, e in sim.log do if e.level == "print" then print(string.format("%.0f %s", e.at, e.text)) end end end
