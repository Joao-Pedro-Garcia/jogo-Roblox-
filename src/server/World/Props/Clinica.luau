--!strict
-- Recepção e ala médica. Cada leito conta um caso (data.state).
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Kitbash = require(Shared.Models.Kitbash)
local Rules = require(Shared.Content.Rules)
local Kit = require(script.Parent.Parent.PropKit)
type B = Kitbash.Builder
local INK, IVORY, BONE, RED, GREEN, QUIET = Kit.INK, Kit.IVORY, Kit.BONE, Kit.RED, Kit.GREEN, Kit.QUIET
local TILE = { 178, 192, 180 }
local Props: { [string]: (b: B) -> () } = {}

function Props.balcao_recepcao(b)
	b:collider({ 12, 3.6, 3.2 })
	b:box({ 11.6, 3.1, 2.4 }, { 0, 1.75, 0.2 }, "Wood", b:wear(b.palette.wood))
	b:box({ 12, 0.24, 3.2 }, { 0, 3.42, 0 }, "Marble", { 150, 148, 138 })
	b:box({ 11.8, 0.3, 2.5 }, { 0, 0.15, 0.1 }, "Granite", { 60, 60, 58 }, QUIET)
	for index = 0, 6 do
		b:box({ 0.18, 2.7, 0.1 }, { -5.1 + index * 1.7, 1.75, -1.04 }, "Wood", b.palette.woodDark, QUIET)
	end
	-- guichê baixo, vidro com recorte e a plaquinha
	b:box({ 4.6, 0.9, 0.08 }, { -2.8, 3.98, -0.9 }, "Glass", b.palette.glass, { transparency = 0.55 })
	for _, x in { -5.1, -0.5 } do
		b:cyl(0.12, 0.95, { x, 4, -0.9 }, "Metal", b.palette.brass, QUIET)
	end
	local plate = b:box({ 2.6, 0.6, 0.08 }, { 3.2, 3.85, -0.9 }, "SmoothPlastic", GREEN, QUIET)
	b:label(plate, "Front", b.prop.text or "RECEPÇÃO", { color = IVORY })
	b:ball({ 0.42, 0.3, 0.42 }, { 1, 3.66, -0.9 }, "Metal", b.palette.brass, QUIET)
	b:box({ 1.2, 0.05, 0.85 }, { 4.7, 3.57, 0.2 }, "SmoothPlastic", IVORY, { rot = { 0, 12, 0 }, shadow = false })
end
function Props.sofa_espera(b)
	b:collider({ 6.6, 2, 2.8 })
	local vinyl = b:wear({ 122, 62, 44 }, 0.2)
	b:box({ 6.4, 0.5, 2.5 }, { 0, 0.85, 0 }, "Wood", b.palette.woodDark)
	for index = -1, 1 do
		b:box({ 2.02, 0.55, 2.1 }, { index * 2.06, 1.28, -0.2 }, "Leather", vinyl, { rot = { 0, 0, index * 1.5 } })
		b:box({ 2.02, 1.5, 0.5 }, { index * 2.06, 2.12, 1.05 }, "Leather", vinyl, { rot = { 10, 0, 0 } })
	end
	for _, x in { -3.15, 3.15 } do
		b:box({ 0.28, 1.1, 2.6 }, { x, 1.35, 0 }, "Wood", b.palette.wood)
	end
	Kit.legs(b, 6, 2.2, 0.6, 0.22, "Wood", b.palette.woodDark)
	b:box({ 0.5, 0.03, 0.14 }, { 0.8, 1.57, -0.5 }, "SmoothPlastic", IVORY, { rot = { 0, 30, 0 }, shadow = false })
end
function Props.cobogo_biombo(b)
	b:collider()
	local clay = b:wear({ 172, 148, 116 })
	b:box({ 8, 0.5, 0.9 }, { 0, 0.25, 0 }, "Concrete", clay)
	b:box({ 8, 0.4, 0.9 }, { 0, 8.8, 0 }, "Concrete", clay)
	-- grelha: réguas verticais e diagonais formam o vazado
	for index = 0, 8 do
		b:box({ 0.16, 8.2, 0.8 }, { -3.92 + index * 0.98, 4.6, 0 }, "Concrete", clay)
	end
	for row = 0, 7 do
		b:box({ 7.9, 0.15, 0.7 }, { 0, 0.95 + row * 1.02, 0 }, "Concrete", b:wear(clay), { rot = { 45, 0, 0 }, shadow = false })
	end
end
function Props.jardineira(b)
	b:collider({ 7, 2, 2.6 })
	b:box({ 7, 1.7, 0.25 }, { 0, 0.85, -1.18 }, "Marble", { 150, 146, 136 })
	b:box({ 7, 1.7, 0.25 }, { 0, 0.85, 1.18 }, "Marble", { 150, 146, 136 })
	b:box({ 0.25, 1.7, 2.4 }, { -3.38, 0.85, 0 }, "Marble", { 150, 146, 136 })
	b:box({ 0.25, 1.7, 2.4 }, { 3.38, 0.85, 0 }, "Marble", { 150, 146, 136 })
	b:box({ 6.6, 0.3, 2.2 }, { 0, 1.45, 0 }, "Ground", { 72, 54, 40 }, QUIET)
	-- espadas-de-são-jorge: algumas de pé, a maioria tombada de sede
	for index = 0, 15 do
		local height = 1 + 1.7 * math.abs(math.sin(index * 2.1))
		local dead = b:chance(0.5)
		local lean = if dead then 34 else 10
		b:wedge(
			{ 0.07, height, 0.3 },
			{ -3 + index * 0.4, 1.5 + height / 2 * (if dead then 0.86 else 0.98), 0.75 * math.sin(index * 4.3) },
			"Grass",
			if dead then { 122, 104, 62 } else b:wear({ 62, 92, 56 }, 0.25),
			{
				rot = { lean * math.sin(index * 3), index * 67, lean * math.cos(index * 1.7) },
				shadow = index % 3 == 0,
			}
		)
	end
end
function Props.pilar_curvo(b)
	b:collider()
	b:cyl(2.4, 15, { 0, 7.5, 0 }, "Concrete", b:wear({ 176, 170, 154 }))
	b:cyl(2.6, 1.2, { 0, 0.6, 0 }, "Marble", { 96, 92, 86 }, QUIET)
	b:cyl(2.5, 0.16, { 0, 4.2, 0 }, "Metal", b.palette.brass, QUIET)
end
local function suitcase(b: B, y: number, w: number, d: number, tone: { number }, turn: number)
	b:box({ w, 0.72, d }, { 0, y + 0.36, 0 }, "Leather", tone, { rot = { 0, turn, 0 } })
	b:box({ w + 0.04, 0.08, d + 0.04 }, { 0, y + 0.42, 0 }, "Metal", b.palette.brass, { rot = { 0, turn, 0 }, shadow = false })
end
function Props.malas_empilhadas(b)
	b:collider({ 3.4, 2.2, 2.2 })
	suitcase(b, 0, 3.2, 2, b.palette.leather, 3)
	suitcase(b, 0.73, 2.8, 1.8, { 70, 78, 66 }, -6)
	suitcase(b, 1.46, 2.3, 1.6, { 118, 84, 54 }, 9)
	local tag = b:box({ 0.5, 0.32, 0.03 }, { 0.7, 1.1, -1.02 }, "SmoothPlastic", IVORY, { rot = { 0, 0, -8 }, shadow = false })
	b:label(tag, "Front", "VOLTO JÁ", { font = "Kalam" })
end
function Props.mala(b)
	b:box({ 2, 1.4, 0.7 }, { 0, 0.72, 0 }, "Leather", b:wear({ 104, 70, 46 }, 0.25))
	b:box({ 0.7, 0.14, 0.14 }, { 0, 1.6, 0 }, "Leather", b.palette.leather, QUIET)
	for _, x in { -0.6, 0.6 } do
		b:box({ 0.2, 0.26, 0.05 }, { x, 1, -0.37 }, "Metal", b.palette.brass, QUIET)
	end
	b:box({ 2.04, 0.06, 0.74 }, { 0, 1.05, 0 }, "Metal", b.palette.metalDark, QUIET)
end
function Props.tapete_norma(b)
	local rug = b:box({ 7, 0.06, 4.2 }, { 0, 0.04, 0 }, "Fabric", { 84, 46, 40 }, QUIET)
	b:box({ 6.5, 0.07, 3.7 }, { 0, 0.045, 0 }, "Fabric", { 64, 78, 66 }, QUIET)
	local field = b:box({ 5.8, 0.02, 2.4 }, { 0, 0.09, 0 }, "Fabric", { 64, 78, 66 }, QUIET)
	b:label(
		field,
		"Top",
		b.prop.text or "NÃO SAIA COM AS MÃOS VAZIAS",
		{ color = { 206, 190, 148 }, rotation = 180, transparency = 0.15 }
	)
	local _ = rug
end
function Props.letreiro_instituto(b)
	local back = b:box({ 14, 2.8, 0.12 }, { 0, 1.4, 0.1 }, "Wood", b.palette.woodDark)
	b:label(
		back,
		"Front",
		b.prop.text or "INSTITUTO NONADA\nDE FÍSICA DO VAZIO",
		{ color = { 206, 176, 112 }, pixels = 40, maxDistance = 120 }
	)
	b:box({ 13.4, 0.07, 0.1 }, { 0, 0.2, -0.02 }, "Metal", b.palette.brass, QUIET)
	b:box({ 13.4, 0.07, 0.1 }, { 0, 2.6, -0.02 }, "Metal", b.palette.brass, QUIET)
end
function Props.quadro_chaves(b)
	b:box({ 3.4, 2.6, 0.16 }, { 0, 1.3, 0.06 }, "Wood", b.palette.wood)
	b:box({ 3.1, 2.3, 0.06 }, { 0, 1.3, -0.03 }, "Fabric", { 62, 82, 70 }, QUIET)
	for index = 0, 11 do
		local x, y = -1.25 + (index % 4) * 0.83, 2.05 - math.floor(index / 4) * 0.72
		b:box({ 0.06, 0.06, 0.16 }, { x, y, -0.1 }, "Metal", b.palette.brass, QUIET)
		if b:chance(0.4) then
			b:box(
				{ 0.12, 0.42, 0.05 },
				{ x, y - 0.24, -0.15 },
				"Metal",
				b:wear(b.palette.brass, 0.3),
				{ rot = { 0, 0, 6 }, shadow = false }
			)
		end
	end
end
function Props.moldura_norma(b)
	local number = tonumber(string.match(tostring(b.prop.text or ""), "%d+")) or (b.prop.variant or 1) % 9 + 1
	b:box({ 2.6, 3.5, 0.1 }, { 0, 1.75, 0.04 }, "Wood", b.palette.woodDark)
	local sheet = b:box({ 2.2, 3.1, 0.06 }, { 0, 1.75, -0.02 }, "SmoothPlastic", b:wear(IVORY), QUIET)
	local rule = Rules[number]
	b:label(sheet, "Front", `NORMA\n{number}\n\n{rule and rule.text or ""}`, { font = "SpecialElite" })
	b:box({ 2.24, 3.14, 0.02 }, { 0, 1.75, -0.06 }, "Glass", b.palette.glass, { transparency = 0.82, reflectance = 0.1, shadow = false })
end
function Props.livro_saida(b)
	b:box({ 1.5, 0.08, 1.1 }, { 0, 0.04, 0 }, "Leather", b.palette.leather, QUIET)
	for _, side in { -1, 1 } do
		local page = b:box({ 0.7, 0.1, 1 }, { side * 0.36, 0.13, 0 }, "SmoothPlastic", IVORY, { rot = { 0, 0, side * -4 }, shadow = false })
		b:label(
			page,
			"Top",
			if side < 0 then "SAÍDA\nDalva · 3h10\nOsvaldo · 3h11\nNelson · 3h11" else "________\n________\n________\n________",
			{
				font = "Kalam",
				rotation = 180,
				maxDistance = 12,
				color = { 38, 54, 104 },
			}
		)
	end
	b:cyl(0.05, 0.8, { 0.6, 0.23, 0.1 }, "SmoothPlastic", INK, { axis = "x", rot = { 0, 40, 0 }, shadow = false })
end

-- ===== ala médica =====
function Props.leito_ferro(b)
	b:collider({ 3.4, 2.3, 7 })
	local enamel = b:wear(b.palette.enamel, 0.2)
	for _, z in { -3.35, 3.35 } do
		local tall = if z > 0 then 4 else 3
		for _, x in { -1.55, 1.55 } do
			b:cyl(0.17, tall, { x, tall / 2, z }, "Metal", enamel)
		end
		b:cyl(0.14, 3.1, { 0, tall - 0.1, z }, "Metal", enamel, { axis = "x", shadow = false })
		for _, x in { -0.75, 0, 0.75 } do
			b:cyl(0.09, tall - 1.8, { x, tall / 2 + 0.8, z }, "Metal", enamel, QUIET)
		end
	end
	b:box({ 3.1, 0.18, 6.6 }, { 0, 1.6, 0 }, "Metal", enamel)
	Kit.bedding(b, 3, 6.3, 2.2, b.prop.data and b.prop.data.state)
	local card = b:box({ 0.8, 0.55, 0.04 }, { 0, 2.35, -3.46 }, "SmoothPlastic", IVORY, QUIET)
	b:label(card, "Front", b.prop.text or `LEITO {(b.prop.variant or 1) % 43 + 1}`, { font = "SpecialElite", maxDistance = 20 })
end
function Props.criado_mudo(b)
	b:collider()
	b:box({ 1.6, 1.5, 1.5 }, { 0, 1.5, 0 }, "Metal", b:wear(b.palette.enamel))
	b:box({ 1.7, 0.12, 1.6 }, { 0, 2.34, 0 }, "Metal", b.palette.metal, QUIET)
	Kit.drawers(b, 0, 1.55, -0.78, 1.5, 0.62, 1, "Metal", b.palette.enamel, if b:chance(0.35) then 1 else nil)
	Kit.legs(b, 1.5, 1.4, 0.8, 0.12, "Metal", b.palette.metalDark)
end
function Props.suporte_soro(b)
	b:collider({ 0.5, 6, 0.5 })
	b:cyl(0.1, 6.2, { 0, 3.3, 0 }, "Metal", b.palette.metal)
	for index = 0, 2 do
		b:box({ 1.3, 0.1, 0.12 }, { 0, 0.2, 0 }, "Metal", b.palette.metalDark, { rot = { 0, index * 60, 0 }, shadow = false })
	end
	b:box({ 1.1, 0.08, 0.08 }, { 0, 6.35, 0 }, "Metal", b.palette.metal, QUIET)
	b:box({ 0.6, 0.95, 0.2 }, { 0.45, 5.75, 0 }, "Glass", { 196, 206, 188 }, { transparency = 0.4, shadow = false })
	b:cyl(0.04, 3.2, { 0.5, 3.7, 0.1 }, "SmoothPlastic", IVORY, { rot = { 6, 0, 4 }, shadow = false })
end
function Props.biombo(b)
	b:collider({ 5.2, 5.8, 0.6 })
	for index = -1, 1 do
		local turn = index * 16
		local z = math.abs(index) * 0.24
		b:box({ 1.66, 4.6, 0.05 }, { index * 1.72, 3.1, z }, "Fabric", b:wear({ 176, 184, 164 }), { rot = { 0, turn, 0 } })
		for _, side in { -1, 1 } do
			b:cyl(0.09, 5.7, { index * 1.72 + side * 0.84, 2.9, z + side * -0.24 * index }, "Metal", b.palette.enamel, QUIET)
		end
		b:box({ 1.7, 0.08, 0.08 }, { index * 1.72, 5.5, z }, "Metal", b.palette.enamel, { rot = { 0, turn, 0 }, shadow = false })
	end
end
function Props.armario_remedios(b)
	b:collider()
	local paint = b:wear({ 190, 198, 180 })
	Kit.carcass(b, 3.4, 6.4, 1.5, "Metal", paint)
	Kit.shelves(b, 3.2, 1.3, { 2.1, 3.15, 4.2, 5.2 }, "Metal", paint)
	for _, y in { 0.16, 2.15, 4.25, 5.25 } do
		for index = 0, 4 do
			if b:chance(0.62) then
				Kit.bottle(
					b,
					-1.3 + index * 0.65,
					y,
					0.1,
					b.rng:range(0.42, 0.66),
					b.rng:pick({ { 110, 66, 30 }, { 170, 186, 176 }, { 60, 84, 62 } })
				)
			end
		end
	end
	-- uma porta de vidro aberta
	b:box({ 1.6, 5.9, 0.08 }, { -2.3, 3.2, -1 }, "Glass", b.palette.glass, { rot = { 0, -62, 0 }, transparency = 0.6 })
	local cross = b:box({ 0.9, 0.9, 0.05 }, { 0, 6, -0.76 }, "SmoothPlastic", IVORY, QUIET)
	b:label(cross, "Front", "✚", { color = RED })
end
function Props.pia_clinica(b)
	b:collider({ 3, 3.2, 1.9 })
	b:box({ 3, 0.8, 1.8 }, { 0, 2.75, 0 }, "Marble", { 216, 214, 204 })
	b:box({ 2.3, 0.12, 1.2 }, { 0, 3.12, -0.1 }, "SmoothPlastic", { 86, 88, 82 }, QUIET)
	b:cyl(0.7, 2.4, { 0, 1.2, 0.3 }, "Marble", { 206, 204, 194 })
	b:cyl(0.12, 0.8, { 0, 3.6, 0.6 }, "Metal", b.palette.metal, QUIET)
	b:cyl(0.12, 0.7, { 0, 3.95, 0.3 }, "Metal", b.palette.metal, { axis = "z", shadow = false })
	b:box({ 2.2, 1.7, 0.06 }, { 0, 4.95, 0.9 }, "Glass", { 128, 140, 136 }, { reflectance = 0.35, shadow = false })
	b:ball({ 0.6, 0.02, 0.9 }, { 0.3, 3.19, -0.2 }, "SmoothPlastic", { 118, 78, 52 }, { transparency = 0.3, shadow = false })
end
local function pad(b: B, w: number, d: number, top: number, tone: { number })
	b:box({ w, 0.4, d * 0.62 }, { 0, top - 0.2, -d * 0.18 }, "Leather", tone)
	b:box({ w, 0.4, d * 0.36 }, { 0, top + 0.1, d * 0.31 }, "Leather", tone, { rot = { -14, 0, 0 } })
end
function Props.mesa_exame(b)
	b:collider({ 2.5, 2.9, 6.4 })
	b:box({ 2.2, 1.5, 5.6 }, { 0, 1.55, 0 }, "Metal", b:wear(b.palette.enamel))
	Kit.drawers(b, 0, 0.9, -2.83, 2, 1.3, 2, "Metal", b.palette.enamel)
	pad(b, 2.4, 6.2, 2.9, b:wear({ 74, 86, 80 }))
	Kit.legs(b, 2, 5.2, 0.8, 0.2, "Metal", b.palette.metalDark)
	b:box({ 2.1, 0.03, 4 }, { 0, 2.93, -0.9 }, "SmoothPlastic", IVORY, QUIET)
end
function Props.maca_rodas(b)
	b:collider({ 2.6, 2.9, 6.8 })
	for _, x in { -1.1, 1.1 } do
		b:cyl(0.12, 6.4, { x, 2.35, 0 }, "Metal", b.palette.metal, { axis = "z" })
		b:cyl(0.09, 5, { x * 1.1, 3.3, 0 }, "Metal", b.palette.metal, { axis = "z", shadow = false })
		for _, z in { -2.4, 2.4 } do
			b:cyl(0.12, 2.2, { x, 1.3, z }, "Metal", b.palette.metal, QUIET)
		end
	end
	b:box({ 2, 0.1, 4.6 }, { 0, 0.8, 0 }, "Metal", b.palette.metalDark, QUIET)
	Kit.casters(b, 2.2, 4.8)
	Kit.bedding(b, 2.3, 6.2, 2.8, b.prop.data and b.prop.data.state)
end
function Props.mesa_cirurgica(b)
	b:collider({ 2.6, 3.2, 6.8 })
	b:cyl(1.5, 0.3, { 0, 0.15, 0 }, "Metal", b.palette.metalDark)
	b:cyl(0.7, 2.6, { 0, 1.5, 0 }, "Metal", b.palette.metal)
	b:box({ 2.3, 0.16, 6.6 }, { 0, 2.8, 0 }, "Metal", b.palette.metal)
	if b.prop.data and b.prop.data.state == "coberto" then
		Kit.bedding(b, 2.3, 6.4, 3.2, "coberto")
	else
		b:box({ 2.2, 0.3, 4 }, { 0, 3.05, -1.1 }, "Leather", { 48, 54, 52 })
		b:box({ 2.2, 0.3, 2 }, { 0, 3.1, 2.1 }, "Leather", { 48, 54, 52 }, { rot = { -8, 0, 0 } })
	end
	for _, x in { -1.6, 1.6 } do
		b:box({ 1, 0.14, 0.7 }, { x, 3.02, 1.2 }, "Leather", { 48, 54, 52 }, QUIET)
	end
end
function Props.foco_cirurgico(b)
	b:cyl(0.24, 1.8, { 0, 3.1, 0 }, "Metal", b.palette.enamel, QUIET)
	b:cyl(4, 0.5, { 0, 1.9, 0 }, "Metal", b:wear(b.palette.enamel))
	b:cyl(3.6, 0.3, { 0, 1.6, 0 }, "Metal", b.palette.metal, QUIET)
	for index = 0, 5 do
		local angle = index * math.pi / 3
		local lit = index == 2
		local lens = b:cyl(
			0.9,
			0.16,
			{ math.cos(angle) * 1.2, 1.42, math.sin(angle) * 1.2 },
			"Glass",
			if lit then { 255, 240, 206 } else { 70, 74, 70 },
			{
				neon = lit,
				shadow = false,
			}
		)
		if lit then
			b:light(lens, "SpotLight", { brightness = 1.6, range = 16, angle = 60, face = "Left", color = { 236, 240, 222 } })
		end
	end
end
function Props.autoclave(b)
	b:collider()
	b:box({ 2.6, 1.6, 2.4 }, { 0, 0.8, 0 }, "Metal", b:wear(b.palette.enamel))
	b:cyl(2.5, 2.5, { 0, 2.9, 0 }, "Metal", b.palette.metal, { axis = "z" })
	b:cyl(2.1, 0.3, { 0, 2.9, -1.35 }, "Metal", b.palette.metalDark, { axis = "z" })
	for index = 0, 1 do
		b:box({ 1.7, 0.16, 0.14 }, { 0, 2.9, -1.56 }, "Metal", b.palette.brass, { rot = { 0, 0, index * 90 + 45 }, shadow = false })
	end
	local dial = b:cyl(0.6, 0.12, { 0.8, 4.4, -0.7 }, "SmoothPlastic", IVORY, { axis = "z", shadow = false })
	b:box({ 0.05, 0.26, 0.04 }, { 0.8, 4.48, -0.78 }, "SmoothPlastic", RED, { rot = { 0, 0, 40 }, shadow = false })
	b:cyl(0.2, 1.2, { -0.6, 4.6, 0.3 }, "Metal", b.palette.rust, QUIET)
	local _ = dial
end
function Props.mesa_instrumental(b)
	b:collider()
	for _, y in { 1, 2.95 } do
		b:box({ 2.8, 0.1, 1.7 }, { 0, y, 0 }, "Metal", b.palette.metal)
	end
	Kit.legs(b, 2.7, 1.6, 2.95, 0.12, "Metal", b.palette.metal)
	b:box({ 2.4, 0.04, 1.3 }, { 0, 3.02, 0 }, "Fabric", { 96, 122, 112 }, QUIET)
	for index = 0, 4 do
		b:box(
			{ 0.08, 0.05, 0.9 - index * 0.08 },
			{ -0.9 + index * 0.42, 3.07, 0 },
			"Metal",
			{ 188, 192, 190 },
			{ rot = { 0, index * 3 - 6, 0 }, shadow = false }
		)
	end
end
function Props.balanca_clinica(b)
	b:collider({ 1.6, 5.2, 2.2 })
	b:box({ 1.5, 0.4, 2 }, { 0, 0.2, 0 }, "Metal", b:wear(b.palette.enamel))
	b:box({ 1.2, 0.06, 1.2 }, { 0, 0.43, -0.3 }, "DiamondPlate", b.palette.rubber, QUIET)
	b:box({ 0.3, 4.2, 0.3 }, { 0, 2.4, 0.8 }, "Metal", b.palette.enamel)
	b:box({ 1.6, 0.14, 0.14 }, { 0, 4.5, 0.8 }, "Metal", b.palette.metal, QUIET)
	b:box({ 0.26, 0.36, 0.22 }, { 0.3, 4.5, 0.72 }, "Metal", b.palette.brass, QUIET)
	b:box({ 0.08, 1.1, 0.08 }, { 0, 4.9, 0.95 }, "Metal", b.palette.metal, QUIET)
end
function Props.negatoscopio(b)
	b:box({ 3.4, 2.2, 0.3 }, { 0, 1.1, 0.04 }, "Metal", b.palette.enamel)
	for _, x in { -0.8, 0.8 } do
		local lit = x > 0 or b:chance(0.5)
		local pane = b:box(
			{ 1.5, 1.8, 0.05 },
			{ x, 1.1, -0.13 },
			"SmoothPlastic",
			if lit then { 206, 224, 216 } else { 98, 104, 100 },
			{ neon = lit, shadow = false }
		)
		if x > 0 then
			b:light(pane, "SurfaceLight", { face = "Front", brightness = 0.7, range = 9, angle = 100, color = { 206, 228, 220 } })
		end
	end
	-- radiografia: uma mão inteira e, dentro da palma, outra menor
	b:box({ 1.2, 1.5, 0.03 }, { 0.8, 1.1, -0.17 }, "SmoothPlastic", { 24, 32, 34 }, { transparency = 0.18, shadow = false })
	b:ball({ 0.55, 0.5, 0.03 }, { 0.8, 0.85, -0.19 }, "SmoothPlastic", { 170, 190, 188 }, QUIET)
	for index = 0, 4 do
		b:box(
			{ 0.08, 0.55, 0.02 },
			{ 0.56 + index * 0.12, 1.32 - math.abs(index - 2) * 0.05, -0.19 },
			"SmoothPlastic",
			{ 170, 190, 188 },
			{ rot = { 0, 0, 16 - index * 8 }, shadow = false }
		)
	end
end
function Props.quadro_anatomia(b)
	local sheet = b:box({ 2.5, 3.8, 0.05 }, { 0, 1.95, 0.05 }, "SmoothPlastic", b:wear({ 210, 196, 158 }), QUIET)
	for _, y in { 0.06, 3.88 } do
		b:cyl(0.14, 2.7, { 0, y, 0 }, "Wood", b.palette.woodDark, { axis = "x", shadow = false })
	end
	-- figura humana impressa; o peito é um recorte vazio
	b:ball({ 0.42, 0.5, 0.03 }, { 0, 3.25, 0.01 }, "SmoothPlastic", { 164, 92, 74 }, QUIET)
	b:box({ 0.78, 1.15, 0.03 }, { 0, 2.35, 0.01 }, "SmoothPlastic", { 164, 92, 74 }, QUIET)
	b:ball({ 0.42, 0.5, 0.04 }, { 0, 2.55, 0 }, "SmoothPlastic", IVORY, QUIET)
	for _, x in { -1, 1 } do
		b:box({ 0.2, 1.3, 0.03 }, { x * 0.55, 2.3, 0.01 }, "SmoothPlastic", { 164, 92, 74 }, { rot = { 0, 0, x * 9 }, shadow = false })
		b:box({ 0.28, 1.4, 0.03 }, { x * 0.22, 1.1, 0.01 }, "SmoothPlastic", { 164, 92, 74 }, QUIET)
	end
	b:label(sheet, "Front", "O ESPAÇO QUE FALTA", { font = "SpecialElite", alignY = "Bottom", size = 13, maxDistance = 20 })
end
function Props.balcao_farmacia(b)
	b:collider()
	b:box({ 6, 3.2, 2 }, { 0, 1.6, 0.1 }, "Wood", b:wear({ 126, 138, 120 }))
	b:box({ 6, 0.2, 2.2 }, { 0, 3.3, 0 }, "Marble", { 206, 204, 192 })
	for index = -1, 1 do
		b:box({ 1.7, 2.4, 0.08 }, { index * 1.9, 1.7, -0.94 }, "Wood", b:wear({ 150, 160, 140 }), QUIET)
	end
	b:box({ 1, 0.5, 0.7 }, { 1.9, 3.65, 0.2 }, "Metal", b.palette.metalDark, QUIET)
	b:box({ 1.3, 0.05, 0.9 }, { -1.4, 3.43, -0.2 }, "SmoothPlastic", IVORY, { rot = { 0, 14, 0 }, shadow = false })
end
function Props.prateleira_frascos(b)
	b:collider()
	Kit.carcass(b, 4.4, 7.2, 1.5, "Wood", b:wear({ 130, 140, 122 }))
	local heights = { 0.16, 1.3, 2.36, 3.42, 4.5, 5.6 }
	Kit.shelves(b, 4.1, 1.3, { 1.25, 2.31, 3.37, 4.45, 5.55 }, "Wood", b.palette.wood)
	local fill = b.prop.data and b.prop.data.fill
	local density = if fill == "vazia" or fill == 0 then 0.08 elseif type(fill) == "number" then fill else 0.6
	for row, y in heights do
		for index = 0, 5 do
			if row ~= 4 and b:chance(density) then
				Kit.bottle(
					b,
					-1.75 + index * 0.7,
					y,
					0.15,
					b.rng:range(0.42, 0.72),
					b.rng:pick({ { 116, 70, 32 }, { 172, 188, 178 }, { 58, 84, 64 }, { 60, 70, 96 } }),
					b:chance(0.6)
				)
			end
		end
	end
	local plate = b:box({ 2, 0.36, 0.05 }, { 0, 6.95, -0.78 }, "SmoothPlastic", IVORY, QUIET)
	b:label(plate, "Front", b.prop.text or "CONTROLADOS", {})
end
function Props.geladeira_vacinas(b)
	b:collider()
	b:box({ 2.7, 5.4, 2.3 }, { 0, 2.7, 0.1 }, "SmoothPlastic", b:wear({ 212, 212, 202 }))
	b:box({ 2.6, 3.9, 0.18 }, { 0, 3.35, -1.12 }, "SmoothPlastic", b:wear({ 220, 220, 210 }), QUIET)
	b:box({ 0.14, 1.3, 0.2 }, { 1, 3.4, -1.28 }, "Metal", b.palette.metal, QUIET)
	b:ball({ 1.6, 1, 0.04 }, { -0.3, 1.9, -1.22 }, "CorrodedMetal", b.palette.rust, { transparency = 0.35, shadow = false })
	local plate = b:box({ 1.2, 0.4, 0.03 }, { -0.3, 4.6, -1.23 }, "SmoothPlastic", IVORY, QUIET)
	b:label(plate, "Front", "NÃO ABRIR\nEM SILÊNCIO", { font = "SpecialElite" })
	local lamp = b:ball({ 0.12, 0.12, 0.08 }, { 0.9, 5.1, -1.24 }, "SmoothPlastic", { 226, 72, 52 }, { neon = true, shadow = false })
	local _ = lamp
end
function Props.cadeira_rodas(b)
	b:collider()
	for _, x in { -1.05, 1.05 } do
		b:cyl(2.2, 0.12, { x, 1.1, 0.4 }, "Metal", b.palette.metalDark, { axis = "x" })
		b:cyl(1.9, 0.14, { x, 1.1, 0.4 }, "Metal", b.palette.metal, { axis = "x", transparency = 0.6, shadow = false })
		b:cyl(0.6, 0.12, { x * 0.9, 0.3, -1.2 }, "SmoothPlastic", b.palette.rubber, { axis = "x", shadow = false })
		b:box({ 0.16, 0.16, 1.7 }, { x * 0.92, 2.25, -0.1 }, "Wood", b.palette.wood, QUIET)
		b:cyl(0.1, 1.7, { x * 0.86, 2.4, 0.95 }, "Metal", b.palette.metal, QUIET)
	end
	b:box({ 1.7, 0.14, 1.7 }, { 0, 1.6, 0 }, "Leather", b.palette.leather)
	b:box({ 1.7, 1.5, 0.12 }, { 0, 2.4, 0.95 }, "Leather", b.palette.leather, { rot = { 6, 0, 0 } })
	b:box({ 1.4, 0.08, 0.6 }, { 0, 0.45, -1.35 }, "Metal", b.palette.metal, { rot = { -16, 0, 0 }, shadow = false })
	b:box({ 1.3, 0.12, 0.9 }, { 0.1, 1.74, -0.2 }, "Fabric", Kit.BLANKET, { rot = { 0, 14, 0 }, shadow = false })
end
function Props.frascos(b)
	for index = 0, 3 do
		Kit.bottle(
			b,
			-0.38 + index * 0.26,
			0,
			0.14 * math.sin(index * 4),
			0.34 + 0.12 * (index % 3),
			b.rng:pick({ { 116, 70, 32 }, { 172, 188, 178 }, { 58, 84, 64 } })
		)
	end
	b:cyl(0.16, 0.36, { 0.2, 0.09, -0.24 }, "Glass", { 116, 70, 32 }, { axis = "x", transparency = 0.25, shadow = false })
end
function Props.prontuario(b)
	b:box({ 0.9, 0.05, 1.2 }, { 0, 0.03, 0 }, "Wood", b.palette.wood, QUIET)
	local sheet = b:box({ 0.8, 0.03, 1.05 }, { 0, 0.07, -0.04 }, "SmoothPlastic", IVORY, QUIET)
	b:label(
		sheet,
		"Top",
		b.prop.text or "PACIENTE ________\nACOMPANHANTE: SIM\nVISTO POR: ________",
		{ font = "SpecialElite", rotation = 180, maxDistance = 14 }
	)
	b:box({ 0.4, 0.07, 0.12 }, { 0, 0.1, 0.52 }, "Metal", b.palette.metal, QUIET)
end
function Props.etiqueta_patrimonio(b)
	local name = b.prop.data and b.prop.data.name
	b:box({ 0.8, 0.05, 0.3 }, { 0, 0.03, 0 }, "Metal", b.palette.metal, QUIET)
	local tag = b:box(
		{ 0.78, 0.3, 0.04 },
		{ 0, 0.18, 0.05 },
		"Metal",
		b.palette.brass,
		{ rot = { 14, 0, 0 }, query = true, shadow = false }
	)
	b:label(tag, "Front", b.prop.text or `NONADA\n{name or "PATRIMÔNIO"}`, { maxDistance = 14, pixels = 120 })
end
return Props
