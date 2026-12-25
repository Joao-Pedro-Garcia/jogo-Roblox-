local load = require("../tools/sim/Load")
return function(t)
	local Rng = load.shared("Util/Rng")
	t.test("Rng é determinístico e uniforme", function()
		local a, b = Rng.new(1234), Rng.new(1234)
		local buckets = table.create(10, 0)
		for _ = 1, 20000 do
			local value = a:next()
			t.eq(value, b:next())
			t.ok(value >= 0 and value < 1)
			buckets[math.floor(value * 10) + 1] += 1
		end
		for _, count in buckets do
			t.ok(math.abs(count - 2000) < 220, "distribuição torta: " .. count)
		end
	end)
	t.test("Rng:fork separa fluxos e seeds vizinhas divergem", function()
		local r = Rng.new(7)
		t.ok(r:fork("a"):next() ~= r:fork("b"):next())
		t.ok(math.abs(Rng.new(1):next() - Rng.new(2):next()) > 1e-6)
	end)
	t.test("configurações são coerentes entre si", function()
		local rooms, facilities = load.shared("Config/RoomTypes"), load.shared("Config/Facilities")
		local sectors, tasks = load.shared("Config/Sectors"), load.shared("Config/Tasks")
		local exits, secrets, creatures = load.shared("Config/Exits"), load.shared("Config/Secrets"), load.shared("Config/Creatures")
		for id, room in rooms do
			t.ok(sectors[room.sector], id .. " usa setor inexistente")
			t.ok(room.minW <= room.maxW and room.minD <= room.maxD, id)
		end
		for id, f in facilities do
			for sector in f.sectors do
				t.ok(sectors[sector], id .. ": " .. sector)
			end
			for _, task in f.tasks do
				t.ok(tasks[task], id .. ": " .. task)
			end
			for _, group in f.exits do
				for _, exit in group do
					t.ok(rooms[exits[exit].roomType], id .. ": " .. exit)
				end
			end
			for _, secret in f.secrets do
				t.ok(rooms[secrets[secret].roomType], id .. ": " .. secret)
			end
			for creature in f.creatures do
				t.ok(creatures[creature], id .. ": " .. creature)
			end
		end
	end)
end
