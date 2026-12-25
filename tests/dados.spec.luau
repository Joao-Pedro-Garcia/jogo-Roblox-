-- Motor de salvamento com tempo virtual e um DataStore de mentira que falha, atrasa e grava sem avisar.
local serde = require("@lune/serde")
local load = require("../tools/sim/Load")

local Template = load.file("src/server/Data/Template")
local Store = load.file("src/server/Data/Store")
local Settings = load.shared("Config/Settings")

local EPOCH = 900000000 -- hora do mundo no começo de cada teste

-- ===== relógio virtual =====
local function newWorld()
	local world = { now = 0, queue = {}, serial = 0 }
	local function resume(thread)
		local ok, err = coroutine.resume(thread)
		if not ok then
			error(tostring(err) .. "\n" .. debug.traceback(thread), 0)
		end
	end
	function world.wait(seconds)
		world.serial += 1
		table.insert(world.queue, { at = world.now + seconds, serial = world.serial, thread = coroutine.running() })
		coroutine.yield()
	end
	function world.spawn(fn)
		resume(coroutine.create(fn))
	end
	function world.run(seconds)
		local limit = world.now + seconds
		while true do
			local best
			for index, entry in world.queue do
				local top = if best then world.queue[best] else nil
				if entry.at <= limit and (not top or entry.at < top.at or (entry.at == top.at and entry.serial < top.serial)) then
					best = index
				end
			end
			if not best then
				break
			end
			local entry = table.remove(world.queue, best)
			world.now = math.max(world.now, entry.at)
			resume(entry.thread)
		end
		world.now = limit
	end
	return world
end

-- ===== DataStore de mentira: guarda JSON, então nada de referência viva nem de valor não serializável =====
local function newCloud(world)
	local cloud = { values = {}, fail = 0, ghost = 0, down = false, latency = 0.1, writes = 0, budget = 100, calls = 0, failBackup = false }
	local function decode(key)
		local text = cloud.values[key]
		return if text then serde.decode("json", text) else nil
	end
	function cloud:gate()
		cloud.calls += 1
		world.wait(cloud.latency)
		if cloud.down then
			error("502: API Services rejected request", 0)
		end
		if cloud.fail > 0 then
			cloud.fail -= 1
			error("500: erro passageiro", 0)
		end
	end
	function cloud:UpdateAsync(key, transform)
		cloud:gate()
		local thread = coroutine.create(transform)
		local ok, value = coroutine.resume(thread, decode(key))
		assert(ok, value)
		assert(coroutine.status(thread) == "dead", "a função do UpdateAsync não pode esperar")
		if value ~= nil then
			cloud.values[key] = serde.encode("json", value)
			cloud.writes += 1
		end
		if cloud.ghost > 0 then
			cloud.ghost -= 1
			error("504: gravou, mas a resposta se perdeu", 0)
		end
		return decode(key)
	end
	function cloud:SetAsync(key, value)
		cloud:gate()
		if cloud.failBackup then
			error("500: sem espaço", 0)
		end
		cloud.values[key] = serde.encode("json", value)
		cloud.writes += 1
	end
	function cloud:peek(userId)
		return decode(tostring(userId))
	end
	function cloud:seed(userId, record)
		cloud.values[tostring(userId)] = serde.encode("json", record)
	end
	return cloud
end

local function newServer(world, cloud, id)
	local logs = {}
	local store = Store.new({
		dataStore = cloud,
		serverId = id,
		clock = function()
			return world.now
		end,
		time = function()
			return EPOCH + math.floor(world.now)
		end,
		wait = world.wait,
		spawn = world.spawn,
		budget = function()
			return cloud.budget
		end,
		log = function(level, message)
			table.insert(logs, level .. ": " .. message)
		end,
	})
	local server = { store = store, logs = logs, events = {}, dead = false }
	world.spawn(function()
		while not server.dead and not store.closeAt do
			world.wait(1)
			if not server.dead then
				store:step()
			end
		end
	end)
	function server.join(userId)
		local box = {}
		world.spawn(function()
			box.session = store:open(userId, function()
				table.insert(server.events, "waiting")
			end, function(_, what)
				table.insert(server.events, what)
			end)
			box.done = true
		end)
		return box
	end
	function server.set(userId, fn)
		local session = store:get(userId)
		local draft = Template.copy(session.data)
		fn(draft)
		return store:commit(session, draft)
	end
	function server.leave(userId)
		local box = {}
		world.spawn(function()
			box.saved = store:close(userId)
			box.done = true
			box.at = world.now
		end)
		return box
	end
	return server
end

local function setup(...)
	local world = newWorld()
	local cloud = newCloud(world)
	local servers = {}
	for _, id in { ... } do
		table.insert(servers, newServer(world, cloud, id))
	end
	return world, cloud, table.unpack(servers)
end

local function profileWith(over)
	local profile = Template.new(EPOCH)
	for key, value in over do
		profile[key] = value
	end
	return profile
end

return function(t)
	t.test("perfil novo nasce do modelo, é gravado na saída e volta igual", function()
		local world, cloud, a = setup("A")
		local box = a.join(1)
		world.run(2)
		t.eq(box.session.status, "active")
		t.eq(box.session.data.vales, 0)
		t.eq(cloud:peek(1).lock.server, "A")
		a.set(1, function(p)
			p.vales = 55
			p.docs.carta = EPOCH
		end)
		a.leave(1)
		world.run(5)
		local record = cloud:peek(1)
		t.eq(record.lock, nil, "a trava ficou para trás")
		t.eq(record.data.vales, 55)
		t.eq(record.data.docs.carta, EPOCH)
		local again = a.join(1)
		world.run(2)
		t.eq(again.session.data.vales, 55)
	end)

	t.test("conexão instável ao carregar: insiste e abre", function()
		local world, cloud, a = setup("A")
		cloud:seed(1, { rev = 3, data = profileWith({ vales = 90 }) })
		cloud.fail = 3
		local box = a.join(1)
		world.run(30)
		t.eq(box.session.status, "active")
		t.eq(box.session.data.vales, 90)
	end)

	t.test("DataStore fora do ar: joga sem salvar, não grava nada e se recupera sozinho", function()
		local world, cloud, a = setup("A")
		cloud:seed(1, { rev = 3, data = profileWith({ vales = 90 }) })
		cloud.down = true
		local box = a.join(1)
		world.run(60)
		t.eq(box.session.status, "unsaved")
		t.eq(box.session.reason, "offline")
		t.eq(a.events[#a.events], "unsaved")
		a.set(1, function(p)
			p.vales = 5
		end)
		world.run(200)
		t.eq(cloud.writes, 0)
		cloud.down = false
		world.run(90)
		t.eq(box.session.status, "active")
		t.eq(a.events[#a.events], "reloaded")
		t.eq(box.session.data.vales, 90, "o provisório não pode vencer o guardado")
	end)

	t.test("jogador novo com o DataStore fora do ar guarda o que fez quando ele volta", function()
		local world, cloud, a = setup("A")
		cloud.down = true
		local box = a.join(1)
		world.run(60)
		a.set(1, function(p)
			p.vales = 40
		end)
		cloud.down = false
		world.run(120)
		t.eq(box.session.status, "active")
		t.eq(cloud:peek(1).data.vales, 40)
	end)

	t.test("conexão perdida ao salvar: repete com recuo e não perde nada", function()
		local world, cloud, a = setup("A")
		a.join(1)
		world.run(2)
		a.set(1, function(p)
			p.vales = 77
		end)
		cloud.fail = 4
		local box = a.leave(1)
		world.run(40)
		t.eq(box.saved, true)
		t.eq(cloud:peek(1).data.vales, 77)
		t.eq(cloud:peek(1).lock, nil)
	end)

	t.test("gravou mas a resposta se perdeu: reconhece a própria escrita", function()
		local world, cloud, a = setup("A")
		a.join(1)
		world.run(2)
		a.set(1, function(p)
			p.vales = 12
		end)
		cloud.ghost = 1
		local rev = cloud:peek(1).rev
		local box = a.leave(1)
		world.run(20)
		t.eq(box.saved, true)
		t.eq(cloud:peek(1).rev, rev + 1, "gravou duas vezes")
		t.eq(cloud:peek(1).lock, nil)
	end)

	t.test("troca de servidor: o segundo espera o primeiro terminar e recebe os dados novos", function()
		local world, cloud, a, b = setup("A", "B")
		a.join(1)
		world.run(2)
		a.set(1, function(p)
			p.vales = 200
		end)
		local box = b.join(1)
		world.run(6)
		t.ok(not box.done, "abriu com a trava viva de outro servidor")
		t.eq(b.events[1], "waiting")
		a.leave(1)
		world.run(15)
		t.eq(box.session.status, "active")
		t.eq(box.session.data.vales, 200)
		t.eq(cloud:peek(1).lock.server, "B")
	end)

	t.test("duas sessões disputando a chave: só uma grava", function()
		local world, cloud, a, b = setup("A", "B")
		a.join(1)
		world.run(2)
		a.set(1, function(p)
			p.vales = 100
		end)
		local box = b.join(1)
		world.run(60)
		t.eq(box.session.status, "unsaved")
		t.eq(box.session.reason, "locked")
		b.set(1, function(p)
			p.vales = 999999
		end)
		world.run(400)
		t.eq(cloud:peek(1).data.vales, 100, "o servidor sem trava gravou")
		t.eq(cloud:peek(1).lock.server, "A")
		b.leave(1)
		world.run(10)
		t.eq(cloud:peek(1).data.vales, 100)
		t.eq(cloud:peek(1).lock.server, "A", "quem não era dono soltou a trava")
	end)

	t.test("servidor caiu: a trava vence em 10 min e o que foi feito sem salvar é preservado", function()
		local world, cloud, a, b = setup("A", "B")
		a.join(1)
		world.run(2)
		a.set(1, function(p)
			p.vales = 100
		end)
		world.run(100)
		a.dead = true -- some sem soltar a trava
		local box = b.join(1)
		world.run(60)
		t.eq(box.session.status, "unsaved")
		t.eq(box.session.data.vales, 100, "deveria mostrar o último registro conhecido")
		b.set(1, function(p)
			p.vales += 30
		end)
		world.run(700)
		t.eq(box.session.status, "active")
		t.eq(cloud:peek(1).data.vales, 130)
	end)

	t.test("servidor que volta do limbo depois de perder a trava para de gravar", function()
		local world, cloud, a, b = setup("A", "B")
		local first = a.join(1)
		world.run(2)
		a.dead = true
		world.run(650)
		local box = b.join(1)
		world.run(3)
		t.eq(box.session.status, "active", "trava velha deveria ser tomada")
		b.set(1, function(p)
			p.vales = 70
		end)
		world.run(40)
		a.set(1, function(p)
			p.vales = 1
		end)
		local saved
		world.spawn(function()
			saved = a.store:save(first.session)
		end)
		world.run(5)
		t.eq(saved, false)
		t.eq(first.session.status, "unsaved")
		t.eq(first.session.reason, "lost")
		t.eq(cloud:peek(1).data.vales, 70)
		t.eq(cloud:peek(1).lock.server, "B")
	end)

	t.test("perfil corrompido: guarda cópia e recupera o que é válido", function()
		local world, cloud, a = setup("A")
		local bad = profileWith({ vales = "muito", xp = 500 })
		bad.docs = { carta = EPOCH, [string.rep("x", 90)] = EPOCH, memo = "ontem" }
		bad.stash = { { uid = "u1", id = "globo" }, "lixo", { uid = 7 } }
		bad.loadout = { "radio", "nao_existe" }
		bad.stats = 12
		cloud:seed(1, { rev = 9, data = bad })
		local box = a.join(1)
		world.run(5)
		local data = box.session.data
		t.eq(box.session.status, "active")
		t.eq(data.vales, 0)
		t.eq(data.xp, 500)
		t.eq(data.docs.carta, EPOCH)
		t.eq(data.docs.memo, nil)
		t.eq(#data.stash, 1)
		t.eq(table.concat(data.loadout, ","), "radio")
		local copies = 0
		for key, text in cloud.values do
			if key:find("^1_avaria_") then
				copies += 1
				t.eq(serde.decode("json", text).raw.vales, "muito", "a cópia precisa ser o original")
			end
		end
		t.eq(copies, 1)
	end)

	t.test("chave com lixo no lugar do registro não derruba a entrada", function()
		for _, junk in { "texto solto", 42, true, { 1, 2, 3 } } do
			local world, cloud, a = setup("A")
			cloud:seed(1, junk)
			local box = a.join(1)
			world.run(5)
			t.eq(box.session.status, "active")
			t.eq(box.session.data.vales, 0)
		end
	end)

	t.test("perfil corrompido sem conseguir fazer a cópia: não grava por cima", function()
		local world, cloud, a = setup("A")
		cloud:seed(1, { rev = 9, data = profileWith({ vales = "muito", xp = 500 }) })
		cloud.failBackup = true
		local box = a.join(1)
		world.run(60)
		t.eq(box.session.status, "unsaved")
		t.eq(box.session.reason, "backup")
		t.eq(cloud:peek(1).data.vales, "muito", "o original foi alterado")
		t.eq(cloud:peek(1).lock, nil, "a trava deveria ter sido solta")
		cloud.failBackup = false
		world.run(120)
		t.eq(box.session.status, "active")
		t.eq(box.session.data.xp, 500)
	end)

	t.test("migração em cadeia, campo novo e versão mais nova que o servidor", function()
		local migrations = {
			[1] = function(data)
				data.vales = data.moedas
				data.moedas = nil
			end,
			[2] = function(data)
				data.vales *= 10
			end,
		}
		local profile, report = Template.open({ version = 1, moedas = 7, xp = 30 }, EPOCH, 3, migrations)
		t.eq(profile.version, 3)
		t.eq(profile.vales, 70)
		t.eq(profile.xp, 30)
		t.eq(report.migrated, true)
		t.eq(#report.damaged, 0, "campo ausente não é avaria: " .. table.concat(report.damaged, ","))
		t.eq(profile.equipped.uniform, "uni_padrao")
		t.eq(profile.settings.captions, true)

		local _, broken = Template.open({ version = 1, xp = 30 }, EPOCH, 3, migrations)
		t.ok(#broken.damaged > 0, "migração que falha precisa pedir cópia de segurança")

		local world, cloud, a = setup("A")
		cloud:seed(1, { rev = 2, data = profileWith({ version = Template.VERSION + 1, vales = 5, novidade = true }) })
		local box = a.join(1)
		world.run(200)
		t.eq(box.session.status, "unsaved")
		t.eq(box.session.reason, "future")
		t.eq(cloud:peek(1).data.novidade, true)
		t.eq(cloud.writes, 0)
	end)

	t.test("ids desconhecidos sobrevivem (conteúdo de um servidor mais novo)", function()
		local profile, report = Template.open(profileWith({
			unlocked = { item_futuro = true },
			upgrades = { melhoria_futura = 9, bolsos = 99 },
			titles = { titulo_futuro = true },
		}), EPOCH)
		t.eq(profile.unlocked.item_futuro, true)
		t.eq(profile.upgrades.melhoria_futura, 9)
		t.eq(profile.upgrades.bolsos, 2, "acima do teto")
		t.eq(profile.titles.titulo_futuro, true)
		t.eq(#report.damaged, 0)
	end)

	t.test("salvamento automático: cada jogador no seu momento, renovando a trava", function()
		local world, cloud, a = setup("A")
		local at = {}
		for userId = 1, 6 do
			a.join(userId)
		end
		world.run(1)
		local rev = {}
		for userId = 1, 6 do
			rev[userId] = cloud:peek(userId).rev
		end
		for _ = 1, 125 do
			world.run(1)
			for userId = 1, 6 do
				if not at[userId] and cloud:peek(userId).rev > rev[userId] then
					at[userId] = world.now
				end
			end
		end
		local distinct = {}
		for userId = 1, 6 do
			t.ok(at[userId] and at[userId] >= Store.AUTOSAVE and at[userId] <= Store.AUTOSAVE + Store.SPREAD + 2, "fora da janela")
			distinct[at[userId]] = true
		end
		local count = 0
		for _ in distinct do
			count += 1
		end
		t.eq(count, 6, "todos gravaram juntos")
	end)

	t.test("mudança importante é gravada logo, sem martelar o DataStore", function()
		local world, cloud, a = setup("A")
		a.join(1)
		world.run(2)
		for index = 1, 100 do
			a.set(1, function(p)
				p.vales = index
			end)
			world.run(0.3)
		end
		world.run(20)
		t.eq(cloud:peek(1).data.vales, 100)
		t.ok(cloud.writes <= 6, "gravou demais: " .. cloud.writes)
	end)

	t.test("sem orçamento: adia o salvamento automático e grava quando houver", function()
		local world, cloud, a = setup("A")
		a.join(1)
		world.run(2)
		a.set(1, function(p)
			p.vales = 9
		end)
		cloud.budget = 0
		local calls = cloud.calls
		world.run(60)
		t.eq(cloud.calls, calls, "pediu sem ter orçamento")
		cloud.budget = 10
		world.run(40)
		t.eq(cloud:peek(1).data.vales, 9)
	end)

	t.test("mexer na tabela durante a gravação não altera o que está sendo gravado", function()
		local world, cloud, a = setup("A")
		local box = a.join(1)
		world.run(2)
		a.set(1, function(p)
			p.vales = 10
		end)
		cloud.latency = 3
		world.spawn(function()
			a.store:save(box.session)
		end)
		world.run(1)
		box.session.data.vales = 666
		world.run(3)
		t.eq(cloud:peek(1).data.vales, 10)
	end)

	t.test("sai e volta depressa no mesmo servidor: espera a gravação anterior", function()
		local world, cloud, a = setup("A")
		a.join(1)
		world.run(2)
		a.set(1, function(p)
			p.vales = 31
		end)
		cloud.latency = 2
		a.leave(1)
		local box = a.join(1)
		world.run(10)
		t.eq(box.session.status, "active")
		t.eq(box.session.data.vales, 31)
	end)

	t.test("saiu enquanto carregava: a trava não fica para trás", function()
		local world, cloud, a = setup("A")
		cloud.latency = 2
		local box = a.join(1)
		world.run(0.5)
		a.leave(1)
		world.run(10)
		t.ok(box.done and box.session == nil)
		t.eq(cloud:peek(1).lock, nil)
		t.eq(next(a.store.sessions), nil)
	end)

	t.test("servidor fechando com 6 jogadores: grava todos em paralelo, mesmo com falhas", function()
		local world, cloud, a = setup("A")
		for userId = 1, 6 do
			a.join(userId)
		end
		world.run(3)
		for userId = 1, 6 do
			a.set(userId, function(p)
				p.vales = userId * 10
			end)
		end
		cloud.latency = 2
		cloud.fail = 5
		local finished, ok
		local began = world.now
		world.spawn(function()
			ok = a.store:closeAll()
			finished = world.now - began
		end)
		-- o Roblox também dispara a saída de cada um durante o fechamento
		for userId = 1, 6 do
			a.leave(userId)
		end
		world.run(30)
		t.eq(ok, true)
		t.ok(finished < 12, "demorou " .. tostring(finished))
		for userId = 1, 6 do
			t.eq(cloud:peek(userId).data.vales, userId * 10)
			t.eq(cloud:peek(userId).lock, nil)
		end
	end)

	t.test("fechamento com o DataStore morto termina dentro do prazo", function()
		local world, cloud, a = setup("A")
		for userId = 1, 6 do
			a.join(userId)
		end
		world.run(3)
		cloud.down = true
		cloud.latency = 7
		local finished
		local began = world.now
		world.spawn(function()
			a.store:closeAll()
			finished = world.now - began
		end)
		world.run(40)
		t.ok(finished and finished <= Store.CLOSE_LIMIT + 1, "passou do prazo: " .. tostring(finished))
	end)

	t.test("ajuste em perfil de quem saiu: uma escrita, respeitando trava de outro servidor", function()
		local world, cloud, a, b = setup("A", "B")
		cloud:seed(1, { rev = 4, data = profileWith({ vales = 10 }) })
		local results = {}
		local function pay()
			world.spawn(function()
				table.insert(
					results,
					a.store:edit(1, function(p)
						if not table.find(p.processed, "exp1") then
							table.insert(p.processed, "exp1")
							p.vales += 50
						end
					end)
				)
			end)
			world.run(20)
		end
		cloud.ghost = 1 -- a resposta se perde: a repetição não pode pagar de novo
		pay()
		t.eq(results[1], true)
		t.eq(cloud:peek(1).data.vales, 60)
		b.join(1)
		world.run(2)
		pay()
		t.eq(results[2], false, "mexeu num perfil aberto em outro servidor")
		t.eq(cloud:peek(1).lock.server, "B")
	end)

	t.test("preferências: chave, tipo, limite e passo", function()
		t.eq(Settings.normalize("volume", 0.337), 0.35)
		t.eq(Settings.normalize("volume", 9), 1)
		t.eq(Settings.normalize("fov", 0 / 0), nil)
		t.eq(Settings.normalize("fov", "80"), nil)
		t.eq(Settings.normalize("captions", 1), nil)
		t.eq(Settings.normalize("quality", "ultra"), nil)
		t.eq(Settings.normalize("quality", "low"), "low")
		t.eq(Settings.normalize("vales", 999), nil)
		local filled = Settings.fill({ volume = 0.5, fov = "x", intruso = true })
		t.eq(filled.volume, 0.5)
		t.eq(filled.fov, Settings.Defs.fov.default)
		t.eq(filled.intruso, nil)
		for _, key in Settings.Order do
			t.eq(Settings.normalize(key, Settings.Defs[key].default), Settings.Defs[key].default, key)
		end
	end)
end
