--!strict
-- As quatro saídas. O rótulo "Estado" é escrito pelo serviço Extraction; peças com Block deixam de colidir quando abertas.
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Kitbash = require(Shared.Models.Kitbash)
local Kit = require(script.Parent.Parent.PropKit)
type B = Kitbash.Builder
local INK, IVORY, RED, QUIET = Kit.INK, Kit.IVORY, Kit.RED, Kit.QUIET
local HAZARD = { 198, 156, 44 }
local GATE = { 96, 104, 98 }
local Props: { [string]: (b: B) -> () } = {}

local function sign(b: B, size: { number }, at: { number }, text: string, glow: boolean?): Part
	local plate = b:box(size, at, "SmoothPlastic", if glow then { 34, 74, 50 } else INK, QUIET)
	local label = b:label(plate, "Front", text, {
		color = if glow then { 212, 240, 214 } else Kit.AMBER,
		lightInfluence = if glow then 0.1 else 0.25,
		brightness = if glow then 1.6 else 1.1,
		maxDistance = 110,
	})
	label.Name = "Estado"
	return plate
end
local function moving(part: Part, slide: Vector3, seconds: number, blocks: boolean?)
	part:SetAttribute("Slide", slide)
	part:SetAttribute("Time", seconds)
	if blocks then
		part:SetAttribute("Block", true)
	end
end

function Props.catraca_saida(b)
	-- pórtico: dois gabinetes já existem ao lado (catraca_gabinete); aqui ficam os braços e o letreiro
	for _, x in { -3.4, 3.4 } do
		b:box({ 0.4, 12.6, 0.6 }, { x, 6.3, 0 }, "Metal", b:wear(GATE))
	end
	b:box({ 7.2, 1.5, 0.7 }, { 0, 11.6, 0 }, "Metal", b:wear(GATE))
	local plate = sign(b, { 5.6, 1.1, 0.06 }, { 0, 11.6, -0.4 }, b.prop.text or "SAÍDA", true)
	b:light(plate, "SurfaceLight", { face = "Front", brightness = 0.8, range = 14, angle = 120, color = { 160, 226, 176 } })
	local small = b:box({ 5.6, 0.6, 0.05 }, { 0, 10.4, -0.38 }, "SmoothPlastic", IVORY, QUIET)
	b:label(small, "Front", "MOSTRE AS MÃOS", {})
	for index = 0, 2 do
		local arm = b:cyl(
			0.16,
			1.5,
			{ -0.75, 2.7, 0 },
			"Metal",
			b.palette.metal,
			{ axis = "x", rot = { index * 120, 0, 0 }, name = "Braco", shadow = false }
		)
		arm:SetAttribute("Turn", Vector3.new(120, 0, 0))
		arm:SetAttribute("Time", 0.45)
	end
	b.model:SetAttribute("Active", false)
	b:tag("Mecanismo")
end
function Props.catraca_gabinete(b)
	b:collider()
	b:box({ 1.2, 3.2, 1.6 }, { 0, 1.6, 0 }, "Metal", b:wear({ 122, 134, 124 }))
	b:box({ 1.26, 0.2, 1.66 }, { 0, 3.3, 0 }, "Metal", b.palette.metal, QUIET)
	b:box({ 0.7, 0.4, 0.05 }, { 0, 2.6, -0.82 }, "SmoothPlastic", INK, QUIET)
end
local function railing(b: B, w: number)
	b:collider()
	b:box({ w, 0.16, 0.2 }, { 0, 3.5, 0 }, "Metal", b:wear(GATE))
	b:box({ w, 0.16, 0.2 }, { 0, 0.5, 0 }, "Metal", GATE, QUIET)
	local count = math.max(1, math.floor(w / 0.8))
	for index = 0, count do
		b:box({ 0.1, 3, 0.1 }, { -w / 2 + 0.05 + (w - 0.1) * index / count, 2, 0 }, "Metal", GATE, QUIET)
	end
end
function Props.grade_saida_4(b)
	railing(b, 4)
end
function Props.grade_saida_2(b)
	railing(b, 2)
end
function Props.grade_saida_1(b)
	railing(b, 1)
end
local function zone(b: B, w: number, d: number)
	for _, side in { -1, 1 } do
		b:box({ w, 0.03, 0.3 }, { 0, 0.03, side * (d / 2 - 0.15) }, "SmoothPlastic", HAZARD, QUIET)
		b:box({ 0.3, 0.03, d }, { side * (w / 2 - 0.15), 0.03, 0 }, "SmoothPlastic", HAZARD, QUIET)
	end
	for index = 0, 5 do
		b:box(
			{ 0.5, 0.025, 1.1 },
			{ -w / 2 + 1.3 + index * (w - 2.6) / 5, 0.03, 0 },
			"SmoothPlastic",
			HAZARD,
			{ rot = { 0, 35, 0 }, transparency = 0.35, shadow = false }
		)
	end
end
function Props.zona_embarque(b)
	zone(b, 12, 10)
end
function Props.zona_embarque_menor(b)
	zone(b, 9, 7)
end

-- ===== elevador =====
function Props.elev_cabine(b)
	b:box({ 14.6, 0.12, 13.2 }, { 0, 0.07, 0 }, "DiamondPlate", b:wear({ 92, 92, 88 }), QUIET)
	b:box({ 14.8, 0.4, 13.5 }, { 0, 11.2, 0 }, "Metal", b:wear({ 74, 78, 74 }))
	for _, x in { -5, 5 } do
		b:cyl(0.16, 3.2, { x, 13, 0 }, "Metal", INK, QUIET)
	end
	b:cyl(2.2, 0.5, { 0, 13.6, 0 }, "Metal", b.palette.rust, { axis = "x", shadow = false })
	local lamp = b:box({ 4, 0.14, 1 }, { 0, 10.95, 0 }, "SmoothPlastic", { 244, 226, 180 }, { neon = true, shadow = false })
	b:light(lamp, "PointLight", { brightness = 0.9, range = 18, color = { 255, 226, 176 } })
end
local function cageWall(b: B, w: number)
	b:collider()
	b:box({ w, 3.4, 0.24 }, { 0, 1.7, 0 }, "Metal", b:wear({ 118, 104, 72 }))
	b:box({ w, 0.3, 0.34 }, { 0, 10.8, 0 }, "Metal", GATE, QUIET)
	local count = math.floor(w / 1.5)
	for index = 0, count do
		b:box({ 0.14, 7.4, 0.14 }, { -w / 2 + 0.1 + (w - 0.2) * index / count, 7.1, 0 }, "Metal", GATE, QUIET)
	end
	b:box({ w, 0.16, 0.16 }, { 0, 7, 0 }, "Metal", GATE, QUIET)
end
function Props.elev_lateral(b)
	cageWall(b, 13.1)
end
function Props.elev_fundo(b)
	cageWall(b, 14.8)
end
function Props.elev_frente(b)
	b:collider()
	b:box({ 3.9, 11, 0.4 }, { 0, 5.5, 0 }, "Metal", b:wear({ 118, 104, 72 }))
	for index = 0, 3 do
		b:box(
			{ 3.4, 0.5, 0.1 },
			{ 0, 0.6 + index * 0.9, -0.24 },
			"SmoothPlastic",
			if index % 2 == 0 then HAZARD else INK,
			{ rot = { 0, 0, 0 }, shadow = false }
		)
	end
end
function Props.elev_porta(b)
	-- pantográfica em duas folhas que se recolhem para os lados
	for _, side in { -1, 1 } do
		local leaf = b:box(
			{ 3.4, 9.6, 0.12 },
			{ side * 1.75, 4.9, 0 },
			"Metal",
			GATE,
			{ transparency = 0.75, collide = true, name = "Folha", shadow = false }
		)
		moving(leaf, Vector3.new(side * 3, 0, 0), 1.4, true)
		for index = 0, 3 do
			local bar = b:box({ 0.14, 9.6, 0.2 }, { side * (0.25 + index * 1), 4.9, 0 }, "Metal", b:wear(GATE), { name = "Folha" })
			moving(bar, Vector3.new(side * (3 - index * 0.85), 0, 0), 1.4)
			if index < 3 then
				local cross = b:box(
					{ 0.09, 3.3, 0.1 },
					{ side * (0.75 + index * 1), 3 + index * 1.6, 0 },
					"Metal",
					GATE,
					{ rot = { 0, 0, 18 }, name = "Folha", shadow = false }
				)
				moving(cross, Vector3.new(side * (2.6 - index * 0.85), 0, 0), 1.4)
			end
		end
	end
	b:box({ 7, 0.5, 0.5 }, { 0, 9.9, 0 }, "Metal", b.palette.metalDark, QUIET)
	b.model:SetAttribute("Active", false)
	b:tag("Mecanismo")
end
function Props.elev_painel(b)
	b:box({ 1.7, 2.6, 0.24 }, { 0, 1.3, 0.05 }, "Metal", b.palette.metal)
	sign(b, { 1.4, 0.6, 0.05 }, { 0, 2.15, -0.09 }, "NO FUNDO")
	for index = 0, 1 do
		b:cyl(
			0.5,
			0.14,
			{ 0, 1.35 - index * 0.7, -0.12 },
			"SmoothPlastic",
			if index == 0 then { 64, 128, 84 } else RED,
			{ axis = "z", query = true, shadow = false }
		)
	end
end
local function crankWheel(b: B, y: number, z: number, radius: number)
	b:cyl(0.26, 0.8, { 0, y, z + 0.3 }, "Metal", b.palette.metal, { axis = "z", shadow = false })
	for index = 0, 2 do
		local arm = b:box(
			{ radius * 2, 0.16, 0.12 },
			{ 0, y, z },
			"Metal",
			b.palette.metalDark,
			{ rot = { 0, 0, index * 60 }, name = "Manivela", query = true, shadow = false }
		)
		arm:SetAttribute("Turn", Vector3.new(0, 0, 1080))
		arm:SetAttribute("Time", 6)
	end
	local grip = b:cyl(0.24, 0.7, { 0, y + radius, z - 0.35 }, "Wood", b.palette.wood, { axis = "z", name = "Manivela", shadow = false })
	-- o cilindro gira os próprios eixos: o pivô vai no espaço dele
	grip:SetAttribute("Pivot", Vector3.new(0, -radius, 0))
	grip:SetAttribute("Turn", Vector3.new(1080, 0, 0))
	grip:SetAttribute("Time", 6)
	b.model:SetAttribute("Active", false)
	b:tag("Mecanismo")
end
function Props.elev_manivela(b)
	b:box({ 1.6, 1.8, 0.3 }, { 0, 1.5, 0.3 }, "Metal", b:wear({ 134, 52, 44 }))
	crankWheel(b, 1.5, -0.1, 1)
	local plate = b:box({ 1.5, 0.36, 0.04 }, { 0, 2.75, 0.1 }, "SmoothPlastic", IVORY, QUIET)
	b:label(plate, "Front", "SEM ENERGIA: GIRAR", {})
end

-- ===== doca =====
function Props.ambulancia(b)
	b:collider({ 6.4, 7, 11 })
	local white, green = b:wear({ 206, 202, 184 }, 0.1), { 62, 96, 78 }
	b:box({ 6.2, 5, 7.2 }, { 0, 4.1, 1.7 }, "SmoothPlastic", white) -- baú
	b:box({ 6, 2.6, 3.4 }, { 0, 2.8, -3.6 }, "SmoothPlastic", white) -- capô/cabine
	b:box({ 5.8, 2.4, 2.2 }, { 0, 5, -2.6 }, "SmoothPlastic", white)
	b:box({ 5.2, 1.7, 0.1 }, { 0, 5.1, -3.75 }, "Glass", { 52, 62, 62 }, { rot = { 14, 0, 0 }, reflectance = 0.25, shadow = false })
	b:box({ 6.26, 0.6, 7.24 }, { 0, 3.4, 1.7 }, "SmoothPlastic", green, QUIET)
	b:box({ 6.06, 0.5, 3.44 }, { 0, 3.3, -3.6 }, "SmoothPlastic", green, QUIET)
	for _, x in { -2.9, 2.9 } do
		for _, z in { -3.5, 3.3 } do
			b:cyl(2.1, 0.9, { x, 1.05, z }, "SmoothPlastic", b.palette.rubber, { axis = "x" })
			b:cyl(1, 0.94, { x, 1.05, z }, "Metal", b.palette.metal, { axis = "x", shadow = false })
		end
		local lamp = b:cyl(0.8, 0.14, { x * 0.72, 2.9, -5.32 }, "Glass", { 255, 238, 196 }, { axis = "z", neon = x > 0, shadow = false })
		if x > 0 then
			b:light(lamp, "SpotLight", { face = "Left", brightness = 1.1, range = 24, angle = 60, color = { 255, 232, 184 } })
		end
	end
	b:box({ 6.2, 0.5, 0.3 }, { 0, 1.8, -5.4 }, "Metal", b.palette.metal, QUIET)
	b:cyl(0.9, 0.6, { 0, 6.9, 0.4 }, "Glass", { 190, 46, 36 }, { transparency = 0.2, shadow = false })
	-- portas traseiras: uma aberta para a doca
	b:box({ 3, 4.4, 0.14 }, { -1.55, 4.1, 5.35 }, "SmoothPlastic", white, QUIET)
	b:box({ 3, 4.4, 0.14 }, { 3.9, 4.1, 6.1 }, "SmoothPlastic", white, { rot = { 0, -64, 0 } })
	b:box({ 2.8, 4.3, 0.05 }, { 1.55, 4.1, 5.33 }, "SmoothPlastic", { 18, 18, 16 }, QUIET)
	for _, side in { -1, 1 } do
		local plate = b:box({ 0.05, 0.9, 4.4 }, { side * 3.15, 5.2, 1.7 }, "SmoothPlastic", white, { transparency = 1, shadow = false })
		b:label(plate, if side < 0 then "Left" else "Right", "AMBULÂNCIA", { color = RED })
	end
	sign(b, { 2.4, 0.5, 0.05 }, { -1.55, 5.7, 5.45 }, "").CFrame *= CFrame.Angles(0, math.pi, 0)
end
function Props.portao_doca(b)
	for _, x in { -5.9, 5.9 } do
		b:box({ 0.4, 12.4, 0.7 }, { x, 6.2, 0 }, "Metal", b.palette.metalDark)
	end
	b:box({ 12, 1.4, 0.7 }, { 0, 11.9, 0 }, "Metal", b:wear(GATE))
	sign(b, { 5, 0.9, 0.05 }, { 0, 11.9, -0.39 }, "DOCA")
	for index = 0, 6 do
		local slat = b:box(
			{ 11.4, 1.5, 0.18 },
			{ 0, 0.85 + index * 1.55, 0.1 },
			"CorrodedMetal",
			b:wear({ 118, 122, 112 }, 0.2),
			{ collide = true, name = "Folha", shadow = index % 3 == 0 }
		)
		moving(slat, Vector3.new(0, 10.6 - index * 1.45, 0), 7, true)
	end
	b.model:SetAttribute("Active", false)
	b:tag("Mecanismo")
end
function Props.manivela_doca(b)
	b:box({ 1.8, 2.4, 0.5 }, { 0, 3.7, 0.3 }, "Metal", b:wear({ 184, 144, 42 }))
	b:cyl(0.12, 3, { 0.6, 1.6, 0.35 }, "Metal", b.palette.metal, QUIET)
	crankWheel(b, 3.7, -0.2, 0.95)
	local plate = b:box({ 1.7, 0.36, 0.04 }, { 0, 5.15, 0.04 }, "SmoothPlastic", IVORY, QUIET)
	b:label(plate, "Front", "PORTÃO", {})
end
function Props.claviculario(b)
	b:box({ 2.8, 2.8, 0.14 }, { 0, 1.4, 0.14 }, "Metal", b:wear({ 112, 124, 112 }))
	for _, x in { -1.35, 1.35 } do
		b:box({ 0.1, 2.8, 0.4 }, { x, 1.4, 0 }, "Metal", { 112, 124, 112 }, QUIET)
	end
	b:box({ 2.6, 2.6, 0.08 }, { -2, 1.4, -0.9 }, "Metal", b:wear({ 112, 124, 112 }), { rot = { 0, 68, 0 }, shadow = false })
	for index = 0, 8 do
		local x, y = -0.85 + (index % 3) * 0.85, 2.3 - math.floor(index / 3) * 0.8
		b:box({ 0.08, 0.08, 0.2 }, { x, y, 0 }, "Metal", b.palette.brass, QUIET)
		if index % 4 ~= 1 then
			b:box({ 0.14, 0.42, 0.05 }, { x, y - 0.25, -0.05 }, "Metal", b:wear(b.palette.brass, 0.3), QUIET)
		end
	end
end

-- ===== trilhos =====
function Props.boca_tunel(b)
	b:box({ 6, 8.6, 0.1 }, { 0, 4.3, 0.55 }, "Neon", { 0, 0, 0 }, QUIET)
	for _, x in { -3.3, 3.3 } do
		b:box({ 1, 8.4, 1.2 }, { x, 4.2, 0 }, "Concrete", b:wear({ 118, 112, 100 }))
	end
	for index = 0, 4 do
		local r = math.rad(18 + index * 36)
		b:box(
			{ 2.3, 1, 1.2 },
			{ math.cos(r) * 3.1, 8 + math.sin(r) * 1.4, 0 },
			"Concrete",
			b:wear({ 118, 112, 100 }),
			{ rot = { 0, 0, math.deg(r) - 90 } }
		)
	end
	local plate = b:box({ 2.4, 0.7, 0.06 }, { 0, 8.7, -0.66 }, "SmoothPlastic", IVORY, QUIET)
	b:label(plate, "Front", "212 m", {})
end
local function track(b: B, long: number)
	for index = 0, math.floor(long / 1.25) - 1 do
		b:box({ 0.6, 0.2, 3.4 }, { -long / 2 + 0.6 + index * 1.25, 0.1, 0 }, "Wood", b:wear(b.palette.woodDark, 0.2), QUIET)
	end
	for _, z in { -1.2, 1.2 } do
		b:box({ long, 0.24, 0.2 }, { 0, 0.32, z }, "Metal", b.palette.rust, QUIET)
	end
end
function Props.trilho_saida(b)
	track(b, 5)
end
function Props.agulha_saida(b)
	track(b, 5)
	local dir = (b.prop.data and b.prop.data.dir) or 1
	for _, z in { -0.9, 0.9 } do
		local blade = b:box(
			{ 4.4, 0.22, 0.16 },
			{ 0, 0.35, z },
			"Metal",
			b.palette.metal,
			{ rot = { 0, dir * 9, 0 }, name = "Agulha", shadow = false }
		)
		blade:SetAttribute("Turn", Vector3.new(0, dir * -9, 0))
		blade:SetAttribute("Time", 0.8)
	end
	b:box({ 0.9, 0.5, 0.9 }, { 0, 0.25, 2.7 }, "Metal", b.palette.metalDark)
	local lever = b:box(
		{ 0.18, 3, 0.18 },
		{ 0, 1.9, 2.7 },
		"Metal",
		b.palette.metal,
		{ rot = { 0, 0, dir * 26 }, name = "Alavanca", query = true }
	)
	lever:SetAttribute("Pivot", Vector3.new(0, -1.5, 0))
	lever:SetAttribute("Turn", Vector3.new(0, 0, dir * -52))
	lever:SetAttribute("Time", 0.8)
	b:cyl(0.8, 0.12, { 0, 1, 3.2 }, "SmoothPlastic", RED, { axis = "z", shadow = false })
	b.model:SetAttribute("Active", false)
	b:tag("Mecanismo")
end
function Props.vagonete_saida(b)
	b:collider({ 6.4, 2.2, 3.6 })
	b:box({ 6.2, 0.4, 3.2 }, { 0, 1.2, 0 }, "Metal", b.palette.metalDark)
	for _, x in { -2, 2 } do
		for _, z in { -1.2, 1.2 } do
			b:cyl(1, 0.3, { x, 0.85, z }, "Metal", b.palette.rust, { axis = "z", shadow = false })
		end
	end
	for _, z in { -1.7, 1.7 } do
		b:box({ 6.2, 1.5, 0.16 }, { 0, 2.1, z }, "CorrodedMetal", b:wear({ 138, 96, 58 }))
	end
	for _, x in { -3.1, 3.1 } do
		b:box({ 0.16, 1.5, 3.4 }, { x, 2.1, 0 }, "CorrodedMetal", b:wear({ 138, 96, 58 }))
	end
	for _, x in { -1.4, 1.4 } do
		b:box({ 0.8, 0.14, 3.2 }, { x, 2.1, 0 }, "Wood", b.palette.wood, QUIET)
	end
	local dir = (b.prop.data and b.prop.data.dir) or 1
	local lamp = b:cyl(0.7, 0.3, { dir * 3.3, 3.3, 0 }, "Glass", { 255, 226, 160 }, { axis = "x", neon = true, shadow = false })
	b:light(
		lamp,
		"SpotLight",
		{ face = if dir > 0 then "Right" else "Left", brightness = 1.4, range = 34, angle = 50, color = { 255, 222, 160 } }
	)
	b:cyl(0.14, 1, { dir * 3.1, 3, 0 }, "Metal", b.palette.metalDark, QUIET)
	sign(b, { 2.4, 0.5, 0.05 }, { 0, 2.2, -1.82 }, "LINHA MORTA")
end
function Props.freio_saida(b)
	b:collider({ 1.2, 2, 1.2 })
	b:box({ 1.2, 0.6, 1.2 }, { 0, 0.3, 0 }, "Metal", b.palette.metalDark)
	local lever = b:box(
		{ 0.2, 3.2, 0.2 },
		{ 0, 2.1, 0 },
		"Metal",
		b:wear({ 184, 144, 42 }),
		{ rot = { -20, 0, 0 }, name = "Alavanca", query = true }
	)
	lever:SetAttribute("Pivot", Vector3.new(0, -1.6, 0))
	lever:SetAttribute("Turn", Vector3.new(44, 0, 0))
	b:ball({ 0.42, 0.42, 0.42 }, { 0, 3.65, -0.56 }, "SmoothPlastic", RED, QUIET)
	b.model:SetAttribute("Active", false)
	b:tag("Mecanismo")
end

-- ===== escada =====
function Props.escada_ferro(b)
	local dir = (b.prop.data and b.prop.data.dir) or 1
	b:collider({ 12, 14, 3 })
	for index = 0, 13 do
		b:box({ 0.95, 0.12, 2.8 }, { dir * (5.5 - index * 0.8), 0.7 + index * 0.95, 0 }, "DiamondPlate", b:wear({ 92, 88, 82 }, 0.2), QUIET)
	end
	for _, z in { -1.45, 1.45 } do
		b:box({ 16.6, 0.4, 0.14 }, { dir * 0.3, 6.6, z }, "Metal", b.palette.rust, { rot = { 0, 0, dir * -49.9 } })
		b:cyl(0.14, 16.4, { dir * 0.3, 9.4, z }, "Metal", { 168, 60, 46 }, { axis = "x", rot = { 0, 0, dir * -49.9 }, shadow = false })
	end
	b:box({ 3, 0.1, 2.8 }, { dir * -5, 14.3, 0 }, "Neon", { 110, 132, 164 }, QUIET) -- alçapão: a noite lá fora
	sign(b, { 2.4, 0.6, 0.05 }, { dir * 3, 3.4, -1.55 }, "")
end
local function cage(b: B, w: number)
	b:collider()
	for _, y in { 0.15, 5.4, 10.85 } do
		b:box({ w, 0.22, 0.26 }, { 0, y, 0 }, "Metal", b:wear(GATE), QUIET)
	end
	local count = math.max(1, math.floor(w / 0.75))
	for index = 0, count do
		b:box({ 0.12, 10.9, 0.12 }, { -w / 2 + 0.06 + (w - 0.12) * index / count, 5.5, 0 }, "Metal", GATE, { shadow = index % 2 == 0 })
	end
end
function Props.gaiola_escada_4(b)
	cage(b, 4)
end
function Props.gaiola_escada_2(b)
	cage(b, 2)
end
function Props.gaiola_escada_1(b)
	cage(b, 1)
end
function Props.porta_corta_fogo(b)
	for _, x in { -2.35, 2.35 } do
		b:box({ 0.3, 11, 0.7 }, { x, 5.5, 0 }, "Metal", b.palette.metalDark, { collide = true })
	end
	b:box({ 5, 2.4, 0.7 }, { 0, 9.8, 0 }, "Metal", b:wear(GATE), { collide = true })
	sign(b, { 4, 1, 0.06 }, { 0, 9.7, -0.4 }, "SAÍDA DE EMERGÊNCIA", true)
	local function leafPiece(size: { number }, at: { number }, material: string, color: { number }, blocks: boolean?): Part
		local part = b:box(size, at, material, color, { name = "Folha", collide = blocks, query = true, shadow = blocks })
		-- gira na dobradiça da esquerda
		part:SetAttribute("Pivot", Vector3.new(-2.2 - at[1], 0, -at[3]))
		part:SetAttribute("Turn", Vector3.new(0, 105, 0))
		part:SetAttribute("Time", 1.3)
		if blocks then
			part:SetAttribute("Block", true)
		end
		return part
	end
	leafPiece({ 4.4, 8.5, 0.3 }, { 0, 4.3, 0 }, "Metal", b:wear({ 142, 50, 42 }), true)
	leafPiece({ 3.4, 0.24, 0.3 }, { 0, 3.6, -0.3 }, "Metal", b.palette.metal)
	leafPiece({ 1.6, 0.34, 0.24 }, { 0.6, 4.4, -0.3 }, "Metal", b.palette.rust) -- a corrente
	leafPiece({ 1.2, 1.4, 0.05 }, { -1, 6.6, -0.17 }, "SmoothPlastic", IVORY)
	b.model:SetAttribute("Active", false)
	b:tag("Mecanismo")
end
return Props
