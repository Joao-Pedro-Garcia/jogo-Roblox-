--!strict
-- Observação e projeção. Frente (-Z) das divisórias = lado do paciente.
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Kitbash = require(Shared.Models.Kitbash)
local Kit = require(script.Parent.Parent.PropKit)
type B = Kitbash.Builder
local INK, IVORY, RED, QUIET = Kit.INK, Kit.IVORY, Kit.RED, Kit.QUIET
local VELVET = { 96, 38, 36 }
local Props: { [string]: (b: B) -> () } = {}

local function wallPiece(b: B, w: number, h: number, x: number, y: number)
	b:box({ w, h, 0.7 }, { x, y, 0 }, "Wood", b:wear({ 122, 132, 116 }, 0.06), { collide = false })
	b:box({ w, 0.35, 0.8 }, { x, 0.18, 0 }, "Wood", b.palette.woodDark, QUIET)
end
local function pane(b: B, w: number, mirror: boolean)
	wallPiece(b, w, 3.4, 0, 1.7)
	b:box({ w, 4.2, 0.7 }, { 0, 10.9, 0 }, "Wood", b:wear({ 122, 132, 116 }, 0.06))
	for _, x in { -1, 1 } do
		b:box({ 0.35, 5.4, 0.8 }, { x * (w / 2 - 0.18), 6.1, 0 }, "Metal", b.palette.metalDark, QUIET)
	end
	b:box({ w - 0.7, 5.4, 0.1 }, { 0, 6.1, 0 }, "Glass", if mirror then { 78, 92, 90 } else b.palette.glass, {
		transparency = if mirror then 0.35 else 0.62,
		reflectance = if mirror then 0.32 else 0.08,
		name = "Vidro",
	})
	b:box({ w, 0.3, 1 }, { 0, 3.5, 0 }, "Wood", b.palette.woodDark, QUIET)
end
function Props.divisoria_espelho(b)
	b:collider()
	pane(b, 12, true)
	local data = b.prop.data or {}
	if data.hands then
		-- marcas de mãos pelo lado de dentro da cabine, na altura de criança e de adulto
		for index = 0, 5 do
			local x, y = -4 + index * 1.5, 4.6 + 1.5 * math.abs(math.sin(index * 2.3))
			b:ball({ 0.42, 0.46, 0.03 }, { x, y, 0.09 }, "SmoothPlastic", { 214, 212, 200 }, { transparency = 0.5, shadow = false })
			for finger = 0, 3 do
				b:box(
					{ 0.08, 0.38, 0.02 },
					{ x - 0.16 + finger * 0.11, y + 0.38, 0.09 },
					"SmoothPlastic",
					{ 214, 212, 200 },
					{ rot = { 0, 0, 9 - finger * 6 }, transparency = 0.5, shadow = false }
				)
			end
		end
	elseif data.words then
		local sheet = b:box({ 7, 1.8, 0.02 }, { 0.6, 6.2, -0.1 }, "Glass", b.palette.glass, { transparency = 1, shadow = false })
		b:label(
			sheet,
			"Front",
			"PAREM DE OLHAR\nELE GOSTA",
			{ font = "Kalam", color = { 206, 200, 186 }, transparency = 0.25, rotation = -3 }
		)
	end
end
function Props.divisoria_vidro(b)
	b:collider()
	pane(b, 7, false)
end
function Props.divisoria_cega(b)
	b:collider()
	wallPiece(b, 5, 13, 0, 6.5)
	b:box({ 5, 0.12, 0.76 }, { 0, 3.5, 0 }, "Wood", b.palette.woodDark, QUIET)
end
function Props.divisoria_porta(b)
	b:box({ 5, 4.4, 0.7 }, { 0, 10.8, 0 }, "Wood", b:wear({ 122, 132, 116 }, 0.06), { collide = true })
	for _, x in { -1, 1 } do
		b:box({ 0.3, 8.6, 0.8 }, { x * 2.35, 4.3, 0 }, "Wood", b.palette.woodDark, { collide = true })
	end
	local plate = b:box({ 2.6, 0.5, 0.05 }, { 0, 9.1, -0.4 }, "SmoothPlastic", INK, QUIET)
	b:label(plate, "Front", b.prop.text or "SÓ OBSERVADORES", { color = IVORY })
end
function Props.poltrona_observador(b)
	b:collider({ 3.3, 3.2, 3.3 })
	local hide = b:wear({ 74, 52, 40 })
	b:box({ 2.3, 0.6, 2.4 }, { 0, 1.4, -0.1 }, "Leather", hide)
	b:box({ 2.3, 2.5, 0.6 }, { 0, 2.6, 1.3 }, "Leather", hide, { rot = { 12, 0, 0 } })
	for _, x in { -1.4, 1.4 } do
		b:box({ 0.5, 1.3, 2.7 }, { x, 1.6, 0 }, "Leather", hide)
	end
	b:box({ 2.8, 0.7, 2.6 }, { 0, 0.7, 0 }, "Wood", b.palette.woodDark, QUIET)
	b:ball({ 1.4, 0.12, 1.3 }, { 0, 1.7, -0.2 }, "Leather", { 56, 40, 32 }, QUIET) -- afundada: alguém passou anos aqui
end
function Props.console_observacao(b)
	b:collider({ 6, 2.8, 2.5 })
	b:box({ 6, 2.4, 1.9 }, { 0, 1.2, 0.3 }, "Metal", b:wear({ 104, 112, 106 }))
	b:box({ 6, 0.14, 1.9 }, { 0, 2.62, -0.2 }, "Metal", b.palette.metalDark, { rot = { -9, 0, 0 } })
	b:box({ 6, 1.4, 0.7 }, { 0, 3.45, 0.85 }, "Metal", b:wear({ 104, 112, 106 }))
	local reading = b:box(
		{ 1.9, 0.9, 0.06 },
		{ -1.7, 3.5, 0.48 },
		"SmoothPlastic",
		Kit.SCREEN,
		{ name = "Visor", query = true, shadow = false }
	)
	b:label(reading, "Front", b.prop.text or "— —", { font = "RobotoMono", color = Kit.AMBER, lightInfluence = 0.1, brightness = 1.4 }).Name =
		"Leitura"
	for index = 0, 9 do
		b:cyl(
			0.2,
			0.14,
			{ -2.6 + index * 0.55, 2.76, -0.5 + (index % 2) * 0.4 },
			"SmoothPlastic",
			if index == 4 then RED elseif index % 3 == 0 then IVORY else INK,
			{ rot = { -9, 0, 0 }, shadow = false }
		)
	end
	b:cyl(0.7, 0.2, { 1.5, 2.85, -0.2 }, "SmoothPlastic", INK, { rot = { -9, 0, 0 }, shadow = false })
	for index = 0, 2 do
		b:ball(
			{ 0.16, 0.16, 0.1 },
			{ 0.4 + index * 0.4, 3.8, 0.5 },
			"SmoothPlastic",
			if index == 0 then { 120, 214, 132 } else { 82, 46, 38 },
			{ neon = index == 0, shadow = false }
		)
	end
end
function Props.medidor_frequencia(b)
	b:collider()
	b:box({ 2.4, 3.6, 1.8 }, { 0, 1.8, 0 }, "Metal", b:wear({ 92, 108, 100 }))
	b:box({ 2.6, 1.7, 1.9 }, { 0, 4.5, 0 }, "Metal", b.palette.metalDark)
	local reading = b:box(
		{ 2, 0.9, 0.06 },
		{ 0, 4.65, -0.97 },
		"SmoothPlastic",
		Kit.SCREEN,
		{ name = "Visor", query = true, shadow = false }
	)
	b:label(reading, "Front", b.prop.text or "— —", { font = "RobotoMono", color = Kit.AMBER, lightInfluence = 0.1, brightness = 1.4 }).Name =
		"Leitura"
	b:cyl(0.5, 0.14, { -0.6, 3.1, -0.95 }, "SmoothPlastic", INK, { axis = "z", shadow = false })
	b:cyl(0.5, 0.14, { 0.6, 3.1, -0.95 }, "SmoothPlastic", INK, { axis = "z", shadow = false })
	local plate = b:box({ 1.8, 0.36, 0.04 }, { 0, 2.4, -0.92 }, "SmoothPlastic", IVORY, QUIET)
	b:label(plate, "Front", "MHz", {})
end
function Props.camera_tripe(b)
	b:collider({ 1.4, 5.4, 1.4 })
	for index = 0, 2 do
		local r = math.rad(index * 120 + 30)
		b:cyl(
			0.12,
			4.1,
			{ math.cos(r) * 0.5, 2, math.sin(r) * 0.5 },
			"Wood",
			b.palette.wood,
			{ rot = { -math.sin(r) * 14, 0, math.cos(r) * 14 }, shadow = false }
		)
	end
	b:box({ 0.8, 1, 1.5 }, { 0, 4.6, 0 }, "Metal", INK)
	b:cyl(0.55, 0.7, { 0, 4.6, -1 }, "Metal", b.palette.metalDark, { axis = "z", shadow = false })
	b:cyl(0.44, 0.06, { 0, 4.6, -1.36 }, "Glass", { 70, 90, 110 }, { axis = "z", reflectance = 0.3, shadow = false })
	for _, z in { -0.35, 0.45 } do
		b:cyl(0.95, 0.24, { 0, 5.35, z }, "Metal", INK, { axis = "x", shadow = false })
	end
end
function Props.luminaria_pe(b)
	b:collider({ 0.8, 5.8, 0.8 })
	b:cyl(1.4, 0.18, { 0, 0.09, 0 }, "Metal", INK, QUIET)
	b:cyl(0.12, 5, { 0, 2.6, 0 }, "Metal", b.palette.brass)
	local shade = b:cyl(1.5, 0.95, { 0, 5.4, 0 }, "Fabric", { 214, 188, 134 }, { neon = false, transparency = 0.1 })
	b:light(shade, "PointLight", { brightness = 0.8, range = 15, color = { 255, 214, 150 } })
	b:ball({ 0.4, 0.5, 0.4 }, { 0, 5.2, 0 }, "SmoothPlastic", { 255, 226, 168 }, { neon = true, shadow = false })
end
function Props.monitor_crt(b)
	b:box({ 1.7, 1.4, 0.9 }, { 0, 0.82, -0.3 }, "SmoothPlastic", b:wear({ 176, 168, 146 }))
	b:box({ 1.2, 1, 0.8 }, { 0, 0.8, 0.4 }, "SmoothPlastic", { 150, 143, 124 }, QUIET)
	local screen = b:box({ 1.36, 1, 0.05 }, { 0, 0.9, -0.77 }, "SmoothPlastic", Kit.SCREEN, QUIET)
	b:label(screen, "Front", b.prop.text or "SALA VAZIA\n43 PESSOAS", { font = "RobotoMono", color = Kit.AMBER, lightInfluence = 0.1 })
	b:light(screen, "SurfaceLight", { face = "Front", brightness = 0.5, range = 7, angle = 100, color = Kit.AMBER })
	b:box({ 1.2, 0.12, 0.9 }, { 0, 0.06, -0.1 }, "SmoothPlastic", INK, QUIET)
end
function Props.mesa_entrevista(b)
	b:collider()
	b:box({ 5, 0.2, 3 }, { 0, 2.5, 0 }, "Wood", b:wear(b.palette.wood))
	Kit.legs(b, 4.7, 2.7, 2.4, 0.24, "Metal", b.palette.metalDark)
	b:box({ 4.2, 0.1, 0.1 }, { 0, 0.7, 0 }, "Metal", b.palette.metalDark, QUIET)
	b:box({ 0.8, 0.3, 0.6 }, { -1.3, 2.75, 0.3 }, "SmoothPlastic", INK, QUIET)
	b:cyl(0.5, 0.08, { 1.2, 2.64, -0.4 }, "Glass", b.palette.glass, { transparency = 0.3, shadow = false })
	-- riscos de unha na borda do entrevistado
	for index = 0, 3 do
		b:box({ 0.04, 0.02, 0.5 }, { -0.4 + index * 0.16, 2.61, -1.15 }, "Wood", { 176, 142, 98 }, { rot = { 0, 6, 0 }, shadow = false })
	end
end
function Props.mural_retratos(b)
	b:box({ 5, 3.4, 0.14 }, { 0, 1.7, 0.06 }, "Fabric", { 74, 70, 58 })
	for index = 0, 9 do
		local x, y = -1.9 + (index % 5) * 0.95, 2.45 - math.floor(index / 5) * 1.5
		local tilt = 5 * math.sin(index * 7)
		b:box({ 0.78, 1.08, 0.04 }, { x, y, -0.03 }, "SmoothPlastic", b:wear(IVORY), { rot = { 0, 0, tilt }, shadow = false })
		b:box({ 0.64, 0.8, 0.03 }, { x, y + 0.07, -0.06 }, "SmoothPlastic", { 66, 64, 60 }, { rot = { 0, 0, tilt }, shadow = false })
		-- em um deles não há ninguém
		if index ~= 6 then
			b:ball({ 0.26, 0.32, 0.03 }, { x, y + 0.2, -0.08 }, "SmoothPlastic", { 150, 146, 138 }, QUIET)
			b:ball({ 0.5, 0.36, 0.03 }, { x, y - 0.18, -0.08 }, "SmoothPlastic", { 118, 114, 106 }, QUIET)
		end
	end
end
function Props.fileira_poltronas(b)
	b:collider({ 7.4, 2.4, 2.4 })
	local data = b.prop.data or {}
	local tone = if data.dusty then { 104, 62, 56 } else VELVET
	for index = 0, 3 do
		local x = -2.7 + index * 1.8
		local down = data.occupied and index == 2 or b:chance(0.25)
		b:box({ 1.5, 2, 0.4 }, { x, 2.4, 0.85 }, "Fabric", b:wear(tone), { rot = { 9, 0, 0 } })
		b:box(
			{ 1.5, 0.4, 1.4 },
			if down then { x, 1.45, -0.1 } else { x, 1.95, 0.45 },
			"Fabric",
			b:wear(tone),
			{ rot = if down then nil else { 68, 0, 0 } }
		)
		b:box({ 0.24, 1.6, 1.7 }, { x - 0.9, 1.3, 0.2 }, "Wood", b.palette.woodDark, QUIET)
	end
	b:box({ 0.24, 1.6, 1.7 }, { 3.6, 1.3, 0.2 }, "Wood", b.palette.woodDark, QUIET)
	b:box({ 7.2, 0.5, 0.3 }, { 0, 0.3, 0.6 }, "Metal", b.palette.metalDark, QUIET)
end
function Props.tela_projecao(b)
	b:cyl(0.4, 12, { 0, 6.8, 0 }, "Metal", b.palette.metalDark, { axis = "x" })
	b:box({ 11.4, 6.3, 0.05 }, { 0, 3.5, 0 }, "Fabric", { 206, 202, 186 })
	b:box({ 11, 5.9, 0.03 }, { 0, 3.5, -0.04 }, "Fabric", { 224, 222, 210 }, QUIET)
	if b.prop.data and b.prop.data.torn then
		b:box({ 0.7, 4.2, 0.04 }, { 1.4, 3, -0.07 }, "Fabric", { 14, 13, 12 }, { rot = { 0, 0, 7 }, shadow = false })
		b:box({ 1.2, 2, 0.04 }, { 2.3, 1.7, -0.14 }, "Fabric", { 206, 202, 186 }, { rot = { 14, 0, 11 }, shadow = false })
	end
end
function Props.projetor(b)
	b:collider({ 2.4, 3.6, 2.6 })
	b:box({ 2.2, 0.16, 2.6 }, { 0, 3.4, 0 }, "Metal", b.palette.metalDark)
	Kit.legs(b, 2, 2.4, 3.3, 0.16, "Metal", b.palette.metalDark)
	b:box({ 1.1, 1.3, 1.8 }, { 0, 4.2, 0.1 }, "Metal", b:wear({ 112, 118, 108 }))
	local lens = b:cyl(0.5, 0.6, { 0, 4.4, -1.1 }, "Glass", { 255, 240, 206 }, { axis = "z", neon = b:chance(0.5), shadow = false })
	b:light(lens, "SpotLight", { face = "Left", brightness = 1.4, range = 34, angle = 34, color = { 236, 232, 210 } })
	for index, z in { -0.5, 1 } do
		local reel = b:cyl(
			1.5,
			0.12,
			{ 0.7, 4.9 + (index - 1) * 0.1, z },
			"Metal",
			b.palette.metal,
			{ axis = "x", name = "Rolo", shadow = false }
		)
		reel:SetAttribute("Spin", Vector3.new(120, 0, 0))
	end
	b.model:SetAttribute("Active", true)
	b:tag("Mecanismo")
end
function Props.estante_rolos(b)
	b:collider()
	Kit.carcass(b, 4.2, 6.6, 1.5, "Wood", b:wear(b.palette.wood))
	Kit.shelves(b, 4, 1.4, { 1.6, 3.28, 4.95 }, "Wood", b.palette.wood)
	for _, y in { 0.86, 2.4, 5.7 } do
		for index = 0, 5 do
			if b:chance(0.75) then
				b:cyl(1.25, 0.24, { -1.6 + index * 0.6, y, 0 }, "Metal", b:wear({ 120, 122, 116 }, 0.3), { axis = "x", shadow = false })
			end
		end
	end
end
function Props.cortina_pesada(b)
	b:collider({ 5, 10, 0.8 })
	for index = 0, 6 do
		b:cyl(0.95, 9.6, { -2.15 + index * 0.72, 4.85, 0.25 * math.sin(index * 2.2) }, "Fabric", b:wear(VELVET, 0.16))
	end
	b:cyl(0.2, 5, { 0, 9.85, 0 }, "Metal", b.palette.brass, { axis = "x", shadow = false })
	b:cyl(1.05, 0.2, { -2.15, 3.8, 0 }, "Fabric", b.palette.brass, QUIET)
end
return Props
