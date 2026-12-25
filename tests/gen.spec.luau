--!nocheck
-- Gerador: todo mapa entregue passou pelo Validate; aqui se confere determinismo, variedade e volume. SEEDS=n aumenta a amostra.
local process = require("@lune/process")
local serde = require("@lune/serde")
local Load = require("../tools/sim/Load")
return function(t)
	local G = Load.shared("Gen/Generator")
	local Validate = Load.shared("Gen/Validate")
	local seeds = tonumber(process.env.SEEDS or "14")
	for _, id in { "barro_preto", "morro_do_eco", "poco_zero" } do
		t.test(id .. ": " .. seeds .. " sementes aprovadas e variadas", function()
			local kinds = {}
			for seed = 5001, 5000 + seeds do
				local layout = G.generate(seed, id, { players = seed % 6 + 1 })
				local ok, problems = Validate.check(layout, G.navOf(layout))
				t.ok(ok, `{seed}: {problems[1]}`)
				local mark = {}
				for _, room in layout.rooms do
					table.insert(mark, room.typeId .. room.rect.x0 .. "," .. room.rect.z0)
				end
				kinds[table.concat(mark, " ")] = true
			end
			local count = 0
			for _ in kinds do count += 1 end
			t.eq(count, seeds, "plantas repetidas")
		end)
	end
	t.test("mesma semente, mesmo mapa", function()
		local a = serde.encode("json", G.generate(77, "poco_zero", { players = 4 }))
		local b = serde.encode("json", G.generate(77, "poco_zero", { players = 4 }))
		t.ok(a == b)
	end)
	t.test("ato final garante o Vão", function()
		for seed = 1, 4 do
			local layout = G.generate(seed, "poco_zero", { players = 3, finale = true })
			t.eq(layout.secret and layout.secret.id, "vao")
		end
	end)
end
