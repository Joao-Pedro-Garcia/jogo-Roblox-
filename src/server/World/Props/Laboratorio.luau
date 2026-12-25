--!strict
-- Laboratórios, ensaio de vácuo e câmara do silêncio.
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Kitbash = require(Shared.Models.Kitbash)
local Kit = require(script.Parent.Parent.PropKit)
type B = Kitbash.Builder
local INK, IVORY, RED, QUIET = Kit.INK, Kit.IVORY, Kit.RED, Kit.QUIET
local TOP = { 58, 62, 60 } -- tampo de laboratório: pedra preta gasta
local FOAM = { 70, 74, 74 }
local Props: { [string]: (b: B) -> () } = {}

local function bench(b: B, w: number, d: number, bays: number)
	local paint = b:wear({ 128, 146, 134 })
	b:box({ w - 0.2, 2.6, d - 0.5 }, { 0, 1.6, 0.1 }, "Wood", paint)
	b:box({ w - 0.4, 0.3, d - 0.8 }, { 0, 0.15, 0.1 }, "SmoothPlastic", INK, QUIET)
	b:box({ w, 0.24, d }, { 0, 3.08, 0 }, "Slate", TOP)
	for bay = 1, bays do
		local x = -w / 2 + w * (bay - 0.5) / bays
		if bay % 2 == 1 then
			Kit.drawers(b, x, 0.4, -d / 2 + 0.3, w / bays - 0.15, 2.4, 3, "Wood", paint, if b:chance(0.2) then 2 else nil)
		else
			b:box({ w / bays - 0.2, 2.3, 0.08 }, { x, 1.6, -d / 2 + 0.31 }, "Wood", b:wear(paint), QUIET)
			b:box({ 0.1, 0.5, 0.12 }, { x + w / bays / 2 - 0.3, 2.1, -d / 2 + 0.24 }, "Metal", b.palette.metal, QUIET)
		end
	end
end
function Props.bancada_lab(b)
	b:collider({ 7, 3.2, 2.8 })
	bench(b, 7, 2.8, 4)
	b:box({ 7, 0.4, 0.12 }, { 0, 3.4, 1.34 }, "Slate", TOP, QUIET)
	b:cyl(0.12, 0.4, { 2.7, 3.4, 0.9 }, "Metal", b.palette.brass, QUIET)
end
function Props.bancada_pia(b)
	b:collider({ 5, 3.2, 2.8 })
	bench(b, 5, 2.8, 2)
	b:box({ 2, 0.06, 1.5 }, { 0.8, 3.21, 0 }, "SmoothPlastic", { 24, 26, 26 }, QUIET)
	b:cyl(0.13, 1.5, { 0.8, 3.9, 1 }, "Metal", b.palette.metal, QUIET)
	b:cyl(0.13, 0.9, { 0.8, 4.6, 0.6 }, "Metal", b.palette.metal, { axis = "z", shadow = false })
	-- escorredor de vidraria
	b:box({ 1.7, 1.6, 0.12 }, { -1.4, 4.1, 1.2 }, "Wood", b.palette.wood)
	for index = 0, 5 do
		b:cyl(
			0.05,
			0.5,
			{ -2 + (index % 3) * 0.6, 3.8 + math.floor(index / 3) * 0.7, 0.95 },
			"Wood",
			b.palette.woodDark,
			{ axis = "z", rot = { -20, 0, 0 }, shadow = false }
		)
	end
	b:cyl(0.4, 0.7, { -2, 3.9, 0.85 }, "Glass", b.palette.glass, { transparency = 0.5, shadow = false })
end
function Props.ilha_lab(b)
	b:collider({ 8, 3.2, 4.4 })
	bench(b, 8, 4.4, 4)
	-- prateleira central com reagentes
	for _, x in { -3.4, 3.4 } do
		b:box({ 0.14, 2.3, 0.14 }, { x, 4.35, 0 }, "Metal", b.palette.metal)
	end
	for _, y in { 4.3, 5.4 } do
		b:box({ 7, 0.1, 0.9 }, { 0, y, 0 }, "Wood", b.palette.wood)
		for index = 0, 6 do
			if b:chance(0.6) then
				Kit.bottle(
					b,
					-3 + index,
					y + 0.05,
					0,
					b.rng:range(0.45, 0.72),
					b.rng:pick({ { 116, 70, 32 }, { 172, 188, 178 }, { 60, 70, 96 } })
				)
			end
		end
	end
end
function Props.capela_exaustao(b)
	b:collider({ 5, 9.4, 3 })
	b:box({ 5, 3.2, 2.8 }, { 0, 1.6, 0.1 }, "Wood", b:wear({ 128, 146, 134 }))
	b:box({ 5, 0.2, 3 }, { 0, 3.3, 0 }, "Slate", TOP)
	b:box({ 5, 4, 0.14 }, { 0, 5.4, 1.4 }, "Metal", b.palette.enamel)
	for _, x in { -2.4, 2.4 } do
		b:box({ 0.2, 4, 2.8 }, { x, 5.4, 0 }, "Metal", b.palette.enamel)
	end
	b:box({ 5, 1.8, 2.9 }, { 0, 8.3, 0.02 }, "Metal", b:wear(b.palette.enamel))
	b:box({ 4.6, 1.7, 0.08 }, { 0, 6.5, -1.3 }, "Glass", b.palette.glass, { transparency = 0.6 })
	b:box({ 4.6, 0.14, 0.2 }, { 0, 5.6, -1.36 }, "Metal", b.palette.metal, QUIET)
	local lamp = b:box({ 3, 0.1, 0.4 }, { 0, 7.35, 0 }, "SmoothPlastic", { 210, 226, 214 }, { neon = true, shadow = false })
	b:light(lamp, "SurfaceLight", { face = "Bottom", brightness = 0.7, range = 7, color = { 208, 228, 214 } })
	b:cyl(0.9, 0.5, { 0, 3.65, 0.3 }, "Metal", b.palette.metalDark, QUIET)
	Kit.bottle(b, -1.5, 3.4, 0.4, 0.7, { 172, 188, 178 })
end
function Props.estante_amostras(b)
	b:collider()
	Kit.carcass(b, 5, 7.4, 1.5, "Metal", b:wear({ 132, 140, 134 }))
	local shelves = { 1.3, 2.35, 3.38, 4.5, 5.6 }
	Kit.shelves(b, 4.8, 1.4, shelves, "Metal", b.palette.metal)
	local gap = b.prop.data and b.prop.data.gap
	for row, y in { 0.16, 1.35, 2.4, 4.55, 5.65 } do
		for index = 0, 5 do
			-- na versão "falta uma", a ausência tem o contorno limpo na poeira
			if gap and row == 4 and index == 3 then
				b:cyl(0.6, 0.02, { -2 + index * 0.8, y + 0.02, 0 }, "SmoothPlastic", IVORY, QUIET)
			elseif b:chance(0.72) then
				local tall = b.rng:range(0.5, 0.8)
				b:cyl(
					0.52,
					tall,
					{ -2 + index * 0.8, y + tall / 2, 0 },
					"Glass",
					{ 168, 176, 140 },
					{ transparency = 0.35, shadow = false }
				)
				b:cyl(0.54, 0.12, { -2 + index * 0.8, y + tall, 0 }, "Metal", b.palette.metalDark, QUIET)
			end
		end
	end
end
function Props.banqueta(b)
	b:collider()
	b:cyl(1.4, 0.22, { 0, 2.2, 0 }, "Wood", b:wear(b.palette.wood))
	b:cyl(0.16, 2, { 0, 1.1, 0 }, "Metal", b.palette.metal, QUIET)
	for index = 0, 1 do
		b:box({ 1.4, 0.12, 0.14 }, { 0, 0.1, 0 }, "Metal", b.palette.metalDark, { rot = { 0, index * 90 + 20, 0 }, shadow = false })
	end
end
function Props.microscopio(b)
	b:box({ 0.8, 0.14, 1.1 }, { 0, 0.07, 0 }, "Metal", INK, QUIET)
	b:box({ 0.2, 1, 0.24 }, { 0, 0.6, 0.35 }, "Metal", INK, { rot = { -8, 0, 0 }, shadow = false })
	b:box({ 0.6, 0.08, 0.6 }, { 0, 0.55, -0.1 }, "Metal", b.palette.metalDark, QUIET)
	b:cyl(0.24, 0.9, { 0, 1.1, -0.05 }, "Metal", b.palette.brass, { rot = { -18, 0, 0 }, shadow = false })
	b:cyl(0.18, 0.14, { 0, 1.5, 0.1 }, "Metal", INK, { rot = { -18, 0, 0 }, shadow = false })
end
function Props.vidraria(b)
	b:ball({ 0.7, 0.7, 0.7 }, { -0.45, 0.38, 0 }, "Glass", b.palette.glass, { transparency = 0.5, shadow = false })
	b:cyl(0.2, 0.55, { -0.45, 0.9, 0 }, "Glass", b.palette.glass, { transparency = 0.5, shadow = false })
	b:ball({ 0.6, 0.3, 0.6 }, { -0.45, 0.22, 0 }, "SmoothPlastic", { 96, 60, 36 }, { transparency = 0.25, shadow = false })
	b:cyl(0.4, 0.75, { 0.2, 0.38, 0.1 }, "Glass", b.palette.glass, { transparency = 0.5, shadow = false })
	b:box({ 0.6, 0.35, 0.3 }, { 0.6, 0.18, -0.15 }, "Wood", b.palette.wood, QUIET)
	for index = 0, 2 do
		b:cyl(0.1, 0.6, { 0.42 + index * 0.18, 0.42, -0.15 }, "Glass", b.palette.glass, { transparency = 0.4, shadow = false })
	end
end
function Props.balanca_precisao(b)
	b:box({ 1.4, 0.2, 1 }, { 0, 0.1, 0 }, "Wood", b.palette.woodDark, QUIET)
	b:box({ 1.36, 1.05, 0.96 }, { 0, 0.74, 0 }, "Glass", b.palette.glass, { transparency = 0.8, shadow = false })
	b:box({ 0.08, 0.9, 0.08 }, { 0, 0.65, 0 }, "Metal", b.palette.brass, QUIET)
	-- pende para o lado do prato vazio
	b:box({ 1, 0.06, 0.06 }, { 0, 1.05, 0 }, "Metal", b.palette.brass, { rot = { 0, 0, 9 }, shadow = false })
	b:cyl(0.4, 0.05, { -0.45, 0.42, 0 }, "Metal", b.palette.brass, QUIET)
	b:cyl(0.4, 0.05, { 0.45, 0.6, 0 }, "Metal", b.palette.brass, QUIET)
	b:cyl(0.16, 0.2, { 0.45, 0.72, 0 }, "Metal", b.palette.metal, QUIET)
end
local BOARDS = {
	"Δm = m(cheio) − m(vazio)\n= 0,31 g ???\n\nrepetir sem ninguém na sala",
	"43 + 1 = 43\n43 + 1 = 43\n43 + 1 = 43",
	"o vácuo não puxa.\no que está fora é que QUER ENTRAR",
	"a taxa de saída é constante\nlogo: há alguém contando",
}
function Props.quadro_negro(b)
	b:box({ 7, 4, 0.16 }, { 0, 2, 0.1 }, "Wood", b.palette.wood)
	local slate = b:box({ 6.6, 3.6, 0.06 }, { 0, 2, 0 }, "Slate", { 44, 62, 54 }, QUIET)
	b:label(
		slate,
		"Front",
		b.prop.text or BOARDS[(b.prop.variant or 1) % #BOARDS + 1],
		{ font = "Kalam", color = { 206, 210, 200 }, transparency = 0.12 }
	)
	b:box({ 6.4, 0.1, 0.32 }, { 0, 0.12, -0.1 }, "Wood", b.palette.wood, QUIET)
	b:box({ 0.6, 0.16, 0.22 }, { 2.4, 0.25, -0.12 }, "Fabric", IVORY, QUIET)
end
function Props.cilindros_gas(b)
	b:collider()
	for index, tone in { { 62, 96, 74 }, { 168, 160, 140 }, { 134, 52, 42 } } :: { any } do
		local x = -1.95 + index * 0.98
		b:cyl(0.88, 4.8, { x, 2.4, 0.1 }, "Metal", b:wear(tone))
		b:ball({ 0.88, 0.8, 0.88 }, { x, 4.8, 0.1 }, "Metal", b:wear(tone), QUIET)
		b:cyl(0.26, 0.5, { x, 5.4, 0.1 }, "Metal", b.palette.brass, QUIET)
	end
	b:box({ 3, 0.14, 0.1 }, { 0, 3.4, -0.4 }, "Metal", b.palette.metalDark, QUIET)
end

-- ===== vácuo =====
function Props.campanula_vacuo(b)
	b:collider({ 4.4, 7.4, 4.4 })
	b:box({ 4, 2.6, 4 }, { 0, 1.3, 0 }, "Metal", b:wear(b.palette.metalDark))
	b:cyl(4.3, 0.5, { 0, 2.85, 0 }, "Metal", b.palette.metal)
	b:cyl(3.7, 3, { 0, 4.6, 0 }, "Glass", b.palette.glass, { transparency = 0.66 })
	b:ball({ 3.7, 2.4, 3.7 }, { 0, 6.1, 0 }, "Glass", b.palette.glass, { transparency = 0.66 })
	b:cyl(0.5, 0.4, { 0, 7.35, 0 }, "Metal", b.palette.brass, QUIET)
	if b.prop.data and b.prop.data.cracked then
		for index = 0, 4 do
			b:box(
				{ 0.03, 1.6, 0.03 },
				{ 1.2 + 0.3 * math.sin(index * 2), 5, -1.45 + index * 0.12 },
				"SmoothPlastic",
				{ 232, 238, 236 },
				{ rot = { 10, 0, index * 34 }, shadow = false }
			)
		end
		b:box({ 1.6, 0.03, 1.2 }, { 0.8, 3.12, -0.8 }, "Glass", b.palette.glass, { transparency = 0.3, shadow = false })
	else
		-- a cadeirinha do ensaio: vazia, e o pó no assento tem marca
		b:box({ 0.7, 0.06, 0.7 }, { 0, 3.75, 0 }, "Wood", b.palette.wood, QUIET)
		b:box({ 0.7, 0.8, 0.06 }, { 0, 4.15, 0.32 }, "Wood", b.palette.wood, QUIET)
		Kit.legs(b, 0.66, 0.66, 0.65, 0.07, "Wood", b.palette.wood, 3.1)
	end
end
function Props.bomba_vacuo(b)
	b:collider()
	b:box({ 3.4, 0.4, 2.2 }, { 0, 0.2, 0 }, "Concrete", { 120, 118, 110 }, QUIET)
	b:cyl(1.5, 1.8, { -0.8, 1.2, 0 }, "Metal", b:wear({ 74, 96, 88 }), { axis = "x" })
	b:box({ 1.2, 1.6, 1.5 }, { 0.95, 1.2, 0 }, "Metal", b:wear({ 74, 96, 88 }))
	b:cyl(1.8, 0.2, { 0.2, 1.3, 0 }, "Metal", b.palette.metalDark, { axis = "x", shadow = false })
	b:cyl(0.4, 1.6, { 1, 2.4, 0.3 }, "CorrodedMetal", b.palette.rust, QUIET)
	b:cyl(0.6, 0.12, { -0.8, 2.05, -0.5 }, "SmoothPlastic", IVORY, { axis = "z", shadow = false })
end
function Props.painel_vacuo(b)
	b:collider()
	b:box({ 4.2, 3, 1.7 }, { 0, 1.5, 0 }, "Metal", b:wear({ 112, 124, 118 }))
	b:box({ 4.2, 4, 0.8 }, { 0, 5, 0.42 }, "Metal", b:wear({ 112, 124, 118 }))
	for index = 0, 3 do
		b:cyl(
			0.82,
			0.1,
			{ -1.45 + (index % 2) * 1.1, 5.9 - math.floor(index / 2) * 1.2, -0.02 },
			"SmoothPlastic",
			IVORY,
			{ axis = "z", shadow = false }
		)
		b:box(
			{ 0.05, 0.34, 0.04 },
			{ -1.45 + (index % 2) * 1.1, 6 - math.floor(index / 2) * 1.2, -0.09 },
			"SmoothPlastic",
			RED,
			{ rot = { 0, 0, index * 38 - 60 }, shadow = false }
		)
	end
	local screen = b:box({ 1.5, 1.2, 0.08 }, { 1.1, 5.6, -0.02 }, "SmoothPlastic", Kit.SCREEN, QUIET)
	b:label(screen, "Front", "0,000", { font = "RobotoMono", color = Kit.AMBER, lightInfluence = 0.1 })
	for index = 0, 5 do
		b:cyl(0.16, 0.12, { -1.5 + index * 0.6, 3.06, -0.4 }, "SmoothPlastic", if index == 2 then RED else INK, QUIET)
	end
end
function Props.tanque_dewar(b)
	b:collider()
	b:cyl(1.9, 3.4, { 0, 1.8, 0 }, "Metal", b:wear({ 176, 182, 180 }))
	b:ball({ 1.9, 1.2, 1.9 }, { 0, 3.5, 0 }, "Metal", { 176, 182, 180 }, QUIET)
	b:cyl(0.5, 0.7, { 0, 4.2, 0 }, "Metal", b.palette.metalDark, QUIET)
	b:cyl(1.96, 0.3, { 0, 2.6, 0 }, "SmoothPlastic", { 190, 148, 44 }, QUIET)
end
function Props.piso_raspado(b)
	-- as marcas convergem para o centro: arrastaram coisas PARA lá
	b:cyl(3.4, 0.03, { 0, 0.02, 0 }, "Concrete", { 44, 42, 40 }, QUIET)
	for index = 0, 9 do
		local angle = index * 36 + 9 * math.sin(index * 3)
		local r = math.rad(angle)
		local long = 2.6 + 1.2 * math.abs(math.sin(index * 5))
		b:box(
			{ long, 0.03, 0.16 },
			{ math.cos(r) * (1.8 + long / 2), 0.03, -math.sin(r) * (1.8 + long / 2) },
			"Concrete",
			{ 58, 54, 50 },
			{ rot = { 0, angle, 0 }, shadow = false }
		)
	end
end

-- ===== câmara do silêncio =====
function Props.painel_anecoico(b)
	b:collider()
	b:box({ 4, 11, 0.3 }, { 0, 5.5, 0.34 }, "Fabric", { 46, 50, 50 })
	local scraped = b.prop.data and b.prop.data.scraped
	for row = 0, 5 do
		for column = 0, 1 do
			local y = 0.92 + row * 1.83
			if not (scraped and row == 2 and column == 0) then
				local upright = (row + column) % 2 == 0
				b:wedge(
					{ if upright then 1.9 else 1.75, 0.8, if upright then 1.75 else 1.9 },
					{ -1 + column * 2, y, -0.12 },
					"Fabric",
					b:wear(FOAM, 0.2),
					{
						rot = { -90, 0, if upright then 0 else 90 },
						shadow = false,
					}
				)
			end
		end
	end
	if scraped then
		for index = 0, 4 do
			b:box(
				{ 0.06, 1.3, 0.04 },
				{ -1.5 + index * 0.22, 4.5, 0.16 },
				"Fabric",
				{ 150, 140, 120 },
				{ rot = { 0, 0, 5 }, shadow = false }
			)
		end
	end
end
function Props.cadeira_escuta(b)
	b:collider({ 2.8, 4.4, 3 })
	b:cyl(1.8, 0.2, { 0, 0.1, 0 }, "Metal", b.palette.metalDark, QUIET)
	b:cyl(0.4, 1.2, { 0, 0.8, 0 }, "Metal", b.palette.metal, QUIET)
	b:box({ 2.3, 0.6, 2.3 }, { 0, 1.55, 0 }, "Leather", b.palette.leather)
	b:box({ 2.2, 2.6, 0.5 }, { 0, 3.1, 1.15 }, "Leather", b.palette.leather, { rot = { 10, 0, 0 } })
	for _, x in { -1.25, 1.25 } do
		b:box({ 0.3, 0.3, 2 }, { x, 2.4, 0 }, "Leather", b.palette.leather, QUIET)
		b:box({ 0.36, 0.1, 0.3 }, { x, 2.58, -0.5 }, "Leather", INK, QUIET) -- correias dos pulsos
		b:cyl(0.7, 0.3, { x * 0.75, 4, 1 }, "SmoothPlastic", INK, { axis = "x", shadow = false }) -- conchas de ouvido
	end
end
function Props.microfone_pedestal(b)
	b:collider({ 0.6, 5, 0.6 })
	b:cyl(1.3, 0.16, { 0, 0.08, 0 }, "Metal", INK, QUIET)
	b:cyl(0.09, 4.6, { 0, 2.4, 0 }, "Metal", b.palette.metal)
	b:cyl(0.42, 0.7, { 0, 4.9, -0.1 }, "Metal", b.palette.metal, { rot = { 14, 0, 0 }, shadow = false })
	b:cyl(0.46, 0.16, { 0, 4.85, -0.1 }, "Metal", INK, { rot = { 14, 0, 0 }, shadow = false })
	b:cyl(0.05, 1.3, { 0.5, 0.05, 0.3 }, "SmoothPlastic", INK, { axis = "x", rot = { 0, 30, 0 }, shadow = false })
end
function Props.mesa_gravacao(b)
	b:collider({ 5, 2.7, 2.2 })
	b:box({ 5, 0.16, 2.2 }, { 0, 2.6, 0 }, "Wood", b.palette.wood)
	Kit.legs(b, 4.8, 2, 2.5, 0.2, "Metal", b.palette.metalDark)
	b:box({ 3, 1.5, 1.1 }, { -0.6, 3.45, 0.3 }, "Metal", b:wear({ 120, 122, 114 }))
	for _, x in { -1.35, 0.15 } do
		local reel = b:cyl(1.15, 0.14, { x, 3.6, -0.32 }, "SmoothPlastic", { 52, 40, 34 }, { axis = "z", name = "Rolo", shadow = false })
		reel:SetAttribute("Spin", Vector3.new(70, 0, 0))
		b:cyl(0.4, 0.18, { x, 3.6, -0.34 }, "Metal", b.palette.metal, { axis = "z", shadow = false })
	end
	b.model:SetAttribute("Active", b:chance(0.6))
	b:tag("Mecanismo")
	b:box({ 1.2, 0.3, 0.9 }, { 1.7, 2.83, 0 }, "SmoothPlastic", INK, QUIET)
	b:box({ 0.9, 0.04, 1.1 }, { -2, 2.7, -0.4 }, "SmoothPlastic", IVORY, { rot = { 0, 11, 0 }, shadow = false })
end
function Props.pedestal_peca(b)
	b:collider()
	b:box({ 2, 0.4, 2 }, { 0, 0.2, 0 }, "Granite", { 66, 66, 64 }, QUIET)
	b:box({ 1.5, 2.7, 1.5 }, { 0, 1.75, 0 }, "Wood", b.palette.woodDark)
	b:box({ 2, 0.3, 2 }, { 0, 3.25, 0 }, "Wood", b.palette.wood)
	b:box({ 1.6, 0.05, 1.6 }, { 0, 3.42, 0 }, "Fabric", { 92, 34, 34 }, QUIET)
	local plate = b:box({ 1.1, 0.4, 0.05 }, { 0, 2.6, -0.78 }, "Metal", b.palette.brass, QUIET)
	b:label(plate, "Front", b.prop.text or "SEM TÍTULO", {})
end
function Props.ninho_espuma(b)
	b:collider({ 5, 1.2, 4 })
	for index = 0, 10 do
		local r = math.rad(index * 33)
		b:wedge({ 1.5, 0.7, 1.3 }, { math.cos(r) * 1.7, 0.4 + 0.5 * (index % 3) * 0.6, math.sin(r) * 1.3 }, "Fabric", b:wear(FOAM, 0.3), {
			rot = { index * 23 % 60 - 30, index * 33, index * 17 % 50 - 25 },
			shadow = index % 2 == 0,
		})
	end
	b:cyl(2.2, 0.12, { 0, 0.4, 0 }, "Fabric", { 40, 42, 42 }, QUIET)
	-- no meio, do tamanho de alguém encolhido, o fundo está gasto e brilha
	b:ball({ 1.7, 0.08, 1.2 }, { 0, 0.48, 0 }, "Fabric", { 128, 120, 104 }, QUIET)
end
return Props
