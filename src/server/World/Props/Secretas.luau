--!strict
-- As salas que não constam na planta.
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Kitbash = require(Shared.Models.Kitbash)
local Kit = require(script.Parent.Parent.PropKit)
type B = Kitbash.Builder
local INK, IVORY, RED, QUIET = Kit.INK, Kit.IVORY, Kit.RED, Kit.QUIET
local JACARANDA = { 86, 48, 34 }
local Props: { [string]: (b: B) -> () } = {}

function Props.cama_arrumada(b)
	b:collider({ 2.8, 2, 6 })
	local enamel = b.palette.enamel
	for _, z in { -2.9, 2.9 } do
		local tall = if z > 0 then 3.2 else 2.4
		for _, x in { -1.3, 1.3 } do
			b:cyl(0.14, tall, { x, tall / 2, z }, "Metal", enamel)
		end
		b:cyl(0.12, 2.6, { 0, tall - 0.08, z }, "Metal", enamel, { axis = "x", shadow = false })
	end
	b:box({ 2.6, 0.5, 5.7 }, { 0, 1.62, 0 }, "Fabric", Kit.LINEN)
	b:box({ 2.66, 0.14, 3.8 }, { 0, 1.9, -0.9 }, "Fabric", Kit.BLANKET, QUIET)
	b:box({ 1.9, 0.3, 0.9 }, { 0, 1.98, 2.2 }, "Fabric", IVORY, QUIET)
	local tag = b:box({ 0.9, 0.5, 0.04 }, { 0, 2.15, -3 }, "SmoothPlastic", IVORY, QUIET)
	b:label(tag, "Front", b.prop.text or "", { font = "SpecialElite", maxDistance = 20 }).Name = "Nome"
	if b.prop.data and b.prop.data.sua then
		-- a sua está morna: o travesseiro tem o afundado de uma cabeça
		b:ball({ 0.8, 0.1, 0.6 }, { 0, 2.13, 2.15 }, "Fabric", { 190, 184, 164 }, QUIET)
	end
end
function Props.mesa_jantar(b)
	b:collider()
	b:box({ 8, 0.2, 4 }, { 0, 2.5, 0 }, "Wood", JACARANDA)
	b:box({ 7.4, 0.05, 3.5 }, { 0, 2.62, 0 }, "Fabric", { 214, 206, 180 }, QUIET)
	b:box({ 7.2, 0.4, 3.2 }, { 0, 2.2, 0 }, "Wood", JACARANDA, QUIET)
	Kit.legs(b, 7.4, 3.4, 2.3, 0.34, "Wood", JACARANDA)
end
function Props.cadeira_jantar(b)
	b:collider({ 1.6, 1.7, 1.6 })
	b:box({ 1.6, 0.22, 1.6 }, { 0, 1.62, 0 }, "Fabric", { 122, 58, 48 })
	Kit.legs(b, 1.55, 1.55, 1.55, 0.18, "Wood", JACARANDA)
	for _, x in { -0.7, 0.7 } do
		b:box({ 0.16, 2, 0.16 }, { x, 2.6, 0.72 }, "Wood", JACARANDA, QUIET)
	end
	for _, y in { 2.5, 3.3 } do
		b:box({ 1.4, 0.34, 0.12 }, { 0, y, 0.72 }, "Wood", JACARANDA, QUIET)
	end
end
function Props.jogo_jantar(b)
	-- seis pratos; o sexto está limpo e virado para baixo
	for index = 0, 5 do
		local x = -2.4 + (index % 3) * 2.4
		local z = if index < 3 then -1.15 else 1.15
		local sixth = index == 4
		b:cyl(1, 0.08, { x, 0.04, z }, "Marble", { 222, 218, 204 }, QUIET)
		b:cyl(
			0.6,
			if sixth then 0.14 else 0.05,
			{ x, 0.1, z },
			if sixth then "Marble" else "SmoothPlastic",
			if sixth then { 222, 218, 204 } else { 168, 140, 96 },
			QUIET
		)
		for _, side in { -0.66, 0.66 } do
			b:box({ 0.08, 0.03, 0.8 }, { x + side, 0.03, z }, "Metal", b.palette.metal, QUIET)
		end
		b:cyl(0.3, 0.5, { x + 0.7, 0.25, z * 0.45 }, "Glass", b.palette.glass, { transparency = 0.45, shadow = false })
	end
	b:cyl(1.1, 0.6, { 0, 0.3, 0 }, "Metal", b:wear({ 116, 120, 118 }), QUIET) -- a panela de arroz
	b:cyl(1.2, 0.08, { 0, 0.64, 0 }, "Metal", b.palette.metal, QUIET)
	b:ball({ 0.2, 0.18, 0.2 }, { 0, 0.76, 0 }, "SmoothPlastic", INK, QUIET)
end
function Props.televisor_pe(b)
	b:collider()
	b:box({ 3.2, 2.5, 1.7 }, { 0, 2.95, 0.1 }, "Wood", JACARANDA)
	local screen = b:box({ 2.1, 1.8, 0.1 }, { -0.35, 3, -0.8 }, "SmoothPlastic", { 176, 190, 196 }, { neon = true, shadow = false })
	b:light(screen, "SurfaceLight", { face = "Front", brightness = 0.9, range = 13, angle = 110, color = { 172, 196, 214 } })
	for index = 0, 1 do
		b:cyl(0.34, 0.12, { 1.15, 3.5 - index * 0.55, -0.8 }, "SmoothPlastic", IVORY, { axis = "z", shadow = false })
	end
	Kit.legs(b, 2.8, 1.4, 1.7, 0.18, "Wood", JACARANDA)
	b:cyl(0.05, 1.5, { -0.3, 4.5, 0.3 }, "Metal", b.palette.metal, { rot = { 0, 0, 62 }, shadow = false })
	b:cyl(0.05, 1.5, { 0.3, 4.5, 0.3 }, "Metal", b.palette.metal, { rot = { 0, 0, -62 }, shadow = false })
end
function Props.cristaleira(b)
	b:collider()
	Kit.carcass(b, 4.6, 6.8, 1.6, "Wood", JACARANDA)
	b:box({ 4.4, 2.7, 1.3 }, { 0, 1.5, 0 }, "Wood", JACARANDA)
	for _, x in { -1.1, 1.1 } do
		b:box({ 2, 2.3, 0.06 }, { x, 1.5, -0.7 }, "Wood", { 106, 62, 42 }, QUIET)
	end
	Kit.shelves(b, 4.3, 1.3, { 3.05, 4.3, 5.5 }, "Wood", JACARANDA)
	for _, y in { 4.35, 5.55 } do
		for index = 0, 5 do
			b:cyl(0.36, 0.55, { -1.7 + index * 0.68, y + 0.28, 0.1 }, "Glass", { 206, 214, 206 }, { transparency = 0.4, shadow = false })
		end
	end
	b:box({ 2.1, 3.3, 0.05 }, { 1.1, 4.9, -0.76 }, "Glass", b.palette.glass, { transparency = 0.75, shadow = false })
end
function Props.abajur_pe(b)
	b:collider({ 0.9, 5.8, 0.9 })
	b:cyl(1.3, 0.2, { 0, 0.1, 0 }, "Wood", JACARANDA, QUIET)
	b:cyl(0.16, 4.6, { 0, 2.5, 0 }, "Wood", JACARANDA)
	b:cyl(1.7, 1.2, { 0, 5.3, 0 }, "Fabric", { 226, 190, 128 }, { transparency = 0.12 })
	b:ball({ 0.5, 0.6, 0.5 }, { 0, 5.2, 0 }, "SmoothPlastic", { 255, 222, 160 }, { neon = true, shadow = false })
end
function Props.janela_falsa(b)
	-- uma manhã pintada, com lâmpada atrás. a cortina é de verdade
	local sky = b:box({ 3.4, 3.8, 0.05 }, { 0, 2.2, 0.1 }, "SmoothPlastic", { 176, 204, 214 }, { neon = true, shadow = false })
	b:light(sky, "SurfaceLight", { face = "Front", brightness = 0.8, range = 11, angle = 110, color = { 232, 222, 190 } })
	b:box({ 3.4, 1.1, 0.04 }, { 0, 0.9, 0.06 }, "SmoothPlastic", { 104, 138, 92 }, QUIET)
	b:ball({ 0.8, 0.8, 0.04 }, { 0.9, 3.3, 0.05 }, "SmoothPlastic", { 246, 226, 150 }, QUIET)
	for _, x in { -1.75, 0, 1.75 } do
		b:box({ 0.18, 4.1, 0.18 }, { x, 2.2, 0 }, "Wood", IVORY, QUIET)
	end
	for _, y in { 0.2, 2.2, 4.2 } do
		b:box({ 3.7, 0.18, 0.18 }, { 0, y, 0 }, "Wood", IVORY, QUIET)
	end
	for _, side in { -1, 1 } do
		b:box({ 1, 4.2, 0.12 }, { side * 1.6, 2.2, -0.12 }, "Fabric", { 214, 178, 142 }, { rot = { 0, side * 12, 0 }, shadow = false })
	end
end

-- ===== o outro Depósito 9 =====
function Props.mesa_mapa_velha(b)
	b:collider()
	b:box({ 7, 0.24, 4.4 }, { 0, 2.85, 0 }, "WoodPlanks", b:wear({ 88, 70, 50 }))
	Kit.legs(b, 6.6, 4, 2.7, 0.34, "Wood", { 70, 54, 38 })
	b:box({ 5.6, 0.03, 3.4 }, { 0, 2.99, 0 }, "SmoothPlastic", { 176, 158, 118 }, { rot = { 0, 3, 0 }, shadow = false })
	for index = 0, 2 do
		b:cyl(0.08, 0.5, { -1.6 + index * 1.7, 3.2, math.sin(index * 2) }, "SmoothPlastic", RED, QUIET)
	end
	b:cyl(0.5, 0.6, { 2.7, 3.3, 1.2 }, "SmoothPlastic", { 188, 184, 168 }, QUIET)
	b:ball({ 0.5, 0.05, 0.5 }, { 2.1, 3.02, 1.3 }, "SmoothPlastic", { 92, 62, 40 }, { transparency = 0.4, shadow = false })
end
function Props.balcao_velho(b)
	b:collider({ 8, 3.4, 2.4 })
	b:box({ 8, 3.2, 2.2 }, { 0, 1.6, 0.1 }, "WoodPlanks", b:wear({ 84, 72, 56 }))
	b:box({ 8, 0.2, 2.4 }, { 0, 3.3, 0 }, "Wood", { 66, 52, 40 })
	-- o guichê da Curadoria: persiana abaixada, fresta escura
	b:box({ 8, 3.4, 0.3 }, { 0, 5.2, 0.7 }, "Wood", b:wear({ 84, 72, 56 }))
	b:box({ 3.4, 2, 0.1 }, { 0, 5, 0.5 }, "Metal", b:wear({ 128, 124, 108 }), QUIET)
	b:box({ 3.4, 0.24, 0.12 }, { 0, 3.9, 0.48 }, "Neon", { 0, 0, 0 }, QUIET)
	local plate = b:box({ 3, 0.6, 0.05 }, { 0, 6.4, 0.52 }, "SmoothPlastic", IVORY, QUIET)
	b:label(plate, "Front", b.prop.text or "RECEBIMENTO", { transparency = 0.35 })
end
function Props.armarios_equipe(b)
	b:collider()
	for index = 0, 5 do
		local x = -3.75 + index * 1.5
		local open = index == 5
		b:box({ 1.46, 7, 1.6 }, { x, 3.5, 0.1 }, "Metal", b:wear({ 96, 108, 100 }, 0.2))
		if open then
			b:box({ 1.3, 6.4, 0.08 }, { x + 0.9, 3.5, -1.25 }, "Metal", b:wear({ 96, 108, 100 }), { rot = { 0, -70, 0 } })
			b:box({ 1.2, 6.2, 0.05 }, { x, 3.5, -0.72 }, "Neon", { 4, 4, 4 }, QUIET)
		else
			b:box({ 1.3, 6.4, 0.08 }, { x, 3.5, -0.74 }, "Metal", b:wear({ 104, 116, 108 }), QUIET)
			b:box({ 0.7, 0.3, 0.04 }, { x, 5.6, -0.8 }, "SmoothPlastic", IVORY, QUIET)
		end
		b:box({ 0.12, 0.4, 0.12 }, { x + 0.45, 3.6, -0.82 }, "Metal", b.palette.brass, QUIET)
	end
end
function Props.quadro_equipe(b)
	b:box({ 5, 4, 0.16 }, { 0, 2, 0.06 }, "Wood", { 70, 54, 38 })
	local sheet = b:box({ 4.6, 3.6, 0.06 }, { 0, 2, -0.04 }, "SmoothPlastic", { 196, 184, 148 }, QUIET)
	b:label(sheet, "Front", b.prop.text or "EQUIPE", { font = "SpecialElite", size = 26, maxDistance = 45 }).Name = "Equipe"
end
function Props.trilho_parede(b)
	for index = 0, 5 do
		b:box({ 4, 0.16, 0.6 }, { 0, 0.08, -3.9 + index * 1.55 }, "Wood", b:wear({ 70, 54, 38 }, 0.2), QUIET)
	end
	for _, x in { -1.3, 1.3 } do
		b:box({ 0.2, 0.22, 9 }, { x, 0.28, 0 }, "Metal", b.palette.rust, QUIET)
	end
end

-- ===== maquete =====
function Props.maquete_base(b)
	b:collider()
	b:box({ 10, 0.3, 8 }, { 0, 2.7, 0 }, "Wood", { 122, 92, 60 })
	b:box({ 9.4, 0.06, 7.4 }, { 0, 2.87, 0 }, "SmoothPlastic", { 168, 160, 136 }, QUIET)
	b:box({ 8.6, 2.4, 6.6 }, { 0, 1.3, 0 }, "Wood", { 84, 62, 44 })
	for _, z in { -4, 4 } do
		b:box({ 10, 0.4, 0.14 }, { 0, 2.8, z }, "Metal", b.palette.brass, QUIET)
	end
end
function Props.bancada_modelista(b)
	b:collider({ 5.4, 2.9, 2.2 })
	b:box({ 5.4, 0.24, 2.2 }, { 0, 2.8, 0 }, "Wood", b:wear(b.palette.wood))
	Kit.legs(b, 5, 1.9, 2.7, 0.28, "Wood", b.palette.woodDark)
	b:box({ 4.6, 0.12, 1.6 }, { 0, 0.8, 0 }, "Wood", b.palette.wood, QUIET)
	-- bonecos por terminar; um deles tem as mãos em concha ao lado da cabeça
	for index = 0, 3 do
		b:cyl(0.16, 0.36, { -0.6 + index * 0.36, 3.1, 0.6 }, "Wood", { 196, 160, 112 }, QUIET)
		b:ball({ 0.15, 0.16, 0.15 }, { -0.6 + index * 0.36, 3.36, 0.6 }, "Wood", { 196, 160, 112 }, QUIET)
	end
	b:box({ 0.8, 0.2, 0.14 }, { 1.9, 3.02, -0.4 }, "Metal", b.palette.metal, { rot = { 0, 24, 0 }, shadow = false })
	b:ball({ 0.9, 0.06, 0.6 }, { 0.8, 2.95, 0 }, "Sand", { 206, 172, 122 }, QUIET)
	b:box({ 0.5, 0.5, 0.5 }, { -2.3, 3.18, 0.5 }, "Wood", { 38, 30, 28 }, QUIET) -- a madeira que ele não tem
end
function Props.planta_parede(b)
	local sheet = b:box({ 6, 4, 0.05 }, { 0, 2, 0.05 }, "SmoothPlastic", { 44, 66, 104 }, QUIET)
	local line = { 196, 210, 222 }
	for _, r in
		{
			{ 0, 3.6, 5.4, 0.04 },
			{ 0, 0.4, 5.4, 0.04 },
			{ -2.7, 2, 0.04, 3.2 },
			{ 2.7, 2, 0.04, 3.2 },
			{ -0.6, 2, 0.04, 3.2 },
			{ 1, 2.9, 0.04, 1.4 },
			{ 1, 2.2, 3.4, 0.04 },
			{ -1.65, 1.6, 2.1, 0.04 },
		}
	do
		b:box({ r[3], r[4], 0.03 }, { r[1], r[2], 0.01 }, "SmoothPlastic", line, QUIET)
	end
	-- um cômodo que não existe, riscado em vermelho
	for _, r in { { 1.9, 1.7, 1.1, 0.06 }, { 1.9, 0.8, 1.1, 0.06 }, { 1.35, 1.25, 0.06, 0.9 }, { 2.45, 1.25, 0.06, 0.9 } } do
		b:box({ r[3], r[4], 0.03 }, { r[1], r[2], 0 }, "SmoothPlastic", RED, { rot = { 0, 0, 2 }, shadow = false })
	end
	local _ = sheet
end

-- ===== o Vão =====
function Props.abismo(b)
	local data = b.prop.data or {}
	local w, d = data.w or 4, data.d or 4
	-- sem luz, sem textura: preto que não reage a lanterna. a barreira impede a queda
	b:box({ w, 0.06, d }, { 0, 0.05, 0 }, "Neon", { 0, 0, 0 }, QUIET)
	b:collider({ w, 7, d })
end
function Props.guarda_corpo_vao(b)
	b:collider()
	for _, x in { -2.4, 0, 2.4 } do
		b:cyl(0.18, 3.3, { x, 1.65, 0 }, "Metal", b.palette.rust)
	end
	b:cyl(0.12, 5, { 0, 3.2, 0 }, "Fabric", { 150, 128, 92 }, { axis = "x", shadow = false })
	b:cyl(0.12, 5, { 0, 1.8, 0 }, "Fabric", { 150, 128, 92 }, { axis = "x", rot = { 0, 0, 2 }, shadow = false })
end
function Props.pedestal_vazio(b)
	b:collider()
	b:box({ 2.4, 0.5, 2.4 }, { 0, 0.25, 0 }, "Slate", { 62, 58, 54 })
	b:cyl(1.3, 2.4, { 0, 1.6, 0 }, "Slate", b:wear({ 78, 72, 66 }))
	b:cyl(2.2, 0.5, { 0, 3.05, 0 }, "Slate", { 62, 58, 54 })
	-- a marca de uma mão, funda, esperando
	b:ball({ 0.7, 0.06, 0.8 }, { 0, 3.3, 0.1 }, "Neon", { 0, 0, 0 }, QUIET)
	for index = 0, 3 do
		b:box(
			{ 0.12, 0.04, 0.5 },
			{ -0.24 + index * 0.16, 3.31, -0.45 },
			"Neon",
			{ 0, 0, 0 },
			{ rot = { 0, 9 - index * 6, 0 }, shadow = false }
		)
	end
end
return Props
