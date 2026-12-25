--!strict
--[[
	BaseModel — Depósito 9: galpão ferroviário de tijolo, tesouras de madeira, trilho entrando pela porta grande, luar nos janelões.
	Origem no centro do piso; +X leste, -Z = porta do trem. Contrato na ARQUITETURA (seção Base).
	Cada estação tem luz própria: dá para entender o galpão inteiro da porta.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Kitbash: any = require(Shared.Models.Kitbash)
local ItemModels: any = require(Shared.Models.ItemModels)
local Facilities = require(Shared.Config.Facilities)
local Progress = require(Shared.Config.Progress)

local W, D, H = 84, 60, 26 -- galpão
local BRICK, BRICK_DARK, WOOD, IRON = { 132, 82, 62 }, { 96, 58, 46 }, { 104, 74, 48 }, { 72, 74, 74 }
local PLASTER, CONCRETE, PAPER, INK = { 150, 140, 122 }, { 112, 106, 98 }, { 224, 214, 186 }, { 36, 32, 26 }
local WARM, MOON, AMBER = { 255, 206, 142 }, { 150, 178, 220 }, { 232, 163, 61 }

local BaseModel = {}

function BaseModel.build(origin: CFrame): any
	local model = Instance.new("Model")
	model.Name = "Deposito9"
	local stations: { [string]: BasePart } = {}
	local wallsPainted: { BasePart } = {}

	local function at(x: number, z: number, turn: number?): CFrame
		return origin * CFrame.new(x, 0, z) * CFrame.Angles(0, math.rad(turn or 0), 0)
	end
	local function kit(name: string, x: number, z: number, turn: number?, parent: Instance?): any
		local b = Kitbash.new(name, at(x, z, turn), { variant = #model:GetChildren() + 1 })
		b.model.Parent = parent or model
		return b
	end
	local function lamp(b: any, x: number, y: number, z: number, options: { [string]: any }?)
		local o: any = options or {}
		b:cyl(0.08, H - y - 3, { x, y + (H - y - 3) / 2, z }, "Metal", IRON, { shadow = false })
		b:cyl(2.2, 0.5, { x, y + 0.3, z }, "Metal", { 62, 78, 68 }, { shadow = false })
		local bulb = b:cyl(0.8, 0.2, { x, y, z }, "Neon", o.color or WARM, { name = "Lampada", neon = true, shadow = false })
		b:light(bulb, "SpotLight", {
			color = o.color or WARM,
			brightness = o.brightness or 2.4,
			range = o.range or 26,
			angle = 110,
			face = o.face or "Left",
			shadows = o.shadows,
		})
		b:light(bulb, "PointLight", { color = o.color or WARM, brightness = 0.5, range = 14 })
	end
	local function station(name: string, b: any, size: { number }, place: { number })
		local part = b:box(size, place, "SmoothPlastic", PAPER, { transparency = 1, shadow = false, name = name })
		stations[name] = part
	end

	-- ===== casca =====
	local shell = kit("Galpao", 0, 0)
	shell:box({ W, 1, D }, { 0, -0.5, 0 }, "Concrete", CONCRETE, { collide = true })
	for x = -36, 36, 12 do
		shell:box({ 0.12, 0.04, D }, { x, 0.02, 0 }, "Concrete", { 84, 78, 72 }, { shadow = false })
	end
	local function wall(size: { number }, place: { number }, color: { number }?)
		return shell:box(size, place, "Brick", color or BRICK, { collide = true })
	end
	-- leste, oeste e fundo: tijolo com faixa pintada (o tema da base muda a faixa)
	for _, side in { -1, 1 } do
		wall({ 1, 8, D }, { side * W / 2, 4, 0 })
		for z = -24, 24, 12 do -- pilastras e janelões entre elas
			wall({ 1.8, H, 2 }, { side * W / 2, H / 2, z }, BRICK_DARK)
		end
		wall({ 1, 5, D }, { side * W / 2, H - 2.5, 0 })
		for z = -18, 18, 12 do
			local pane = shell:box(
				{ 0.2, 13, 10 },
				{ side * W / 2, 14.5, z },
				"Glass",
				{ 128, 150, 176 },
				{ transparency = 0.45, shadow = false }
			)
			for bar = -4, 4, 2 do
				shell:box({ 0.3, 13, 0.15 }, { side * W / 2, 14.5, z + bar }, "Metal", IRON, { shadow = false })
			end
			for bar = -4, 4, 2.6 do
				shell:box({ 0.3, 0.15, 10 }, { side * W / 2, 14.5 + bar, z }, "Metal", IRON, { shadow = false })
			end
			if side < 0 and (z == -6 or z == 18) then
				shell:light(pane, "SurfaceLight", { color = MOON, brightness = 1.6, range = 34, angle = 80, face = "Right" })
			end
		end
		wall({ 1, 13, 6 }, { side * W / 2, 14.5, -27 })
		wall({ 1, 13, 6 }, { side * W / 2, 14.5, 27 })
		local paint = shell:box({ 0.12, 5, D - 1 }, { side * (W / 2 - 0.55), 2.5, 0 }, "SmoothPlastic", PLASTER, { shadow = false })
		table.insert(wallsPainted, paint)
	end
	wall({ W, H, 1 }, { 0, H / 2, D / 2 })
	table.insert(wallsPainted, shell:box({ W - 1, 5, 0.12 }, { 0, 2.5, D / 2 - 0.55 }, "SmoothPlastic", PLASTER, { shadow = false }))
	-- frente: porta do trem (16 x 17), fechada por portões de correr
	for _, side in { -1, 1 } do
		wall({ W / 2 - 8, H, 1 }, { side * (W / 4 + 4), H / 2, -D / 2 })
		local gate = shell:box({ 8, 17, 0.6 }, { side * 4, 8.5, -D / 2 + 0.2 }, "WoodPlanks", { 74, 82, 74 }, { collide = true })
		shell:box({ 7.6, 0.5, 0.8 }, { side * 4, 4, -D / 2 + 0.2 }, "CorrodedMetal", IRON, { shadow = false })
		shell:box({ 7.6, 0.5, 0.8 }, { side * 4, 13, -D / 2 + 0.2 }, "CorrodedMetal", IRON, { shadow = false })
		if side == 1 then
			shell:label(gate, "Back", "DEPÓSITO\n9", { font = "Oswald", color = { 206, 196, 166 }, pixels = 30 })
		end
	end
	wall({ 16, H - 17, 1 }, { 0, 17 + (H - 17) / 2, -D / 2 })
	local motto = shell:box({ 34, 3, 0.2 }, { 0, 20.5, D / 2 - 0.7 }, "SmoothPlastic", { 196, 186, 156 }, { shadow = false })
	shell:label(
		motto,
		"Front",
		"NÃO SAIA COM AS MÃOS VAZIAS",
		{ font = "Oswald", color = { 130, 42, 34 }, pixels = 30, maxDistance = 120 }
	)
	-- telhado com tesouras
	shell:box({ W + 2, 0.6, D + 2 }, { 0, H + 0.3, 0 }, "CorrodedMetal", { 78, 70, 64 }, { collide = true })
	for z = -24, 24, 12 do
		shell:box({ W, 0.9, 0.7 }, { 0, H - 3.4, z }, "Wood", WOOD)
		for _, side in { -1, 1 } do
			shell:box({ W / 2, 0.6, 0.5 }, { side * W / 4, H - 1.7, z }, "Wood", WOOD, { rot = { 0, 0, side * -4 } })
			for step = 1, 3 do
				shell:box(
					{ 0.4, 3, 0.4 },
					{ side * step * 11, H - 2, z },
					"Wood",
					{ 86, 60, 40 },
					{ rot = { 0, 0, side * 24 }, shadow = false }
				)
			end
		end
	end

	-- trilho entra pela porta e termina no batente
	local rail = kit("Trilho", 0, -14)
	for z = -15, 14, 2.4 do
		rail:box({ 7, 0.3, 1 }, { 0, 0.1, z }, "Wood", { 70, 52, 38 }, { shadow = false })
	end
	for _, side in { -1, 1 } do
		rail:box({ 0.3, 0.5, 31 }, { side * 2.4, 0.4, -0.5 }, "Metal", { 120, 112, 104 }, { shadow = false })
	end
	rail:box({ 6, 2, 1 }, { 0, 1.2, 15 }, "CorrodedMetal", { 150, 60, 44 }, { collide = true })
	-- vagonete de carga com caixotes: a próxima descida
	rail:box({ 6.4, 0.8, 9 }, { 0, 1.8, -4 }, "CorrodedMetal", { 84, 78, 70 }, { collide = true })
	for _, wheel in { { -2.4, -7 }, { 2.4, -7 }, { -2.4, -1 }, { 2.4, -1 } } do
		rail:cyl(1.4, 0.4, { wheel[1], 1, wheel[2] }, "Metal", IRON, { axis = "x" })
	end
	rail:box({ 3, 2.4, 3 }, { -1.4, 3.4, -6 }, "WoodPlanks", { 132, 100, 66 }, { collide = true, rot = { 0, 8, 0 } })
	rail:box({ 2.2, 1.8, 2.4 }, { 1.6, 3.1, -5.6 }, "WoodPlanks", { 118, 88, 58 }, { collide = true, rot = { 0, -14, 0 } })
	lamp(rail, 0, 15, -4, { range = 30, brightness = 1.8 })

	-- ===== MAPA: mesa grande no centro, com as três pastas =====
	local map = kit("MesaMapa", 0, 12)
	map:box({ 13, 0.5, 7 }, { 0, 3, 0 }, "Wood", WOOD, { collide = true })
	for _, leg in { { -5.8, -2.8 }, { 5.8, -2.8 }, { -5.8, 2.8 }, { 5.8, 2.8 } } do
		map:box({ 0.6, 2.8, 0.6 }, { leg[1], 1.4, leg[2] }, "Wood", { 80, 56, 38 })
	end
	local sheet = map:box({ 11.6, 0.06, 5.8 }, { 0, 3.28, 0 }, "SmoothPlastic", PAPER, { shadow = false })
	map:label(
		sheet,
		"Top",
		"INTERIOR DO BRASIL — ÁREAS SOB CUSTÓDIA",
		{ font = "SpecialElite", color = { 120, 104, 74 }, pixels = 40, alignY = "Top" }
	)
	for index, id in { "barro_preto", "morro_do_eco", "poco_zero" } do
		local x = (index - 2) * 3.8
		local folder = map:box(
			{ 2.6, 0.14, 3.2 },
			{ x, 3.4, 0.3 },
			"Cardboard",
			{ 178, 146, 100 },
			{ rot = { 0, (index - 2) * -6, 0 }, shadow = false }
		)
		map:label(folder, "Top", Facilities[id].name, { font = "SpecialElite", color = INK, pixels = 50 })
		map:cyl(0.24, 0.5, { x, 3.7, -1.9 }, "SmoothPlastic", { 166, 58, 43 }, { shadow = false })
	end
	map:cyl(0.7, 1, { 5, 3.8, 2 }, "SmoothPlastic", { 188, 180, 160 }, { shadow = false })
	lamp(map, 0, 10, 0, { brightness = 3.4, shadows = true })
	station("Map", map, { 6, 2, 4 }, { 0, 4, -1 })

	-- ===== REQUISIÇÃO: balcão com prateleiras de equipamento =====
	local gear = kit("Requisicao", -30, 20, 0)
	gear:box({ 16, 3.4, 2.4 }, { 0, 1.7, -3 }, "WoodPlanks", { 98, 104, 92 }, { collide = true })
	gear:box({ 16.4, 0.3, 2.8 }, { 0, 3.55, -3 }, "Wood", WOOD, { shadow = false })
	gear:box({ 16, 10, 0.4 }, { 0, 5, 5.4 }, "WoodPlanks", { 84, 64, 46 })
	for level = 0, 2 do
		gear:box({ 15.6, 0.25, 2 }, { 0, 2.6 + level * 2.5, 4.4 }, "Wood", WOOD, { shadow = false })
	end
	for index, id in { "lanterna", "radio", "sinalizador", "lampiao", "metronomo", "kit_reparo", "vacuometro", "pe_de_cabra", "flash" } do
		local ok, item = pcall(
			ItemModels.build,
			id,
			at(-30, 20)
				* CFrame.new(-6.4 + ((index - 1) % 3) * 6.2, 2.75 + math.floor((index - 1) / 3) * 2.5, 4.2)
				* CFrame.Angles(0, math.rad(index * 23), 0)
		)
		if ok then
			item.Parent = gear.model
		end
	end
	local sign = gear:box({ 9, 1.4, 0.2 }, { 0, 10.6, 5.1 }, "SmoothPlastic", { 58, 84, 70 }, { shadow = false })
	gear:label(sign, "Front", "REQUISIÇÃO", { font = "Highway", color = { 236, 230, 208 } })
	lamp(gear, 0, 11.5, 0)
	station("Requisition", gear, { 12, 2, 2 }, { 0, 4.4, -3.4 })

	-- ===== BALCÃO DA CURADORIA: guichê gradeado, escuro por dentro =====
	local counter = kit("Balcao", 30, 20, 0)
	counter:box({ 14, 3.6, 2.4 }, { 0, 1.8, -3 }, "Wood", { 74, 48, 34 }, { collide = true })
	counter:box({ 14, 11, 0.6 }, { 0, 5.5, 5 }, "Wood", { 44, 32, 26 })
	for _, x in { -7, 7 } do
		counter:box({ 0.8, 11, 9 }, { x, 5.5, 1 }, "Wood", { 58, 40, 30 }, { collide = true })
	end
	counter:box({ 14, 2.4, 0.6 }, { 0, 9.8, -3 }, "Wood", { 58, 40, 30 })
	for x = -6.4, 6.4, 0.8 do
		if math.abs(x) > 1.4 then
			counter:cyl(0.16, 5, { x, 6.1, -3 }, "Metal", { 128, 104, 62 }, { shadow = false })
		end
	end
	local plate = counter:box({ 10, 1.6, 0.2 }, { 0, 9.8, -3.4 }, "Metal", { 142, 114, 64 }, { shadow = false })
	counter:label(plate, "Front", "CURADORIA — ENTREGA DE ACERVO", { font = "Oswald", color = { 40, 28, 18 } })
	counter:box({ 2.2, 0.2, 1.4 }, { 0, 3.7, -3 }, "Metal", { 150, 124, 74 }, { shadow = false })
	-- só um abajur verde aceso; quem atende não aparece
	local shade = counter:box({ 1.8, 0.6, 0.9 }, { 4, 5, -1.6 }, "SmoothPlastic", { 38, 92, 62 }, { shadow = false })
	counter:light(shade, "PointLight", { color = { 170, 220, 160 }, brightness = 1.2, range = 11 })
	lamp(counter, 0, 12, -7, { brightness = 1.8 })
	station("Counter", counter, { 5, 2, 2 }, { 0, 4.6, -3.6 })

	-- ===== OFICINA =====
	local shop = kit("Oficina", 36, -2, 90)
	shop:box({ 14, 0.5, 3.4 }, { 0, 3, 3 }, "Wood", { 122, 92, 60 }, { collide = true })
	for _, x in { -6.4, 0, 6.4 } do
		shop:box({ 0.6, 3, 3 }, { x, 1.5, 3 }, "Wood", { 90, 66, 44 })
	end
	shop:box({ 14, 5, 0.3 }, { 0, 6.6, 4.8 }, "WoodPlanks", { 146, 116, 78 })
	for index = 1, 9 do -- ferramentas no painel; a décima deixou só o contorno
		shop:box(
			{ 0.3, 1.2 + (index % 3) * 0.6, 0.2 },
			{ -6 + index * 1.2, 6.6, 4.55 },
			"Metal",
			{ 128, 126, 122 },
			{ shadow = false, rot = { 0, 0, (index % 4) * 8 } }
		)
	end
	shop:box({ 1.6, 1.2, 1.2 }, { -4.6, 3.8, 2.6 }, "Metal", { 60, 84, 96 }, { shadow = false })
	shop:box({ 2.4, 0.9, 1.2 }, { 3, 3.7, 3 }, "Metal", { 150, 52, 42 }, { shadow = false })
	local shopSign = shop:box({ 6, 1.2, 0.2 }, { 0, 10, 4.7 }, "SmoothPlastic", { 164, 92, 44 }, { shadow = false })
	shop:label(shopSign, "Front", "OFICINA", { font = "Highway", color = { 240, 232, 212 } })
	lamp(shop, 0, 11, 0)
	station("Workshop", shop, { 10, 2, 2 }, { 0, 4.2, 2 })

	-- ===== ACERVO: estante de fichários e mural =====
	local archive = kit("Acervo", 30, -21, 180)
	for _, x in { -5.4, 0, 5.4 } do
		archive:box({ 5, 9, 1.8 }, { x, 4.5, 6.6 }, "Wood", { 92, 66, 44 }, { collide = true })
		for level = 1, 4 do
			for book = 1, 7 do
				archive:box(
					{ 0.5, 1.3 + (book * level % 3) * 0.15, 1 },
					{ x - 2.2 + book * 0.56, level * 2.1 - 0.6, 5.6 },
					"Cardboard",
					if (book + level) % 4 == 0 then { 126, 52, 44 } else { 168 - book * 6, 142 - level * 8, 100 },
					{ shadow = false }
				)
			end
		end
	end
	archive:box({ 7, 0.4, 3 }, { 0, 2.9, 1 }, "Wood", WOOD, { collide = true })
	archive:box({ 0.8, 2.8, 2.6 }, { -3, 1.4, 1 }, "Wood", { 80, 56, 38 })
	archive:box({ 0.8, 2.8, 2.6 }, { 3, 1.4, 1 }, "Wood", { 80, 56, 38 })
	local open = archive:box({ 2.4, 0.1, 1.6 }, { 0, 3.15, 0.8 }, "SmoothPlastic", PAPER, { shadow = false, rot = { 0, 8, 0 } })
	archive:label(open, "Top", "213", { font = "SpecialElite", color = INK })
	lamp(archive, 0, 10.5, 0.5)
	station("Collection", archive, { 7, 2, 3 }, { 0, 4, 0.6 })

	-- ===== VESTIÁRIO: seis armários com os nomes =====
	local wardrobe = kit("Vestiario", -36, -4, 270)
	local nameplates: { TextLabel } = {}
	for index = 1, 6 do
		local x = (index - 3.5) * 2.6
		wardrobe:box({ 2.5, 8, 2 }, { x, 4, 4.6 }, "Metal", { 96, 116, 106 }, { collide = true })
		wardrobe:box({ 0.08, 7.4, 0.1 }, { x + 1.1, 4, 3.58 }, "Metal", { 58, 72, 66 }, { shadow = false })
		for slot = 1, 3 do
			wardrobe:box({ 1.3, 0.1, 0.1 }, { x, 6.2 + slot * 0.3, 3.58 }, "Metal", { 40, 48, 44 }, { shadow = false })
		end
		wardrobe:box({ 0.18, 0.6, 0.2 }, { x + 0.8, 4, 3.5 }, "Metal", { 170, 166, 150 }, { shadow = false })
		local tag = wardrobe:box({ 1.7, 0.6, 0.1 }, { x, 5.5, 3.56 }, "SmoothPlastic", PAPER, { shadow = false })
		table.insert(nameplates, wardrobe:label(tag, "Front", "VAGO", { font = "SpecialElite", color = INK, pixels = 90 }))
	end
	wardrobe:box({ 11, 0.4, 1.6 }, { 0, 1.7, 0 }, "Wood", WOOD, { collide = true })
	lamp(wardrobe, 0, 11, 1)
	station("Wardrobe", wardrobe, { 14, 5, 1 }, { 0, 4, 3 })

	-- ===== RELÓGIO DE PONTO: perto do trilho, com 43 cartões =====
	local punch = kit("RelogioPonto", -11, -8, 270)
	punch:box({ 3, 8, 0.6 }, { 0, 4, 0.6 }, "Wood", { 86, 60, 42 }, { collide = true })
	punch:box({ 2, 2.6, 1.1 }, { 0, 5, -0.1 }, "Metal", { 70, 92, 82 })
	punch:cyl(1.4, 0.1, { 0, 5.5, -0.7 }, "SmoothPlastic", { 232, 226, 204 }, { axis = "z", shadow = false })
	punch:box({ 0.08, 0.5, 0.05 }, { 0, 5.7, -0.8 }, "Metal", INK, { shadow = false })
	punch:box({ 0.36, 0.08, 0.05 }, { 0.15, 5.5, -0.8 }, "Metal", INK, { shadow = false })
	punch:box({ 1.2, 0.16, 0.2 }, { 0, 4.3, -0.7 }, "Metal", { 30, 30, 28 }, { shadow = false })
	for index = 0, 13 do
		punch:box(
			{ 0.34, 0.6, 0.06 },
			{ -1.1 + (index % 7) * 0.37, 2.8 - math.floor(index / 7) * 0.8, 0.26 },
			"SmoothPlastic",
			{ 214, 200, 164 },
			{ shadow = false }
		)
	end
	local punchSign = punch:box({ 2.8, 0.7, 0.1 }, { 0, 7.3, 0.25 }, "SmoothPlastic", { 130, 42, 34 }, { shadow = false })
	punch:label(punchSign, "Front", "BATA O PONTO", { font = "Highway", color = { 240, 232, 212 } })
	lamp(punch, 0, 10.5, -2, { brightness = 2 })
	station("PunchClock", punch, { 2.4, 3, 1.4 }, { 0, 5, -0.2 })

	-- ===== MONITOR =====
	local crt = kit("Monitor", 12, -9, 90)
	crt:box({ 4.6, 3, 2.6 }, { 0, 1.5, 0 }, "Metal", { 84, 88, 86 }, { collide = true })
	crt:box({ 3.6, 3, 2.8 }, { 0, 4.5, 0.2 }, "SmoothPlastic", { 116, 110, 94 }, { collide = true })
	local screen = crt:box({ 2.8, 2.1, 0.1 }, { 0, 4.6, -1.24 }, "Neon", { 70, 46, 14 }, { neon = true, shadow = false, name = "Tela" })
	crt:label(screen, "Front", "SEM EQUIPE\nEM CAMPO", { font = "RobotoMono", color = AMBER, lightInfluence = 0, brightness = 2 })
	crt:light(screen, "SurfaceLight", { color = AMBER, brightness = 1, range = 9, face = "Front" })
	station("Monitor", crt, { 3.4, 3, 1 }, { 0, 4.5, -1.4 })

	-- gente viveu aqui: sofá, café, pilha de engradados
	local corner = kit("Canto", -30, -22, 200)
	corner:box({ 8, 1.4, 3 }, { 0, 1, 0 }, "Leather", { 92, 58, 42 }, { collide = true })
	corner:box({ 8, 2.4, 0.9 }, { 0, 2.4, 1.4 }, "Leather", { 84, 52, 38 }, { rot = { 6, 0, 0 } })
	for _, side in { -1, 1 } do
		corner:box({ 0.8, 2.2, 3.2 }, { side * 4.2, 1.4, 0 }, "Leather", { 78, 48, 35 })
		corner:box(
			{ 3.7, 0.5, 2.6 },
			{ side * 1.95, 1.85, -0.2 },
			"Leather",
			{ 106, 68, 48 },
			{ rot = { 0, 0, side * 1.5 }, shadow = false }
		)
		corner:box({ 0.24, 1.3, 0.24 }, { side * 1.3, 0.65, -4.3 }, "Wood", { 74, 50, 34 }, { shadow = false })
		corner:box({ 0.24, 1.3, 0.24 }, { side * 1.3, 0.65, -2.9 }, "Wood", { 74, 50, 34 }, { shadow = false })
	end
	corner:box({ 1.3, 0.35, 1.7 }, { 2.4, 2.4, 0.4 }, "Fabric", { 196, 170, 112 }, { rot = { 58, 20, 0 }, shadow = false }) -- almofada
	corner:box({ 3, 0.3, 2 }, { 0, 1.4, -3.6 }, "Wood", WOOD, { collide = true })
	corner:box({ 11, 0.05, 8.6 }, { 0, 0.04, -2.2 }, "Fabric", { 116, 52, 44 }, { shadow = false })
	corner:box({ 10, 0.06, 7.6 }, { 0, 0.05, -2.2 }, "Fabric", { 172, 132, 84 }, { shadow = false })
	corner:cyl(0.16, 5.4, { 5.4, 2.7, 0.6 }, "Metal", { 150, 120, 66 }, { shadow = false })
	local reading = corner:cyl(1.7, 1.2, { 5.4, 5.6, 0.6 }, "Fabric", { 232, 196, 132 }, { transparency = 0.15, shadow = false })
	corner:light(reading, "PointLight", { color = { 255, 212, 150 }, brightness = 1.3, range = 18 })
	corner:cyl(0.7, 1.3, { 0.6, 2.2, -3.6 }, "SmoothPlastic", { 178, 62, 46 }, { shadow = false })
	for index = 1, 3 do
		corner:cyl(0.36, 0.4, { -0.9 + index * 0.45, 1.75, -3.2 }, "SmoothPlastic", { 226, 220, 202 }, { shadow = false })
	end
	lamp(corner, 0, 10, -2, { brightness = 1.6 })
	for index, box in { { -3, -26, 20 }, { 1.5, -26.6, -8 }, { -1, -26.2, 4 } } do
		local crate = kit("Engradado", 18 + box[1], box[2], box[3])
		crate:box({ 3.4, 3, 3.4 }, { 0, if index == 3 then 4.5 else 1.5, 0 }, "WoodPlanks", { 128, 98 - index * 6, 64 }, { collide = true })
	end

	-- ===== expansões: aparecem quando compradas =====
	local expansions: { [string]: Folder } = {}
	local hidden = Instance.new("Folder")
	hidden.Name = "ExpansoesGuardadas"
	local function expansion(id: string): Folder
		local folder = Instance.new("Folder")
		folder.Name = "Expansao_" .. id
		folder.Parent = hidden
		expansions[id] = folder
		return folder
	end
	local function banner(b: any, text: string, color: { number }, y: number, z: number)
		local part = b:box({ 7, 1.1, 0.2 }, { 0, y, z }, "SmoothPlastic", color, { shadow = false })
		b:label(part, "Front", text, { font = "Highway", color = { 240, 234, 214 } })
	end
	local nurse = kit("Enfermaria", -14, 25, 0, expansion("enfermaria"))
	nurse:box({ 3.4, 0.6, 7 }, { -2.6, 2, 0 }, "Fabric", { 214, 214, 202 }, { collide = true })
	nurse:box({ 3.4, 2, 0.2 }, { -2.6, 2.6, 3.5 }, "Metal", { 206, 208, 200 }, { shadow = false })
	nurse:box({ 3, 6.4, 1.4 }, { 2.4, 3.2, 3 }, "Metal", { 196, 204, 196 }, { collide = true })
	nurse:box({ 1.2, 0.36, 0.05 }, { 2.4, 5, 2.28 }, "SmoothPlastic", { 176, 44, 40 }, { shadow = false })
	nurse:box({ 0.36, 1.2, 0.05 }, { 2.4, 5, 2.27 }, "SmoothPlastic", { 176, 44, 40 }, { shadow = false })
	banner(nurse, "ENFERMARIA", { 92, 142, 112 }, 9, 3.9)
	lamp(nurse, 0, 11, 0, { color = { 226, 238, 214 } })

	local radio = kit("SalaRadio", 14, 25, 0, expansion("sala_radio"))
	radio:box({ 7, 0.4, 3 }, { 0, 3, 2.4 }, "Wood", WOOD, { collide = true })
	radio:box({ 6, 2.8, 1.6 }, { 0, 4.6, 3 }, "Metal", { 74, 84, 80 })
	for dial = -2, 2 do
		radio:cyl(0.7, 0.1, { dial * 1.1, 4.9, 2.15 }, "Neon", AMBER, { axis = "z", neon = true, shadow = false })
	end
	radio:cyl(0.12, 12, { 3.4, 9, 3.6 }, "Metal", { 160, 160, 156 }, { shadow = false })
	banner(radio, "SALA DE RÁDIO", { 74, 104, 128 }, 9, 3.9)
	lamp(radio, 0, 11, 0)

	local files = kit("ArquivoProprio", 12, -26, 180, expansion("arquivo"))
	files:box({ 12, 7, 0.4 }, { 0, 5.4, 2.6 }, "Cardboard", { 168, 130, 84 })
	for index = 1, 9 do
		local x, y = -4.8 + ((index - 1) % 5) * 2.4, 6.9 - math.floor((index - 1) / 5) * 2.6
		files:box({ 1.5, 1.9, 0.06 }, { x, y, 2.34 }, "SmoothPlastic", PAPER, { shadow = false, rot = { 0, 0, (index * 37 % 11) - 5 } })
		if index > 1 and index ~= 6 then
			files:box(
				{ 2.4, 0.05, 0.05 },
				{ x - 1.2, y + 0.7, 2.28 },
				"Fabric",
				{ 170, 42, 36 },
				{ shadow = false, rot = { 0, 0, (index * 13 % 17) - 8 } }
			)
		end
	end
	banner(files, "MURAL", { 126, 48, 44 }, 9.8, 2.3)
	lamp(files, 0, 11.5, -1)

	local shelf = kit("EstanteTrofeus", -18, -26, 180, expansion("trofeus"))
	shelf:box({ 12, 8, 0.4 }, { 0, 4, 2.6 }, "Wood", { 74, 48, 34 })
	for level = 0, 2 do
		shelf:box({ 12, 0.25, 1.8 }, { 0, 1.6 + level * 2.4, 1.6 }, "Wood", { 96, 66, 44 }, { shadow = false })
	end
	banner(shelf, "TROFÉUS", { 148, 118, 62 }, 9, 2.3)
	lamp(shelf, 0, 11, -1)
	local trophies = Instance.new("Folder")
	trophies.Name = "Trofeus"
	trophies.Parent = expansions.trofeus

	local garden = kit("JardimInverno", -36, 11, 270, expansion("jardim"))
	garden:box({ 10, 1.6, 5 }, { 0, 0.8, 2 }, "Brick", BRICK_DARK, { collide = true })
	garden:box({ 9.4, 0.3, 4.4 }, { 0, 1.6, 2 }, "Ground", { 74, 56, 42 }, { shadow = false })
	for index = 1, 14 do
		local x, z = -4 + (index * 2.7 % 8.2), 0.6 + (index * 1.9 % 3.4)
		garden:ball(
			{ 1.4, 2 + index % 3, 1.4 },
			{ x, 2.6 + (index % 3) * 0.4, z },
			"LeafyGrass",
			{ 62 + index * 3, 104 + index % 4 * 8, 58 },
			{ shadow = false }
		)
	end
	garden:box({ 5, 0.3, 1.4 }, { 0, 1.7, -2.6 }, "Wood", WOOD, { collide = true })
	lamp(garden, 0, 9, 1, { color = { 255, 226, 178 }, brightness = 2.6 })

	model.PrimaryPart = map.model.PrimaryPart
	model.Parent = Workspace

	-- chegada: ao lado do trilho, de frente para a mesa do mapa
	local spawns = {}
	for index = 1, 6 do
		table.insert(spawns, at((index - 3.5) * 3.2, 3.4 - (index % 2) * 2, 180))
	end

	local handle: any = { model = model, spawns = spawns, stations = stations }
	function handle.setExpansion(id: string, on: boolean)
		local folder = expansions[id]
		if folder then
			folder.Parent = if on then model else hidden
		end
	end
	function handle.setDecor(id: string)
		local cosmetic = Progress.Cosmetics[id] or Progress.Cosmetics.decor_padrao
		for _, part in wallsPainted do
			part.Color = Kitbash.color3(cosmetic.color)
		end
	end
	function handle.setTrophies(ids: { string })
		trophies:ClearAllChildren()
		for index, id in ids do
			local trophy = Progress.Trophies[id]
			if trophy and index <= 9 then
				local b = Kitbash.new(
					"Trofeu",
					at(-18, -26, 180) * CFrame.new(-4.4 + ((index - 1) % 3) * 4.4, 1.75 + math.floor((index - 1) / 3) * 2.4, 1.4),
					{ variant = index }
				)
				b:box({ 1.6, 0.4, 0.9 }, { 0, 0.2, 0 }, "Wood", { 60, 40, 28 }, { shadow = false })
				b:cyl(0.5, 0.9, { 0, 0.85, 0 }, "Metal", { 184, 146, 74 }, { shadow = false })
				b:ball({ 0.9, 0.6, 0.9 }, { 0, 1.4, 0 }, "Metal", { 196, 158, 84 }, { shadow = false })
				local tag = b:box({ 1.5, 0.3, 0.05 }, { 0, 0.2, -0.48 }, "SmoothPlastic", PAPER, { shadow = false })
				b:label(tag, "Front", trophy.name, { font = "SpecialElite", color = INK, pixels = 110 })
				b.model.Parent = trophies
			end
		end
	end
	function handle.setNames(names: { string })
		for index, label in nameplates do
			label.Text = names[index] or "VAGO"
		end
	end
	function handle.setMonitor(text: string)
		local label = screen:FindFirstChild("Rotulo", true)
		if label and label:IsA("TextLabel") then
			label.Text = text
		end
	end
	return handle
end

return BaseModel
