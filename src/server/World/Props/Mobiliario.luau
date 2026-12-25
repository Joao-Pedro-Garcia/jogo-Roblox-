--!strict
-- Móveis comuns de repartição e mobília de escritório/administração. Frente do objeto em -Z.
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Kitbash = require(Shared.Models.Kitbash)

type Builder = Kitbash.Builder
type Triple = Kitbash.Triple

local STEEL: Triple = { 112, 122, 112 } -- cinza-esverdeado do mobiliário de aço nacional
local INK: Triple = { 34, 30, 26 }
local IVORY: Triple = { 214, 206, 182 }
local BLACK: Triple = { 28, 28, 28 }
local RED: Triple = { 150, 44, 34 }
local GOLD: Triple = { 156, 126, 66 }
local GREEN_FELT: Triple = { 52, 78, 62 }
local TYPED = { font = "SpecialElite", maxDistance = 26, color = INK }

local Props: { [string]: (b: Builder) -> () } = {}

-- folha solta sobre um tampo
local function sheet(b: Builder, x: number, y: number, z: number, turn: number, color: Triple?)
	b:box(
		{ 0.62, 0.02, 0.86 },
		{ x, y, z },
		"SmoothPlastic",
		b:wear(color or b.palette.paper, 0.1),
		{ rot = { 0, turn, 0 }, shadow = false }
	)
end

local function numberFrom(b: Builder, low: number, high: number): number
	return b.rng:int(low, high)
end

function Props.mesa_escritorio(b)
	local steel = b:chance(0.55)
	local body = if steel then b:wear(STEEL) else b:wear(b.palette.wood)
	local material = if steel then "Metal" else "Wood"
	local side = if b:chance(0.5) then 1 else -1
	b:box({ 5, 0.16, 2.6 }, { 0, 2.52, 0 }, if steel then "SmoothPlastic" else "Wood", b:wear(b.palette.woodDark))
	b:box({ 5.02, 0.1, 0.05 }, { 0, 2.42, -1.27 }, "Metal", b.palette.metalDark, { shadow = false })
	-- gaveteiro de um lado, pés do outro: ninguém projeta mesa simétrica
	b:box({ 1.4, 2.2, 2.2 }, { side * 1.7, 1.32, 0.05 }, material, body)
	for row = 0, 2 do
		local open = row == 1 and b:chance(0.3)
		b:box({ 1.26, 0.6, 0.08 }, { side * 1.7, 0.62 + row * 0.68, if open then -1.28 else -1.08 }, material, b:wear(body))
		b:box(
			{ 0.4, 0.07, 0.06 },
			{ side * 1.7, 0.7 + row * 0.68, if open then -1.35 else -1.15 },
			"Metal",
			b.palette.metal,
			{ shadow = false }
		)
	end
	for _, z in { -1.05, 1.05 } do
		b:box({ 0.14, 2.42, 0.14 }, { -side * 2.3, 1.21, z }, "Metal", b.palette.metalDark)
	end
	b:box({ 3.4, 1.4, 0.08 }, { -side * 0.7, 1.6, 1.16 }, material, b:wear(body))
	b:box({ 1.9, 0.02, 1.3 }, { -side * 0.6, 2.61, -0.35 }, "Fabric", GREEN_FELT, { shadow = false })
	b:collider()
end

function Props.cadeira(b)
	local wood = b:wear(b.palette.wood)
	b:box({ 1.5, 0.14, 1.45 }, { 0, 1.54, -0.08 }, "Wood", wood)
	for _, x in { -0.62, 0.62 } do
		b:box({ 0.14, 1.5, 0.14 }, { x, 0.75, -0.66 }, "Wood", b:wear(wood))
		b:box({ 0.14, 3.1, 0.14 }, { x, 1.55, 0.68 }, "Wood", b:wear(wood), { rot = { 3, 0, 0 } })
	end
	b:box({ 1.36, 0.36, 0.08 }, { 0, 2.86, 0.74 }, "Wood", b:wear(wood))
	b:box({ 1.24, 0.22, 0.08 }, { 0, 2.28, 0.72 }, "Wood", b:wear(wood))
	b:box({ 1.2, 0.1, 0.1 }, { 0, 0.6, -0.66 }, "Wood", b:wear(wood), { shadow = false })
	b:collider({ 1.5, 1.6, 1.5 })
end

function Props.cadeira_giratoria(b)
	local leather = b:wear(if b:chance(0.5) then b.palette.leather else { 58, 74, 62 })
	for spoke = 0, 4 do
		local angle = spoke * 72
		local r = math.rad(angle)
		b:box(
			{ 0.85, 0.12, 0.16 },
			{ math.cos(r) * 0.42, 0.24, -math.sin(r) * 0.42 },
			"Metal",
			b.palette.metalDark,
			{ rot = { 0, angle, 0 }, shadow = false }
		)
	end
	b:cyl(0.18, 1.2, { 0, 0.86, 0 }, "Metal", b.palette.metal)
	-- o encosto nunca está exatamente alinhado
	local turn = b.rng:range(-14, 14)
	b:box({ 1.6, 0.26, 1.5 }, { 0, 1.58, -0.05 }, "Leather", leather, { rot = { 0, turn, 0 } })
	b:box({ 0.2, 1.2, 0.1 }, { 0, 2.1, 0.76 }, "Metal", b.palette.metalDark, { rot = { 6, 0, 0 } })
	b:box({ 1.4, 1.15, 0.2 }, { 0, 2.75, 0.72 }, "Leather", b:wear(leather), { rot = { 6, turn * 0.4, 0 } })
	b:collider({ 1.6, 1.7, 1.6 })
end

function Props.estante_metal(b)
	local paint = b:wear(STEEL)
	for _, x in { -1.92, 1.92 } do
		b:box({ 0.12, 7.2, 1.45 }, { x, 3.6, 0 }, "Metal", b:wear(paint))
	end
	for index, y in { 0.35, 1.7, 3.02, 5, 6.7 } do
		b:box({ 3.8, 0.12, 1.42 }, { 0, y, 0 }, "Metal", b:wear(if index == 3 then b.palette.metal else paint))
	end
	b:box({ 3.9, 0.08, 0.06 }, { 0, 4, 0.72 }, "Metal", b.palette.rust, { rot = { 0, 0, 24 }, shadow = false })
	-- caixas nas prateleiras que não são a de apoio
	for _, y in { 0.41, 1.76, 5.06 } do
		local x = -1.75
		while x < 1.2 do
			local w = b.rng:range(0.8, 1.4)
			if x + w < 1.8 and b:chance(0.72) then
				local box = b:box(
					{ w - 0.06, b.rng:range(0.75, 1.05), 1.2 },
					{ x + w / 2, y + 0.5, b.rng:range(-0.05, 0.08) },
					"Cardboard",
					b:wear({ 150, 118, 80 }, 0.2),
					{ shadow = false }
				)
				if y > 3 and w > 1.1 then
					b:label(box, "Front", `CX {numberFrom(b, 11, 98)}`, TYPED)
				end
			end
			x += w
		end
	end
	b:collider()
end

local function drawerCabinet(b: Builder, z: number, open: number?)
	local paint = b:wear(if b:chance(0.6) then STEEL else { 146, 138, 112 })
	b:box({ 1.7, 4.6, 2.05 }, { 0, 2.36, z + 0.05 }, "Metal", paint)
	b:box({ 1.6, 0.12, 1.95 }, { 0, 0.06, z + 0.05 }, "Metal", b.palette.metalDark, { shadow = false })
	local first = b.rng:int(1, 18)
	for index = 1, 4 do
		local y = 5.02 - index * 1.1
		local out = if open == index then -1.15 else 0
		local front = b:box(
			{ 1.52, 1.0, 0.09 },
			{ 0, y, z - 1.02 + out },
			"Metal",
			b:wear(paint, 0.07),
			{ name = `Gaveta{index}`, query = true }
		)
		front:SetAttribute("Aberta", open == index)
		b:box({ 0.46, 0.08, 0.1 }, { 0, y - 0.18, z - 1.09 + out }, "Metal", b.palette.metal, { shadow = false })
		local card = b:box({ 0.66, 0.3, 0.03 }, { 0, y + 0.2, z - 1.075 + out }, "SmoothPlastic", b.palette.paper, { shadow = false })
		local letter = string.char(64 + math.min(26, first + index * 2))
		b:label(card, "Front", `{letter} – {string.char(math.min(90, string.byte(letter) + 1))}`, TYPED)
		if open == index then
			b:box({ 1.4, 0.8, 1.15 }, { 0, y - 0.04, z - 0.4 + out + 0.02 }, "Metal", b.palette.metalDark)
			b:box({ 1.24, 0.5, 0.95 }, { 0, y + 0.26, z - 0.4 + out }, "SmoothPlastic", b:wear(b.palette.paper), { shadow = false })
			b:box(
				{ 1.1, 0.62, 0.05 },
				{ 0.05, y + 0.36, z - 0.62 + out },
				"Cardboard",
				{ 176, 142, 92 },
				{ rot = { -14, 0, 3 }, shadow = false }
			)
		end
	end
end

function Props.arquivo_aco(b)
	drawerCabinet(b, 0)
	b:collider()
end

-- mesmo arquivo com uma gaveta esquecida para fora; ocupa a profundidade da gaveta
function Props.arquivo_aberto(b)
	drawerCabinet(b, 0.6, (b.prop.data and b.prop.data.gaveta) or numberFrom(b, 2, 3))
	b:collider()
end

function Props.armario_aco(b)
	local paint = b:wear(if b:chance(0.7) then STEEL else { 98, 112, 124 })
	b:box({ 2.2, 0.3, 2 }, { 0, 0.15, 0 }, "Metal", b.palette.metalDark)
	b:box({ 0.1, 6.5, 1.9 }, { -1.05, 3.5, 0.05 }, "Metal", paint)
	b:box({ 0.1, 6.5, 1.9 }, { 1.05, 3.5, 0.05 }, "Metal", paint)
	b:box({ 2.1, 6.5, 0.08 }, { 0, 3.5, 0.94 }, "Metal", b:wear(paint))
	b:box({ 2.2, 0.2, 2 }, { 0, 6.88, 0 }, "Metal", b:wear(paint))
	-- porta um dedo aberta: dá para ver que cabe alguém
	local ajar = if b:chance(0.4) then b.rng:range(4, 10) else 0
	local r = math.rad(ajar)
	local door = b:box(
		{ 1.98, 6.4, 0.09 },
		{ 0.99 - math.cos(r) * 0.99, 3.5, -0.93 - math.sin(r) * 0.99 },
		"Metal",
		b:wear(paint, 0.08),
		{ rot = { 0, -ajar, 0 }, name = "Porta", query = true }
	)
	door:SetAttribute("Pivot", Vector3.new(0.99, 0, 0))
	for row = 0, 2 do
		b:box(
			{ 1, 0.07, 0.04 },
			{ 0, 5.7 + row * 0.2, -1.0 - math.sin(r) * 0.99 },
			"Metal",
			b.palette.metalDark,
			{ rot = { 0, -ajar, 0 }, shadow = false }
		)
	end
	b:box({ 0.1, 0.4, 0.1 }, { -0.75, 3.5, -1.02 - math.sin(r) * 1.7 }, "Metal", b.palette.brass, { shadow = false })
	local plate = b:box(
		{ 0.6, 0.26, 0.03 },
		{ 0.1, 5.2, -1.0 - math.sin(r) * 0.9 },
		"SmoothPlastic",
		b.palette.paper,
		{ rot = { 0, -ajar, 0 }, shadow = false }
	)
	b:label(plate, "Front", b.prop.text or string.format("%03d", numberFrom(b, 1, 212)), TYPED)
	b:box(
		{ 0.5, 0.9, 0.02 },
		{ -0.5, 0.9, -0.99 - math.sin(r) * 1.4 },
		"CorrodedMetal",
		b.palette.rust,
		{ rot = { 0, -ajar, 0 }, shadow = false }
	)
	b:collider()
end

function Props.lixeira(b)
	local steel = b:wear(b.palette.metalDark)
	b:cyl(0.86, 1.3, { 0, 0.65, 0 }, "Metal", steel)
	b:cyl(0.96, 0.08, { 0, 1.3, 0 }, "Metal", b.palette.metal)
	b:cyl(0.8, 0.02, { 0, 1.35, 0 }, "SmoothPlastic", BLACK, { shadow = false })
	-- papel amassado transbordando
	b:ball({ 0.42, 0.36, 0.4 }, { 0.12, 1.42, -0.1 }, "SmoothPlastic", b.palette.paper)
	b:ball({ 0.34, 0.3, 0.36 }, { -0.2, 1.38, 0.12 }, "SmoothPlastic", b:wear(b.palette.paper))
end

function Props.relogio_parede(b)
	local hour = (b.prop.data and b.prop.data.hora) or string.format("%02d:%02d", numberFrom(b, 0, 23), numberFrom(b, 0, 11) * 5)
	local rim = if b:chance(0.5) then BLACK else b:wear(b.palette.woodDark)
	b:cyl(1.7, 0.24, { 0, 0.85, 0.04 }, "SmoothPlastic", rim, { axis = "z" })
	local face = b:cyl(1.48, 0.04, { 0, 0.85, -0.09 }, "SmoothPlastic", IVORY, { axis = "z", name = "Mostrador", query = true })
	for mark = 0, 3 do
		local angle = math.rad(mark * 90)
		b:box(
			{ 0.07, 0.17, 0.02 },
			{ -math.sin(angle) * 0.6, 0.85 + math.cos(angle) * 0.6, -0.12 },
			"SmoothPlastic",
			INK,
			{ rot = { 0, 0, mark * 90 }, shadow = false }
		)
	end
	local hourHand = b:box({ 0.09, 0.4, 0.02 }, { 0, 1.05, -0.13 }, "SmoothPlastic", INK, { name = "PonteiroHora", shadow = false })
	local minuteHand = b:box({ 0.055, 0.6, 0.02 }, { 0, 1.15, -0.15 }, "SmoothPlastic", INK, { name = "PonteiroMinuto", shadow = false })
	b:cyl(0.12, 0.06, { 0, 0.85, -0.15 }, "Metal", b.palette.brass, { axis = "z", shadow = false })
	hourHand:SetAttribute("Pivot", Vector3.new(0, -0.2, 0))
	minuteHand:SetAttribute("Pivot", Vector3.new(0, -0.3, 0))
	b.model:SetAttribute("Hora", hour)
	b.model:SetAttribute("Active", false)
	b:tag("Mecanismo")
	-- centro do mostrador, com os eixos do objeto (o cilindro gira os próprios eixos)
	local toCenter = face.CFrame:ToObjectSpace(b.base * CFrame.new(0, 0.85, 0))
	local function aim()
		local text = b.model:GetAttribute("Hora")
		local h, m = tostring(text):match("^(%d+):(%d+)$")
		if not h or not m then
			return
		end
		local hours, minutes = tonumber(h) or 0, tonumber(m) or 0
		local center = face.CFrame * toCenter
		hourHand.CFrame = center * CFrame.Angles(0, 0, math.rad((hours % 12) * 30 + minutes * 0.5)) * CFrame.new(0, 0.2, -0.13)
		minuteHand.CFrame = center * CFrame.Angles(0, 0, math.rad(minutes * 6)) * CFrame.new(0, 0.3, -0.15)
	end
	aim()
	-- acertar o relógio é só trocar o atributo: os ponteiros acompanham
	b.model:GetAttributeChangedSignal("Hora"):Connect(aim)
end

function Props.quadro_aviso(b)
	b:box({ 4, 2.8, 0.12 }, { 0, 1.4, 0.05 }, "Wood", b:wear(b.palette.woodDark))
	b:box({ 3.7, 2.5, 0.06 }, { 0, 1.4, -0.02 }, "Fabric", { 150, 116, 76 }, { shadow = false })
	local title = b:box({ 2.4, 0.36, 0.03 }, { 0, 2.42, -0.06 }, "SmoothPlastic", b.palette.paper, { shadow = false })
	b:label(title, "Front", "AVISOS", { font = "Oswald", maxDistance = 40, color = RED })
	for index = 1, 5 do
		local x = -1.35 + (index - 1) * 0.68
		local paper = b:box(
			{ 0.58, 0.78, 0.02 },
			{ x, 1.3 + b.rng:range(-0.45, 0.4), -0.06 - index * 0.004 },
			"SmoothPlastic",
			b:wear(b.palette.paper, 0.18),
			{ rot = { 0, 0, b.rng:range(-7, 7) }, shadow = false }
		)
		if index == 3 then
			b:label(paper, "Front", b.prop.text or "ESCALA DA NOITE\n\nVAGO\nVAGO\nVAGO", TYPED)
		end
	end
end

function Props.garrafa_cafe(b)
	local body = b:wear(b.rng:pick({ { 146, 52, 40 }, { 60, 92, 108 }, { 176, 140, 66 } }))
	b:cyl(0.5, 0.86, { 0, 0.44, 0 }, "SmoothPlastic", body)
	b:cyl(0.52, 0.05, { 0, 0.88, 0 }, "Metal", b.palette.metal, { shadow = false })
	b:cyl(0.4, 0.26, { 0, 1.02, 0 }, "SmoothPlastic", IVORY)
	b:box({ 0.12, 0.5, 0.12 }, { 0.3, 0.52, 0 }, "SmoothPlastic", IVORY)
	b:box({ 0.08, 0.08, 0.2 }, { 0, 0.94, -0.28 }, "SmoothPlastic", IVORY, { shadow = false })
end

function Props.telefone(b)
	local body = b:wear(b.rng:pick({ BLACK, BLACK, { 118, 122, 116 }, { 148, 46, 38 } }))
	b:wedge({ 0.86, 0.34, 0.66 }, { 0, 0.17, -0.05 }, "SmoothPlastic", body)
	b:box({ 0.86, 0.12, 0.3 }, { 0, 0.38, 0.2 }, "SmoothPlastic", body)
	b:cyl(0.42, 0.05, { 0, 0.24, -0.14 }, "Metal", b.palette.metal, { rot = { -27, 0, 0 }, shadow = false })
	b:cyl(0.16, 0.07, { 0, 0.25, -0.14 }, "SmoothPlastic", b.palette.paper, { rot = { -27, 0, 0 }, shadow = false })
	-- fone: no gancho, ou largado de lado
	if b.prop.data and b.prop.data.fora then
		b:box({ 0.86, 0.12, 0.16 }, { -0.1, 0.07, -0.42 }, "SmoothPlastic", body, { rot = { 0, 18, 0 } })
	else
		b:box({ 0.96, 0.12, 0.17 }, { 0, 0.5, 0.2 }, "SmoothPlastic", body)
		b:box({ 0.2, 0.14, 0.22 }, { -0.4, 0.43, 0.2 }, "SmoothPlastic", body, { shadow = false })
		b:box({ 0.2, 0.14, 0.22 }, { 0.4, 0.43, 0.2 }, "SmoothPlastic", body, { shadow = false })
	end
end

function Props.luminaria_mesa(b)
	local paint = b:wear(b.rng:pick({ { 58, 82, 66 }, { 40, 42, 44 }, { 148, 122, 68 } }))
	b:cyl(0.72, 0.1, { 0, 0.05, 0.15 }, "Metal", paint)
	b:box({ 0.08, 0.95, 0.08 }, { 0, 0.55, 0.24 }, "Metal", b.palette.brass, { rot = { 12, 0, 0 } })
	b:box({ 0.08, 0.7, 0.08 }, { 0, 1.18, 0.02 }, "Metal", b.palette.brass, { rot = { -58, 0, 0 } })
	b:cyl(0.62, 0.3, { 0, 1.28, -0.28 }, "Metal", paint, { rot = { 14, 0, 0 } })
	b:cyl(0.46, 0.03, { 0, 1.12, -0.24 }, "Glass", { 226, 216, 186 }, { rot = { 14, 0, 0 }, shadow = false, name = "Lampada" })
end

function Props.caixa_papelao(b)
	local card = b:wear({ 158, 124, 84 }, 0.18)
	local body = b:box({ 1.7, 1.2, 1.4 }, { 0, 0.6, 0 }, "Cardboard", card)
	b:box({ 0.24, 0.02, 1.42 }, { 0, 1.21, 0 }, "SmoothPlastic", { 176, 152, 108 }, { shadow = false })
	b:box({ 0.24, 0.5, 0.02 }, { 0, 0.96, -0.71 }, "SmoothPlastic", { 176, 152, 108 }, { shadow = false })
	b:box({ 0.8, 0.03, 1.4 }, { -0.45, 1.24, 0 }, "Cardboard", b:wear(card), { rot = { 0, 0, b.rng:range(0, 5) }, shadow = false })
	b:label(body, "Front", b.prop.text or b.rng:pick({ "PATRIMÔNIO", "NÃO ABRIR", "BAIXA 1983", "SETOR EXTINTO", "CONFERIR" }), {
		font = "SpecialElite",
		maxDistance = 24,
		color = INK,
		size = 22,
		alignY = "Bottom",
	})
	b:collider()
end

function Props.banco_madeira(b)
	local wood = b:wear(b.palette.wood)
	for index = 0, 2 do
		b:box({ 5, 0.12, 0.4 }, { 0, 1.52, -0.46 + index * 0.46 }, "Wood", b:wear(wood, 0.16))
	end
	for _, x in { -2.05, 2.05 } do
		b:box({ 0.16, 1.46, 0.16 }, { x, 0.73, -0.5 }, "Wood", b:wear(wood))
		b:box({ 0.16, 1.46, 0.16 }, { x, 0.73, 0.5 }, "Wood", b:wear(wood))
		b:box({ 0.12, 0.18, 1.2 }, { x, 1.3, 0 }, "Wood", b:wear(wood), { shadow = false })
	end
	b:box({ 4.1, 0.14, 0.1 }, { 0, 0.5, 0 }, "Wood", b:wear(wood), { shadow = false })
	b:collider()
end

function Props.bebedouro(b)
	b:box({ 1.36, 3.2, 1.2 }, { 0, 1.6, 0.03 }, "Metal", b:wear({ 160, 164, 160 }))
	b:box({ 1.4, 0.2, 1.26 }, { 0, 3.28, 0 }, "Metal", b.palette.metal)
	b:cyl(0.8, 0.04, { 0, 3.38, -0.06 }, "Metal", b.palette.metalDark, { shadow = false })
	b:cyl(0.1, 0.34, { -0.42, 3.52, 0.3 }, "Metal", b.palette.metal, { shadow = false })
	b:box({ 0.1, 0.1, 0.3 }, { -0.42, 3.64, 0.2 }, "Metal", b.palette.metal, { shadow = false })
	b:box({ 1.1, 0.6, 0.03 }, { 0, 0.6, -0.58 }, "Metal", b.palette.metalDark, { shadow = false })
	b:box({ 0.12, 1.5, 0.02 }, { 0.3, 2.2, -0.58 }, "CorrodedMetal", b.palette.rust, { transparency = 0.25, shadow = false })
	local notice = b:box({ 0.8, 0.5, 0.02 }, { -0.1, 2.5, -0.585 }, "SmoothPlastic", b.palette.paper, { rot = { 0, 0, 3 }, shadow = false })
	b:label(notice, "Front", "SEM ÁGUA", TYPED)
	b:collider()
end

function Props.ventilador_teto(b)
	local paint = b:wear({ 178, 172, 152 })
	b:cyl(0.5, 0.2, { 0, 1.6, 0 }, "Metal", paint)
	b:cyl(0.12, 1, { 0, 1, 0 }, "Metal", b.palette.metalDark)
	b:cyl(0.95, 0.5, { 0, 0.4, 0 }, "Metal", paint)
	b:cyl(0.5, 0.16, { 0, 0.1, 0 }, "Metal", b.palette.brass)
	for index = 0, 2 do
		local angle = index * 120 + 15
		local r = math.rad(angle)
		local blade = b:box(
			{ 2, 0.05, 0.5 },
			{ math.cos(r) * 1.45, 0.4, -math.sin(r) * 1.45 },
			"Wood",
			b:wear(b.palette.wood),
			{ rot = { 0, angle, 0 }, name = "Pa", shadow = false }
		)
		-- cada pá gira em torno do eixo do motor, que fica no X negativo dela
		blade:SetAttribute("Spin", Vector3.new(0, 95, 0))
		blade:SetAttribute("Pivot", Vector3.new(-1.45, 0, 0))
	end
	b.model:SetAttribute("Active", b.prop.data ~= nil and b.prop.data.ligado == true)
	b:tag("Mecanismo")
end

function Props.planta_morta(b)
	b:cyl(1.2, 1.1, { 0, 0.55, 0 }, "Brick", b:wear({ 142, 82, 56 }))
	b:cyl(1.34, 0.16, { 0, 1.08, 0 }, "Brick", b:wear({ 150, 90, 62 }))
	b:cyl(1.08, 0.04, { 0, 1.15, 0 }, "Ground", { 70, 54, 40 }, { shadow = false })
	b:box({ 0.12, 1.6, 0.12 }, { 0, 1.9, 0 }, "Wood", { 92, 76, 50 }, { rot = { 4, 0, -5 } })
	for index = 0, 4 do
		local angle = index * 72 + b.rng:range(-15, 15)
		local r = math.rad(angle)
		b:box(
			{ 1, 0.04, 0.3 },
			{ math.cos(r) * 0.42, 2.75 + b.rng:range(-0.5, 0.45), -math.sin(r) * 0.42 },
			"LeafyGrass",
			b:wear({ 116, 92, 52 }, 0.25),
			{ rot = { 0, angle, -52 }, shadow = false }
		)
	end
	b:box({ 0.6, 0.02, 0.26 }, { 0.5, 0.02, -0.55 }, "LeafyGrass", { 104, 80, 46 }, { rot = { 0, 40, 0 }, shadow = false })
	b:collider({ 1.3, 1.6, 1.3 })
end

function Props.extintor(b)
	b:cyl(0.55, 1.4, { 0, 0.72, 0 }, "Metal", b:wear(RED))
	b:ball({ 0.54, 0.34, 0.54 }, { 0, 1.42, 0 }, "Metal", b:wear(RED))
	b:cyl(0.16, 0.24, { 0, 1.62, 0 }, "Metal", b.palette.brass, { shadow = false })
	b:box({ 0.1, 0.1, 0.42 }, { 0, 1.76, -0.1 }, "Metal", BLACK, { rot = { 12, 0, 0 }, shadow = false })
	b:cyl(0.1, 0.9, { -0.32, 1.06, -0.08 }, "Rubber", b.palette.rubber, { rot = { 0, 0, 8 }, shadow = false })
	b:box({ 0.5, 0.1, 0.14 }, { 0, 1, 0.32 }, "Metal", b.palette.metalDark, { shadow = false })
	local tag = b:box({ 0.34, 0.42, 0.02 }, { 0, 0.86, -0.28 }, "SmoothPlastic", b.palette.paper, { shadow = false })
	b:label(tag, "Front", "RECARGA\n08/83", TYPED)
end

function Props.medidor_vacancia(b)
	b:cyl(2.4, 0.3, { 0, 1.6, 0.08 }, "Metal", b:wear(b.palette.brass), { axis = "z" })
	local face = b:cyl(2.12, 0.04, { 0, 1.6, -0.09 }, "SmoothPlastic", IVORY, { axis = "z", name = "Mostrador" })
	face:SetAttribute("Min", -120)
	face:SetAttribute("Max", 120)
	-- 0 à esquerda-baixo, 100 à direita-baixo; o último quarto é vermelho
	for mark = 0, 8 do
		local angle = -120 + mark * 30
		local r = math.rad(angle)
		local red = mark >= 6
		b:box(
			{ if red then 0.12 else 0.06, 0.24, 0.02 },
			{ -math.sin(r) * 0.88, 1.6 + math.cos(r) * 0.88, -0.12 },
			"SmoothPlastic",
			if red then RED else INK,
			{ rot = { 0, 0, angle }, shadow = false }
		)
	end
	local start = math.rad(-120)
	local pointer = b:box(
		{ 0.08, 0.86, 0.03 },
		{ -math.sin(start) * 0.36, 1.6 + math.cos(start) * 0.36, -0.15 },
		"SmoothPlastic",
		RED,
		{ rot = { 0, 0, -120 }, name = "Ponteiro", shadow = false }
	)
	pointer:SetAttribute("Pivot", Vector3.new(0, -0.36, 0))
	b:cyl(0.26, 0.08, { 0, 1.6, -0.16 }, "Metal", b.palette.brass, { axis = "z", shadow = false })
	local plate = b:box({ 1.5, 0.3, 0.05 }, { 0, 0.18, 0.02 }, "Metal", b.palette.metalDark, { shadow = false })
	b:label(plate, "Front", "VACÂNCIA", { font = "Oswald", color = IVORY, maxDistance = 45 })
	b:cyl(0.2, 0.42, { 0, 0.5, 0.12 }, "Metal", b.palette.brass, { shadow = false })
	b:tag("Medidor")
end

function Props.maquina_escrever(b)
	local body = b:wear(b.rng:pick({ { 72, 92, 88 }, { 52, 54, 56 }, { 142, 138, 118 } }))
	b:box({ 1.5, 0.3, 1.36 }, { 0, 0.17, 0 }, "Metal", body)
	b:box({ 1.5, 0.42, 0.62 }, { 0, 0.52, 0.32 }, "Metal", b:wear(body))
	for row = 0, 2 do
		b:box({ 1.16, 0.07, 0.13 }, { 0, 0.36 + row * 0.07, -0.54 + row * 0.19 }, "SmoothPlastic", IVORY, { shadow = false })
	end
	b:cyl(0.24, 1.5, { 0, 0.82, 0.36 }, "Rubber", b.palette.rubber, { axis = "x" })
	b:cyl(0.3, 0.08, { 0.78, 0.82, 0.36 }, "Metal", b.palette.metal, { axis = "x", shadow = false })
	local paper = b:box({ 0.96, 0.56, 0.02 }, { 0, 1.06, 0.3 }, "SmoothPlastic", b.palette.paper, { rot = { -12, 0, 0 }, shadow = false })
	if b.prop.text then
		b:label(paper, "Front", b.prop.text, { font = "SpecialElite", color = INK, maxDistance = 22, pixels = 90 })
	end
end

function Props.mesa_pabx(b)
	local wood = b:wear(b.palette.wood)
	b:box({ 4.8, 0.16, 2.4 }, { 0, 2.52, 0 }, "Wood", wood)
	b:box({ 4.6, 2.4, 0.9 }, { 0, 1.22, 0.7 }, "Wood", b:wear(b.palette.woodDark))
	for _, x in { -2.3, 2.3 } do
		b:box({ 0.14, 2.44, 2.2 }, { x, 1.22, 0 }, "Wood", b:wear(wood))
	end
	b:box({ 4.6, 2.2, 0.7 }, { 0, 3.7, 0.75 }, "Wood", wood)
	local panel = b:box({ 4.3, 1.9, 0.06 }, { 0, 3.74, 0.38 }, "SmoothPlastic", BLACK, { shadow = false })
	b:label(
		panel,
		"Front",
		"o  o  o  o  o  o  o  o\no  o  o  o  o  o  o  o\no  o  o  o  o  o  o  o\no  o  o  o  o  o  o  o",
		{ font = "RobotoMono", color = GOLD, maxDistance = 30 }
	)
	-- cordões: quase todos caídos na mesa, três ainda ligados
	local plugged = { { -1.4, 4.1 }, { 0.3, 3.5 }, { 1.2, 4.3 } }
	for index, at in plugged do
		local color = if index == 2 then RED else { 116, 92, 60 }
		local height = at[2] - 2.6
		b:cyl(0.07, height + 0.2, { at[1], 2.6 + height / 2, 0.12 }, "Fabric", color, { rot = { 14, 0, 0 }, shadow = false })
		b:cyl(0.12, 0.26, { at[1], at[2], 0.24 }, "Metal", b.palette.brass, { axis = "z", shadow = false })
	end
	for index = 0, 4 do
		b:cyl(0.13, 0.3, { -1.6 + index * 0.8, 2.74, -0.1 }, "Metal", b.palette.brass, { shadow = false })
	end
	local lamp = b:ball(
		{ 0.18, 0.18, 0.12 },
		{ 0.3, 4.6, 0.34 },
		"Glass",
		{ 232, 150, 60 },
		{ neon = true, shadow = false, name = "LuzRamal" }
	)
	b:light(lamp, "PointLight", { color = { 255, 170, 80 }, brightness = 0.5, range = 6 })
	b:collider()
end

function Props.mesa_diretoria(b)
	local wood = b:wear({ 82, 48, 32 })
	b:box({ 6.6, 0.22, 3.2 }, { 0, 2.59, 0 }, "Wood", wood, { reflectance = 0.04 })
	b:box({ 6.3, 0.1, 2.95 }, { 0, 2.43, 0 }, "Wood", b:wear(wood), { shadow = false })
	for _, x in { -2.4, 2.4 } do
		b:box({ 1.5, 2.2, 2.7 }, { x, 1.28, 0 }, "Wood", b:wear(wood))
		b:box({ 1.56, 0.18, 2.76 }, { x, 0.09, 0 }, "Wood", b.palette.woodDark, { shadow = false })
		-- gavetas do lado de quem senta (+Z)
		for row = 0, 2 do
			b:box({ 1.26, 0.56, 0.06 }, { x, 0.62 + row * 0.66, 1.38 }, "Wood", b:wear(wood), { shadow = false })
			b:box({ 0.34, 0.06, 0.06 }, { x, 0.62 + row * 0.66, 1.43 }, "Metal", b.palette.brass, { shadow = false })
		end
	end
	b:box({ 3.4, 1.9, 0.12 }, { 0, 1.42, -1.2 }, "Wood", b:wear(wood))
	b:box({ 2.7, 0.02, 1.7 }, { 0, 2.71, 0.5 }, "Leather", { 58, 34, 28 }, { shadow = false })
	b:collider()
end

function Props.poltrona(b)
	local leather = b:wear(b.palette.leather)
	b:box({ 2.5, 0.5, 2.3 }, { 0, 0.65, 0.1 }, "Leather", leather)
	b:box({ 1.6, 0.4, 1.7 }, { 0, 1.1, -0.2 }, "Leather", b:wear(leather))
	b:box({ 2.3, 2.2, 0.5 }, { 0, 2.05, 0.98 }, "Leather", leather, { rot = { 8, 0, 0 } })
	for _, x in { -1.05, 1.05 } do
		b:box({ 0.44, 1.2, 2.2 }, { x, 1.25, 0 }, "Leather", b:wear(leather))
		b:cyl(0.5, 2.2, { x, 1.85, 0 }, "Leather", b:wear(leather), { axis = "z" })
		b:cyl(0.16, 0.4, { x, 0.2, -0.9 }, "Wood", b.palette.woodDark, { shadow = false })
		b:cyl(0.16, 0.4, { x, 0.2, 1 }, "Wood", b.palette.woodDark, { shadow = false })
	end
	b:collider({ 2.5, 1.5, 2.4 })
end

function Props.sofa_couro(b)
	local leather = b:wear(b.palette.leather)
	b:box({ 5.6, 0.55, 2.3 }, { 0, 0.68, 0.1 }, "Leather", leather)
	for index = 0, 2 do
		-- a almofada do meio está afundada: alguém esperou muito tempo ali
		local sunk = if index == 1 then 0.14 else 0
		b:box({ 1.55, 0.4 - sunk, 1.7 }, { -1.58 + index * 1.58, 1.14 - sunk / 2, -0.22 }, "Leather", b:wear(leather, 0.16))
	end
	b:box({ 5.2, 1.7, 0.5 }, { 0, 1.95, 1 }, "Leather", b:wear(leather), { rot = { 7, 0, 0 } })
	for _, x in { -2.65, 2.65 } do
		b:box({ 0.46, 1.4, 2.3 }, { x, 1.2, 0.05 }, "Leather", b:wear(leather))
		b:cyl(0.16, 0.42, { x * 0.96, 0.21, -0.95 }, "Wood", b.palette.woodDark, { shadow = false })
		b:cyl(0.16, 0.42, { x * 0.96, 0.21, 1 }, "Wood", b.palette.woodDark, { shadow = false })
	end
	b:collider({ 5.6, 1.5, 2.4 })
end

function Props.mesa_centro(b)
	b:box({ 3.4, 0.14, 2 }, { 0, 1.23, 0 }, "Wood", b:wear(b.palette.woodDark), { reflectance = 0.05 })
	for _, x in { -1.4, 1.4 } do
		for _, z in { -0.75, 0.75 } do
			-- pé palito, inclinado para fora
			b:cyl(
				0.13,
				1.2,
				{ x, 0.6, z },
				"Wood",
				b:wear(b.palette.wood),
				{ rot = { if z > 0 then -8 else 8, 0, if x > 0 then 8 else -8 } }
			)
		end
	end
	b:cyl(0.62, 0.1, { 0.9, 1.35, 0.2 }, "Glass", { 126, 108, 74 }, { shadow = false })
	b:cyl(0.08, 0.32, { 0.98, 1.42, 0.2 }, "SmoothPlastic", IVORY, { axis = "x", shadow = false })
	b:collider()
end

local function meetingTable(b: Builder, length: number, depth: number)
	local wood = b:wear({ 88, 54, 36 })
	b:box({ length - 2, 0.2, depth }, { 0, 2.5, 0 }, "Wood", wood, { reflectance = 0.05 })
	for _, x in { -1, 1 } do
		-- cabeceiras chanfradas
		b:box({ 1, 0.2, depth * 0.78 }, { x * (length / 2 - 0.5), 2.5, 0 }, "Wood", b:wear(wood, 0.05), { reflectance = 0.05 })
		b:box({ 0.5, 2.2, depth * 0.5 }, { x * (length / 2 - 1.8), 1.3, 0 }, "Wood", b:wear(wood))
		b:box({ 0.9, 0.2, depth * 0.66 }, { x * (length / 2 - 1.8), 0.1, 0 }, "Wood", b.palette.woodDark, { shadow = false })
	end
	b:box({ length - 4, 0.5, 0.16 }, { 0, 1.1, 0 }, "Wood", b.palette.woodDark)
	for index = 1, math.floor(length / 2.4) do
		sheet(b, -length / 2 + index * 2.4 - 0.6, 2.615, if index % 2 == 0 then depth * 0.3 else -depth * 0.3, b.rng:range(-9, 9))
	end
	b:collider()
end

function Props.mesa_reuniao(b)
	meetingTable(b, 11, 4.2)
end

function Props.mesa_reuniao_curta(b)
	meetingTable(b, 7.5, 4)
end

function Props.aparador(b)
	local wood = b:wear({ 92, 58, 38 })
	b:box({ 5, 0.14, 1.6 }, { 0, 2.93, 0 }, "Wood", wood)
	b:box({ 4.8, 2.3, 1.45 }, { 0, 1.7, 0.03 }, "Wood", b:wear(wood))
	for index = 0, 3 do
		b:box({ 1.12, 2.1, 0.06 }, { -1.77 + index * 1.18, 1.7, -0.72 }, "Wood", b:wear(wood, 0.16))
		b:cyl(0.12, 0.08, { -1.35 + index * 1.18, 1.8, -0.77 }, "Metal", b.palette.brass, { axis = "z", shadow = false })
	end
	for _, x in { -2.2, 2.2 } do
		b:cyl(0.14, 0.6, { x, 0.3, -0.5 }, "Wood", b.palette.woodDark)
		b:cyl(0.14, 0.6, { x, 0.3, 0.55 }, "Wood", b.palette.woodDark)
	end
	b:collider()
end

function Props.cofre(b)
	local paint = b:wear({ 62, 72, 66 })
	b:box({ 2.4, 3.2, 2 }, { 0, 1.8, 0.1 }, "Metal", paint)
	b:box({ 2.2, 0.2, 1.8 }, { 0, 0.1, 0.1 }, "Metal", BLACK)
	b:box({ 1.9, 2.6, 0.14 }, { 0, 1.8, -0.95 }, "Metal", b:wear(paint, 0.06), { name = "Porta" })
	b:cyl(0.6, 0.12, { -0.3, 2.2, -1.06 }, "Metal", b.palette.metal, { axis = "z", shadow = false })
	b:cyl(0.14, 0.12, { -0.3, 2.2, -1.12 }, "Metal", BLACK, { axis = "z", shadow = false })
	b:box({ 0.8, 0.1, 0.1 }, { 0.3, 1.5, -1.08 }, "Metal", b.palette.brass, { rot = { 0, 0, 24 }, shadow = false })
	for _, y in { 0.9, 2.8 } do
		b:cyl(0.18, 0.5, { 1, y, -1 }, "Metal", b.palette.metalDark, { shadow = false })
	end
	local plate = b:box({ 0.9, 0.24, 0.03 }, { 0, 2.8, -1.03 }, "Metal", b.palette.brass, { shadow = false })
	b:label(plate, "Front", "FIEL · SP", { font = "Oswald", color = INK, maxDistance = 20 })
	b:collider()
end

function Props.retrato_parede(b)
	b:box({ 2.2, 2.8, 0.12 }, { 0, 1.4, 0.03 }, "Wood", b:wear(b.palette.woodDark))
	b:box({ 1.96, 2.56, 0.04 }, { 0, 1.4, -0.04 }, "SmoothPlastic", { 176, 160, 126 }, { shadow = false })
	-- busto oval: o rosto foi raspado do papel, não coberto
	b:ball({ 1.5, 1.2, 0.05 }, { 0, 0.72, -0.05 }, "Fabric", { 52, 48, 44 }, { shadow = false })
	b:ball({ 0.78, 1, 0.05 }, { 0, 1.72, -0.06 }, "Plaster", { 206, 194, 164 }, { shadow = false })
	b:ball({ 0.86, 0.5, 0.04 }, { 0, 2.1, -0.055 }, "Fabric", { 60, 52, 44 }, { shadow = false })
	local plate = b:box({ 1.1, 0.2, 0.03 }, { 0, 0.16, -0.06 }, "Metal", b.palette.brass, { shadow = false })
	b:label(plate, "Front", b.prop.text or "1958 –", { font = "Oswald", color = INK, maxDistance = 24 })
end

function Props.tapete(b)
	local field = b:wear({ 104, 40, 36 })
	b:box({ 9, 0.05, 7 }, { 0, 0.03, 0 }, "Fabric", b:wear({ 58, 40, 34 }), { shadow = false })
	b:box({ 8.2, 0.05, 6.2 }, { 0, 0.045, 0 }, "Fabric", field, { shadow = false })
	b:box({ 7.2, 0.05, 5.2 }, { 0, 0.055, 0 }, "Fabric", b:wear({ 128, 96, 58 }), { shadow = false })
	b:box({ 6.6, 0.05, 4.6 }, { 0, 0.065, 0 }, "Fabric", field, { shadow = false })
	-- desbotado onde ficava um móvel que não está mais ali
	b:box({ 2.2, 0.05, 1.6 }, { 1.6, 0.07, 0.9 }, "Fabric", { 142, 78, 68 }, { shadow = false })
end

function Props.lousa(b)
	b:box({ 7, 3.4, 0.14 }, { 0, 1.8, 0.1 }, "Wood", b:wear(b.palette.wood))
	local board = b:box({ 6.6, 3, 0.05 }, { 0, 1.84, 0.01 }, "Slate", { 48, 70, 58 }, { shadow = false })
	b:label(
		board,
		"Front",
		b.prop.text or "PRESENTES: 43\nCADEIRAS: 44",
		{ font = "IndieFlower", color = { 214, 214, 200 }, maxDistance = 45, transparency = 0.12 }
	)
	b:box({ 6.8, 0.1, 0.24 }, { 0, 0.12, -0.06 }, "Wood", b.palette.wood)
	b:box({ 0.5, 0.16, 0.18 }, { -2.2, 0.25, -0.06 }, "Fabric", { 74, 70, 62 }, { shadow = false })
	b:box({ 0.3, 0.06, 0.06 }, { 1.6, 0.2, -0.08 }, "SmoothPlastic", IVORY, { shadow = false })
end

function Props.bandeira_mastro(b)
	b:cyl(1.2, 0.2, { 0, 0.1, 0 }, "Wood", b.palette.woodDark)
	b:cyl(0.8, 0.16, { 0, 0.28, 0 }, "Wood", b:wear(b.palette.wood))
	b:cyl(0.14, 6.8, { 0, 3.7, 0 }, "Wood", b:wear(b.palette.wood))
	b:ball({ 0.28, 0.34, 0.28 }, { 0, 7.2, 0 }, "Metal", b.palette.brass)
	-- pano caído em dobras, sem vento há catorze anos
	local green = b:wear({ 52, 96, 62 })
	b:box({ 0.5, 3.4, 0.26 }, { 0.24, 5.1, -0.05 }, "Fabric", green, { rot = { 0, 0, 2 } })
	b:box({ 0.34, 3, 0.36 }, { 0.42, 4.95, 0.08 }, "Fabric", b:wear(green), { rot = { 0, 18, 4 } })
	b:box({ 0.2, 1.5, 0.3 }, { 0.36, 5, -0.12 }, "Fabric", b:wear({ 176, 150, 60 }), { rot = { 0, 10, 3 }, shadow = false })
	b:collider({ 1, 7, 1 })
end

function Props.relogio_ponto(b)
	b:box({ 1.6, 2.2, 0.8 }, { 0, 1.2, 0.08 }, "Metal", b:wear({ 88, 96, 88 }))
	b:wedge({ 1.6, 0.5, 0.4 }, { 0, 0.4, -0.3 }, "Metal", b:wear({ 88, 96, 88 }))
	b:cyl(1.1, 0.08, { 0, 1.72, -0.35 }, "SmoothPlastic", IVORY, { axis = "z", shadow = false })
	-- parado às 03:17, hora em que a última pessoa bateu a saída
	b:box({ 0.08, 0.32, 0.02 }, { -0.16, 1.72, -0.41 }, "SmoothPlastic", INK, { rot = { 0, 0, 98 }, shadow = false })
	b:box({ 0.05, 0.46, 0.02 }, { -0.22, 1.67, -0.43 }, "SmoothPlastic", INK, { rot = { 0, 0, 102 }, shadow = false })
	b:box({ 0.7, 0.07, 0.12 }, { 0, 0.98, -0.34 }, "SmoothPlastic", BLACK, { shadow = false })
	local card = b:box({ 0.5, 0.6, 0.03 }, { 0, 1.1, -0.42 }, "SmoothPlastic", b.palette.paper, { shadow = false })
	b:label(card, "Front", "SAÍDA\n03:17", TYPED)
	b:box({ 0.16, 0.9, 0.16 }, { 0.72, 1.1, -0.38 }, "Metal", b.palette.metal, { rot = { 20, 0, 0 }, shadow = false })
	b:cyl(0.12, 0.3, { 0, 2.26, 0.1 }, "Metal", b.palette.metalDark, { shadow = false })
end

function Props.porta_cartoes(b)
	b:box({ 3.6, 3.6, 0.2 }, { 0, 1.8, 0.08 }, "Wood", b:wear(b.palette.wood))
	local title = b:box({ 1.7, 0.26, 0.03 }, { 0, 3.62, -0.02 }, "SmoothPlastic", b.palette.paper, { shadow = false })
	b:label(title, "Front", b.prop.text or "SAÍDA", { font = "Oswald", color = INK, maxDistance = 35 })
	-- cartões em faixas: uma peça por fileira, com as fendas desenhadas no texto
	for row = 0, 5 do
		local y = 0.42 + row * 0.52
		local strip = b:box({ 3.3, 0.36, 0.05 }, { 0, y, -0.05 }, "SmoothPlastic", b:wear(b.palette.paper, 0.08), { shadow = false })
		local first = (5 - row) * 8 + 1
		local names = {}
		for number = first, math.min(first + 7, 44) do
			table.insert(names, if number == 44 then "  " else string.format("%02d", number))
		end
		b:label(strip, "Front", table.concat(names, " | "), { font = "RobotoMono", color = INK, maxDistance = 22 })
		b:box({ 3.4, 0.08, 0.14 }, { 0, y - 0.2, -0.08 }, "Metal", b.palette.metalDark, { shadow = false })
	end
end

function Props.placar_ramais(b)
	b:box({ 2.8, 2.6, 0.12 }, { 0, 1.3, 0.03 }, "Wood", b:wear(b.palette.woodDark))
	local paper = b:box({ 2.6, 2.4, 0.03 }, { 0, 1.3, -0.05 }, "SmoothPlastic", b:wear(b.palette.paper), { shadow = false })
	b:label(
		paper,
		"Front",
		b.prop.text or "RAMAIS\n21 PORTARIA\n33 ENFERMARIA\n38 ARQUIVO\n40 DIRETORIA\n44 — NÃO TRANSFERIR —",
		TYPED
	)
	b:box({ 0.12, 0.12, 0.05 }, { -1.15, 2.42, -0.08 }, "Metal", b.palette.brass, { shadow = false })
	b:box({ 0.12, 0.12, 0.05 }, { 1.15, 2.42, -0.08 }, "Metal", b.palette.brass, { shadow = false })
end

function Props.medidor_linha(b)
	b:box({ 1.8, 2.2, 0.5 }, { 0, 1.1, 0.08 }, "Metal", b:wear(STEEL))
	local face = b:box({ 1.4, 0.8, 0.04 }, { 0, 1.55, -0.18 }, "SmoothPlastic", IVORY, { shadow = false })
	b:label(face, "Front", "87    97    107\nMHz", { font = "RobotoMono", color = INK, maxDistance = 20, alignY = "Top" })
	local needle = b:box(
		{ 0.04, 0.6, 0.02 },
		{ 0.12, 1.5, -0.22 },
		"SmoothPlastic",
		RED,
		{ rot = { 0, 0, -20 }, name = "Ponteiro", shadow = false }
	)
	needle:SetAttribute("Pivot", Vector3.new(0, -0.3, 0))
	local screen = b:box({ 1.2, 0.36, 0.04 }, { 0, 0.9, -0.18 }, "SmoothPlastic", BLACK, { shadow = false, name = "Visor" })
	local reading =
		b:label(screen, "Front", "--.-", { font = "RobotoMono", color = { 232, 163, 61 }, maxDistance = 30, lightInfluence = 0 })
	reading.Name = "Leitura"
	for index = 0, 2 do
		b:cyl(0.24, 0.12, { -0.5 + index * 0.5, 0.42, -0.22 }, "SmoothPlastic", BLACK, { axis = "z", shadow = false })
	end
	b:cyl(0.14, 0.3, { 0.6, 2.06, 0.1 }, "Metal", b.palette.metalDark, { shadow = false })
end

function Props.escaninho(b)
	local wood = b:wear(b.palette.wood)
	b:box({ 4.4, 0.12, 1.4 }, { 0, 2.64, 0 }, "Wood", wood)
	b:box({ 4.2, 2.5, 1.2 }, { 0, 1.3, 0.05 }, "Wood", b:wear(b.palette.woodDark))
	b:box({ 4.4, 0.1, 0.9 }, { 0, 4.95, 0.22 }, "Wood", wood)
	b:box({ 4.4, 2.3, 0.08 }, { 0, 3.8, 0.64 }, "Wood", b:wear(wood))
	for index = 0, 4 do
		b:box({ 0.08, 2.3, 0.86 }, { -2.16 + index * 1.08, 3.8, 0.22 }, "Wood", b:wear(wood), { shadow = false })
	end
	b:box({ 4.3, 0.07, 0.86 }, { 0, 3.95, 0.22 }, "Wood", wood, { shadow = false })
	for index = 0, 3 do
		if b:chance(0.7) then
			b:box(
				{ 0.8, b.rng:range(0.12, 0.5), 0.7 },
				{ -1.62 + index * 1.08, 4.2, 0.2 },
				"SmoothPlastic",
				b:wear(b.palette.paper),
				{ shadow = false }
			)
		end
	end
	b:collider({ 4.4, 5, 1.4 })
end

function Props.cabide_pe(b)
	local wood = b:wear(b.palette.woodDark)
	b:box({ 1.3, 0.14, 0.2 }, { 0, 0.07, 0 }, "Wood", wood)
	b:box({ 0.2, 0.14, 1.3 }, { 0, 0.08, 0 }, "Wood", wood)
	b:cyl(0.16, 5.8, { 0, 3, 0 }, "Wood", wood)
	for index = 0, 3 do
		local angle = math.rad(index * 90 + 20)
		b:cyl(
			0.09,
			0.7,
			{ math.cos(angle) * 0.3, 5.5, math.sin(angle) * 0.3 },
			"Wood",
			wood,
			{ rot = { math.sin(angle) * 45, 0, -math.cos(angle) * 45 }, shadow = false }
		)
	end
	-- um paletó ficou
	b:box({ 1.1, 2, 0.4 }, { 0.1, 4.2, -0.36 }, "Fabric", b:wear({ 74, 68, 58 }), { rot = { 0, 14, 0 } })
	b:box({ 0.26, 1.7, 0.26 }, { -0.5, 4.1, -0.26 }, "Fabric", { 68, 62, 54 }, { rot = { 0, 0, -6 } })
	b:collider({ 0.9, 6, 0.9 })
end

return Props
