--!strict
-- Arquivo morto, sala de leitura e microfilmagem. Frente do objeto em -Z.
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Kitbash = require(Shared.Models.Kitbash)

type Builder = Kitbash.Builder
type Triple = Kitbash.Triple

local INK: Triple = { 34, 30, 26 }
local BLACK: Triple = { 28, 28, 28 }
local IVORY: Triple = { 214, 206, 182 }
local KRAFT: Triple = { 164, 130, 88 }
local TYPED = { font = "SpecialElite", color = INK, maxDistance = 24 }
local SPINES: { Triple } = { { 118, 44, 38 }, { 58, 78, 66 }, { 122, 96, 58 }, { 60, 66, 84 }, { 92, 70, 52 } }

local Props: { [string]: (b: Builder) -> () } = {}

function Props.estante_arquivo(b)
	local steel = b:wear({ 108, 112, 100 })
	for _, x in { -2.94, 2.94 } do
		b:box({ 0.12, 8, 1.6 }, { x, 4, 0 }, "Metal", b:wear(steel))
	end
	for _, y in { 0.3, 1.7, 3.08, 4.9, 6.35 } do
		b:box({ 5.8, 0.12, 1.6 }, { 0, y, 0 }, "Metal", b:wear(steel))
	end
	-- caixas-arquivo e livros em blocos: uma peça por lote, para pesar pouco no celular
	for index, y in { 0.36, 1.76, 4.96, 6.41 } do
		local x = -2.8
		while x < 2.1 do
			local w = b.rng:range(1.2, 2.2)
			if x + w > 2.8 then
				w = 2.8 - x
			end
			if b:chance(0.82) then
				local books = b:chance(0.4)
				local h = b.rng:range(0.92, 1.18)
				local block = b:box(
					{ w - 0.08, h, 1.25 },
					{ x + w / 2, y + h / 2, b.rng:range(-0.12, 0.04) },
					if books then "Leather" else "Cardboard",
					b:wear(if books then b.rng:pick(SPINES) else KRAFT, 0.2),
					{ shadow = false }
				)
				if index % 2 == 0 and not books and w > 1.4 then
					local year = b.rng:int(1958, 1983)
					b:label(block, "Front", `{year}  |  {year}`, TYPED)
				end
			end
			x += w
		end
	end
	-- a prateleira do peito tem só um maço esquecido no canto
	b:box({ 0.8, 0.5, 1.1 }, { 2.3, 3.4, 0 }, "SmoothPlastic", b:wear(b.palette.paper), { rot = { 0, 6, 0 }, shadow = false })
	local sign = b:box({ 1.3, 0.4, 0.04 }, { -2, 7.75, -0.79 }, "SmoothPlastic", IVORY, { shadow = false })
	b:label(sign, "Front", b.prop.text or "CORREDOR", { font = "Oswald", color = INK, maxDistance = 45 })
	b:collider()
end

function Props.fichario_madeira(b)
	local wood = b:wear({ 128, 88, 54 })
	b:box({ 3.4, 3.2, 1.7 }, { 0, 2.9, 0.05 }, "Wood", wood)
	b:box({ 3.4, 0.12, 1.8 }, { 0, 4.54, 0 }, "Wood", b:wear(wood))
	for _, x in { -1.5, 1.5 } do
		b:box({ 0.2, 1.3, 0.2 }, { x, 0.65, -0.65 }, "Wood", b:wear(wood))
		b:box({ 0.2, 1.3, 0.2 }, { x, 0.65, 0.7 }, "Wood", b:wear(wood))
	end
	-- quatro fileiras de gavetinhas: frente única por fileira, puxadores de latão marcam a divisão
	for row = 1, 4 do
		local y = 4.88 - row * 0.78
		local front = b:box(
			{ 3.2, 0.7, 0.06 },
			{ 0, y, -0.82 },
			"Wood",
			b:wear(wood, 0.16),
			{ name = `Gaveta{row}`, query = true, shadow = false }
		)
		local first = 64 + row * 4 - 3
		local letters = {}
		for column = 0, 3 do
			table.insert(letters, string.char(first + column))
		end
		b:label(front, "Front", table.concat(letters, "     "), { font = "SpecialElite", color = b.palette.paper, maxDistance = 22 })
		b:box({ 3, 0.05, 0.1 }, { 0, y - 0.2, -0.88 }, "Metal", b.palette.brass, { shadow = false })
	end
	b:collider()
end

function Props.armario_rolos(b)
	local steel = b:wear({ 122, 128, 118 })
	b:box({ 3, 5.2, 1.5 }, { 0, 2.8, 0.08 }, "Metal", steel)
	b:box({ 2.8, 0.2, 1.4 }, { 0, 0.1, 0.05 }, "Metal", b.palette.metalDark, { shadow = false })
	for row = 0, 6 do
		local y = 0.72 + row * 0.66
		b:box({ 2.8, 0.58, 0.06 }, { 0, y, -0.7 }, "Metal", b:wear(steel, 0.14), { name = `Gaveta{row + 1}`, shadow = false })
		b:box({ 1.9, 0.06, 0.08 }, { 0, y - 0.14, -0.76 }, "Metal", b.palette.metal, { shadow = false })
	end
	local sign = b:box({ 1.4, 0.24, 0.03 }, { 0, 4.86, -0.75 }, "SmoothPlastic", b.palette.paper, { shadow = false })
	b:label(sign, "Front", b.prop.text or "ROLOS 1–212", TYPED)
	b:collider()
end

function Props.mesa_leitura(b)
	local wood = b:wear({ 106, 70, 44 })
	b:box({ 7, 0.2, 3.4 }, { 0, 2.5, 0 }, "Wood", wood)
	for _, x in { -3, 3 } do
		for _, z in { -1.3, 1.3 } do
			b:box({ 0.3, 2.4, 0.3 }, { x, 1.2, z }, "Wood", b:wear(wood))
		end
	end
	b:box({ 6, 0.24, 0.2 }, { 0, 0.6, 0 }, "Wood", b:wear(wood))
	b:box({ 6.4, 0.3, 2.9 }, { 0, 2.26, 0 }, "Wood", b:wear(wood), { shadow = false })
	-- calha de latão no centro, onde ficavam presas as luminárias
	b:box({ 5.4, 0.05, 0.16 }, { 0, 2.62, 0 }, "Metal", b.palette.brass, { shadow = false })
	b:collider()
end

function Props.leitor_microfilme(b)
	local shell = b:wear({ 118, 126, 120 })
	b:box({ 2.1, 0.5, 2 }, { 0, 0.25, 0 }, "Metal", shell)
	b:box({ 0.2, 2.2, 1.5 }, { -0.95, 1.5, 0.2 }, "Metal", b:wear(shell))
	b:box({ 0.2, 2.2, 1.5 }, { 0.95, 1.5, 0.2 }, "Metal", b:wear(shell))
	b:box({ 2.1, 0.4, 1.7 }, { 0, 2.66, 0.1 }, "Metal", shell)
	b:box({ 1.8, 2, 0.1 }, { 0, 1.5, 0.8 }, "Metal", BLACK, { shadow = false })
	-- tela ainda acesa numa ficha: a do próprio leitor
	local screen = b:box(
		{ 1.66, 1.5, 0.05 },
		{ 0, 1.6, 0.62 },
		"SmoothPlastic",
		{ 198, 204, 178 },
		{ rot = { -8, 0, 0 }, name = "Visor", shadow = false }
	)
	b:label(
		screen,
		"Front",
		b.prop.text or "FICHA 213\nNOME: ▇▇▇▇▇▇\nSITUAÇÃO: PRESENTE",
		{ font = "SpecialElite", color = INK, maxDistance = 22, lightInfluence = 0.2 }
	)
	b:light(screen, "PointLight", { color = { 226, 236, 196 }, brightness = 0.7, range = 9 })
	for _, x in { -0.6, 0.6 } do
		b:cyl(0.6, 0.1, { x, 0.62, -0.5 }, "Metal", b.palette.metal, { axis = "x", shadow = false })
	end
	b:cyl(0.3, 0.14, { 0, 0.58, -0.7 }, "SmoothPlastic", BLACK, { shadow = false })
end

function Props.filmadora_microfilme(b)
	local gray = b:wear({ 96, 102, 98 })
	b:box({ 3.4, 0.24, 2.8 }, { 0, 2.6, 0 }, "SmoothPlastic", b:wear({ 66, 62, 56 }))
	b:box({ 3.1, 2.4, 2.4 }, { 0, 1.24, 0.1 }, "Metal", gray)
	b:box({ 0.3, 3.7, 0.4 }, { 0, 4.4, 1.15 }, "Metal", b.palette.metal)
	-- cabeça da câmera olhando para a mesa
	b:box({ 1.1, 0.9, 1.7 }, { 0, 5.7, 0.4 }, "Metal", b:wear(gray))
	b:cyl(0.6, 0.5, { 0, 5.05, 0 }, "Metal", BLACK, { shadow = false })
	b:cyl(0.42, 0.04, { 0, 4.79, 0 }, "Glass", { 84, 110, 126 }, { reflectance = 0.25, shadow = false })
	b:cyl(0.8, 0.3, { 0.7, 5.9, 0.6 }, "Metal", BLACK, { axis = "x", shadow = false })
	for _, x in { -1.45, 1.45 } do
		b:box({ 0.1, 1.4, 0.1 }, { x, 3.4, 0.6 }, "Metal", b.palette.metalDark, { shadow = false })
		b:cyl(0.6, 0.5, { x, 4.2, 0.4 }, "Metal", b:wear(gray), { rot = { 0, 0, if x > 0 then 35 else -35 } })
	end
	-- a ficha que estava sendo filmada quando todos saíram
	b:box({ 1.5, 0.02, 1.1 }, { 0, 2.74, -0.1 }, "SmoothPlastic", b.palette.paper, { rot = { 0, 4, 0 }, shadow = false })
	b:box({ 1.4, 0.1, 0.5 }, { 0, 1.8, -1.12 }, "Metal", b.palette.metalDark, { shadow = false })
	b:collider()
end

function Props.escada_biblioteca(b)
	local wood = b:wear({ 118, 84, 54 })
	for _, x in { -0.72, 0.72 } do
		b:box({ 0.14, 6.2, 0.22 }, { x, 3.05, -0.36 }, "Wood", b:wear(wood), { rot = { 14, 0, 0 } })
		b:box({ 0.12, 5.9, 0.16 }, { x, 2.95, 0.72 }, "Wood", b:wear(wood), { rot = { -8, 0, 0 } })
	end
	for index = 0, 4 do
		b:box({ 1.36, 0.12, 0.44 }, { 0, 1 + index, -0.87 + index * 0.25 }, "Wood", b:wear(wood), { shadow = false })
	end
	b:box({ 1.4, 0.06, 0.06 }, { 0, 1.8, 0.88 }, "Metal", b.palette.metal, { shadow = false })
	b:collider({ 1.5, 5, 2 })
end

function Props.carrinho_livros(b)
	local steel = b:wear({ 74, 92, 82 })
	for _, x in { -1.42, 1.42 } do
		b:box({ 0.12, 2.9, 1.5 }, { x, 1.85, 0 }, "Metal", b:wear(steel))
	end
	for _, y in { 0.6, 1.9, 3.3 } do
		b:box({ 2.8, 0.12, 1.4 }, { 0, y, 0 }, "Metal", b:wear(steel))
	end
	for index = 0, 2 do
		local h = b.rng:range(0.75, 1.05)
		b:box({ 0.84, h, 1 }, { -0.92 + index * 0.9, 0.66 + h / 2, 0 }, "Leather", b:wear(b.rng:pick(SPINES), 0.2), { shadow = false })
	end
	b:box({ 1.5, 0.86, 1 }, { -0.5, 2.4, 0 }, "Cardboard", b:wear(KRAFT), { shadow = false })
	b:box({ 0.2, 0.9, 1 }, { 0.6, 2.4, 0 }, "Leather", b.rng:pick(SPINES), { rot = { 0, 0, -22 }, shadow = false })
	for _, x in { -1.2, 1.2 } do
		b:cyl(0.4, 0.14, { x, 0.22, -0.5 }, "Rubber", b.palette.rubber, { axis = "x", shadow = false })
		b:cyl(0.4, 0.14, { x, 0.22, 0.5 }, "Rubber", b.palette.rubber, { axis = "x", shadow = false })
	end
	b:collider()
end

-- fichas espalhadas em leque, como cartas; uma ficou virada para baixo
function Props.fichas_leque(b)
	for index = 0, 8 do
		local angle = -48 + index * 12
		local r = math.rad(angle)
		local card = b:box(
			{ 0.62, 0.02, 0.92 },
			{ -math.sin(r) * 1.05, 0.02 + index * 0.006, 0.7 - math.cos(r) * 1.05 },
			"SmoothPlastic",
			if index == 6 then { 176, 150, 112 } else b:wear(b.palette.paper, 0.12),
			{
				rot = { 0, angle, 0 },
				shadow = false,
			}
		)
		if index == 4 then
			b:label(card, "Top", b.prop.text or "AMPARO, C.", { font = "SpecialElite", color = INK, maxDistance = 14, pixels = 80 })
		end
	end
end

function Props.pilha_pastas(b)
	local y = 0
	for index = 0, 4 do
		local h = b.rng:range(0.12, 0.19)
		b:box(
			{ 1.05, h, 0.8 },
			{ b.rng:range(-0.05, 0.05), y + h / 2, b.rng:range(-0.05, 0.05) },
			"Cardboard",
			b:wear(if index == 3 then { 132, 58, 46 } else KRAFT, 0.18),
			{ rot = { 0, b.rng:range(-7, 7), 0 }, shadow = false }
		)
		y += h
	end
	b:box({ 0.06, y + 0.02, 0.84 }, { 0.1, y / 2, 0 }, "Fabric", { 146, 126, 92 }, { shadow = false })
end

function Props.balcao_consulta(b)
	local wood = b:wear({ 104, 70, 44 })
	b:box({ 6, 0.2, 1.8 }, { 0, 3.4, 0 }, "Wood", wood)
	b:box({ 5.7, 3.2, 1.3 }, { 0, 1.6, 0.15 }, "Wood", b:wear(wood))
	for index = 0, 2 do
		b:box({ 1.6, 2.2, 0.06 }, { -1.85 + index * 1.85, 1.75, -0.53 }, "Wood", b:wear(wood, 0.16), { shadow = false })
	end
	b:box({ 5.7, 0.3, 0.1 }, { 0, 0.15, -0.54 }, "Wood", b.palette.woodDark, { shadow = false })
	local sign = b:box({ 2, 0.4, 0.04 }, { 0, 3.02, -0.56 }, "SmoothPlastic", IVORY, { shadow = false })
	b:label(sign, "Front", b.prop.text or "CONSULTA", { font = "Oswald", color = INK, maxDistance = 45 })
	b:cyl(0.34, 0.14, { 2.3, 3.57, -0.3 }, "Metal", b.palette.brass, { shadow = false }) -- campainha
	b:cyl(0.06, 0.1, { 2.3, 3.62, -0.3 }, "Metal", b.palette.metalDark, { shadow = false })
	b:collider()
end

return Props
