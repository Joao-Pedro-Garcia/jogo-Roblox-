--!nocheck
-- Sonda rápida do gerador: lune run tools/sim/probe_gen.luau [seeds] [instalacao]
local process = require("@lune/process")
local load = require("./Load")
local G = load.shared("Gen/Generator")
local seeds = tonumber(process.args[1]) or 30
for _, id in { "barro_preto", "morro_do_eco", "poco_zero" } do
	if not process.args[2] or process.args[2] == id then
		local reasons, ok, first, attempts, worst, total = {}, 0, 0, 0, 0, os.clock()
		local tasks, exits, secrets, rooms = {}, {}, {}, 0
		for seed = 1, seeds do
			local at = os.clock()
			local good, layout = pcall(G.generate, seed, id, { players = seed % 6 + 1 })
			worst = math.max(worst, os.clock() - at)
			for _, r in G.report.reasons do
				r = r:gsub("%d+", "#"):sub(1, 110)
				reasons[r] = (reasons[r] or 0) + 1
			end
			attempts += G.report.attempts
			if good then
				ok += 1
				first += if G.report.attempts == 1 then 1 else 0
				rooms += #layout.rooms
				for _, x in layout.tasks do tasks[x.id] = (tasks[x.id] or 0) + 1 end
				for _, x in layout.exits do exits[x.id] = (exits[x.id] or 0) + 1 end
				local s = if layout.secret then layout.secret.id else "nenhuma"
				secrets[s] = (secrets[s] or 0) + 1
			else
				print("FALHA", id, seed, layout)
			end
		end
		print(string.format("%s: %d/%d ok, %d de primeira, %.1f tentativas, média %.0f ms, pior %.0f ms, %.0f salas", id, ok, seeds, first, attempts / seeds, (os.clock() - total) / seeds * 1000, worst * 1000, rooms / math.max(ok, 1)))
		local function dump(name, map) local o = {} for k, v in map do table.insert(o, k .. "=" .. v) end table.sort(o) print("  " .. name .. ": " .. table.concat(o, " ")) end
		dump("tarefas", tasks) dump("saídas", exits) dump("secretas", secrets)
		local list = {} for k, v in reasons do table.insert(list, { v, k }) end table.sort(list, function(a, b) return a[1] > b[1] end)
		for i = 1, math.min(8, #list) do print("  rejeição", list[i][1], list[i][2]) end
	end
end
