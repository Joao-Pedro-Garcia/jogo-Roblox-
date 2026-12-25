local load = require("../tools/sim/Load")
return function(t)
	local Rng = load.shared("Util/Rng")
	local CaseMaker = load.shared("Content/CaseMaker")
	local Facilities = load.shared("Config/Facilities")
	t.test("amostra", function()
		local total, worst, at = 0, 0, os.clock()
		for id, f in Facilities do
			local sectors, creatures = {"subsolo"}, {}
			for s in f.sectors do table.insert(sectors, s) end
			for c in f.creatures do table.insert(creatures, c) end
			for seed = 1, 1000 do
				local c, a = CaseMaker.build(Rng.new(seed), id, sectors, creatures)
				total += a.attempts; worst = math.max(worst, a.attempts)
				if seed == 7 then
					print(c.number, c.briefing)
					print(c.answer.who, c.answer.where, c.answer.what, a.structure, table.concat(c.places, " "), table.concat(c.entities, " "))
					for _, p in c.candidates do print(p.name, p.badge, p.extension, table.concat(p.traits, " | ")) end
					for _, e in c.evidence do print("\n### " .. e.title .. " (" .. e.id .. ")", table.concat(e.excludesWho or {}, ","), table.concat(e.excludesWhere or {}, ","), table.concat(e.excludesWhat or {}, ",")) print(e.body) end
				end
			end
		end
		print("tentativas media", total / 3000, "pior", worst, os.clock() - at)
	end)
end
