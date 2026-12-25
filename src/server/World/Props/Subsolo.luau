--!strict
-- Galerias, cisterna e depósito subterrâneo. Frente do objeto em -Z.
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Kitbash = require(Shared.Models.Kitbash)

type Builder = Kitbash.Builder
type Triple = Kitbash.Triple

local INK: Triple = { 34, 30, 26 }
local IVORY: Triple = { 214, 206, 182 }
local WATER: Triple = { 38, 52, 48 }
local EARTH: Triple = { 104, 70, 50 }

local VALVE_COLORS: { [string]: Triple } = {
	vermelho = { 172, 44, 34 },
	amarelo = { 206, 164, 44 },
	azul = { 44, 86, 146 },
	verde = { 52, 118, 70 },
}

local Props: { [string]: (b: Builder) -> () } = {}

function Props.registro_valvula(b)
	local pipe = b:wear(b.palette.rust)
	local colorName = (b.prop.data and b.prop.data.color) or "vermelho"
	local paint = VALVE_COLORS[colorName] or VALVE_COLORS.vermelho
	-- cano desce do teto, faz a volta e entra no piso; corpo do registro no meio
	b:cyl(0.8, 2.6, { 0, 1.3, 0.35 }, "CorrodedMetal", pipe)
	b:cyl(1.2, 0.2, { 0, 0.1, 0.35 }, "Metal", b.palette.metalDark, { shadow = false })
	b:box({ 1.1, 1.2, 1.1 }, { 0, 3, 0.35 }, "Metal", b:wear({ 92, 96, 92 }))
	b:cyl(1.16, 0.2, { 0, 2.3, 0.35 }, "Metal", b.palette.metalDark, { shadow = false })
	b:cyl(0.8, 0.8, { 0, 4, 0.35 }, "CorrodedMetal", pipe)
	b:cyl(0.24, 0.7, { 0, 3, -0.4 }, "Metal", b.palette.metal, { axis = "z" })
	-- volante: aro em oito segmentos + dois raios, girando em torno do mesmo eixo
	local radius, turn = 0.86, Vector3.new(0, 0, 340)
	for index = 0, 7 do
		local angle = index * 45
		local r = math.rad(angle)
		local segment = b:box({ 0.74, 0.17, 0.17 }, { -math.sin(r) * radius, 3 + math.cos(r) * radius, -0.72 }, "Metal", paint, {
			rot = { 0, 0, angle },
			name = "Volante",
			query = true,
			shadow = false,
		})
		segment:SetAttribute("Turn", turn)
		segment:SetAttribute("Pivot", Vector3.new(0, -radius, 0))
		segment:SetAttribute("Time", 1.6)
	end
	for index = 0, 1 do
		local spoke = b:box(
			{ radius * 2, 0.12, 0.1 },
			{ 0, 3, -0.72 },
			"Metal",
			paint,
			{ rot = { 0, 0, index * 90 }, name = "Volante", shadow = false }
		)
		spoke:SetAttribute("Turn", turn)
		spoke:SetAttribute("Time", 1.6)
	end
	local tag = b:box({ 0.9, 0.36, 0.03 }, { 0, 1.7, -0.08 }, "SmoothPlastic", IVORY, { shadow = false })
	b:label(tag, "Front", b.prop.text or "REGISTRO", { font = "Oswald", color = INK, maxDistance = 26 })
	b.model:SetAttribute("Active", false)
	b.model:SetAttribute("Cor", colorName)
	b:tag("Mecanismo")
	b:collider({ 1.4, 4.4, 1.6 })
end

function Props.trilho_vagonete(b)
	for index = 0, 5 do
		b:box(
			{ 3, 0.14, 0.5 },
			{ b.rng:range(-0.08, 0.08), 0.07, -4.4 + index * 1.76 },
			"WoodPlanks",
			b:wear({ 82, 62, 46 }, 0.2),
			{ rot = { 0, b.rng:range(-3, 3), 0 }, shadow = false }
		)
	end
	for _, x in { -1, 1 } do
		b:box({ 0.3, 0.05, 10 }, { x, 0.16, 0 }, "CorrodedMetal", b.palette.rust, { shadow = false })
		b:box({ 0.14, 0.16, 10 }, { x, 0.25, 0 }, "Metal", b:wear({ 112, 92, 78 }), { shadow = false })
	end
end

function Props.vagonete(b)
	local iron = b:wear({ 108, 78, 58 })
	b:box({ 2.6, 0.24, 4 }, { 0, 1, 0 }, "CorrodedMetal", iron)
	b:box({ 0.16, 2, 4.2 }, { -1.3, 2.3, 0 }, "CorrodedMetal", b:wear(iron), { rot = { 0, 0, 7 } })
	b:box({ 0.16, 2, 4.2 }, { 1.3, 2.3, 0 }, "CorrodedMetal", b:wear(iron), { rot = { 0, 0, -7 } })
	b:box({ 2.7, 2, 0.16 }, { 0, 2.3, -2 }, "CorrodedMetal", b:wear(iron))
	b:box({ 2.7, 2, 0.16 }, { 0, 2.3, 2 }, "CorrodedMetal", b:wear(iron))
	for _, x in { -1, 1 } do
		for _, z in { -1.3, 1.3 } do
			b:cyl(0.96, 0.24, { x, 0.48, z }, "Metal", b.palette.metalDark, { axis = "x" })
		end
	end
	b:ball({ 2.3, 1.2, 3.6 }, { 0, 2.9, 0 }, "Ground", b:wear(EARTH))
	b:box({ 0.7, 0.5, 0.6 }, { 0.4, 3.3, -0.6 }, "Slate", b:wear({ 92, 82, 74 }), { rot = { 20, 30, 10 } })
	b:box({ 0.5, 0.3, 0.3 }, { 0, 0.9, -2.15 }, "Metal", b.palette.metal, { shadow = false })
	b:collider()
end

function Props.escora_madeira(b)
	local wood = b:wear({ 122, 90, 58 }, 0.2)
	b:box({ 0.76, 10.2, 0.76 }, { 0, 5.2, 0 }, "Wood", wood, { rot = { 0, b.rng:range(-5, 5), 0 } })
	b:box({ 1, 0.2, 1 }, { 0, 0.1, 0 }, "WoodPlanks", b:wear(wood))
	b:box({ 1, 0.24, 0.96 }, { 0, 10.26, 0 }, "WoodPlanks", b:wear(wood), { shadow = false })
	b:box({ 0.82, 0.16, 0.82 }, { 0, 7.2, 0 }, "Metal", b.palette.rust, { shadow = false })
	-- riscos de contagem a faca
	for index = 0, 3 do
		b:box({ 0.03, 0.42, 0.02 }, { -0.2 + index * 0.1, 4.6, -0.4 }, "Wood", { 176, 146, 104 }, { shadow = false })
	end
	b:collider({ 0.8, 10.4, 0.8 })
end

function Props.viga_madeira(b)
	local wood = b:wear({ 112, 82, 54 }, 0.2)
	b:box({ 10, 0.8, 0.8 }, { 0, 0.55, 0 }, "Wood", wood, { rot = { 0, 0, b.rng:range(-0.8, 0.8) } })
	b:box({ 9.6, 0.14, 1 }, { 0, 1, 0 }, "WoodPlanks", b:wear(wood), { shadow = false })
	for _, x in { -3.9, 3.9 } do
		b:box({ 0.2, 0.9, 0.86 }, { x, 0.56, 0 }, "Metal", b.palette.rust, { shadow = false })
	end
	b:box({ 0.04, 0.5, 0.6 }, { 1.2, 0.5, -0.12 }, "Wood", { 60, 44, 32 }, { rot = { 0, 0, 34 }, shadow = false })
end

function Props.tanque_agua(b)
	local paint = b:wear({ 88, 104, 104 })
	b:cyl(5.8, 6.4, { 0, 4.4, 0 }, "CorrodedMetal", paint)
	for _, y in { 1.4, 4.4, 7.4 } do
		b:cyl(6, 0.24, { 0, y, 0 }, "Metal", b:wear(paint), { shadow = false })
	end
	b:cyl(3.4, 0.5, { 0, 7.8, 0 }, "Metal", b:wear(paint))
	b:cyl(1.2, 0.3, { 0.6, 8.2, 0.4 }, "Metal", b.palette.metalDark, { shadow = false })
	for _, x in { -1.8, 1.8 } do
		b:box({ 0.7, 1.3, 4.6 }, { x, 0.65, 0 }, "Concrete", b:wear({ 118, 112, 104 }))
	end
	-- escada de marinheiro
	for _, x in { -0.5, 0.5 } do
		b:box({ 0.1, 6, 0.1 }, { x, 4.2, -2.94 }, "Metal", b.palette.metal, { shadow = false })
	end
	for index = 0, 4 do
		b:box({ 1, 0.08, 0.08 }, { 0, 1.8 + index * 1.15, -2.95 }, "Metal", b.palette.metal, { shadow = false })
	end
	b:box({ 0.5, 3.4, 0.05 }, { 1.7, 2.9, -2.42 }, "CorrodedMetal", b.palette.rust, { rot = { 0, -36, 0 }, shadow = false })
	b:collider({ 5.4, 8.2, 5.4 })
end

-- cano de concreto deitado: anel de oito placas, dá para se enfiar dentro
local function concreteRing(b: Builder, radius: number, length: number, center: Triple, color: Triple)
	local side = radius * 0.83
	for index = 0, 7 do
		local angle = index * 45
		local r = math.rad(angle)
		b:box(
			{ side, 0.3, length },
			{ center[1] - math.sin(r) * (radius - 0.15), center[2] + math.cos(r) * (radius - 0.15), center[3] },
			"Concrete",
			b:wear(color, 0.08),
			{
				rot = { 0, 0, angle },
				shadow = index % 2 == 0,
			}
		)
	end
end

function Props.manilha(b)
	concreteRing(b, 1.72, 4.3, { 0, 1.76, 0 }, { 140, 134, 122 })
	b:box({ 1.7, 0.06, 4 }, { 0, 0.36, 0 }, "Ground", EARTH, { shadow = false })
	b:box({ 0.5, 0.3, 0.7 }, { 1.4, 0.15, -1.5 }, "Wood", b:wear({ 112, 82, 54 }))
	b:box({ 0.5, 0.3, 0.7 }, { -1.4, 0.15, 1.4 }, "Wood", b:wear({ 112, 82, 54 }))
	b:collider()
end

function Props.pilha_manilhas(b)
	local color: Triple = { 146, 138, 124 }
	-- duas embaixo, uma em cima; miolo escuro em vez de anel, porque ninguém entra
	for index, at in { { -1.75, 1.7 }, { 1.75, 1.7 }, { 0, 4.72 } } do
		b:cyl(3.3, 4.3, { at[1], at[2], if index == 3 then 0.05 else 0 }, "Concrete", b:wear(color, 0.12), { axis = "z" })
		b:cyl(2.6, 0.04, { at[1], at[2], -2.17 }, "SmoothPlastic", { 18, 16, 15 }, { axis = "z", shadow = false })
		b:cyl(2.6, 0.04, { at[1], at[2], 2.2 }, "SmoothPlastic", { 18, 16, 15 }, { axis = "z", shadow = false })
	end
	for _, x in { -3.5, 3.5 } do
		b:wedge({ 1, 0.6, 0.36 }, { x, 0.3, 0 }, "Wood", b:wear({ 112, 82, 54 }), { rot = { 0, if x > 0 then 90 else -90, 0 } })
	end
	b:collider({ 7, 6.4, 4.3 })
end

function Props.bomba_agua(b)
	local paint = b:wear({ 54, 84, 104 })
	b:box({ 4.4, 0.4, 2.2 }, { 0, 0.2, 0 }, "Concrete", b:wear({ 122, 116, 106 }))
	b:cyl(1.7, 1.9, { 1, 1.5, 0 }, "Metal", paint, { axis = "x" })
	for index = 0, 2 do
		b:cyl(1.84, 0.1, { 0.5 + index * 0.45, 1.5, 0 }, "Metal", b:wear(paint), { axis = "x", shadow = false })
	end
	b:cyl(0.3, 0.8, { -0.2, 1.5, 0 }, "Metal", b.palette.metal, { axis = "x" })
	b:cyl(2, 0.8, { -1, 1.5, 0 }, "CorrodedMetal", b:wear({ 74, 92, 88 }), { axis = "x" })
	b:cyl(0.7, 1.4, { -1, 2.7, 0 }, "CorrodedMetal", b:wear(b.palette.rust))
	b:cyl(0.7, 0.9, { -1.75, 1.5, 0 }, "CorrodedMetal", b:wear(b.palette.rust), { axis = "x" })
	b:cyl(0.6, 0.06, { 0.9, 2.5, -0.5 }, "SmoothPlastic", IVORY, { axis = "z", shadow = false })
	b:cyl(0.12, 0.4, { 0.9, 2.3, -0.4 }, "Metal", b.palette.brass, { shadow = false })
	b:box({ 1.4, 0.02, 0.9 }, { -1.2, 0.42, -0.6 }, "Glass", WATER, { transparency = 0.3, reflectance = 0.12, shadow = false })
	b:collider()
end

local function pool(b: Builder, w: number, d: number)
	local concrete = b:wear({ 118, 114, 104 })
	b:box({ w, 1.6, 0.7 }, { 0, 0.8, -d / 2 + 0.35 }, "Concrete", b:wear(concrete))
	b:box({ w, 1.6, 0.7 }, { 0, 0.8, d / 2 - 0.35 }, "Concrete", b:wear(concrete))
	b:box({ 0.7, 1.6, d - 1.4 }, { -w / 2 + 0.35, 0.8, 0 }, "Concrete", b:wear(concrete))
	b:box({ 0.7, 1.6, d - 1.4 }, { w / 2 - 0.35, 0.8, 0 }, "Concrete", b:wear(concrete))
	b:box({ w - 1.4, 0.1, d - 1.4 }, { 0, 0.06, 0 }, "Slate", { 20, 24, 24 }, { shadow = false })
	b:box(
		{ w - 1.4, 0.06, d - 1.4 },
		{ 0, 1.12, 0 },
		"Glass",
		WATER,
		{ transparency = 0.18, reflectance = 0.22, shadow = false, name = "Agua" }
	)
	-- a linha de limo mostra que a água já esteve mais alta
	b:box({ w - 1.38, 0.22, 0.04 }, { 0, 1.42, d / 2 - 0.71 }, "Grass", { 60, 72, 48 }, { shadow = false })
	-- um sapato boiando
	b:ball({ 0.4, 0.26, 0.8 }, { w * 0.18, 1.2, -d * 0.12 }, "Leather", { 46, 34, 28 }, { rot = { 0, 38, 8 }, shadow = false })
	b:collider()
end

function Props.reservatorio(b)
	pool(b, 12, 9)
end

function Props.reservatorio_menor(b)
	pool(b, 9, 7)
end

function Props.poca_dagua(b)
	b:cyl(3.4, 0.03, { -0.4, 0.02, 0 }, "Glass", WATER, { transparency = 0.3, reflectance = 0.2, shadow = false })
	b:cyl(2.2, 0.03, { 1.1, 0.025, 0.5 }, "Glass", WATER, { transparency = 0.3, reflectance = 0.2, shadow = false })
	b:cyl(1.2, 0.03, { 0.8, 0.03, -1 }, "Glass", WATER, { transparency = 0.3, reflectance = 0.2, shadow = false })
end

function Props.palete_caixas(b)
	for index = 0, 2 do
		b:box({ 4.2, 0.14, 1.1 }, { 0, 0.42, -1.4 + index * 1.4 }, "WoodPlanks", b:wear({ 128, 100, 66 }, 0.18))
		b:box({ 0.4, 0.34, 3.9 }, { -1.8 + index * 1.8, 0.18, 0 }, "Wood", b:wear({ 112, 86, 58 }))
	end
	local stencil = b.prop.text or "INSTITUTO NONADA"
	local first = b:box({ 2, 1.7, 1.8 }, { -0.95, 1.36, -0.85 }, "WoodPlanks", b:wear({ 146, 112, 72 }))
	b:label(first, "Front", stencil, { font = "Oswald", color = INK, maxDistance = 30 })
	b:box({ 1.7, 1.5, 1.7 }, { 1, 1.26, -0.9 }, "WoodPlanks", b:wear({ 136, 102, 66 }))
	b:box({ 3.7, 1.9, 1.7 }, { 0, 1.46, 0.95 }, "WoodPlanks", b:wear({ 124, 94, 62 }))
	b:box({ 1.8, 1.5, 1.6 }, { -0.3, 3.18, 0.9 }, "WoodPlanks", b:wear({ 146, 112, 72 }), { rot = { 0, 9, 0 } })
	-- lona por cima da pilha de trás
	b:box({ 1.9, 0.08, 1.9 }, { 0.95, 2.48, 0.95 }, "Fabric", b:wear({ 88, 96, 72 }), { shadow = false })
	b:box({ 0.06, 1.2, 1.9 }, { 1.9, 1.9, 0.95 }, "Fabric", b:wear({ 88, 96, 72 }), { shadow = false })
	b:collider()
end

function Props.engradado(b)
	local wood = b:wear({ 142, 110, 72 }, 0.16)
	b:box({ 2.8, 2.1, 2.2 }, { 0, 1.1, 0 }, "WoodPlanks", wood)
	for _, x in { -1.36, 1.36 } do
		b:box({ 0.28, 2.3, 2.36 }, { x, 1.15, 0 }, "Wood", b:wear(wood))
	end
	b:box({ 2.5, 0.28, 0.08 }, { 0, 0.3, -1.14 }, "Wood", b:wear(wood), { shadow = false })
	b:box({ 2.5, 0.28, 0.08 }, { 0, 2, -1.14 }, "Wood", b:wear(wood), { shadow = false })
	b:box({ 2.6, 0.24, 0.06 }, { 0, 1.15, -1.13 }, "Wood", b:wear(wood), { rot = { 0, 0, 32 }, shadow = false })
	b:box({ 1.7, 0.02, 1.4 }, { 0, 2.24, 0 }, "Fabric", { 112, 102, 80 }, { rot = { 0, 6, 0 }, shadow = false })
	b:collider()
end

-- oito ganchos, sete capacetes
function Props.cabide_capacetes(b)
	b:box({ 4.6, 0.36, 0.14 }, { 0, 1.4, 0.3 }, "Wood", b:wear({ 112, 82, 54 }))
	local missing = b.rng:int(2, 7)
	for index = 1, 8 do
		local x = -2.3 + index * 0.51
		b:box({ 0.06, 0.06, 0.24 }, { x, 1.36, 0.14 }, "Metal", b.palette.metal, { shadow = false })
		if index ~= missing then
			b:ball({ 0.48, 0.62, 0.42 }, { x, 1.06, 0.02 }, "SmoothPlastic", b:wear({ 186, 146, 50 }, 0.2), { shadow = false })
		end
	end
	local sign = b:box({ 1.8, 0.24, 0.03 }, { 0, 1.68, 0.24 }, "SmoothPlastic", IVORY, { shadow = false })
	b:label(sign, "Front", b.prop.text or "TURMA DO POÇO: 8", { font = "Oswald", color = INK, maxDistance = 28 })
end

function Props.entulho(b)
	b:ball({ 4.2, 1.7, 3.2 }, { 0, 0.5, 0 }, "Ground", b:wear(EARTH))
	for index = 0, 5 do
		local angle = math.rad(index * 60 + b.rng:range(-18, 18))
		local size = b.rng:range(0.6, 1.1)
		b:box(
			{ size, size * 0.7, size * 0.8 },
			{ math.cos(angle) * 1.3, 0.5 + (index % 2) * 0.4, math.sin(angle) * 0.95 },
			if index % 3 == 0 then "Brick" else "Slate",
			b:wear({ 112, 92, 78 }, 0.22),
			{
				rot = { b.rng:range(-20, 20), index * 40, b.rng:range(-20, 20) },
			}
		)
	end
	b:box({ 3, 0.2, 0.36 }, { 0.2, 1.3, 0.2 }, "Wood", b:wear({ 112, 82, 54 }), { rot = { 0, 24, 14 } })
	b:collider({ 3.8, 1.5, 2.8 })
end

function Props.regua_nivel(b)
	local face = b:box({ 0.8, 6, 0.1 }, { 0, 3, 0.04 }, "SmoothPlastic", b:wear(IVORY))
	for index = 0, 5 do
		b:box({ if index % 2 == 0 then 0.6 else 0.36, 0.1, 0.02 }, { 0.08, 0.5 + index, -0.03 }, "SmoothPlastic", INK, { shadow = false })
	end
	b:label(face, "Front", b.prop.text or "5\n\n4\n\n3\n\n2\n\n1", { font = "Oswald", color = INK, maxDistance = 40, alignX = "Left" })
	b:box({ 0.84, 1.3, 0.02 }, { 0, 0.66, -0.045 }, "Grass", { 60, 72, 48 }, { transparency = 0.35, shadow = false })
end

return Props
