local load = require("../tools/sim/Load")
return function(t)
	local L = load.file("src/client/UI/BaseLogic")
	local Items = load.shared("Config/Items")
	local Creatures = load.shared("Config/Creatures")
	local Facilities = load.shared("Config/Facilities")
	local Progress = load.shared("Config/Progress")

	local function profile(over)
		local base = {
			vales = 0,
			xp = 0,
			unlocked = {},
			upgrades = {},
			expansions = {},
			cosmetics = {},
			titles = {},
			trophies = {},
			docs = {},
			creatures = {},
			stats = {},
		}
		for key, value in over or {} do
			base[key] = value
		end
		return base
	end

	t.test("perfil ausente não quebra nenhuma conta", function()
		t.eq(L.rank(L.number(nil, "xp")).name, "Avulso")
		t.eq(L.slots(nil), 4)
		t.eq(L.maxWeight(nil), 14)
		t.eq(#L.sanitize(nil, nil), 0)
		t.eq(L.creatureStage("surdina", nil), 0)
		t.eq(L.facilityLock(Facilities.barro_preto, nil).open, true)
		t.eq(L.facilityLock(Facilities.poco_zero, nil).open, false)
		t.eq(#L.chapters({}, nil), 0)
	end)

	t.test("números em formato brasileiro", function()
		t.eq(L.thousands(0), "0")
		t.eq(L.thousands(999), "999")
		t.eq(L.thousands(1000), "1.000")
		t.eq(L.thousands(123456), "123.456")
		t.eq(L.thousands(1234567), "1.234.567")
		t.eq(L.decimal(1.5), "1,5")
		t.eq(L.decimal(2), "2")
		t.eq(L.decimal(2.60000001), "2,6")
		t.eq(L.vales(1), "1 vale")
		t.eq(L.vales(1200), "1.200 vales")
		t.eq(L.clock(125.9), "02:05")
	end)

	t.test("tempo de casa: cada degrau começa no xp certo", function()
		for index, rank in Progress.Ranks do
			t.eq(L.rank(rank.xp).index, index)
			if index > 1 then
				t.eq(L.rank(rank.xp - 1).index, index - 1)
			end
		end
		local top = L.rank(1e6)
		t.eq(top.nextXp, nil)
		t.eq(top.fraction, 1)
		t.near(L.rank(60).fraction, 0.5)
	end)

	t.test("instalação exige xp E documentos", function()
		local need = Facilities.morro_do_eco.unlock
		local docs = {}
		for index = 1, need.docs do
			docs["d" .. index] = index
		end
		t.eq(L.facilityLock(Facilities.morro_do_eco, profile({ xp = need.xp })).open, false)
		t.eq(L.facilityLock(Facilities.morro_do_eco, profile({ docs = docs })).open, false)
		t.eq(L.facilityLock(Facilities.morro_do_eco, profile({ xp = need.xp, docs = docs })).open, true)
	end)

	t.test("requisição: espaços, peso, limite por equipe e item bloqueado", function()
		local p = profile({ unlocked = { holofote = true, pe_de_cabra = true } })
		local ok, why = L.canAdd({}, "flash", p)
		t.eq(ok, false)
		t.ok(why and why:find("liberado"))
		t.eq(L.canAdd({}, "fusivel", p), false, "peça de mapa não se requisita")
		t.eq(L.canAdd({}, "nao_existe", p), false)
		t.eq(L.canAdd({ "bandagem", "bandagem", "bandagem" }, "bandagem", p), false)
		t.eq(L.canAdd({ "pilhas", "pilhas", "pilhas", "pilhas" }, "radio", p), false, "quatro espaços")
		t.eq(L.canAdd({ "pilhas", "pilhas", "pilhas" }, "radio", p), true)
		p.upgrades = { bolsos = 2, mochila = 4 }
		t.eq(L.slots(p), 6)
		t.near(L.maxWeight(p), 20)
		-- 14 kg de teto sem melhoria: quatro pés de cabra (12) cabem, cinco (15) não
		local heavy = profile({ unlocked = { pe_de_cabra = true }, upgrades = { bolsos = 1 } })
		local four = { "pe_de_cabra", "pe_de_cabra", "pe_de_cabra", "pe_de_cabra" }
		t.near(L.weight(four), Items.pe_de_cabra.weight * 4)
		local fits, reason = L.canAdd(four, "pe_de_cabra", heavy)
		t.eq(fits, false)
		t.ok(reason and reason:find("Peso"))
	end)

	t.test("requisição salva é limpa sem perder a ordem", function()
		local clean = L.sanitize({ "radio", "flash", "lanterna", 7, "sumiu", "pilhas", "pilhas", "pilhas" }, profile())
		t.eq(table.concat(clean, ","), "radio,lanterna,pilhas,pilhas")
	end)

	t.test("oferta: dono, falta tempo de casa, faltam vales, pode comprar", function()
		t.eq(L.offer(true, 10, 10, nil).state, "owned")
		t.eq(L.offer(false, 10, 100, profile({ xp = 40, vales = 999 })).state, "xp")
		t.eq(L.offer(false, 10, 100, profile({ xp = 40, vales = 999 })).missing, 60)
		t.eq(L.offer(false, 50, 0, profile({ vales = 20 })).missing, 30)
		t.eq(L.offer(false, 50, 0, profile({ vales = 50 })).state, "buy")
	end)

	t.test("o item só revela a criatura depois que o jogador escapou dela", function()
		local seen = profile({ creatures = { surdina = { seen = 3, captured = 1, escaped = 0 } } })
		local known, unknown = L.repels(Items.metronomo, seen)
		t.eq(#known, 0)
		t.eq(unknown, true)
		local escaped = profile({ creatures = { surdina = { seen = 1, captured = 0, escaped = 1 } } })
		known, unknown = L.repels(Items.metronomo, escaped)
		t.eq(known[1], Creatures.surdina.name)
		t.eq(unknown, false)
		t.eq(L.creatureStage("surdina", seen), 2)
	end)

	t.test("texto censurado conserva a forma e não vaza letra", function()
		local hidden = L.redact("Não corra. Esconda-se já")
		t.eq(hidden:find("%w"), nil)
		t.eq(#hidden:split(" "), 4)
	end)

	t.test("dossiês: capítulos em ordem, lacunas contadas", function()
		local docs = {
			b = { id = "b", title = "B", chapter = 1, order = 2 },
			a = { id = "a", title = "A", chapter = 1, order = 1 },
			c = { id = "c", title = "C", chapter = 10, order = 1 },
			d = { id = "d", title = "D", chapter = 2, order = 1 },
		}
		local list = L.chapters(docs, profile({ docs = { b = 1700000000, d = 1 } }))
		t.eq(#list, 3)
		t.eq(list[1].key .. list[2].key .. list[3].key, "1210")
		t.eq(list[1].entries[1].id, "a")
		t.eq(list[1].entries[1].found, false)
		t.eq(list[1].found, 1)
		t.eq(list[1].total, 2)
	end)

	t.test("faixas de Vacância batem com o Balance", function()
		t.eq(L.vacancyBand(0), 1)
		t.eq(L.vacancyBand(24.9), 1)
		t.eq(L.vacancyBand(25), 2)
		t.eq(L.vacancyBand(75), 4)
	end)
end
