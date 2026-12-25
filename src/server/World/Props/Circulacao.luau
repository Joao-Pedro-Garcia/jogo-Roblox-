--!strict
-- Objetos de corredor, túnel e escada. Medidas em Shared/Gen/PropDefs/Circulacao.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Kitbash = require(ReplicatedStorage:WaitForChild("Shared").Models.Kitbash)

type B = Kitbash.Builder
type T = { number }

local SHEET = { 204, 200, 184 }
local BOTTLE = { 122, 84, 46 }
local RED = { 158, 44, 34 }
local WATER = { 44, 46, 42 }
local GAUGE_SWEEP = 180 -- graus do ponteiro entre 0 e 100
local INK = { 44, 40, 34 }

local function wheels(b: B, w: number, d: number, diameter: number)
	for _, x in { -w / 2, w / 2 } do
		for _, z in { -d / 2, d / 2 } do
			b:cyl(diameter, 0.18, { x, diameter / 2, z }, "Rubber", b.palette.rubber, { axis = "z" })
		end
	end
end

local function chair(b: B, x: number, y: number, z: number, turn: number, color: T, legs: boolean)
	local seat = b:box({ 1.6, 0.14, 1.5 }, { x, y + 1.65, z }, "Wood", color, { rot = { 0, turn, 0 } })
	local r = math.rad(turn)
	local bx, bz = math.sin(r) * 0.72, math.cos(r) * 0.72
	b:box({ 1.5, 0.9, 0.12 }, { x + bx, y + 2.7, z + bz }, "Wood", color, { rot = { -8, turn, 0 } })
	b:box(
		{ 1.36, 1.6, 0.1 },
		{ x + bx * 0.9, y + 2.2, z + bz * 0.9 },
		"Metal",
		b.palette.metalDark,
		{ rot = { -4, turn, 0 }, transparency = 0.35 }
	)
	if legs then
		for _, side in { -0.68, 0.68 } do
			b:box(
				{ 0.1, 1.6, 1.3 },
				{ x + math.cos(r) * side, y + 0.8, z - math.sin(r) * side },
				"Metal",
				b.palette.metalDark,
				{ rot = { 0, turn, 0 }, transparency = 0.2 }
			)
		end
	end
	return seat
end

local Circulacao = {}

function Circulacao.circ_maca(b: B)
	local iron = b:wear({ 178, 182, 170 }, 0.15)
	wheels(b, 5.2, 1.7, 0.56)
	for _, x in { -2.5, 2.5 } do
		b:box({ 0.14, 1.7, 1.8 }, { x, 1.2, 0 }, "Metal", iron, { transparency = 0.1 })
	end
	b:box({ 6.1, 0.16, 2.2 }, { 0, 2.05, 0 }, "Metal", iron)
	b:box({ 5.9, 0.42, 2 }, { 0, 2.32, 0 }, "Fabric", b:wear(SHEET, 0.2))
	b:box({ 1.2, 0.36, 1.5 }, { -2.2, 2.66, 0 }, "Fabric", b:wear(SHEET, 0.1), { rot = { 0, 6, 5 } })
	-- lençol escorrido de um lado: alguém saiu às pressas (ou foi tirado)
	b:box({ 2.4, 1.5, 0.08 }, { 1.2, 1.85, -1.14 }, "Fabric", b:wear(SHEET, 0.18), { rot = { 4, 0, b.rng:range(-7, 7) } })
	b:box({ 1.9, 0.1, 0.24 }, { 0.6, 2.58, -0.2 }, "Leather", b.palette.leather, { rot = { 0, 82, 0 } })
	if b:chance(0.6) then
		b:cyl(0.09, 3.2, { 2.75, 3.6, 0.8 }, "Metal", iron)
		b:ball({ 0.42, 0.7, 0.42 }, { 2.75, 4.8, 0.62 }, "Glass", b.palette.glass, { transparency = 0.4 })
	end
	b:collider({ 6.2, 2.6, 2.3 })
end

function Circulacao.circ_banco(b: B)
	local wood = b:wear(b.palette.wood)
	for _, x in { -2.5, 0, 2.5 } do
		b:box({ 0.16, 1.5, 1.5 }, { x, 0.75, 0 }, "Metal", b.palette.metalDark)
	end
	for index = 0, 2 do
		b:box({ 5.9, 0.12, 0.46 }, { 0, 1.56, -0.6 + index * 0.55 }, "Wood", b:wear(wood, 0.1))
	end
	for index = 0, 1 do
		if index == 0 or b:chance(0.75) then
			b:box({ 5.9, 0.46, 0.1 }, { 0, 2.1 + index * 0.62, 0.76 + index * 0.06 }, "Wood", b:wear(wood, 0.1), { rot = { -8, 0, 0 } })
		end
	end
	if b:chance(0.3) then
		-- chapéu esquecido desde 1983
		b:cyl(1, 0.06, { 1.7, 1.66, -0.1 }, "Fabric", { 74, 62, 50 })
		b:cyl(0.6, 0.4, { 1.7, 1.86, -0.1 }, "Fabric", { 74, 62, 50 })
	end
	b:collider({ 6, 1.65, 1.7 })
end

function Circulacao.circ_carrinho(b: B)
	local enamel = b:wear(b.palette.enamel)
	wheels(b, 2.5, 1.4, 0.4)
	for _, x in { -1.35, 1.35 } do
		b:box({ 0.1, 2.7, 1.5 }, { x, 1.75, 0 }, "Metal", b.palette.metal, { transparency = 0.45 })
	end
	for _, y in { 0.7, 1.85, 2.96 } do
		b:box({ 2.8, 0.12, 1.6 }, { 0, y, 0 }, "Metal", enamel)
	end
	for index = 0, b.rng:int(1, 3) do
		b:cyl(0.26, 0.5, { -1 + index * 0.42, 2.16, b.rng:range(-0.4, 0.4) }, "Glass", BOTTLE, { transparency = 0.25 })
	end
	b:ball({ 0.9, 0.3, 0.6 }, { 0.6, 1, 0.1 }, "Fabric", b:wear(SHEET))
	b:collider({ 2.9, 3, 1.7 })
end

function Circulacao.circ_cadeiras(b: B)
	local color = b:wear(b.palette.wood)
	for index = 0, 3 do
		-- pilha bamba: cada cadeira um pouco mais torta
		chair(b, b.rng:range(-0.06, 0.06), index * 0.52, 0.1, b.rng:range(-7, 7) * (index / 3), color, index == 0)
	end
	b:collider({ 1.8, 4.6, 1.9 })
end

function Circulacao.circ_cadeira(b: B)
	chair(b, 0, 0, 0, b.rng:range(-14, 14), b:wear(b.palette.wood), true)
	b:collider({ 1.6, 1.75, 1.6 })
end

function Circulacao.circ_cadeira_rodas(b: B)
	local steel = b:wear(b.palette.metal)
	for _, x in { -0.95, 0.95 } do
		b:cyl(2, 0.12, { x, 1, 0.35 }, "Rubber", b.palette.rubber, { axis = "x" })
		b:cyl(1.7, 0.14, { x, 1, 0.35 }, "Metal", steel, { axis = "x", transparency = 0.7 })
		b:cyl(0.5, 0.12, { x * 0.85, 0.25, -0.95 }, "Rubber", b.palette.rubber, { axis = "x" })
		b:box({ 0.12, 0.12, 1.5 }, { x * 0.9, 2.45, 0 }, "Metal", steel)
	end
	b:box({ 1.6, 0.16, 1.5 }, { 0, 1.72, -0.05 }, "Leather", b.palette.leather)
	b:box({ 1.6, 1.6, 0.14 }, { 0, 2.55, 0.8 }, "Leather", b:wear(b.palette.leather), { rot = { -8, 0, 0 } })
	b:box({ 1.4, 0.08, 0.6 }, { 0, 0.35, -1.05 }, "Metal", steel, { rot = { -14, 0, 0 } })
	b:collider({ 2.1, 2, 2.3 })
end

function Circulacao.circ_bebedouro(b: B)
	local enamel = b:wear(b.palette.enamel, 0.2)
	b:box({ 1.4, 2.9, 1.3 }, { 0, 1.45, 0 }, "Metal", enamel)
	b:box({ 1.5, 0.16, 1.4 }, { 0, 2.98, 0 }, "Metal", b.palette.metal, { reflectance = 0.08 })
	b:cyl(0.9, 0.08, { 0, 3.05, -0.1 }, "Metal", b.palette.metalDark)
	b:cyl(0.12, 0.42, { 0.35, 3.25, 0.25 }, "Metal", b.palette.brass)
	b:box({ 0.9, 0.3, 0.06 }, { 0, 0.5, -0.67 }, "Metal", b.palette.metalDark)
	b:box({ 0.5, 1.3, 0.04 }, { -0.35, 1.9, -0.66 }, "SmoothPlastic", b.palette.rust, { transparency = 0.45 })
	b:collider({ 1.5, 3.1, 1.4 })
end

function Circulacao.circ_lixeira(b: B)
	b:cyl(1.2, 1.9, { 0, 0.95, 0 }, "Metal", b:wear(b.palette.paint))
	b:cyl(1.28, 0.14, { 0, 1.92, 0 }, "Metal", b.palette.metalDark)
	b:ball({ 0.7, 0.5, 0.6 }, { 0.1, 2, 0 }, "Fabric", b.palette.paper)
	b:collider({ 1.2, 2, 1.2 })
end

function Circulacao.circ_vaso(b: B)
	b:cyl(1.5, 1.2, { 0, 0.6, 0 }, "Concrete", b:wear({ 162, 142, 118 }))
	b:cyl(1.3, 0.08, { 0, 1.2, 0 }, "Ground", { 58, 44, 34 })
	b:cyl(0.14, 2, { 0.05, 2.1, 0 }, "Wood", b.palette.woodDark, { rot = { 0, 0, 5 } })
	for index = 0, 4 do
		-- folhas secas pendendo em leque
		local turn = index * 72 + b.rng:range(-14, 14)
		local r = math.rad(turn)
		b:box(
			{ 0.34, 0.05, 1.5 },
			{ math.sin(r) * 0.55, 3.1 - index * 0.16, math.cos(r) * 0.55 },
			"Fabric",
			b:wear({ 108, 88, 50 }, 0.3),
			{ rot = { b.rng:range(22, 46), turn, 0 } }
		)
	end
	b:collider({ 1.5, 2.4, 1.5 })
end

function Circulacao.circ_caixas(b: B)
	local card = { 148, 116, 78 }
	local first = b:box({ 1.7, 1.6, 1.7 }, { -0.7, 0.8, 0 }, "Cardboard", b:wear(card), { rot = { 0, b.rng:range(-6, 6), 0 } })
	b:box({ 1.4, 1.7, 1.5 }, { 0.85, 0.85, 0.1 }, "Cardboard", b:wear(card), { rot = { 0, b.rng:range(-9, 9), 0 } })
	b:box({ 1.5, 1.3, 1.4 }, { -0.6, 2.25, 0.05 }, "Cardboard", b:wear(card), { rot = { 0, b.rng:range(-16, 16), 0 } })
	b:box({ 0.2, 1.64, 1.72 }, { -0.7, 0.8, 0 }, "SmoothPlastic", { 176, 150, 104 }, { rot = { 0, 0, 0 } })
	b:label(
		first,
		"Front",
		"ALA " .. b.rng:pick({ "A", "B", "C" }) .. "\nNÃO ABRIR",
		{ font = "SpecialElite", maxDistance = 30, color = INK }
	)
	b:collider({ 3.1, 1.7, 2 })
end

function Circulacao.circ_balde(b: B)
	b:cyl(1.3, 1.2, { 0, 0.6, 0 }, "Metal", b:wear(b.palette.metal))
	b:cyl(1.12, 0.05, { 0, 1.12, 0 }, "Glass", WATER, { transparency = 0.2, reflectance = 0.15 })
	b:cyl(0.14, 4.2, { 0.3, 2.3, 0.3 }, "Wood", b.palette.wood, { rot = { 9, 0, -9 } })
	b:ball({ 0.9, 0.5, 0.7 }, { 0.05, 0.95, 0 }, "Fabric", b:wear({ 128, 122, 106 }))
	b:collider({ 1.3, 1.5, 1.3 })
end

function Circulacao.circ_tambor(b: B)
	local color = b.rng:pick({ { 118, 62, 44 }, { 62, 82, 92 }, { 128, 104, 52 } })
	b:cyl(1.8, 2.9, { 0, 1.45, 0 }, "CorrodedMetal", b:wear(color, 0.2))
	for _, y in { 0.9, 1.95, 2.86 } do
		b:cyl(1.92, 0.12, { 0, y, 0 }, "Metal", b:wear(color, 0.3))
	end
	b:cyl(0.26, 0.1, { 0.5, 2.96, 0.2 }, "Metal", b.palette.metalDark)
	b:collider({ 1.8, 2.95, 1.8 })
end

function Circulacao.circ_entulho(b: B)
	b:ball({ 3.9, 1.4, 2.3 }, { 0, 0.2, 0 }, "Ground", b:wear({ 92, 74, 58 }))
	for _ = 1, 5 do
		local s = b.rng:range(0.5, 1.2)
		b:box(
			{ s, s * 0.7, s * 0.9 },
			{ b.rng:range(-1.4, 1.4), b.rng:range(0.3, 0.9), b.rng:range(-0.7, 0.7) },
			if b:chance(0.5) then "Brick" else "Concrete",
			b:wear({ 116, 96, 82 }, 0.25),
			{ rot = { b.rng:range(0, 90), b.rng:range(0, 90), b.rng:range(0, 40) } }
		)
	end
	b:box({ 3.4, 0.16, 0.5 }, { 0.2, 1, -0.2 }, "Wood", b.palette.woodDark, { rot = { 6, 24, 16 } })
	b:collider({ 3.6, 1.1, 2 })
end

function Circulacao.circ_tabuas(b: B)
	for index = 0, 4 do
		b:box(
			{ b.rng:range(4.4, 5.3), 0.2, 0.62 },
			{ b.rng:range(-0.1, 0.1), 0.12 + math.floor(index / 2) * 0.4, -0.35 + (index % 2) * 0.7 },
			"WoodPlanks",
			b:wear(b.palette.wood, 0.25),
			{ rot = { 0, b.rng:range(-3, 3), 0 } }
		)
	end
	for _, x in { -1.6, 1.6 } do
		b:box({ 0.3, 0.24, 1.3 }, { x, 0.32, 0 }, "Wood", b.palette.woodDark)
	end
	b:collider({ 5.2, 1, 1.4 })
end

function Circulacao.circ_poca(b: B)
	-- três elipses sobrepostas: contorno irregular sem malha
	local extra = { transparency = 0.38, reflectance = 0.22 }
	b:ball({ 3.4, 0.05, 2.4 }, { 0, 0.02, 0 }, "Glass", WATER, extra)
	b:ball({ 1.9, 0.05, 1.5 }, { 1.2, 0.022, 0.6 }, "Glass", WATER, extra)
	b:ball({ 1.5, 0.05, 1.1 }, { -1.3, 0.018, -0.7 }, "Glass", WATER, extra)
end

function Circulacao.circ_papeis(b: B)
	for index = 1, 7 do
		b:box(
			{ 0.62, 0.02, 0.86 },
			{ b.rng:range(-1.9, 1.9), 0.02 + index * 0.004, b.rng:range(-1.3, 1.3) },
			"SmoothPlastic",
			b:wear(b.palette.paper, 0.2),
			{ rot = { b.rng:range(-3, 3), b.rng:range(0, 180), 0 } }
		)
	end
end

function Circulacao.circ_marcas(b: B)
	for _, z in { -0.8, 0.8 } do
		b:box(
			{ 5.8, 0.03, 0.13 },
			{ 0, 0.015, z },
			"SmoothPlastic",
			{ 38, 35, 30 },
			{ transparency = 0.6, rot = { 0, b.rng:range(-3, 3), 0 } }
		)
	end
end

function Circulacao.circ_extintor(b: B)
	b:box({ 1, 2.6, 0.06 }, { 0, 1.35, 0.34 }, "SmoothPlastic", { 196, 186, 160 })
	b:cyl(0.6, 1.7, { 0, 1.05, -0.02 }, "Metal", b:wear(RED))
	b:ball({ 0.6, 0.4, 0.6 }, { 0, 1.92, -0.02 }, "Metal", b:wear(RED))
	b:box({ 0.42, 0.14, 0.2 }, { 0.1, 2.24, -0.04 }, "Metal", b.palette.metalDark)
	b:cyl(0.1, 1.2, { 0.36, 1.5, -0.1 }, "Rubber", b.palette.rubber, { rot = { 0, 0, 8 } })
	b:box({ 0.4, 0.5, 0.04 }, { 0, 1.15, -0.32 }, "SmoothPlastic", b.palette.paper)
end

function Circulacao.circ_hidrante(b: B)
	b:box({ 2.1, 2.7, 0.44 }, { 0, 1.4, 0.06 }, "Metal", b:wear(RED))
	local glass = b:box({ 1.6, 1.9, 0.06 }, { 0, 1.55, -0.19 }, "Glass", b.palette.glass, { transparency = 0.45 })
	b:cyl(1.3, 0.12, { 0, 1.5, -0.12 }, "Fabric", b:wear({ 192, 180, 148 }), { axis = "z" })
	b:cyl(0.36, 0.14, { 0, 1.5, -0.13 }, "Metal", b.palette.brass, { axis = "z" })
	b:label(glass, "Front", "INCÊNDIO", { color = { 238, 226, 200 }, maxDistance = 40, alignY = "Top", size = 26 })
end

function Circulacao.circ_telefone(b: B)
	b:box({ 1.2, 1.9, 0.3 }, { 0, 1.1, 0.12 }, "SmoothPlastic", b.palette.plastic)
	b:cyl(0.8, 0.1, { 0, 0.85, -0.07 }, "Metal", b.palette.metal, { axis = "z" })
	b:cyl(0.34, 0.12, { 0, 0.85, -0.1 }, "SmoothPlastic", b.palette.paper, { axis = "z" })
	-- fone fora do gancho, pendurado pelo fio
	if b:chance(0.5) then
		b:cyl(0.05, 1.5, { -0.42, -0.4, -0.05 }, "Rubber", b.palette.rubber)
		b:box({ 0.26, 0.95, 0.26 }, { -0.42, -1.4, -0.05 }, "SmoothPlastic", b.palette.plastic, { rot = { 8, 0, 12 } })
	else
		b:box({ 1.1, 0.26, 0.28 }, { 0, 1.85, -0.1 }, "SmoothPlastic", b.palette.plastic)
	end
	local tag = b:box({ 0.8, 0.26, 0.04 }, { 0, 1.42, -0.06 }, "SmoothPlastic", b.palette.paper)
	b:label(tag, "Front", "RAMAL " .. b.rng:int(10, 43), { font = "SpecialElite", maxDistance = 25 })
end

function Circulacao.circ_avisos(b: B)
	b:box({ 4.5, 2.9, 0.12 }, { 0, 1.5, 0.03 }, "Wood", b.palette.woodDark)
	b:box({ 4.2, 2.6, 0.1 }, { 0, 1.5, -0.01 }, "Fabric", b:wear({ 92, 112, 92 }))
	local notes = { "ESCALA DO\nPLANTÃO", "PERDEU-SE\nUM CRACHÁ", "CAFÉ: R$ 2\nPOR SEMANA", "QUEM LEVOU\nA CADEIRA?" }
	b.rng:shuffle(notes)
	for index = 0, 3 do
		local paper = b:box(
			{ 0.82, 1.05, 0.03 },
			{ -1.5 + index * 1, 1.5 + b.rng:range(-0.5, 0.5), -0.08 },
			"SmoothPlastic",
			b:wear(b.palette.paper, 0.12),
			{ rot = { 0, 0, b.rng:range(-9, 9) } }
		)
		b:label(paper, "Front", notes[index + 1], { font = "SpecialElite", maxDistance = 24, pixels = 80, color = INK })
	end
end

function Circulacao.circ_cartaz(b: B)
	local paper = b:box(
		{ 1.8, 2.5, 0.04 },
		{ 0, 1.3, 0 },
		"SmoothPlastic",
		b:wear(b.palette.paper, 0.18),
		{ rot = { 0, 0, b.rng:range(-3, 3) } }
	)
	b:label(paper, "Front", b.prop.text or "SILÊNCIO", {
		font = "Oswald",
		color = if b:chance(0.4) then { 166, 58, 43 } else { 46, 62, 54 },
		maxDistance = 45,
		pixels = 70,
	})
end

function Circulacao.circ_relogio(b: B)
	b:cyl(1.6, 0.22, { 0, 0.8, 0.04 }, "Metal", b.palette.metalDark, { axis = "z" })
	b:cyl(1.42, 0.06, { 0, 0.8, -0.09 }, "SmoothPlastic", b.palette.paper, { axis = "z" })
	-- cada relógio de corredor parou numa hora
	for _, hand in { { 0.62, b.rng:range(0, 360), 0.05 }, { 0.42, b.rng:range(0, 360), 0.08 } } do
		local r = math.rad(hand[2])
		b:box(
			{ hand[3], hand[1], 0.03 },
			{ -math.sin(r) * hand[1] / 2, 0.8 + math.cos(r) * hand[1] / 2, -0.14 },
			"SmoothPlastic",
			INK,
			{ rot = { 0, 0, hand[2] } }
		)
	end
end

-- Medidor de Vacância: o servidor publica Level (0..1), o cliente gira o ponteiro.
function Circulacao.circ_medidor(b: B)
	b:box({ 1.6, 2, 0.3 }, { 0, 1.05, 0.06 }, "Metal", b:wear(b.palette.paint))
	b:cyl(1.36, 0.08, { 0, 1.25, -0.12 }, "SmoothPlastic", b.palette.paper, { axis = "z" })
	-- faixa de perigo no último quarto do mostrador (lado direito de quem lê)
	b:box({ 0.12, 0.46, 0.02 }, { -0.5, 1.42, -0.17 }, "SmoothPlastic", RED, { rot = { 0, 0, -20 } })
	local length = 0.52
	local needle = b:box(
		{ 0.06, length, 0.03 },
		{ length / 2 + 0.02, 1.25, -0.19 },
		"SmoothPlastic",
		INK,
		{ rot = { 0, 0, -90 }, name = "Ponteiro" }
	)
	-- a frente olha para -Z: girar para a direita de quem lê é Z positivo no espaço do objeto
	needle:SetAttribute("Pivot", Vector3.new(0, -length / 2, 0))
	needle:SetAttribute("Turn", Vector3.new(0, 0, GAUGE_SWEEP))
	needle:SetAttribute("Time", 1.2)
	b:cyl(0.16, 0.05, { 0, 1.25, -0.21 }, "Metal", b.palette.brass, { axis = "z" })
	local tag = b:box({ 1.3, 0.3, 0.03 }, { 0, 0.32, -0.11 }, "SmoothPlastic", b.palette.paper)
	b:label(tag, "Front", "VACÂNCIA", { maxDistance = 30, color = INK, pixels = 90 })
	b:tag("Mecanismo")
	b.model:SetAttribute("Active", true)
	b.model:SetAttribute("Level", 0)
end

function Circulacao.circ_canos(b: B)
	for index = 0, 2 do
		local diameter = b.rng:range(0.2, 0.42)
		b:cyl(diameter, 5.5, { -1.8 + index * 0.75, 2.8, 0 }, "CorrodedMetal", b:wear(b.palette.rust, 0.3))
	end
	b:cyl(0.3, 3.4, { 0.9, 1.6, 0.02 }, "Metal", b:wear(b.palette.metal), { axis = "x" })
	b:cyl(0.9, 0.12, { 1.4, 1.6, -0.18 }, "Metal", RED, { axis = "z" })
	b:box({ 3, 0.16, 0.12 }, { -0.8, 4.4, 0.1 }, "Metal", b.palette.metalDark)
end

return Circulacao
