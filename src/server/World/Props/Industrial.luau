--!strict
-- Máquinas, oficina, lavanderia, copa e sanitários. Frente do objeto em -Z.
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Kitbash = require(Shared.Models.Kitbash)

type Builder = Kitbash.Builder
type Triple = Kitbash.Triple

local INK: Triple = { 34, 30, 26 }
local IVORY: Triple = { 214, 206, 182 }
local BLACK: Triple = { 28, 28, 28 }
local RED: Triple = { 150, 44, 34 }
local AMBER: Triple = { 232, 163, 61 }
local HAZARD: Triple = { 190, 150, 44 }
local PORCELAIN: Triple = { 210, 208, 196 }
local STAINED: Triple = { 150, 132, 96 }
local COPPER: Triple = { 150, 92, 58 }
local MACHINE_GREEN: Triple = { 74, 98, 86 }
local PLATE = { font = "Oswald", color = IVORY, maxDistance = 40 }

local Props: { [string]: (b: Builder) -> () } = {}

-- fita zebrada no chão ou na borda: três faixas pretas sobre amarelo
local function hazardStrip(b: Builder, width: number, at: Triple)
	b:box({ width, 0.18, 0.04 }, at, "SmoothPlastic", HAZARD, { shadow = false })
	for index = 0, 2 do
		b:box(
			{ width * 0.12, 0.18, 0.02 },
			{ at[1] - width * 0.32 + index * width * 0.32, at[2], at[3] - 0.03 },
			"SmoothPlastic",
			BLACK,
			{ shadow = false }
		)
	end
end

function Props.gerador_diesel(b)
	local green = b:wear(MACHINE_GREEN)
	-- base de aço + bloco do motor + alternador + volante exposto na ponta
	b:box({ 9, 0.6, 3.4 }, { 0, 0.3, 0 }, "CorrodedMetal", b:wear(b.palette.metalDark))
	b:box({ 4.4, 2.6, 2.3 }, { -0.9, 1.9, 0 }, "Metal", green)
	b:box({ 4, 0.7, 1.5 }, { -0.9, 3.5, 0 }, "Metal", b:wear(green))
	for index = 0, 3 do
		b:cyl(0.62, 0.6, { -2.3 + index * 0.95, 4.05, 0 }, "Metal", b:wear(b.palette.metal), { shadow = false })
	end
	b:cyl(2.7, 2.3, { 2.5, 2.1, 0 }, "Metal", b:wear({ 104, 108, 100 }), { axis = "x" })
	b:cyl(1.2, 0.7, { 3.95, 2.1, 0 }, "Metal", b.palette.metalDark, { axis = "x" })
	local flywheel = b:cyl(3.3, 0.36, { -3.45, 2.2, 0 }, "Metal", b:wear({ 92, 88, 82 }), { axis = "x", name = "Volante" })
	-- o eixo do cilindro é o X da própria peça
	flywheel:SetAttribute("Spin", Vector3.new(540, 0, 0))
	b:cyl(0.7, 0.6, { -3.8, 2.2, 0 }, "Metal", b.palette.brass, { axis = "x", shadow = false })
	-- escapamento sobe e sai pela parede; linha de cobre do combustível
	b:cyl(0.5, 1.6, { 0.95, 4.7, 0.7 }, "CorrodedMetal", b:wear(b.palette.rust))
	b:cyl(0.5, 1.5, { 0.95, 5.5, 1.3 }, "CorrodedMetal", b:wear(b.palette.rust), { axis = "z" })
	b:cyl(0.14, 4.2, { -0.8, 1, -1.3 }, "Metal", COPPER, { axis = "x", shadow = false })
	b:box({ 1.7, 1.5, 0.4 }, { 2.4, 4.3, -0.3 }, "Metal", b:wear({ 96, 92, 78 }))
	local gauge = b:cyl(0.62, 0.06, { 2.05, 4.5, -0.52 }, "SmoothPlastic", IVORY, { axis = "z", shadow = false })
	gauge.Name = "Manometro"
	b:cyl(0.62, 0.06, { 2.8, 4.5, -0.52 }, "SmoothPlastic", IVORY, { axis = "z", shadow = false })
	local plate = b:box({ 1.5, 0.4, 0.04 }, { -0.9, 2.5, -1.18 }, "Metal", b.palette.metalDark, { shadow = false })
	b:label(plate, "Front", "MOTOR VILLARES 1961", PLATE)
	b:box({ 3, 0.02, 1 }, { -1.2, 0.02, -1.65 }, "SmoothPlastic", { 30, 26, 22 }, { reflectance = 0.12, shadow = false })
	b.model:SetAttribute("Active", b.prop.data ~= nil and b.prop.data.ligado == true)
	b:tag("Mecanismo")
	b:collider({ 8.8, 5, 3.4 })
end

function Props.tanque_diesel(b)
	local paint = b:wear({ 124, 62, 44 })
	b:cyl(2.9, 5.4, { 0, 3.1, 0 }, "CorrodedMetal", paint, { axis = "x" })
	for _, x in { -2.4, 0.4, 2.4 } do
		b:cyl(2.98, 0.16, { x, 3.1, 0 }, "Metal", b.palette.metalDark, { axis = "x", shadow = false })
	end
	for _, x in { -1.7, 1.7 } do
		b:box({ 0.5, 1.9, 2.4 }, { x, 0.95, 0 }, "Metal", b:wear(b.palette.metalDark))
	end
	b:cyl(0.7, 0.3, { -1, 4.62, 0 }, "Metal", b.palette.metal)
	b:cyl(0.16, 2.4, { 2.86, 2.2, 0 }, "Glass", { 176, 138, 62 }, { transparency = 0.2, shadow = false })
	b:cyl(0.24, 1.2, { 2.2, 1.1, -1 }, "Metal", COPPER, { shadow = false })
	local sign = b:box({ 1.6, 0.8, 0.04 }, { -0.9, 3.1, -1.5 }, "SmoothPlastic", HAZARD, { shadow = false })
	b:label(sign, "Front", "ÓLEO DIESEL\nNÃO FUME", { font = "Oswald", color = INK, maxDistance = 40 })
	b:collider()
end

function Props.quadro_eletrico(b)
	local gray = b:wear({ 118, 122, 116 })
	b:box({ 4.4, 7, 1.1 }, { 0, 3.7, 0.12 }, "Metal", gray)
	b:box({ 4.4, 0.3, 1.2 }, { 0, 0.15, 0.08 }, "Concrete", { 112, 108, 100 })
	for _, x in { -1.1, 1.1 } do
		b:box({ 2.06, 6.6, 0.06 }, { x, 3.75, -0.45 }, "Metal", b:wear(gray, 0.08))
		b:box({ 0.1, 0.6, 0.12 }, { x * 0.12, 3.6, -0.52 }, "Metal", BLACK, { shadow = false })
	end
	for index = 0, 2 do
		b:cyl(0.7, 0.07, { -1.75 + index * 0.72, 6, -0.5 }, "SmoothPlastic", IVORY, { axis = "z", shadow = false })
		b:box({ 0.04, 0.3, 0.02 }, { -1.75 + index * 0.72, 6.05, -0.55 }, "SmoothPlastic", RED, { rot = { 0, 0, -50 }, shadow = false })
	end
	-- só um sinaleiro insiste em acender
	for index = 0, 2 do
		local alive = index == 1
		local lamp = b:cyl(
			0.24,
			0.1,
			{ 0.6 + index * 0.5, 6, -0.52 },
			"Glass",
			if alive then { 220, 60, 40 } else { 70, 34, 28 },
			{ axis = "z", neon = alive, shadow = false }
		)
		if alive then
			b:light(lamp, "PointLight", { color = { 255, 70, 45 }, brightness = 0.6, range = 7 })
		end
	end
	local sign = b:box({ 1.3, 0.7, 0.03 }, { 1.1, 4.7, -0.5 }, "SmoothPlastic", HAZARD, { shadow = false })
	b:label(sign, "Front", "PERIGO\n13.800 V", { font = "Oswald", color = INK, maxDistance = 40 })
	b:cyl(0.4, 0.5, { -1.2, 7.18, 0.2 }, "Metal", b.palette.metalDark, { shadow = false })
	b:collider()
end

function Props.quadro_fusiveis(b)
	b:box({ 2.4, 3, 0.4 }, { 0, 1.5, 0.08 }, "Metal", b:wear({ 126, 120, 100 }))
	b:box({ 2.1, 2.7, 0.04 }, { 0, 1.5, -0.13 }, "SmoothPlastic", { 58, 48, 40 }, { shadow = false })
	-- tampa escancarada para o lado
	b:box({ 0.08, 2.9, 0.26 }, { 1.16, 1.5, -0.24 }, "Metal", b:wear({ 126, 120, 100 }), { rot = { 0, -8, 0 } })
	for index = 1, 2 do
		local x = -0.5 + (index - 1)
		b:box({ 0.5, 0.2, 0.16 }, { x, 2.2, -0.2 }, "Metal", b.palette.brass, { shadow = false })
		b:box({ 0.5, 0.2, 0.16 }, { x, 1.1, -0.2 }, "Metal", b.palette.brass, { shadow = false })
		-- invisível até a equipe repor o fusível
		b:cyl(
			0.3,
			1.1,
			{ x, 1.65, -0.24 },
			"SmoothPlastic",
			{ 206, 196, 168 },
			{ name = `Fusivel{index}`, transparency = 1, shadow = false }
		)
	end
	b:box({ 0.12, 0.7, 0.02 }, { -0.5, 1.66, -0.155 }, "SmoothPlastic", { 20, 16, 14 }, { rot = { 0, 0, 12 }, shadow = false })
	local plate = b:box({ 1.4, 0.24, 0.03 }, { 0, 2.66, -0.16 }, "SmoothPlastic", b.palette.paper, { shadow = false })
	b:label(plate, "Front", "FUSÍVEIS NH 200A", { font = "SpecialElite", color = INK, maxDistance = 24 })
	b:cyl(0.24, 0.4, { -0.7, 0.2, -0.05 }, "Rubber", b.palette.rubber, { shadow = false })
end

function Props.disjuntor(b)
	b:box({ 1.5, 2.4, 0.42 }, { 0, 1.2, 0.2 }, "Metal", b:wear({ 88, 92, 88 }))
	b:box({ 0.5, 1.5, 0.06 }, { 0, 1.25, -0.03 }, "SmoothPlastic", BLACK, { shadow = false })
	-- desarmado: alavanca para baixo. Turn leva a ponta pela frente até em cima.
	local lever = b:box({ 0.2, 0.8, 0.16 }, { 0, 0.92, -0.14 }, "Metal", b.palette.metal, { name = "Alavanca", query = true })
	lever:SetAttribute("Turn", Vector3.new(150, 0, 0))
	lever:SetAttribute("Pivot", Vector3.new(0, 0.36, 0))
	lever:SetAttribute("Time", 0.35)
	local grip = b:box({ 0.34, 0.32, 0.3 }, { 0, 0.56, -0.16 }, "SmoothPlastic", RED, { name = "Punho", query = true, shadow = false })
	grip:SetAttribute("Turn", Vector3.new(150, 0, 0))
	grip:SetAttribute("Pivot", Vector3.new(0, 0.72, 0.02))
	grip:SetAttribute("Time", 0.35)
	local on = b:box({ 0.7, 0.24, 0.03 }, { 0, 2.18, -0.03 }, "SmoothPlastic", b.palette.paper, { shadow = false })
	b:label(on, "Front", "LIGADO", { font = "Oswald", color = INK, maxDistance = 25 })
	local off = b:box({ 0.9, 0.24, 0.03 }, { 0, 0.2, -0.03 }, "SmoothPlastic", b.palette.paper, { shadow = false })
	b:label(off, "Front", "DESLIGADO", { font = "Oswald", color = RED, maxDistance = 25 })
	b:cyl(0.2, 0.3, { 0.5, 2.3, 0.2 }, "Metal", b.palette.metalDark, { shadow = false })
	b.model:SetAttribute("Active", false)
	b:tag("Mecanismo")
end

function Props.console_transmissao(b)
	local paint = b:wear({ 96, 110, 104 })
	b:box({ 6.4, 0.16, 2.8 }, { 0, 2.62, 0 }, "SmoothPlastic", b:wear({ 70, 64, 54 }))
	b:box({ 6, 2.5, 1.4 }, { 0, 1.3, 0.6 }, "Metal", paint)
	for _, x in { -3.05, 3.05 } do
		b:box({ 0.2, 2.6, 2.6 }, { x, 1.3, 0 }, "Metal", b:wear(paint))
	end
	b:box({ 6.2, 2, 0.9 }, { 0, 3.72, 0.85 }, "Metal", paint)
	-- visor âmbar da frequência
	local screen = b:box(
		{ 1.9, 0.7, 0.05 },
		{ 0, 4.1, 0.38 },
		"SmoothPlastic",
		{ 24, 18, 12 },
		{ shadow = false, name = "Visor", query = true }
	)
	local reading = b:label(screen, "Front", "--.-", { font = "RobotoMono", color = AMBER, lightInfluence = 0, maxDistance = 45 })
	reading.Name = "Leitura"
	b:light(screen, "PointLight", { color = { 255, 176, 80 }, brightness = 0.55, range = 8 })
	local dial = b:cyl(0.74, 0.18, { 0, 3.3, 0.36 }, "Metal", b.palette.metal, { axis = "z", name = "Sintonia" })
	dial:SetAttribute("Level", 0)
	for _, x in { -2.2, 2.2 } do
		b:cyl(1, 0.06, { x, 4, 0.38 }, "SmoothPlastic", IVORY, { axis = "z", shadow = false })
		b:box({ 0.04, 0.42, 0.02 }, { x, 4.08, 0.33 }, "SmoothPlastic", RED, { rot = { 0, 0, if x < 0 then 40 else -32 }, shadow = false })
	end
	for index = 0, 4 do
		b:box(
			{ 0.16, 0.12, 0.3 },
			{ -2.5 + index * 0.34, 2.76, -0.35 },
			"SmoothPlastic",
			if index == 2 then RED else IVORY,
			{ shadow = false }
		)
	end
	-- microfone de mesa apontado para a cadeira
	b:cyl(0.5, 0.08, { 1.7, 2.74, -0.5 }, "Metal", BLACK, { shadow = false })
	b:cyl(0.07, 0.8, { 1.7, 3.1, -0.5 }, "Metal", b.palette.metal, { shadow = false })
	b:box({ 0.26, 0.42, 0.2 }, { 1.7, 3.6, -0.52 }, "Metal", b.palette.metal)
	b:collider()
end

function Props.rack_transmissor(b)
	b:box({ 2.4, 7.2, 1.9 }, { 0, 3.6, 0.05 }, "Metal", b:wear({ 82, 90, 88 }))
	for index, y in { 1, 2.5, 4, 5.4, 6.5 } do
		local h = if index == 5 then 0.8 else 1.25
		b:box({ 2.16, h, 0.06 }, { 0, y, -0.92 }, "Metal", b:wear({ 108, 114, 110 }, 0.1), { shadow = false })
	end
	for index = 0, 3 do
		b:box({ 1.5, 0.08, 0.03 }, { 0, 0.7 + index * 0.2, -0.96 }, "SmoothPlastic", BLACK, { shadow = false })
	end
	for _, x in { -0.55, 0.55 } do
		b:cyl(0.7, 0.05, { x, 5.4, -0.97 }, "SmoothPlastic", IVORY, { axis = "z", shadow = false })
	end
	-- válvula termiônica ainda morna atrás da janelinha
	b:box({ 1.2, 0.8, 0.04 }, { 0, 4, -0.96 }, "Glass", { 40, 32, 24 }, { transparency = 0.35, shadow = false })
	local glow = b:cyl(0.24, 0.5, { 0, 4, -0.88 }, "Glass", { 255, 130, 50 }, { neon = true, shadow = false })
	b:light(glow, "PointLight", { color = { 255, 140, 60 }, brightness = 0.5, range = 6 })
	b:box({ 0.5, 0.2, 0.1 }, { 0.6, 2.5, -0.98 }, "Metal", b.palette.metalDark, { shadow = false })
	b:collider()
end

function Props.transformador(b)
	local gray = b:wear({ 104, 110, 106 })
	b:box({ 2.6, 3.2, 2 }, { 0, 2.1, 0 }, "Metal", gray)
	b:box({ 3, 0.2, 2.4 }, { 0, 3.8, 0 }, "Metal", b:wear(gray))
	for index = 0, 3 do
		local x = -1.05 + index * 0.7
		b:box({ 0.12, 2.5, 0.5 }, { x, 2.1, -1.24 }, "Metal", b:wear(gray), { shadow = false })
		b:box({ 0.12, 2.5, 0.5 }, { x, 2.1, 1.24 }, "Metal", b:wear(gray), { shadow = false })
	end
	for index = 0, 2 do
		-- isoladores de porcelana marrom
		b:cyl(0.42, 1.1, { -0.9 + index * 0.9, 4.4, 0 }, "SmoothPlastic", { 104, 58, 38 })
		b:cyl(0.6, 0.12, { -0.9 + index * 0.9, 4.5, 0 }, "SmoothPlastic", { 118, 66, 42 }, { shadow = false })
	end
	for _, z in { -0.8, 0.8 } do
		b:box({ 3.4, 0.4, 0.4 }, { 0, 0.3, z }, "Metal", b.palette.metalDark)
	end
	hazardStrip(b, 2.4, { 0, 0.7, -1.02 })
	b:collider()
end

function Props.bobina_cabo(b)
	local wood = b:wear({ 128, 100, 66 })
	for _, z in { -0.8, 0.8 } do
		b:cyl(2.8, 0.16, { 0, 1.4, z }, "WoodPlanks", b:wear(wood), { axis = "z" })
		b:cyl(0.5, 0.2, { 0, 1.4, z * 1.03 }, "Metal", b.palette.metalDark, { axis = "z", shadow = false })
	end
	b:cyl(1.9, 1.44, { 0, 1.4, 0 }, "Rubber", b.palette.rubber, { axis = "z" })
	b:cyl(2, 0.3, { 0, 1.4, 0.4 }, "Rubber", { 54, 50, 46 }, { axis = "z", shadow = false })
	b:box({ 0.16, 0.14, 1.6 }, { 1.1, 0.08, -0.1 }, "Rubber", b.palette.rubber, { rot = { 0, 24, 0 }, shadow = false })
	b:box({ 0.5, 0.3, 1.8 }, { -1.05, 0.15, 0 }, "Wood", b:wear(wood))
	b:collider({ 2.6, 2.8, 1.8 })
end

function Props.tambor_oleo(b)
	local paint = b:wear(b.rng:pick({ { 52, 72, 92 }, { 128, 58, 40 }, { 74, 88, 66 } }))
	b:cyl(1.84, 2.9, { 0, 1.45, 0 }, "CorrodedMetal", paint)
	for _, y in { 0.06, 1, 1.95, 2.92 } do
		b:cyl(1.96, 0.1, { 0, y, 0 }, "Metal", b:wear(paint), { shadow = false })
	end
	b:cyl(0.26, 0.1, { 0.55, 2.98, 0.2 }, "Metal", b.palette.brass, { shadow = false })
	local plate = b:box({ 0.9, 0.5, 0.03 }, { 0, 1.5, -0.93 }, "SmoothPlastic", IVORY, { shadow = false })
	b:label(plate, "Front", b.prop.text or "LUBRAX 40", { font = "Oswald", color = INK, maxDistance = 24 })
	b:collider({ 1.8, 3, 1.8 })
end

function Props.tubulacao_parede(b)
	b:cyl(0.6, 6, { 0, 1.5, 0.05 }, "CorrodedMetal", b:wear(b.palette.rust), { axis = "x" })
	b:cyl(0.34, 6, { 0, 0.8, 0.05 }, "Metal", b:wear({ 96, 116, 110 }), { axis = "x" })
	b:cyl(0.18, 6, { 0, 0.38, 0.1 }, "Metal", COPPER, { axis = "x", shadow = false })
	for _, x in { -2.2, 1.6 } do
		b:cyl(0.82, 0.18, { x, 1.5, 0.02 }, "Metal", b.palette.metalDark, { axis = "x", shadow = false })
		b:box({ 0.12, 1.9, 0.2 }, { x + 0.5, 1, 0.33 }, "Metal", b.palette.metalDark, { shadow = false })
	end
	b:box({ 0.8, 0.5, 0.5 }, { 0.4, 0.8, 0.02 }, "Fabric", { 150, 140, 116 }, { rot = { 6, 0, 0 }, shadow = false })
end

function Props.bancada_morsa(b)
	local wood = b:wear({ 122, 92, 60 })
	b:box({ 7, 0.3, 2.5 }, { 0, 2.75, 0 }, "WoodPlanks", wood)
	for _, x in { -3.1, 3.1 } do
		b:box({ 0.36, 2.6, 0.36 }, { x, 1.3, -0.95 }, "Wood", b:wear(wood))
		b:box({ 0.36, 2.6, 0.36 }, { x, 1.3, 0.95 }, "Wood", b:wear(wood))
	end
	b:box({ 6.4, 0.16, 2 }, { 0, 0.7, 0 }, "WoodPlanks", b:wear(wood))
	-- morsa na ponta esquerda de quem usa
	b:box({ 0.7, 0.3, 0.9 }, { 2.7, 3.05, -0.6 }, "Metal", b.palette.metalDark)
	b:box({ 0.8, 0.5, 0.26 }, { 2.7, 3.4, -0.4 }, "Metal", { 62, 84, 100 })
	b:box({ 0.8, 0.5, 0.26 }, { 2.7, 3.4, -0.9 }, "Metal", { 62, 84, 100 })
	b:cyl(0.12, 0.7, { 2.7, 3.2, -1.2 }, "Metal", b.palette.metal, { axis = "z", shadow = false })
	b:cyl(0.08, 0.9, { 2.7, 3.2, -1.46 }, "Metal", b.palette.metal, { rot = { 0, 0, 20 }, shadow = false })
	-- debaixo: caixas e lata, com espaço para uma pessoa encolhida
	b:box({ 1.4, 1, 1.4 }, { -2.2, 1.28, 0.2 }, "Wood", b:wear(b.palette.woodDark))
	b:cyl(0.7, 0.8, { 2.2, 1.18, 0.4 }, "Metal", b:wear(b.palette.rust))
	b:box({ 1.6, 0.02, 1 }, { 0.2, 2.91, 0.4 }, "SmoothPlastic", { 46, 36, 28 }, { rot = { 0, 14, 0 }, shadow = false })
	b:collider()
end

function Props.painel_ferramentas(b)
	b:box({ 6, 3.2, 0.14 }, { 0, 1.6, 0.08 }, "WoodPlanks", b:wear({ 148, 124, 88 }))
	local white: Triple = { 226, 220, 200 }
	-- cada ferramenta tem o contorno pintado; uma delas só tem o contorno
	local tools: { { x: number, w: number, h: number, head: Triple? } } = {
		{ x = -2.5, w = 0.2, h = 1.7, head = { 0.8, 0.32, 0.12 } },
		{ x = -1.6, w = 0.26, h = 1.9, head = { 0.46, 0.4, 0.12 } },
		{ x = -0.7, w = 0.2, h = 1.4, head = { 0.36, 0.3, 0.12 } },
		{ x = 0.4, w = 0.3, h = 2.1, head = { 0.9, 0.36, 0.12 } },
		{ x = 1.4, w = 0.18, h = 1.5, head = { 0.5, 0.2, 0.12 } },
		{ x = 2.3, w = 0.22, h = 1.8, head = { 0.4, 0.5, 0.12 } },
	}
	local missing = 4
	for index, tool in tools do
		local head = tool.head :: Triple
		b:box({ tool.w + 0.14, tool.h + 0.1, 0.02 }, { tool.x, 1.55, 0 }, "SmoothPlastic", white, { shadow = false })
		b:box({ head[1] + 0.14, head[2] + 0.14, 0.02 }, { tool.x, 1.55 + tool.h / 2, -0.004 }, "SmoothPlastic", white, { shadow = false })
		if index ~= missing then
			b:box({ tool.w, tool.h, 0.08 }, { tool.x, 1.55, -0.06 }, "Wood", b:wear(b.palette.wood), { shadow = false })
			b:box(head, { tool.x, 1.55 + tool.h / 2, -0.09 }, "Metal", b:wear(b.palette.metal), { shadow = false })
		else
			-- o miolo do contorno: madeira limpa, sem a gordura do resto
			b:box({ tool.w, tool.h, 0.02 }, { tool.x, 1.55, -0.012 }, "Wood", { 176, 150, 110 }, { shadow = false })
			b:box({ head[1], head[2], 0.02 }, { tool.x, 1.55 + tool.h / 2, -0.018 }, "Wood", { 176, 150, 110 }, { shadow = false })
		end
	end
end

function Props.caixa_ferramentas(b)
	local paint = b:wear(RED)
	b:box({ 1.5, 0.5, 0.7 }, { 0, 0.26, 0 }, "Metal", paint)
	b:box({ 1.5, 0.12, 0.34 }, { 0, 0.58, 0.24 }, "Metal", b:wear(paint), { rot = { -50, 0, 0 } })
	b:box({ 1.5, 0.12, 0.34 }, { 0, 0.58, -0.24 }, "Metal", b:wear(paint), { rot = { 50, 0, 0 } })
	b:box({ 1.2, 0.07, 0.07 }, { 0, 0.92, 0 }, "Metal", b.palette.metal, { shadow = false })
	b:box({ 0.9, 0.08, 0.12 }, { -0.1, 0.54, 0 }, "Metal", b.palette.metal, { rot = { 0, 12, 0 }, shadow = false })
end

function Props.furadeira_coluna(b)
	local paint = b:wear({ 72, 96, 88 })
	b:box({ 1.7, 0.4, 2.2 }, { 0, 0.2, 0 }, "Metal", paint)
	b:cyl(0.4, 5, { 0, 2.8, 0.6 }, "Metal", b.palette.metal)
	b:box({ 1.4, 0.2, 1.3 }, { 0, 2.6, -0.2 }, "Metal", b:wear(b.palette.metalDark))
	b:box({ 1.1, 1.3, 2.1 }, { 0, 5, 0 }, "Metal", paint)
	b:box({ 1.2, 0.34, 1.8 }, { 0, 5.8, 0 }, "Metal", b:wear(paint))
	b:cyl(0.34, 0.6, { 0, 4.1, -0.6 }, "Metal", b.palette.metalDark)
	b:cyl(0.09, 0.7, { 0, 3.5, -0.6 }, "Metal", b.palette.metal, { shadow = false })
	for index = 0, 2 do
		b:box({ 0.07, 0.9, 0.07 }, { 0.62, 4.7, -0.5 }, "Metal", b.palette.metal, { rot = { index * 60, 0, 0 }, shadow = false })
	end
	b:cyl(0.9, 0.03, { 0.3, 0.42, -0.5 }, "Metal", b:wear(b.palette.rust), { shadow = false })
	b:collider({ 1.6, 6, 2.2 })
end

function Props.cavalete_tabuas(b)
	local wood = b:wear({ 138, 106, 70 })
	for _, x in { -1.6, 1.6 } do
		b:box({ 0.24, 0.3, 1.9 }, { x, 2, 0 }, "Wood", b:wear(wood))
		b:box({ 0.2, 2.1, 0.2 }, { x, 0.98, -0.7 }, "Wood", b:wear(wood), { rot = { 12, 0, 0 } })
		b:box({ 0.2, 2.1, 0.2 }, { x, 0.98, 0.7 }, "Wood", b:wear(wood), { rot = { -12, 0, 0 } })
	end
	for index = 0, 2 do
		b:box(
			{ 5 - index * 0.3, 0.14, 0.56 },
			{ b.rng:range(-0.05, 0.05), 2.22 + index * 0.1, -0.56 + index * 0.56 },
			"WoodPlanks",
			b:wear(wood, 0.2)
		)
	end
	b:box({ 1.5, 0.12, 0.5 }, { 0.4, 2.52, 0.1 }, "Metal", b.palette.metal, { rot = { 0, 20, 0 }, shadow = false })
	b:box({ 1.8, 0.03, 1.2 }, { 0.2, 0.02, 0 }, "Sand", { 168, 138, 94 }, { shadow = false })
	b:collider()
end

function Props.maquina_lavar(b)
	local paint = b:wear({ 178, 182, 174 })
	b:box({ 4, 5.2, 3.2 }, { 0, 2.9, 0.18 }, "Metal", paint)
	b:box({ 4, 0.4, 3.3 }, { 0, 0.2, 0.12 }, "Concrete", { 120, 116, 108 })
	b:cyl(2.7, 0.2, { 0, 2.8, -1.46 }, "Metal", b.palette.metal, { axis = "z" })
	b:cyl(2.2, 0.1, { 0, 2.8, -1.56 }, "Glass", { 40, 52, 54 }, { axis = "z", transparency = 0.15, reflectance = 0.1, shadow = false })
	-- roupa parada contra o vidro
	b:ball({ 1.5, 0.9, 0.2 }, { -0.15, 2.3, -1.56 }, "Fabric", { 176, 170, 152 }, { shadow = false })
	b:box({ 0.24, 0.8, 0.3 }, { -1.3, 2.8, -1.6 }, "Metal", b.palette.metalDark, { shadow = false })
	b:box({ 3.6, 0.8, 0.1 }, { 0, 4.95, -1.46 }, "Metal", b:wear({ 94, 104, 104 }))
	for index = 0, 2 do
		b:cyl(0.36, 0.14, { 0.4 + index * 0.5, 4.95, -1.56 }, "SmoothPlastic", BLACK, { axis = "z", shadow = false })
	end
	local plate = b:box({ 1.3, 0.4, 0.03 }, { -0.95, 4.95, -1.52 }, "SmoothPlastic", IVORY, { shadow = false })
	b:label(plate, "Front", b.prop.text or "40 KG", { font = "Oswald", color = INK, maxDistance = 35 })
	b:cyl(0.3, 0.9, { 1.5, 5.4, 1.1 }, "Metal", COPPER, { shadow = false })
	b:box({ 0.6, 2.2, 0.02 }, { 0.9, 1.4, -1.43 }, "CorrodedMetal", b.palette.rust, { transparency = 0.35, shadow = false })
	b:collider()
end

function Props.calandra(b)
	local paint = b:wear({ 118, 134, 126 })
	for _, x in { -3.2, 3.2 } do
		b:box({ 0.6, 3.6, 2.6 }, { x, 1.8, 0 }, "Metal", b:wear(paint))
	end
	b:cyl(1.3, 5.8, { 0, 2.6, 0.3 }, "Fabric", b:wear({ 186, 178, 154 }), { axis = "x" })
	b:cyl(0.7, 5.8, { 0, 3.35, -0.35 }, "Metal", b.palette.metal, { axis = "x" })
	b:box({ 5.8, 0.12, 1 }, { 0, 2.3, -0.86 }, "Metal", b:wear(b.palette.metal), { rot = { -8, 0, 0 } })
	b:box({ 5.8, 1.4, 1.8 }, { 0, 0.8, 0.2 }, "Metal", b:wear(paint))
	-- lençol preso no meio do caminho
	b:box({ 3.4, 0.05, 1 }, { -0.5, 2.42, -0.86 }, "Fabric", { 208, 204, 188 }, { rot = { -8, 0, 0 }, shadow = false })
	b:box({ 3.4, 1.9, 0.06 }, { -0.5, 1.4, -1.36 }, "Fabric", { 200, 196, 180 }, { rot = { 2, 0, 0 } })
	b:box({ 0.3, 0.3, 0.1 }, { 3.2, 2.9, -1.34 }, "SmoothPlastic", RED, { shadow = false })
	b:collider()
end

function Props.tanque_lavar(b)
	local concrete = b:wear({ 148, 144, 132 })
	b:box({ 4, 0.3, 2.1 }, { 0, 1.7, 0 }, "Concrete", concrete)
	for _, x in { -1.9, 0, 1.9 } do
		b:box({ 0.2, 1.2, 2.1 }, { x, 2.4, 0 }, "Concrete", b:wear(concrete))
	end
	b:box({ 4, 1.2, 0.2 }, { 0, 2.4, -0.95 }, "Concrete", concrete)
	b:box({ 4, 1.5, 0.2 }, { 0, 2.44, 0.95 }, "Concrete", b:wear(concrete))
	for _, x in { -1.6, 1.6 } do
		b:box({ 0.5, 1.6, 1.7 }, { x, 0.8, 0 }, "Brick", b:wear({ 142, 96, 72 }))
	end
	for index = 0, 3 do
		-- esfregadeira
		b:box({ 1.6, 0.08, 0.12 }, { 0.95, 2.55 + index * 0.12, -0.7 + index * 0.16 }, "Concrete", b:wear(concrete), { shadow = false })
	end
	b:box({ 1.66, 0.04, 1.6 }, { -0.95, 2.45, 0 }, "Glass", { 74, 84, 76 }, { transparency = 0.25, reflectance = 0.1, shadow = false })
	b:cyl(0.14, 0.6, { -0.95, 2.98, 0.7 }, "Metal", b.palette.brass, { axis = "z", shadow = false })
	b:collider()
end

function Props.carrinho_roupa(b)
	local canvas = b:wear({ 164, 154, 128 })
	b:box({ 3, 1.8, 0.1 }, { 0, 1.7, -1 }, "Fabric", canvas)
	b:box({ 3, 1.8, 0.1 }, { 0, 1.7, 1 }, "Fabric", b:wear(canvas))
	b:box({ 0.1, 1.8, 2 }, { -1.45, 1.7, 0 }, "Fabric", b:wear(canvas))
	b:box({ 0.1, 1.8, 2 }, { 1.45, 1.7, 0 }, "Fabric", b:wear(canvas))
	b:box({ 3.1, 0.16, 2.2 }, { 0, 0.72, 0 }, "Metal", b.palette.metalDark)
	b:box({ 3.16, 0.1, 0.12 }, { 0, 2.64, -1.04 }, "Metal", b.palette.metal, { shadow = false })
	b:box({ 3.16, 0.1, 0.12 }, { 0, 2.64, 1.04 }, "Metal", b.palette.metal, { shadow = false })
	for _, x in { -1.25, 1.25 } do
		for _, z in { -0.8, 0.8 } do
			b:cyl(0.5, 0.16, { x, 0.3, z }, "Rubber", b.palette.rubber, { axis = "x", shadow = false })
		end
	end
	b:ball({ 2.6, 1.2, 1.8 }, { -0.1, 2.5, 0 }, "Fabric", b:wear({ 198, 194, 178 }))
	b:ball({ 1.3, 0.8, 1.1 }, { 0.7, 2.8, 0.2 }, "Fabric", b:wear({ 184, 186, 176 }))
	b:collider()
end

function Props.trouxa_lencois(b)
	b:ball({ 1.7, 1.1, 1.6 }, { 0, 0.5, 0 }, "Fabric", b:wear({ 196, 190, 170 }))
	b:ball({ 0.6, 0.5, 0.6 }, { 0.1, 1, 0 }, "Fabric", b:wear({ 188, 182, 162 }))
	b:box({ 0.7, 0.06, 0.3 }, { 0.3, 1.08, 0.1 }, "Fabric", { 180, 174, 154 }, { rot = { 0, 30, 18 }, shadow = false })
	b:box({ 1, 0.04, 0.8 }, { -0.35, 0.03, -0.4 }, "Fabric", b:wear({ 196, 190, 170 }), { rot = { 0, 12, 0 }, shadow = false })
end

function Props.mesa_dobrar(b)
	b:box({ 5.5, 0.14, 2.6 }, { 0, 2.73, 0 }, "SmoothPlastic", b:wear({ 170, 184, 172 }))
	for _, x in { -2.5, 2.5 } do
		for _, z in { -1.05, 1.05 } do
			b:cyl(0.16, 2.66, { x, 1.33, z }, "Metal", b.palette.metal)
		end
	end
	b:box({ 5, 0.1, 2 }, { 0, 0.6, 0 }, "Metal", b:wear(b.palette.metalDark))
	-- pilhas dobradas com a mesma medida, ao fundo do tampo
	for index = 0, 2 do
		for layer = 0, 1 do
			b:box(
				{ 1.3, 0.2, 0.9 },
				{ -1.8 + index * 1.5, 2.9 + layer * 0.21, 0.75 },
				"Fabric",
				b:wear({ 204, 200, 184 }, 0.1),
				{ shadow = false }
			)
		end
	end
	b:collider()
end

function Props.pia_copa(b)
	local tile: Triple = { 188, 176, 144 }
	b:box({ 5, 0.2, 2.2 }, { 0, 2.8, 0 }, "Marble", b:wear({ 176, 170, 158 }))
	b:box({ 4.8, 2.4, 1.9 }, { 0, 1.5, 0.1 }, "Wood", b:wear({ 126, 148, 140 }))
	b:box({ 4.7, 0.3, 1.7 }, { 0, 0.15, 0.15 }, "Wood", b.palette.woodDark, { shadow = false })
	for index = 0, 3 do
		b:box(
			{ 1.1, 2, 0.06 },
			{ -1.77 + index * 1.18, 1.55, -0.88 },
			"Wood",
			b:wear({ 140, 162, 152 }),
			{ rot = { 0, if index == 2 then 3 else 0, 0 }, shadow = false }
		)
		b:box({ 0.08, 0.3, 0.08 }, { -1.36 + index * 1.18, 2, -0.95 }, "Metal", b.palette.metal, { shadow = false })
	end
	b:box({ 1.7, 0.06, 1.3 }, { -1.3, 2.9, -0.1 }, "Metal", b.palette.metal, { shadow = false })
	b:box({ 1.4, 0.04, 1 }, { -1.3, 2.935, -0.1 }, "Metal", b.palette.metalDark, { shadow = false })
	b:box({ 5, 0.9, 0.1 }, { 0, 3.34, 1.05 }, "CeramicTiles", b:wear(tile), { shadow = false })
	b:cyl(0.14, 0.7, { -1.3, 3.4, 0.75 }, "Metal", b.palette.metal, { axis = "z", shadow = false })
	b:cyl(0.24, 0.14, { -1.3, 3.55, 0.92 }, "Metal", b.palette.brass, { shadow = false })
	b:collider({ 5, 2.9, 2.2 })
end

function Props.fogao(b)
	local enamel = b:wear({ 196, 190, 166 })
	b:box({ 2.2, 2.6, 2 }, { 0, 1.45, 0.05 }, "SmoothPlastic", enamel)
	b:box({ 2.2, 0.1, 2.1 }, { 0, 2.8, 0 }, "Metal", b.palette.metalDark)
	b:box({ 1.9, 1.3, 0.06 }, { 0, 1.35, -0.97 }, "SmoothPlastic", b:wear(enamel))
	b:box({ 1.1, 0.6, 0.03 }, { 0, 1.4, -1.01 }, "Glass", { 34, 30, 26 }, { shadow = false })
	b:box({ 1.6, 0.08, 0.1 }, { 0, 1.92, -1.02 }, "Metal", b.palette.metal, { shadow = false })
	for index = 0, 3 do
		b:cyl(0.2, 0.1, { -0.75 + index * 0.5, 2.4, -1 }, "SmoothPlastic", BLACK, { axis = "z", shadow = false })
	end
	for _, x in { -0.5, 0.5 } do
		b:cyl(0.7, 0.06, { x, 2.87, -0.45 }, "Metal", BLACK, { shadow = false })
		b:cyl(0.7, 0.06, { x, 2.87, 0.5 }, "Metal", BLACK, { shadow = false })
	end
	b:cyl(0.66, 0.5, { 0.5, 3.12, 0.5 }, "Metal", b:wear({ 150, 152, 150 }))
	b:cyl(0.68, 0.06, { 0.5, 3.4, 0.5 }, "Metal", b.palette.metal, { shadow = false })
	b:collider({ 2.2, 2.9, 2.1 })
end

function Props.geladeira(b)
	local enamel = b:wear(b.rng:pick({ { 172, 188, 176 }, { 204, 196, 170 }, { 158, 176, 184 } }))
	b:box({ 2.5, 4.7, 2.1 }, { 0, 2.6, 0.12 }, "SmoothPlastic", enamel)
	-- topo arredondado, como as de 1960
	b:cyl(1, 2.5, { 0, 4.95, 0.12 }, "SmoothPlastic", enamel, { axis = "x" })
	b:box({ 2.5, 0.6, 1.4 }, { 0, 5.2, 0.12 }, "SmoothPlastic", enamel)
	b:box({ 2.36, 4.5, 0.1 }, { 0, 2.65, -1 }, "SmoothPlastic", b:wear(enamel, 0.06))
	b:box({ 0.14, 1, 0.16 }, { 0.95, 3.2, -1.1 }, "Metal", b.palette.metal)
	b:box({ 0.8, 0.14, 0.04 }, { -0.6, 4.4, -1.07 }, "Metal", b.palette.metal, { rot = { 0, 0, 6 }, shadow = false })
	b:box({ 2.3, 0.24, 2 }, { 0, 0.12, 0.1 }, "Metal", BLACK, { shadow = false })
	b:box({ 0.9, 0.6, 0.02 }, { 0.5, 0.7, -1.055 }, "CorrodedMetal", b.palette.rust, { shadow = false })
	local note = b:box({ 0.6, 0.7, 0.02 }, { -0.5, 3.5, -1.06 }, "SmoothPlastic", b.palette.paper, { rot = { 0, 0, -4 }, shadow = false })
	b:label(note, "Front", b.prop.text or "NÃO COMER.\nÉ DE ALGUÉM.", { font = "Kalam", color = INK, maxDistance = 20 })
	b:collider()
end

function Props.filtro_barro(b)
	local clay = b:wear({ 166, 98, 64 })
	b:cyl(0.94, 0.72, { 0, 0.6, 0 }, "Brick", clay)
	b:cyl(0.98, 0.1, { 0, 0.98, 0 }, "Brick", b:wear(clay), { shadow = false })
	b:cyl(0.9, 0.68, { 0, 1.35, 0 }, "Brick", b:wear(clay))
	b:cyl(1, 0.12, { 0, 1.72, 0 }, "Brick", clay, { shadow = false })
	b:ball({ 0.24, 0.24, 0.24 }, { 0, 1.86, 0 }, "Brick", clay)
	b:cyl(0.7, 0.24, { 0, 0.12, 0 }, "Wood", b.palette.woodDark)
	b:cyl(0.12, 0.26, { 0, 0.42, -0.5 }, "SmoothPlastic", IVORY, { axis = "z", shadow = false })
	b:box({ 0.06, 0.18, 0.12 }, { 0, 0.52, -0.55 }, "SmoothPlastic", { 60, 92, 120 }, { shadow = false })
end

-- seis xícaras viradas e sete colheres: sobra uma colher, a da ponta
function Props.jogo_xicaras(b)
	b:box({ 2.4, 0.04, 1 }, { 0, 0.02, 0 }, "Fabric", b:wear({ 180, 170, 144 }), { shadow = false })
	for index = 0, 5 do
		local x = -1 + (index % 3) * 0.62
		local z = if index < 3 then -0.24 else 0.24
		b:cyl(0.3, 0.26, { x, 0.17, z }, "SmoothPlastic", PORCELAIN, { shadow = false })
	end
	for index = 0, 6 do
		b:box(
			{ 0.05, 0.03, 0.42 },
			{ 0.6 + (index % 6) * 0.1, 0.06, if index < 6 then -0.1 else 0.34 },
			"Metal",
			b.palette.metal,
			{ rot = { 0, if index < 6 then 0 else 74, 0 }, shadow = false }
		)
	end
end

function Props.mesa_formica(b)
	b:box({ 3.8, 0.14, 2.6 }, { 0, 2.53, 0 }, "SmoothPlastic", b:wear(b.rng:pick({ { 164, 84, 66 }, { 118, 154, 150 }, { 190, 164, 92 } })))
	b:box({ 3.84, 0.1, 2.64 }, { 0, 2.5, 0 }, "Metal", b.palette.metal, { shadow = false })
	for _, x in { -1.6, 1.6 } do
		for _, z in { -1, 1 } do
			b:cyl(0.12, 2.5, { x, 1.25, z }, "Metal", b.palette.metal, { rot = { if z > 0 then -5 else 5, 0, if x > 0 then 5 else -5 } })
		end
	end
	-- marca redonda de xícara
	b:cyl(0.34, 0.012, { -1.1, 2.606, -0.6 }, "SmoothPlastic", { 92, 58, 40 }, { shadow = false, transparency = 0.4 })
	b:collider()
end

function Props.cabine_sanitaria(b)
	local panel = b:wear({ 126, 148, 138 })
	for _, x in { -1.84, 1.84 } do
		b:box({ 0.12, 6.4, 4.9 }, { x, 3.9, 0 }, "SmoothPlastic", b:wear(panel))
		b:box({ 0.16, 0.8, 0.16 }, { x, 0.4, -2.36 }, "Metal", b.palette.metal, { shadow = false })
	end
	b:box({ 0.7, 6.4, 0.12 }, { -1.45, 3.9, -2.4 }, "SmoothPlastic", panel)
	b:box({ 0.6, 6.4, 0.12 }, { 1.5, 3.9, -2.4 }, "SmoothPlastic", panel)
	-- porta entreaberta para dentro
	local door = b:box(
		{ 2.2, 5.9, 0.1 },
		{ 0.36, 3.75, -1.6 },
		"SmoothPlastic",
		b:wear({ 136, 158, 146 }),
		{ rot = { 0, 48, 0 }, name = "Porta", query = true }
	)
	door:SetAttribute("Pivot", Vector3.new(1.1, 0, 0))
	local sign = b:box({ 0.5, 0.2, 0.03 }, { -1.45, 4.4, -2.48 }, "SmoothPlastic", IVORY, { shadow = false })
	b:label(sign, "Front", b.prop.text or "LIVRE", { font = "Oswald", color = { 52, 92, 68 }, maxDistance = 25 })
	b:box({ 0.9, 1.2, 1.2 }, { -0.5, 0.6, 1.3 }, "SmoothPlastic", b:wear(PORCELAIN))
	b:cyl(1.3, 0.22, { -0.5, 1.3, 1.1 }, "SmoothPlastic", b:wear(PORCELAIN))
	b:cyl(0.86, 0.06, { -0.5, 1.42, 1.05 }, "SmoothPlastic", STAINED, { shadow = false })
	b:box({ 1.1, 0.9, 0.6 }, { -0.5, 6, 2.1 }, "SmoothPlastic", b:wear(PORCELAIN)) -- caixa de descarga alta
	b:cyl(0.12, 4.2, { -0.5, 3.5, 2.2 }, "Metal", b.palette.metal, { shadow = false })
	b:cyl(0.05, 2.2, { 0, 4.6, 1.95 }, "Metal", b.palette.brass, { shadow = false })
	-- bloco inteiro colide: quem se esconde é levado para dentro pelo servidor, ninguém fica preso na porta
	b:collider()
end

function Props.lavatorio(b)
	b:box({ 2.4, 0.5, 1.6 }, { 0, 2.65, 0.05 }, "SmoothPlastic", b:wear(PORCELAIN))
	b:ball({ 1.7, 0.3, 1 }, { 0, 2.86, -0.1 }, "SmoothPlastic", STAINED, { shadow = false })
	b:box({ 0.6, 2.4, 0.6 }, { 0, 1.2, 0.4 }, "SmoothPlastic", b:wear(PORCELAIN))
	b:cyl(0.14, 0.5, { 0, 3.08, 0.55 }, "Metal", b.palette.metal, { shadow = false })
	b:box({ 0.12, 0.12, 0.5 }, { 0, 3.26, 0.35 }, "Metal", b.palette.metal, { shadow = false })
	for _, x in { -0.42, 0.42 } do
		b:cyl(0.24, 0.18, { x, 3, 0.55 }, "Metal", b.palette.brass, { shadow = false })
	end
	b:box({ 0.14, 0.4, 0.02 }, { 0.1, 2.6, -0.76 }, "CorrodedMetal", b.palette.rust, { transparency = 0.3, shadow = false })
	b:collider({ 2.4, 2.9, 1.7 })
end

function Props.espelho_parede(b)
	b:box({ 2.4, 2.6, 0.1 }, { 0, 1.3, 0.04 }, "Metal", b:wear(b.palette.metalDark))
	b:box({ 2.2, 2.4, 0.04 }, { 0, 1.3, -0.03 }, "Glass", { 116, 128, 124 }, { reflectance = 0.45, shadow = false })
	-- prata do espelho comida nos cantos
	b:box({ 0.7, 0.4, 0.02 }, { 0.75, 0.3, -0.06 }, "CorrodedMetal", { 62, 54, 46 }, { rot = { 0, 0, 12 }, shadow = false })
	b:box({ 0.3, 0.8, 0.02 }, { -0.95, 2, -0.06 }, "CorrodedMetal", { 62, 54, 46 }, { shadow = false })
	b:box({ 0.03, 2, 0.02 }, { 0.2, 1.4, -0.06 }, "SmoothPlastic", { 214, 220, 216 }, { rot = { 0, 0, -28 }, shadow = false })
end

function Props.mictorio(b)
	b:box({ 1.6, 2.6, 0.4 }, { 0, 1.4, 0.36 }, "SmoothPlastic", b:wear(PORCELAIN))
	for _, x in { -0.68, 0.68 } do
		b:box({ 0.24, 2.2, 0.8 }, { x, 1.2, -0.1 }, "SmoothPlastic", b:wear(PORCELAIN))
	end
	b:box({ 1.6, 0.6, 1 }, { 0, 0.4, -0.05 }, "SmoothPlastic", b:wear(PORCELAIN))
	b:box({ 1, 0.04, 0.6 }, { 0, 0.71, -0.05 }, "SmoothPlastic", STAINED, { shadow = false })
	b:cyl(0.12, 0.6, { 0, 2.5, 0.05 }, "Metal", b.palette.metal, { shadow = false })
	b:box({ 0.3, 0.2, 0.2 }, { 0, 2.66, -0.02 }, "Metal", b.palette.brass, { shadow = false })
end

return Props
