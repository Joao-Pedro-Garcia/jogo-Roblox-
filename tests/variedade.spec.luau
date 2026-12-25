--!nocheck
-- Rejogabilidade medida: 60 mapas por instalação. Quanto uma expedição difere da outra?
local Load = require("../tools/sim/Load")
return function(t)
	local Generator = Load.shared("Gen/Generator")
	for _, f in { "barro_preto", "morro_do_eco", "poco_zero" } do
		t.test("variedade em " .. f, function()
			local exits, tasks, culprits, secrets, times, types, sizes = {}, {}, {}, 0, 0, {}, {}
			local function bump(m, k) m[k] = (m[k] or 0) + 1 end
			for seed = 1, 40 do
				local l = Generator.generate(seed * 131, f, { players = seed % 6 + 1, ownedDocs = {}, finale = false })
				local e = {} for _, x in l.exits do table.insert(e, x.id) end table.sort(e) bump(exits, table.concat(e, "+"))
				local k = {} for _, x in l.tasks do table.insert(k, x.id) end table.sort(k) bump(tasks, table.concat(k, "+"))
				bump(culprits, l.case.answer.what)
				if l.secret then secrets += 1 end
				local set = {} for _, r in l.rooms do if r.kind == "room" then set[r.typeId] = true end end
				for id in set do bump(types, id) end
				bump(sizes, #l.rooms)
				times += 1
			end
			local function n(m) local c = 0 for _ in m do c += 1 end return c end
			print(string.format("      %d combinações de saída, %d de tarefas, %d culpadas, segredo em %d%%, %d tipos de sala vistos", n(exits), n(tasks), n(culprits), secrets * 100 / times, n(types)))
			t.ok(n(exits) >= 2 and n(tasks) >= 8 and n(culprits) >= 4, "variedade baixa")
			t.ok(secrets / times > 0.2 and secrets / times < 0.85, "segredos: " .. secrets)
		end)
	end
end
