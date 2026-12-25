--!strict
-- Contenção e triagem de objetos.
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Kitbash = require(Shared.Models.Kitbash)
local Kit = require(script.Parent.Parent.PropKit)
type B = Kitbash.Builder
local INK, IVORY, RED, QUIET = Kit.INK, Kit.IVORY, Kit.RED, Kit.QUIET
local STEEL = { 108, 112, 108 }
local HAZARD = { 198, 156, 44 }
local Props: { [string]: (b: B) -> () } = {}

local function catre(b: B, x: number, z: number, state: string?)
	b:box({ 2.6, 0.2, 6 }, { x, 1.2, z }, "Metal", STEEL)
	b:box({ 2.5, 0.35, 5.8 }, { x, 1.45, z }, "Fabric", if state == "arrumada" then Kit.LINEN else b:wear({ 150, 142, 118 }, 0.2))
	if state == "arrumada" then
		b:box({ 2.56, 0.12, 3.4 }, { x, 1.62, z - 0.9 }, "Fabric", Kit.BLANKET, QUIET)
		b:box({ 1.8, 0.28, 0.9 }, { x, 1.74, z + 2.2 }, "Fabric", Kit.BONE, QUIET)
	end
	for _, dz in { -2.4, 2.4 } do
		b:box({ 2.4, 0.16, 0.16 }, { x, 0.75, z + dz }, "Metal", STEEL, { rot = { 0, 0, 12 }, shadow = false })
	end
end
function Props.cela_fechada(b)
	b:collider()
	local wall = b:wear({ 128, 132, 122 })
	-- caixa: fundo, lados, teto; a frente (-Z) é vidro com grade
	b:box({ 8, 10, 0.3 }, { 0, 5, 3.65 }, "Concrete", wall)
	for _, x in { -3.85, 3.85 } do
		b:box({ 0.3, 10, 7.6 }, { x, 5, 0 }, "Concrete", wall)
	end
	b:box({ 8, 0.3, 7.6 }, { 0, 9.85, 0 }, "Concrete", wall, QUIET)
	b:box({ 7.4, 0.06, 7.2 }, { 0, 0.05, 0 }, "Concrete", { 84, 84, 78 }, QUIET)
	b:box({ 7.4, 1.6, 0.4 }, { 0, 0.8, -3.6 }, "Metal", STEEL)
	b:box({ 7.4, 1.8, 0.4 }, { 0, 9, -3.6 }, "Metal", STEEL)
	b:box({ 7.4, 6.5, 0.1 }, { 0, 4.85, -3.55 }, "Glass", { 128, 146, 140 }, { transparency = 0.62, reflectance = 0.1 })
	for _, x in { -3.6, -0.1, 3.6 } do
		b:box({ 0.35, 6.6, 0.3 }, { x, 4.85, -3.6 }, "Metal", STEEL, QUIET)
	end
	local plate = b:box({ 1.5, 0.8, 0.05 }, { -2, 9, -3.83 }, "SmoothPlastic", HAZARD, QUIET)
	b:label(plate, "Front", b.prop.text or "C", { color = INK })
	local data = b.prop.data or {}
	local state = data.state or "vazia"
	local lamp = b:box({ 1.6, 0.12, 0.5 }, { 0, 9.62, 0 }, "SmoothPlastic", { 214, 222, 200 }, { neon = true, shadow = false })
	b:light(lamp, "PointLight", { brightness = 0.55, range = 11, color = { 206, 220, 196 } })
	if state == "cadeira" then
		b:box({ 1.7, 0.16, 1.7 }, { 0.4, 1.7, 1.2 }, "Wood", b.palette.wood)
		b:box({ 1.7, 2, 0.16 }, { 0.4, 2.7, 0.4 }, "Wood", b.palette.wood)
		Kit.legs(b, 1.6, 1.6, 1.6, 0.16, "Wood", b.palette.wood)
	else
		catre(b, 2.2, 0.4, state)
	end
	if state == "ocupada" then
		-- alguém sentado de costas na beira do catre. não se mexe. nunca.
		b:ball({ 1.2, 1.9, 0.95 }, { 1, 2.6, 0.6 }, "Fabric", { 92, 96, 88 })
		b:ball({ 0.85, 0.95, 0.9 }, { 0.95, 3.95, 0.55 }, "Fabric", { 58, 48, 42 })
		b:box({ 0.9, 0.4, 1 }, { 0.7, 1.75, 0.6 }, "Fabric", { 66, 66, 62 })
	elseif state == "maos" then
		for index = 0, 6 do
			local x, y = -3 + index * 0.95, 3 + 2.4 * math.abs(math.sin(index * 1.9))
			b:ball({ 0.45, 0.5, 0.03 }, { x, y, -3.47 }, "SmoothPlastic", { 206, 204, 192 }, { transparency = 0.45, shadow = false })
			for finger = 0, 3 do
				b:box(
					{ 0.08, 0.4, 0.02 },
					{ x - 0.17 + finger * 0.11, y + 0.4, -3.47 },
					"SmoothPlastic",
					{ 206, 204, 192 },
					{ rot = { 0, 0, 9 - finger * 6 }, transparency = 0.45, shadow = false }
				)
			end
		end
	end
end
function Props.frente_cela(b)
	local side = (b.prop.data and b.prop.data.side) or 1
	b:box({ 8, 1.8, 0.4 }, { 0, 9, 0 }, "Metal", STEEL, { collide = true })
	-- metade fixa de vidro, metade aberta: a porta foi forçada para fora
	b:box({ 3.4, 8, 0.12 }, { side * 2.2, 4.1, 0 }, "Glass", { 128, 146, 140 }, { transparency = 0.62, reflectance = 0.1, collide = true })
	for _, x in { side * 3.85, side * 0.4, side * -3.85 } do
		b:box({ 0.3, 8.1, 0.4 }, { x, 4.05, 0 }, "Metal", STEEL, { collide = true })
	end
	b:box({ 3, 7.4, 0.16 }, { side * -3.4, 3.9, -1.3 }, "Metal", b:wear(STEEL, 0.2), { rot = { 0, side * 72, 3 } })
	local plate = b:box({ 1.5, 0.8, 0.05 }, { side * 2, 9, -0.24 }, "SmoothPlastic", HAZARD, QUIET)
	b:label(plate, "Front", b.prop.text or "C", { color = INK })
end
function Props.catre(b)
	b:collider()
	catre(b, 0, 0, b.prop.data and b.prop.data.state)
end
function Props.riscos_parede(b)
	-- contagem em grupos de cinco; o último grupo tem um risco a mais
	for group = 0, 7 do
		local x, y = -1.7 + (group % 4) * 1.05, 2.3 - math.floor(group / 4) * 1.35
		for line = 0, 3 do
			b:box(
				{ 0.045, 0.85, 0.03 },
				{ x + line * 0.17, y, 0 },
				"Slate",
				IVORY,
				{ rot = { 0, 0, 4 * math.sin(group + line) }, shadow = false }
			)
		end
		b:box({ 0.045, 1, 0.03 }, { x + 0.26, y, -0.01 }, "Slate", IVORY, { rot = { 0, 0, 62 }, shadow = false })
	end
	b:box({ 0.045, 0.85, 0.03 }, { 2.15, 0.95, 0 }, "Slate", RED, QUIET)
end
function Props.marcacao_chao(b)
	for index = 0, 9 do
		b:box(
			{ 0.55, 0.03, 0.4 },
			{ -3.6 + index * 0.8, 0.03, -0.85 },
			"SmoothPlastic",
			if index % 2 == 0 then HAZARD else INK,
			{ rot = { 0, 30, 0 }, shadow = false }
		)
	end
	local text = b:box({ 3, 0.02, 1.2 }, { 0, 0.03, 0.2 }, "Concrete", { 90, 90, 86 }, { transparency = 1, shadow = false })
	b:label(text, "Top", b.prop.text or "C", { color = HAZARD, rotation = 180, transparency = 0.25 })
end
function Props.camera_vigilancia(b)
	b:box({ 0.5, 0.5, 0.2 }, { 0, 1.1, 0.7 }, "Metal", b.palette.metalDark, QUIET)
	b:cyl(0.14, 0.8, { 0, 1, 0.4 }, "Metal", b.palette.metalDark, { axis = "z", shadow = false })
	b:box({ 0.6, 0.55, 1.1 }, { 0, 0.8, -0.2 }, "Metal", b:wear(b.palette.enamel), { rot = { -18, 0, 0 } })
	b:cyl(0.34, 0.12, { 0, 0.62, -0.76 }, "Glass", { 30, 34, 44 }, { axis = "z", rot = { -18, 0, 0 }, reflectance = 0.3, shadow = false })
	b:ball({ 0.09, 0.09, 0.09 }, { 0.2, 0.95, -0.72 }, "SmoothPlastic", { 226, 60, 44 }, { neon = true, shadow = false })
end
function Props.vitrine_contencao(b)
	b:collider({ 7, 3.4, 6 })
	b:box({ 7, 3.2, 6 }, { 0, 1.6, 0 }, "Metal", b:wear(STEEL))
	b:box({ 6.6, 0.2, 5.6 }, { 0, 3.3, 0 }, "Metal", b.palette.metal)
	b:box({ 7, 1.6, 6 }, { 0, 10.2, 0 }, "Metal", b:wear(STEEL))
	for _, x in { -3.3, 3.3 } do
		for _, z in { -2.8, 2.8 } do
			b:box({ 0.4, 6, 0.4 }, { x, 6.4, z }, "Metal", b.palette.metalDark)
		end
		b:box({ 0.1, 6, 5.2 }, { x, 6.4, 0 }, "Glass", { 128, 156, 148 }, { transparency = 0.6, reflectance = 0.08 })
	end
	b:box({ 6.2, 6, 0.1 }, { 0, 6.4, 2.8 }, "Glass", { 128, 156, 148 }, { transparency = 0.6 })
	-- guilhotina de vidro na frente: sobe quando alguém segura o pedal
	local shield = b:box(
		{ 6.2, 6, 0.16 },
		{ 0, 6.4, -2.8 },
		"Glass",
		{ 150, 176, 166 },
		{ transparency = 0.42, reflectance = 0.12, collide = true, name = "Guilhotina" }
	)
	shield:SetAttribute("Slide", Vector3.new(0, 5.4, 0))
	shield:SetAttribute("Time", 0.7)
	shield:SetAttribute("Block", true)
	local rail = b:box({ 6.4, 0.3, 0.3 }, { 0, 3.55, -2.8 }, "SmoothPlastic", HAZARD, { name = "Guilhotina", shadow = false })
	rail:SetAttribute("Slide", Vector3.new(0, 5.4, 0))
	rail:SetAttribute("Time", 0.7)
	local lamp = b:box({ 3, 0.12, 1 }, { 0, 9.36, 0 }, "SmoothPlastic", { 220, 236, 214 }, { neon = true, shadow = false })
	b:light(lamp, "SurfaceLight", { face = "Bottom", brightness = 1.4, range = 12, angle = 110, color = { 214, 236, 214 } })
	local plate = b:box({ 3.4, 0.7, 0.06 }, { 0, 10.2, -3.04 }, "SmoothPlastic", HAZARD, QUIET)
	b:label(plate, "Front", b.prop.text or "NÃO DEIXAR O PEDAL SOZINHO", { color = INK })
	b.model:SetAttribute("Active", false)
	b:tag("Mecanismo")
end
function Props.pedal_seguranca(b)
	b:box({ 2.8, 0.12, 2.8 }, { 0, 0.06, 0 }, "DiamondPlate", b.palette.metalDark, QUIET)
	for index = 0, 3 do
		local r = index * 90
		b:box(
			{ 2.7, 0.04, 0.18 },
			{ math.sin(math.rad(r)) * 1.25, 0.14, math.cos(math.rad(r)) * 1.25 },
			"SmoothPlastic",
			HAZARD,
			{ rot = { 0, r, 0 }, shadow = false }
		)
	end
	local plate = b:box({ 1.5, 0.22, 1.5 }, { 0, 0.38, 0 }, "Metal", RED, { name = "Pedal", query = true })
	plate:SetAttribute("Slide", Vector3.new(0, -0.22, 0))
	plate:SetAttribute("Time", 0.15)
	b.model:SetAttribute("Active", false)
	b:tag("Mecanismo")
end
function Props.painel_contencao(b)
	b:collider({ 5.4, 3, 2.2 })
	b:box({ 5.4, 2.7, 1.9 }, { 0, 1.35, 0.1 }, "Metal", b:wear({ 96, 104, 98 }))
	b:box({ 5.4, 0.14, 1.9 }, { 0, 2.85, -0.1 }, "Metal", b.palette.metalDark, { rot = { -8, 0, 0 } })
	b:box({ 5.4, 1.7, 0.5 }, { 0, 3.9, 0.85 }, "Metal", b:wear({ 96, 104, 98 }))
	for index = 0, 3 do
		b:cyl(0.7, 0.08, { -1.95 + index * 0.95, 4, 0.57 }, "SmoothPlastic", IVORY, { axis = "z", shadow = false })
		b:box(
			{ 0.04, 0.3, 0.03 },
			{ -1.95 + index * 0.95, 4.1, 0.51 },
			"SmoothPlastic",
			RED,
			{ rot = { 0, 0, index * 31 - 50 }, shadow = false }
		)
	end
	for index = 0, 6 do
		b:box(
			{ 0.24, 0.14, 0.34 },
			{ -2 + index * 0.6, 3, -0.4 },
			"SmoothPlastic",
			if index % 3 == 0 then RED else IVORY,
			{ rot = { -8, 0, 0 }, shadow = false }
		)
	end
	b:cyl(0.14, 0.6, { 2.1, 3.2, -0.2 }, "Metal", INK, { rot = { 22, 0, 0 }, shadow = false })
	b:ball({ 0.26, 0.26, 0.26 }, { 2.1, 3.5, -0.32 }, "SmoothPlastic", RED, QUIET)
end
function Props.vitrine_peca(b)
	b:collider({ 3, 6.2, 3 })
	b:box({ 3, 3.1, 3 }, { 0, 1.55, 0 }, "Wood", b.palette.woodDark)
	b:box({ 2.7, 0.08, 2.7 }, { 0, 3.15, 0 }, "Fabric", { 52, 62, 58 }, QUIET)
	b:box({ 2.8, 2.8, 2.8 }, { 0, 4.6, 0 }, "Glass", b.palette.glass, { transparency = 0.82, reflectance = 0.06, shadow = false })
	b:box({ 3, 0.2, 3 }, { 0, 6.1, 0 }, "Metal", b.palette.brass, QUIET)
	local plate = b:box({ 1.6, 0.5, 0.05 }, { 0, 2.6, -1.53 }, "Metal", b.palette.brass, QUIET)
	b:label(plate, "Front", b.prop.text or "EM ESTUDO", {})
end
function Props.tambores(b)
	b:collider()
	for index, tone in { { 182, 142, 42 }, { 74, 84, 78 } } :: { any } do
		local x = -3.6 + index * 2.4
		b:cyl(2.2, 3.1, { x, 1.55, 0 }, "Metal", b:wear(tone, 0.2))
		for _, y in { 1, 2.1, 3.1 } do
			b:cyl(2.3, 0.14, { x, y, 0 }, "Metal", b:wear(tone, 0.25), QUIET)
		end
	end
	local label = b:box({ 1.1, 0.8, 0.05 }, { -1.2, 1.6, -1.11 }, "SmoothPlastic", IVORY, QUIET)
	b:label(label, "Front", "RESÍDUO DE\nAUSÊNCIA", { font = "Oswald" })
end
function Props.guarda_corpo(b)
	b:collider({ 6, 3.4, 0.4 })
	for _, x in { -2.9, 0, 2.9 } do
		b:cyl(0.2, 3.3, { x, 1.65, 0 }, "Metal", HAZARD)
	end
	for _, y in { 1.7, 3.3 } do
		b:cyl(0.2, 6, { 0, y, 0 }, "Metal", b:wear(HAZARD), { axis = "x", shadow = false })
	end
	b:box({ 6, 0.4, 0.08 }, { 0, 0.25, 0 }, "Metal", STEEL, QUIET)
end
function Props.esteira_triagem(b)
	b:collider()
	b:box({ 7.8, 0.3, 2.2 }, { 0, 2.9, 0 }, "SmoothPlastic", { 36, 36, 34 })
	for _, z in { -1.25, 1.25 } do
		b:box({ 8, 0.6, 0.2 }, { 0, 2.8, z }, "Metal", b:wear({ 112, 122, 112 }))
	end
	for _, x in { -3.9, 3.9 } do
		b:cyl(0.7, 2.2, { x, 2.75, 0 }, "Metal", b.palette.metal, { axis = "z", shadow = false })
	end
	Kit.legs(b, 7, 2.4, 2.6, 0.26, "Metal", b.palette.metalDark)
	for index = 0, 2 do
		b:box(
			{ 0.9, 0.04, 0.6 },
			{ -2.4 + index * 2.3, 3.07, 0.2 },
			"Cardboard",
			{ 150, 120, 80 },
			{ rot = { 0, index * 20, 0 }, shadow = false }
		)
	end
end
function Props.gaiola_objetos(b)
	b:collider()
	local packed = b.prop.data and b.prop.data.packed
	for _, x in { -2.4, 2.4 } do
		for _, z in { -0.9, 0.9 } do
			b:box({ 0.18, 7.4, 0.18 }, { x, 3.7, z }, "Metal", b.palette.metalDark)
		end
	end
	Kit.shelves(b, 4.8, 1.8, { 0.3, 3.1, 5.2, 7.3 }, "Metal", STEEL)
	for index = 0, 6 do
		b:box({ 0.06, 7, 0.06 }, { -2.1 + index * 0.7, 3.8, -0.92 }, "Metal", STEEL, QUIET)
	end
	b:box({ 0.3, 0.6, 0.2 }, { 0.4, 3.6, -1 }, "Metal", b.palette.brass, QUIET)
	for index = 0, 5 do
		if packed or b:chance(0.5) then
			local y = ({ 0.35, 5.25 })[index % 2 + 1]
			local size = b.rng:range(0.7, 1.2)
			b:box(
				{ size, size * 0.8, 1.1 },
				{ -1.7 + math.floor(index / 2) * 1.6, y + size * 0.4, 0 },
				"Cardboard",
				b:wear({ 158, 128, 88 }, 0.2),
				{ rot = { 0, 8 * math.sin(index * 5), 0 } }
			)
		end
	end
end
function Props.cabide_trajes(b)
	b:collider({ 4.4, 6.8, 1.4 })
	for _, x in { -2.1, 2.1 } do
		b:box({ 0.16, 7, 0.16 }, { x, 3.5, 0 }, "Metal", b.palette.metal)
		b:box({ 0.16, 0.12, 1.7 }, { x, 0.1, 0 }, "Metal", b.palette.metal, QUIET)
	end
	b:cyl(0.16, 4.3, { 0, 6.9, 0 }, "Metal", b.palette.metal, { axis = "x" })
	local missing = b.prop.data and b.prop.data.missing
	for index = 0, 2 do
		local x = -1.35 + index * 1.35
		if missing and index == 1 then
			b:box({ 0.9, 0.08, 0.08 }, { x, 6.5, 0 }, "Metal", b.palette.metalDark, { rot = { 0, 0, 8 }, shadow = false })
		else
			local tone = b:wear({ 196, 178, 118 })
			b:box({ 1.1, 2.4, 0.6 }, { x, 5, 0 }, "Fabric", tone)
			for _, side in { -1, 1 } do
				b:box({ 0.34, 2.3, 0.4 }, { x + side * 0.6, 4.9, 0 }, "Fabric", tone, { rot = { 0, 0, side * 7 }, shadow = false })
				b:box({ 0.48, 2.6, 0.5 }, { x + side * 0.28, 2.6, 0 }, "Fabric", tone, QUIET)
			end
			b:ball({ 0.85, 0.9, 0.85 }, { x, 6.5, 0 }, "SmoothPlastic", INK, QUIET)
			b:box({ 0.6, 0.36, 0.1 }, { x, 6.52, -0.4 }, "Glass", { 96, 120, 112 }, { reflectance = 0.25, shadow = false })
		end
	end
end
function Props.chuveiro_emergencia(b)
	b:collider({ 0.8, 8.4, 0.8 }, { 0, 4.2, 1 })
	b:cyl(0.26, 8.3, { 0, 4.15, 1 }, "Metal", { 168, 48, 40 })
	b:cyl(0.24, 1.2, { 0, 8.2, 0.4 }, "Metal", { 168, 48, 40 }, { axis = "z", shadow = false })
	b:cyl(1.3, 0.3, { 0, 7.9, -0.1 }, "Metal", b.palette.metal)
	b:cyl(0.05, 1.6, { 0.4, 7, -0.1 }, "Metal", b.palette.metal, QUIET)
	b:wedge({ 0.7, 0.5, 0.08 }, { 0.4, 6.1, -0.1 }, "Metal", HAZARD, QUIET)
	b:cyl(2.7, 0.08, { 0, 0.05, 0 }, "Concrete", { 72, 74, 70 }, QUIET)
	b:cyl(0.5, 0.1, { 0, 0.07, 0 }, "Metal", INK, QUIET)
	b:cyl(0.9, 0.36, { 0, 3.3, 0.5 }, "Metal", b.palette.metal, QUIET)
end
function Props.carrinho_carga(b)
	b:collider({ 2.6, 0.9, 4.6 })
	b:box({ 2.6, 0.2, 4.2 }, { 0, 0.78, 0 }, "Wood", b:wear(b.palette.wood))
	Kit.casters(b, 2.1, 3.4)
	for _, x in { -1.15, 1.15 } do
		b:cyl(0.14, 3, { x, 2.3, 2 }, "Metal", { 52, 82, 112 })
	end
	for _, y in { 2.4, 3.7 } do
		b:cyl(0.14, 2.4, { 0, y, 2 }, "Metal", { 52, 82, 112 }, { axis = "x", shadow = false })
	end
end
function Props.guiche_triagem(b)
	b:collider({ 5.4, 3.2, 2.4 })
	b:box({ 5.4, 3, 2 }, { 0, 1.5, 0.1 }, "Metal", b:wear({ 104, 116, 106 }))
	b:box({ 5.4, 0.2, 2.4 }, { 0, 3.1, 0 }, "Metal", b.palette.metal)
	b:box({ 5.4, 3.2, 0.12 }, { 0, 4.8, 0 }, "Glass", { 128, 146, 140 }, { transparency = 0.6 })
	b:box({ 1.5, 0.5, 0.2 }, { 0, 3.45, 0 }, "SmoothPlastic", INK, QUIET)
	b:box({ 5.4, 1.1, 0.5 }, { 0, 7, 0 }, "Metal", b.palette.metalDark)
	local plate = b:box({ 4.4, 0.8, 0.06 }, { 0, 7, -0.28 }, "SmoothPlastic", INK, QUIET)
	b:label(plate, "Front", b.prop.text or "TRIAGEM", { color = Kit.AMBER, lightInfluence = 0.3 })
	b:box({ 0.8, 0.5, 0.6 }, { 1.8, 3.45, -0.6 }, "Metal", b.palette.metalDark, QUIET)
end
return Props
