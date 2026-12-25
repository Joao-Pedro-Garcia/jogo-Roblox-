--!strict
-- Acervo comum: o que o Instituto deixou para trás. Cada objeto tem uma silhueta própria e uma marca de uso que conta algo.
local Kitbash = require(script.Parent.Parent.Kitbash)

type B = Kitbash.Builder
local STEEL, DARK, BRASS = { 158, 160, 156 }, { 58, 60, 62 }, { 164, 132, 72 }
local RUBBER, BAKELITE = { 38, 38, 38 }, { 46, 34, 28 }
local WOOD, WALNUT, LEATHER = { 126, 86, 52 }, { 84, 52, 34 }, { 98, 60, 40 }
local GREEN, RED, CREAM = { 86, 110, 92 }, { 158, 48, 38 }, { 214, 206, 182 }
local PAPER, INK, GLASS = { 230, 221, 196 }, { 31, 28, 23 }, { 176, 196, 192 }
local RUST, BRONZE = { 118, 76, 52 }, { 122, 88, 52 }

local function text(b: B, part: Part, words: string, color: { number }, font: string?, pixels: number?)
	b:label(part, "Front", words, { font = font or "Oswald", color = color, pixels = pixels or 200, maxDistance = 16 })
end

return {
	maquina_escrever = {
		size = { 1.9, 1.15, 1.7 },
		grip = { 0, 0.3, 0 },
		turn = { 0, 180, 0 },
		build = function(b: B)
			b:box({ 1.6, 0.26, 1.5 }, { 0, 0.15, 0 }, "Metal", GREEN)
			b:box({ 1.5, 0.5, 0.7 }, { 0, 0.5, 0.36 }, "Metal", GREEN)
			b:wedge({ 1.5, 0.3, 0.6 }, { 0, 0.42, -0.26 }, "Metal", { 74, 96, 80 })
			b:cyl(0.24, 1.7, { 0, 0.86, 0.42 }, "SmoothPlastic", RUBBER, { axis = "x" })
			b:box({ 1.72, 0.1, 0.2 }, { 0, 0.76, 0.42 }, "Metal", STEEL)
			b:box({ 1.05, 0.5, 0.02 }, { 0, 0.9, 0.56 }, "SmoothPlastic", PAPER, { rot = { -14, 0, 0 } })
			-- três fileiras de teclas em degrau
			for row = 0, 2 do
				b:box({ 1.24 - row * 0.05, 0.05, 0.13 }, { 0, 0.34 + row * 0.07, -0.62 + row * 0.17 }, "SmoothPlastic", BAKELITE)
			end
			b:box({ 0.78, 0.05, 0.1 }, { 0, 0.31, -0.72 }, "SmoothPlastic", BAKELITE)
		end,
		detail = function(b: B)
			for _, x in { -0.9, 0.9 } do
				b:cyl(0.26, 0.09, { x, 0.86, 0.42 }, "SmoothPlastic", BAKELITE, { axis = "x" })
			end
			b:cyl(0.05, 0.36, { -0.84, 0.96, 0.24 }, "Metal", STEEL, { rot = { 40, 0, 0 } }) -- alavanca de retorno
			local plate = b:box({ 0.6, 0.12, 0.012 }, { 0, 0.68, 0.004 }, "Metal", BRASS, { shadow = false })
			text(b, plate, "NONADA 58", INK, "SpecialElite")
			b:box({ 0.3, 0.012, 0.22 }, { 0.5, 0.757, 0.2 }, "CorrodedMetal", RUST, { shadow = false })
		end,
	},
	microscopio = {
		size = { 0.72, 1.24, 0.92 },
		grip = { 0, 0.62, 0.24 },
		build = function(b: B)
			b:box({ 0.66, 0.12, 0.86 }, { 0, 0.06, 0 }, "Metal", DARK)
			b:box({ 0.16, 0.8, 0.2 }, { 0, 0.5, 0.26 }, "Metal", DARK, { rot = { 8, 0, 0 } })
			b:box({ 0.5, 0.06, 0.46 }, { 0, 0.42, -0.1 }, "Metal", INK)
			b:cyl(0.2, 0.52, { 0, 0.86, -0.02 }, "Metal", BRASS, { rot = { 22, 0, 0 } })
			b:cyl(0.14, 0.16, { 0, 1.13, 0.1 }, "SmoothPlastic", RUBBER, { rot = { 22, 0, 0 } })
			b:cyl(0.12, 0.18, { 0, 0.56, -0.13 }, "Metal", STEEL)
		end,
		detail = function(b: B)
			b:cyl(0.22, 0.32, { 0, 0.44, 0.24 }, "Metal", BRASS, { axis = "x" })
			b:cyl(0.24, 0.04, { 0, 0.22, -0.13 }, "Glass", GLASS, { rot = { 40, 0, 0 }, reflectance = 0.2 })
			b:box({ 0.34, 0.015, 0.1 }, { 0, 0.458, -0.13 }, "Glass", { 214, 226, 222 }, { transparency = 0.3, shadow = false }) -- lâmina de ar
			b:box({ 0.08, 0.017, 0.1 }, { 0.13, 0.46, -0.13 }, "SmoothPlastic", PAPER, { shadow = false })
			b:cyl(0.26, 0.05, { 0, 0.67, -0.08 }, "Metal", BRASS, { rot = { 22, 0, 0 } })
		end,
	},
	radio_valvulado = {
		size = { 2.1, 1.4, 1.0 },
		grip = { 0, 0.4, 0 },
		turn = { 0, 180, 0 },
		build = function(b: B)
			b:box({ 2.0, 1.1, 0.9 }, { 0, 0.63, 0.03 }, "Wood", WALNUT)
			b:cyl(0.9, 1.5, { 0, 0.95, 0.03 }, "Wood", WALNUT, { axis = "x" })
			b:box({ 1.05, 0.78, 0.03 }, { -0.36, 0.66, -0.43 }, "Fabric", { 168, 138, 90 })
			local dial = b:box({ 0.62, 0.42, 0.03 }, { 0.6, 0.86, -0.43 }, "Glass", { 226, 190, 120 }, { shadow = false })
			text(b, dial, "88 · 94 · 100 · 106", { 70, 40, 20 }, "Oswald", 150)
			for _, x in { 0.42, 0.78 } do
				b:cyl(0.24, 0.1, { x, 0.4, -0.46 }, "SmoothPlastic", { 214, 200, 164 }, { axis = "z" })
			end
			b:box({ 2.06, 0.1, 0.96 }, { 0, 0.05, 0.02 }, "Wood", { 60, 38, 26 })
		end,
		detail = function(b: B)
			for index = 0, 3 do
				b:box({ 0.04, 0.8, 0.03 }, { -0.75 + index * 0.26, 0.66, -0.452 }, "Metal", BRASS)
			end
			b:box({ 0.02, 0.36, 0.01 }, { 0.68, 0.86, -0.452 }, "SmoothPlastic", RED, { shadow = false }) -- ainda na estação de 1983
			b:cyl(0.05, 0.03, { 0.6, 0.6, -0.44 }, "SmoothPlastic", { 90, 120, 70 }, { axis = "z", shadow = false })
		end,
	},
	garrafa_termica = {
		size = { 0.56, 1.22, 0.62 },
		grip = { 0, 0.62, 0.24 },
		build = function(b: B)
			b:cyl(0.5, 0.82, { 0, 0.43, 0 }, "SmoothPlastic", { 176, 66, 44 })
			b:cyl(0.52, 0.08, { 0, 0.04, 0 }, "SmoothPlastic", CREAM)
			b:cyl(0.4, 0.14, { 0, 0.9, 0 }, "SmoothPlastic", CREAM)
			b:cyl(0.32, 0.2, { 0, 1.1, 0 }, "SmoothPlastic", CREAM)
			b:box({ 0.08, 0.5, 0.06 }, { 0, 0.6, 0.3 }, "SmoothPlastic", CREAM)
			for _, y in { 0.38, 0.82 } do
				b:box({ 0.08, 0.07, 0.12 }, { 0, y, 0.25 }, "SmoothPlastic", CREAM)
			end
		end,
		detail = function(b: B)
			-- estampa xadrez de cozinha dos anos 70
			for _, y in { 0.28, 0.46, 0.64 } do
				b:cyl(0.508, 0.03, { 0, y, 0 }, "SmoothPlastic", { 222, 178, 92 }, { shadow = false })
			end
			b:cyl(0.07, 0.1, { 0, 0.93, -0.22 }, "SmoothPlastic", CREAM, { axis = "z" })
			b:box({ 0.05, 0.2, 0.012 }, { 0.05, 0.75, -0.245 }, "SmoothPlastic", { 70, 42, 26 }, { transparency = 0.3, shadow = false }) -- café escorrido
		end,
	},
	estetoscopio = {
		size = { 0.72, 0.14, 1.1 },
		grip = { 0, 0.06, 0.2 },
		build = function(b: B)
			b:cyl(0.28, 0.08, { 0.02, 0.05, -0.4 }, "Metal", STEEL)
			b:cyl(0.05, 0.42, { 0.02, 0.05, -0.1 }, "SmoothPlastic", RUBBER, { axis = "z" })
			for _, side in { -1, 1 } do
				b:cyl(0.05, 0.36, { side * 0.11 + 0.01, 0.05, 0.22 }, "SmoothPlastic", RUBBER, { axis = "z", rot = { 0, side * 36, 0 } })
				b:cyl(0.04, 0.3, { side * 0.19, 0.05, 0.42 }, "Metal", STEEL, { axis = "z", rot = { 0, side * -20, 0 } })
				b:ball({ 0.08, 0.08, 0.08 }, { side * 0.14, 0.05, 0.53 }, "SmoothPlastic", RUBBER)
			end
		end,
		detail = function(b: B)
			b:cyl(0.22, 0.02, { 0.02, 0.1, -0.4 }, "SmoothPlastic", { 236, 232, 222 }, { shadow = false }) -- gesso da parede
			b:cyl(0.09, 0.07, { 0.02, 0.05, -0.23 }, "Metal", BRASS, { axis = "z" })
			b:cyl(0.08, 0.06, { 0.02, 0.05, 0.1 }, "Metal", STEEL)
		end,
	},
	projetor_slides = {
		size = { 1.6, 1.35, 1.8 },
		grip = { 0, 0.4, 0 },
		build = function(b: B)
			b:box({ 1.4, 0.56, 1.4 }, { 0, 0.38, 0.14 }, "Metal", { 150, 146, 130 })
			b:box({ 1.42, 0.12, 1.42 }, { 0, 0.12, 0.14 }, "SmoothPlastic", DARK)
			b:cyl(1.3, 0.26, { 0, 0.82, 0.14 }, "SmoothPlastic", BAKELITE)
			b:cyl(0.42, 0.28, { 0, 0.86, 0.14 }, "Metal", STEEL)
			b:cyl(0.42, 0.42, { 0.3, 0.42, -0.68 }, "Metal", DARK, { axis = "z" })
			b:cyl(0.32, 0.03, { 0.3, 0.42, -0.885 }, "Glass", GLASS, { axis = "z", reflectance = 0.25, shadow = false })
		end,
		detail = function(b: B)
			for index = 0, 5 do
				local a = math.rad(index * 60 + 12)
				b:box(
					{ 0.05, 0.2, 0.22 },
					{ math.cos(a) * 0.48, 1.02, 0.14 + math.sin(a) * 0.48 },
					"SmoothPlastic",
					PAPER,
					{ rot = { 0, -index * 60 - 12 + 90, 0 }, shadow = false }
				)
			end
			for index = 0, 2 do
				b:box({ 0.012, 0.05, 0.7 }, { 0.706, 0.32 + index * 0.1, 0.24 }, "SmoothPlastic", INK, { shadow = false })
			end
			local plate = b:box({ 0.5, 0.12, 0.012 }, { -0.36, 0.5, -0.566 }, "SmoothPlastic", PAPER, { shadow = false })
			text(b, plate, "CORREDOR 1–80", INK, "SpecialElite")
		end,
	},
	fita_rolo = {
		size = { 1.12, 0.2, 1.12 },
		grip = { 0, 0.1, 0.36 },
		turn = { 50, 180, 0 },
		build = function(b: B)
			b:cyl(1.1, 0.03, { 0, 0.03, 0 }, "Metal", STEEL)
			b:cyl(0.84, 0.12, { 0, 0.1, 0 }, "SmoothPlastic", { 64, 40, 30 })
			b:cyl(1.1, 0.02, { 0, 0.17, 0 }, "Metal", STEEL)
			b:cyl(0.3, 0.03, { 0, 0.185, 0 }, "SmoothPlastic", CREAM)
			b:cyl(0.09, 0.04, { 0, 0.185, 0 }, "SmoothPlastic", INK)
		end,
		detail = function(b: B)
			for index = 0, 2 do
				local a = math.rad(index * 120 + 30)
				b:cyl(0.24, 0.012, { math.cos(a) * 0.36, 0.18, math.sin(a) * 0.36 }, "SmoothPlastic", { 64, 40, 30 }, { shadow = false })
			end
			local tag = b:box({ 0.5, 0.22, 0.006 }, { 0, 0.19, -0.3 }, "SmoothPlastic", PAPER, { rot = { 90, 0, 0 }, shadow = false })
			text(b, tag, "SILÊNCIO 40 MIN\nNÃO REPRODUZIR", RED, "SpecialElite", 240)
			b:box({ 0.03, 0.012, 0.22 }, { 0.5, 0.1, 0.34 }, "SmoothPlastic", { 64, 40, 30 }, { rot = { 0, 40, 0 }, shadow = false })
		end,
	},
	telefone_disco = {
		size = { 1.1, 0.82, 0.98 },
		grip = { 0, 0.3, 0.1 },
		turn = { 0, 180, 0 },
		build = function(b: B)
			b:box({ 0.94, 0.24, 0.9 }, { 0, 0.14, 0 }, "SmoothPlastic", { 172, 164, 140 })
			b:wedge({ 0.86, 0.32, 0.72 }, { 0, 0.4, 0.02 }, "SmoothPlastic", { 172, 164, 140 })
			b:cyl(0.52, 0.05, { 0, 0.42, -0.16 }, "SmoothPlastic", CREAM, { rot = { -24, 0, 0 } })
			b:cyl(0.2, 0.07, { 0, 0.44, -0.17 }, "Metal", STEEL, { rot = { -24, 0, 0 } })
			b:box({ 0.86, 0.12, 0.18 }, { 0, 0.72, 0.24 }, "SmoothPlastic", { 158, 150, 126 })
			for _, x in { -0.42, 0.42 } do
				b:cyl(0.26, 0.16, { x, 0.64, 0.24 }, "SmoothPlastic", { 158, 150, 126 })
			end
		end,
		detail = function(b: B)
			for index = 0, 5 do
				local a = math.rad(index * 42 - 20)
				b:cyl(
					0.075,
					0.012,
					{ math.cos(a) * 0.185, 0.448 + math.sin(a) * 0.075, -0.17 + math.sin(a) * 0.17 },
					"SmoothPlastic",
					INK,
					{ rot = { -24, 0, 0 }, shadow = false }
				)
			end
			b:cyl(0.05, 0.3, { -0.5, 0.06, 0.2 }, "SmoothPlastic", BAKELITE, { axis = "z" }) -- fio cortado
			b:box({ 0.16, 0.012, 0.03 }, { 0, 0.482, -0.16 }, "SmoothPlastic", RED, { rot = { -24, 20, 0 }, shadow = false }) -- ramal riscado
		end,
	},
	caixa_lentes = {
		size = { 1.15, 0.66, 0.84 },
		grip = { 0, 0.16, 0.1 },
		turn = { 24, 180, 0 },
		build = function(b: B)
			b:box({ 1.12, 0.2, 0.72 }, { 0, 0.1, -0.04 }, "Wood", WALNUT)
			b:box({ 1.02, 0.02, 0.62 }, { 0, 0.205, -0.04 }, "Fabric", { 96, 34, 40 }, { shadow = false })
			b:box({ 1.12, 0.62, 0.08 }, { 0, 0.42, 0.36 }, "Wood", WALNUT, { rot = { 12, 0, 0 } })
			for row = 0, 1 do
				for index = -1, 1 do
					b:cyl(
						0.25 - row * 0.05,
						0.03,
						{ index * 0.32, 0.225, -0.18 + row * 0.28 },
						"Glass",
						{ 168, 200, 206 },
						{ transparency = 0.2, reflectance = 0.2, shadow = false }
					)
				end
			end
		end,
		detail = function(b: B)
			b:box({ 0.98, 0.5, 0.012 }, { 0, 0.41, 0.31 }, "Fabric", { 96, 34, 40 }, { rot = { 12, 0, 0 }, shadow = false })
			for index = -1, 1 do
				b:cyl(0.27, 0.018, { index * 0.32, 0.218, -0.18 }, "Metal", BRASS, { shadow = false })
			end
			b:box({ 0.14, 0.1, 0.03 }, { 0, 0.14, -0.41 }, "Metal", BRASS)
			local tag = b:box({ 0.44, 0.11, 0.008 }, { 0, 0.43, 0.3 }, "SmoothPlastic", PAPER, { rot = { 12, 0, 0 }, shadow = false })
			text(b, tag, "CÔNCAVAS", INK, "SpecialElite")
		end,
	},
	barometro = {
		size = { 1.0, 1.2, 0.34 },
		grip = { 0, 0.34, 0 },
		turn = { 10, 180, 0 },
		build = function(b: B)
			b:cyl(0.98, 0.2, { 0, 0.62, 0.04 }, "Wood", WALNUT, { axis = "z" })
			b:cyl(0.82, 0.05, { 0, 0.62, -0.08 }, "Metal", BRASS, { axis = "z" })
			b:cyl(0.74, 0.02, { 0, 0.62, -0.112 }, "SmoothPlastic", PAPER, { axis = "z", shadow = false })
			b:box({ 0.03, 0.34, 0.012 }, { -0.09, 0.53, -0.13 }, "SmoothPlastic", INK, { rot = { 0, 0, -45 }, shadow = false })
			b:cyl(0.08, 0.03, { 0, 0.62, -0.13 }, "Metal", BRASS, { axis = "z", shadow = false })
			b:box({ 0.5, 0.12, 0.3 }, { 0, 0.06, 0.02 }, "Wood", WALNUT)
			b:cyl(0.16, 0.05, { 0, 1.14, 0.04 }, "Metal", BRASS, { axis = "z" })
		end,
		detail = function(b: B)
			for index = 0, 6 do
				local a = math.rad(index * 45 + 225)
				b:box(
					{ 0.02, 0.07, 0.008 },
					{ math.sin(a) * 0.32, 0.62 + math.cos(a) * 0.32, -0.126 },
					"SmoothPlastic",
					INK,
					{ rot = { 0, 0, -(index * 45 + 225) }, shadow = false }
				)
			end
			local zero = b:box({ 0.22, 0.12, 0.006 }, { 0, 0.44, -0.126 }, "SmoothPlastic", PAPER, { shadow = false })
			text(b, zero, "ZERO", RED, "Oswald", 260)
		end,
	},
	balanca = {
		size = { 1.2, 1.18, 0.74 },
		grip = { 0, 0.2, 0.1 },
		turn = { 0, 180, 0 },
		build = function(b: B)
			b:box({ 1.16, 0.2, 0.7 }, { 0, 0.1, 0 }, "Wood", WALNUT)
			b:cyl(0.09, 0.84, { 0, 0.6, 0 }, "Metal", BRASS)
			b:box({ 0.96, 0.05, 0.06 }, { 0, 1.0, 0 }, "Metal", BRASS, { rot = { 0, 0, -5 } })
			b:cyl(0.4, 0.04, { -0.4, 0.52, 0 }, "Metal", BRASS)
			b:cyl(0.4, 0.04, { 0.4, 0.43, 0 }, "Metal", BRASS)
			b:cyl(0.02, 0.5, { -0.4, 0.78, 0 }, "Metal", STEEL)
			b:cyl(0.02, 0.5, { 0.4, 0.69, 0 }, "Metal", STEEL)
		end,
		detail = function(b: B)
			b:ball({ 0.13, 0.13, 0.13 }, { 0, 1.09, 0 }, "Metal", BRASS)
			for index = 0, 2 do
				b:cyl(
					0.13 - index * 0.025,
					0.15 - index * 0.03,
					{ 0.36 + index * 0.07, 0.52 - index * 0.012, 0.06 - index * 0.08 },
					"Metal",
					BRASS
				)
			end
			local dial = b:box({ 0.3, 0.14, 0.012 }, { 0, 0.11, -0.357 }, "Metal", BRASS, { shadow = false })
			text(b, dial, "200", INK, "SpecialElite", 220)
			b:box({ 0.03, 0.26, 0.012 }, { 0.01, 0.84, -0.05 }, "SmoothPlastic", RED, { rot = { 0, 0, -5 }, shadow = false })
		end,
	},
	placa_bronze = {
		size = { 1.24, 0.96, 0.26 },
		grip = { 0, 0.16, 0 },
		turn = { 0, 180, 0 },
		build = function(b: B)
			b:box({ 1.22, 0.92, 0.09 }, { 0, 0.48, 0 }, "Metal", BRONZE, { rot = { 8, 0, 0 } })
			local face = b:box({ 1.08, 0.78, 0.02 }, { 0, 0.485, -0.055 }, "Metal", { 98, 68, 40 }, { rot = { 8, 0, 0 }, shadow = false })
			text(b, face, "AOS 212\nFUNCIONÁRIOS\n1958 — 1983", { 214, 178, 112 }, "Oswald", 130)
			b:box({ 1.22, 0.05, 0.13 }, { 0, 0.9, 0.06 }, "Metal", { 142, 104, 62 }, { rot = { 8, 0, 0 } })
			b:box({ 1.22, 0.05, 0.13 }, { 0, 0.06, -0.06 }, "Metal", { 142, 104, 62 }, { rot = { 8, 0, 0 } })
		end,
		detail = function(b: B)
			for _, corner in { { -0.54, 0.12 }, { 0.54, 0.12 }, { -0.54, 0.84 }, { 0.54, 0.84 } } do
				b:cyl(0.09, 0.05, { corner[1], corner[2], (corner[2] - 0.48) * 0.14 - 0.06 }, "Metal", { 176, 138, 82 }, { axis = "z" })
			end
			b:box(
				{ 0.4, 0.2, 0.01 },
				{ -0.3, 0.2, -0.105 },
				"Slate",
				{ 92, 128, 104 },
				{ rot = { 8, 0, 0 }, transparency = 0.45, shadow = false }
			) -- zinabre
		end,
	},
	trofeu = {
		size = { 0.7, 1.24, 0.5 },
		grip = { 0, 0.4, 0 },
		build = function(b: B)
			b:box({ 0.5, 0.28, 0.46 }, { 0, 0.14, 0 }, "Marble", { 44, 42, 42 })
			b:cyl(0.12, 0.26, { 0, 0.4, 0 }, "Metal", BRASS)
			b:cyl(0.46, 0.36, { 0, 0.72, 0 }, "Metal", BRASS)
			b:cyl(0.52, 0.05, { 0, 0.91, 0 }, "Metal", { 190, 156, 92 })
			b:ball({ 0.22, 0.26, 0.22 }, { 0, 1.1, 0 }, "Metal", BRASS)
			for _, side in { -1, 1 } do
				b:box({ 0.05, 0.28, 0.06 }, { side * 0.32, 0.74, 0 }, "Metal", BRASS)
			end
		end,
		detail = function(b: B)
			for _, side in { -1, 1 } do
				for _, y in { 0.61, 0.87 } do
					b:box({ 0.12, 0.05, 0.06 }, { side * 0.27, y, 0 }, "Metal", BRASS)
				end
			end
			local plate = b:box({ 0.42, 0.18, 0.012 }, { 0, 0.14, -0.236 }, "Metal", BRASS, { shadow = false })
			text(b, plate, "FUNCIONÁRIO\nDO MÊS", INK, "Oswald", 240)
			b:cyl(0.15, 0.012, { 0, 1.1, -0.12 }, "SmoothPlastic", CREAM, { axis = "z", shadow = false }) -- medalhão com o mesmo sorriso
			b:box({ 0.06, 0.012, 0.012 }, { 0, 1.07, -0.13 }, "SmoothPlastic", INK, { shadow = false })
		end,
	},
	calculadora = {
		size = { 1.0, 0.72, 1.12 },
		grip = { 0, 0.24, 0.1 },
		turn = { 0, 180, 0 },
		build = function(b: B)
			b:box({ 0.84, 0.3, 1.1 }, { 0, 0.15, 0 }, "Metal", { 96, 106, 104 })
			b:wedge({ 0.84, 0.32, 0.72 }, { 0, 0.44, 0.0 }, "Metal", { 112, 122, 118 })
			b:box({ 0.84, 0.32, 0.2 }, { 0, 0.44, 0.45 }, "Metal", { 112, 122, 118 })
			local window = b:box({ 0.6, 0.15, 0.03 }, { 0, 0.58, 0.3 }, "SmoothPlastic", INK, { rot = { 24, 0, 0 }, shadow = false })
			text(b, window, "0 0 2 1 3", { 232, 226, 208 }, "RobotoMono", 260)
			b:cyl(0.07, 0.36, { 0.47, 0.5, 0.14 }, "Metal", STEEL, { rot = { 18, 0, 0 } })
			b:ball({ 0.14, 0.14, 0.14 }, { 0.47, 0.67, 0.2 }, "SmoothPlastic", RED)
		end,
		detail = function(b: B)
			for column = -1, 1 do
				for row = 0, 2 do
					b:cyl(
						0.12,
						0.06,
						{ column * 0.2, 0.36 + row * 0.075, -0.24 + row * 0.17 },
						"SmoothPlastic",
						if column == 1 then RED else CREAM,
						{ rot = { -24, 0, 0 }, shadow = false }
					)
				end
			end
		end,
	},
	maleta = {
		size = { 1.26, 1.1, 0.4 },
		grip = { 0, 1.0, 0 },
		turn = { 0, 90, 0 },
		build = function(b: B)
			b:box({ 1.24, 0.84, 0.34 }, { 0, 0.42, 0 }, "Leather", LEATHER)
			b:box({ 1.26, 0.05, 0.36 }, { 0, 0.58, 0 }, "Leather", { 70, 42, 28 })
			b:box({ 0.42, 0.07, 0.09 }, { 0, 1.0, 0 }, "Leather", { 70, 42, 28 })
			for _, x in { -0.19, 0.19 } do
				b:box({ 0.05, 0.16, 0.07 }, { x, 0.91, 0 }, "Metal", BRASS)
			end
			for _, x in { -0.38, 0.38 } do
				b:box({ 0.14, 0.13, 0.05 }, { x, 0.6, -0.18 }, "Metal", BRASS)
			end
		end,
		detail = function(b: B)
			for _, x in { -0.57, 0.57 } do
				b:box({ 0.12, 0.14, 0.365 }, { x, 0.07, 0 }, "Leather", { 70, 42, 28 })
			end
			local tag = b:box({ 0.24, 0.15, 0.012 }, { 0.1, 0.3, -0.18 }, "SmoothPlastic", PAPER, { rot = { 0, 0, 6 }, shadow = false })
			text(b, tag, "J. TIBIRIÇÁ", { 44, 58, 112 }, "Kalam", 260)
			b:box({ 0.5, 0.012, 0.02 }, { -0.2, 0.18, -0.175 }, "SmoothPlastic", { 146, 104, 74 }, { rot = { 0, 0, 14 }, shadow = false })
		end,
	},
	cofre = {
		size = { 1.6, 1.6, 1.5 },
		grip = { 0, 0.5, 0 },
		turn = { 0, 180, 0 },
		build = function(b: B)
			b:box({ 1.56, 1.46, 1.36 }, { 0, 0.85, 0.05 }, "Metal", { 64, 78, 72 })
			b:box({ 1.3, 1.2, 0.06 }, { 0, 0.85, -0.65 }, "Metal", { 76, 92, 84 })
			b:cyl(0.36, 0.08, { 0.26, 0.98, -0.7 }, "Metal", BRASS, { axis = "z" })
			b:box({ 0.34, 0.07, 0.07 }, { -0.24, 0.86, -0.72 }, "Metal", STEEL, { rot = { 0, 0, 20 } })
			for _, x in { -0.62, 0.62 } do
				b:box({ 0.2, 0.12, 1.2 }, { x, 0.06, 0.05 }, "Metal", DARK)
			end
		end,
		detail = function(b: B)
			for _, y in { 0.42, 1.28 } do
				b:cyl(0.12, 0.26, { -0.7, y, -0.66 }, "Metal", STEEL)
			end
			b:cyl(0.1, 0.06, { 0.26, 0.98, -0.73 }, "Metal", DARK, { axis = "z" })
			local plate = b:box({ 0.6, 0.15, 0.012 }, { 0, 1.34, -0.686 }, "Metal", BRASS, { shadow = false })
			text(b, plate, "TESOURARIA", INK)
			b:box({ 0.44, 0.24, 0.012 }, { 0.36, 0.42, -0.684 }, "CorrodedMetal", RUST, { shadow = false })
			b:box({ 0.02, 0.5, 0.012 }, { -0.44, 0.7, -0.684 }, "SmoothPlastic", { 140, 150, 144 }, { rot = { 0, 0, 24 }, shadow = false })
		end,
	},
	globo = {
		size = { 0.94, 1.24, 0.94 },
		grip = { 0, 0.18, 0 },
		build = function(b: B)
			b:cyl(0.54, 0.1, { 0, 0.05, 0 }, "Wood", WALNUT)
			b:cyl(0.09, 0.2, { 0, 0.18, 0 }, "Metal", BRASS)
			b:ball({ 0.84, 0.84, 0.84 }, { 0, 0.72, 0 }, "SmoothPlastic", { 116, 146, 148 })
			b:cyl(0.95, 0.03, { 0, 0.72, 0.02 }, "Metal", BRASS, { rot = { 0, 0, 67 }, transparency = 0.35 })
			b:ball({ 0.5, 0.46, 0.18 }, { -0.12, 0.7, -0.33 }, "SmoothPlastic", { 184, 162, 104 }, { rot = { 0, 14, 12 } }) -- América do Sul
			b:ball({ 0.3, 0.26, 0.16 }, { 0.26, 0.98, -0.22 }, "SmoothPlastic", { 150, 160, 104 }, { rot = { 34, -30, 0 } })
		end,
		detail = function(b: B)
			b:ball({ 0.34, 0.44, 0.2 }, { 0.3, 0.6, 0.24 }, "SmoothPlastic", { 170, 146, 96 }, { rot = { 0, 42, 0 } })
			b:cyl(0.05, 0.14, { -0.02, 1.16, 0 }, "Metal", BRASS)
			b:cyl(0.012, 0.18, { -0.1, 0.74, -0.47 }, "Metal", STEEL, { axis = "z", shadow = false })
			b:ball({ 0.05, 0.05, 0.05 }, { -0.1, 0.74, -0.45 }, "SmoothPlastic", RED, { shadow = false }) -- alfinete no Poço Zero
		end,
	},
	ventilador = {
		size = { 1.0, 1.26, 0.72 },
		grip = { 0, 0.3, 0.08 },
		mechanism = true,
		build = function(b: B)
			b:cyl(0.62, 0.12, { 0, 0.06, 0.06 }, "Metal", { 92, 118, 116 })
			b:cyl(0.12, 0.42, { 0, 0.3, 0.1 }, "Metal", { 92, 118, 116 })
			b:cyl(0.34, 0.34, { 0, 0.76, 0.16 }, "Metal", { 92, 118, 116 }, { axis = "z" })
			for index = 0, 2 do
				local a = math.rad(index * 120 + 90)
				local blade = b:box(
					{ 0.4, 0.2, 0.03 },
					{ math.cos(a) * 0.23, 0.76 + math.sin(a) * 0.23, -0.12 },
					"Metal",
					{ 176, 178, 170 },
					{ rot = { 0, 0, index * 120 + 90 }, name = "Pa" }
				)
				blade:SetAttribute("Spin", Vector3.new(0, 0, 420))
				blade:SetAttribute("Pivot", Vector3.new(-0.23, 0, 0))
			end
			b:cyl(0.16, 0.1, { 0, 0.76, -0.14 }, "Metal", BRASS, { axis = "z" })
		end,
		detail = function(b: B)
			-- grade: raios finos na frente
			for index = 0, 3 do
				b:box({ 0.94, 0.018, 0.018 }, { 0, 0.76, -0.24 }, "Metal", STEEL, { rot = { 0, 0, index * 45 + 20 }, shadow = false })
			end
			b:cyl(0.1, 0.05, { 0, 0.15, -0.2 }, "SmoothPlastic", CREAM)
			b:box({ 0.2, 0.012, 0.16 }, { 0.12, 0.125, 0.2 }, "CorrodedMetal", RUST, { shadow = false })
		end,
	},
	fichario_sigiloso = {
		size = { 0.92, 0.66, 1.2 },
		grip = { 0, 0.2, 0.2 },
		turn = { 0, 180, 0 },
		build = function(b: B)
			b:box({ 0.9, 0.08, 1.14 }, { 0, 0.04, 0.02 }, "Metal", { 88, 100, 92 })
			for _, x in { -0.43, 0.43 } do
				b:box({ 0.05, 0.4, 1.14 }, { x, 0.24, 0.02 }, "Metal", { 88, 100, 92 })
			end
			b:box({ 0.92, 0.46, 0.05 }, { 0, 0.25, -0.56 }, "Metal", { 100, 114, 104 })
			b:box({ 0.92, 0.46, 0.05 }, { 0, 0.25, 0.58 }, "Metal", { 88, 100, 92 })
			b:box({ 0.78, 0.42, 0.86 }, { 0, 0.32, 0.08 }, "SmoothPlastic", { 214, 200, 164 })
			b:box({ 0.3, 0.05, 0.06 }, { 0, 0.14, -0.61 }, "Metal", BRASS)
		end,
		detail = function(b: B)
			for index = 0, 4 do
				b:box(
					{ 0.2, 0.09, 0.02 },
					{ -0.26 + (index % 3) * 0.26, 0.56, -0.3 + index * 0.18 },
					"SmoothPlastic",
					if index == 2 then RED else PAPER
				)
			end
			local tag = b:box({ 0.5, 0.16, 0.012 }, { 0, 0.32, -0.592 }, "SmoothPlastic", PAPER, { shadow = false })
			text(b, tag, "SIGILOSO", RED, "SpecialElite", 220)
		end,
	},
	retrato_ondina = {
		size = { 1.9, 2.4, 0.5 },
		grip = { 0, 0.7, 0 },
		turn = { 0, 180, 0 },
		build = function(b: B)
			b:box({ 1.9, 2.36, 0.12 }, { 0, 1.19, 0.03 }, "Wood", { 118, 88, 46 }, { rot = { 6, 0, 0 } })
			b:box({ 1.56, 2.0, 0.03 }, { 0, 1.195, -0.04 }, "SmoothPlastic", { 58, 62, 52 }, { rot = { 6, 0, 0 }, shadow = false })
			b:ball({ 1.2, 0.9, 0.06 }, { 0, 0.62, -0.112 }, "Fabric", { 38, 40, 46 }, { rot = { 6, 0, 0 } })
			b:ball({ 0.6, 0.78, 0.07 }, { 0.02, 1.46, -0.02 }, "SmoothPlastic", { 52, 40, 32 }, { rot = { 6, 0, 0 } }) -- cabelo
			b:ball({ 0.44, 0.58, 0.07 }, { -0.05, 1.42, -0.045 }, "SmoothPlastic", { 198, 164, 132 }, { rot = { 6, 0, 0 } })
			b:box({ 0.16, 0.24, 0.03 }, { -0.02, 1.08, -0.075 }, "SmoothPlastic", { 188, 154, 122 }, { rot = { 6, 0, 0 }, shadow = false })
			b:box({ 0.3, 0.34, 0.03 }, { 0, 0.88, -0.125 }, "SmoothPlastic", { 220, 214, 196 }, { rot = { 6, 0, 45 }, shadow = false })
		end,
		detail = function(b: B)
			-- os olhos miram para fora do quadro, à esquerda de quem vê
			for _, x in { -0.14, 0.05 } do
				b:box({ 0.08, 0.035, 0.01 }, { x, 1.47, -0.085 }, "SmoothPlastic", { 226, 220, 206 }, { rot = { 6, 0, 0 }, shadow = false })
				b:box({ 0.03, 0.035, 0.01 }, { x + 0.025, 1.47, -0.092 }, "SmoothPlastic", INK, { rot = { 6, 0, 0 }, shadow = false })
			end
			b:box({ 0.12, 0.02, 0.01 }, { -0.05, 1.26, -0.103 }, "SmoothPlastic", { 140, 78, 66 }, { rot = { 6, 0, 0 }, shadow = false })
			local plate = b:box({ 0.8, 0.13, 0.012 }, { 0, 0.09, -0.155 }, "Metal", BRASS, { rot = { 6, 0, 0 }, shadow = false })
			text(b, plate, "DRA. ONDINA TELES · 1958", INK, "Oswald", 160)
			b:box(
				{ 0.5, 0.02, 0.012 },
				{ 0.4, 0.5, -0.15 },
				"SmoothPlastic",
				{ 176, 164, 132 },
				{ rot = { 6, 0, 32 }, transparency = 0.3, shadow = false }
			)
		end,
	},
	relogio_mesa = {
		size = { 1.2, 0.94, 0.5 },
		grip = { 0, 0.2, 0 },
		turn = { 0, 180, 0 },
		build = function(b: B)
			b:box({ 1.18, 0.12, 0.48 }, { 0, 0.06, 0 }, "Wood", { 60, 38, 26 })
			b:cyl(0.8, 0.4, { 0, 0.52, 0.02 }, "Wood", WALNUT, { axis = "z" })
			b:box({ 0.8, 0.4, 0.4 }, { 0, 0.3, 0.02 }, "Wood", WALNUT)
			b:cyl(0.64, 0.04, { 0, 0.52, -0.2 }, "Metal", BRASS, { axis = "z" })
			b:cyl(0.56, 0.02, { 0, 0.52, -0.222 }, "SmoothPlastic", PAPER, { axis = "z", shadow = false })
			-- 03:17: hora 98,5°, minuto 102° no sentido horário (para quem olha de frente, +X fica à esquerda)
			for _, hand in { { 0.15, 98.5, 0.035 }, { 0.22, 102, 0.022 } } do
				local a = math.rad(hand[2])
				b:box(
					{ hand[3], hand[1], 0.01 },
					{ -math.sin(a) * hand[1] / 2, 0.52 + math.cos(a) * hand[1] / 2, -0.24 },
					"SmoothPlastic",
					INK,
					{ rot = { 0, 0, hand[2] }, shadow = false }
				)
			end
		end,
		detail = function(b: B)
			for index = 0, 3 do
				local a = math.rad(index * 90)
				b:box(
					{ 0.03, 0.06, 0.008 },
					{ math.sin(a) * 0.23, 0.52 + math.cos(a) * 0.23, -0.234 },
					"SmoothPlastic",
					INK,
					{ rot = { 0, 0, -index * 90 }, shadow = false }
				)
			end
			b:cyl(0.05, 0.02, { 0, 0.52, -0.245 }, "Metal", BRASS, { axis = "z", shadow = false })
			b:cyl(0.07, 0.012, { 0, 0.24, -0.186 }, "Metal", INK, { axis = "z", shadow = false }) -- furo da corda
		end,
	},
	instrumental = {
		size = { 1.24, 0.18, 0.82 },
		grip = { 0, 0.05, 0.1 },
		build = function(b: B)
			b:box({ 1.22, 0.04, 0.8 }, { 0, 0.02, 0 }, "Metal", STEEL)
			for _, z in { -0.39, 0.39 } do
				b:box({ 1.24, 0.12, 0.03 }, { 0, 0.07, z }, "Metal", STEEL)
			end
			for _, x in { -0.6, 0.6 } do
				b:box({ 0.03, 0.12, 0.8 }, { x, 0.07, 0 }, "Metal", STEEL)
			end
			b:box({ 1.1, 0.012, 0.68 }, { 0, 0.047, 0 }, "Fabric", { 128, 150, 138 }, { shadow = false })
			for index = 0, 2 do
				b:box({ 0.045, 0.03, 0.46 }, { -0.42 + index * 0.17, 0.07, 0 }, "Metal", { 196, 200, 198 }, { shadow = false })
			end
		end,
		detail = function(b: B)
			b:wedge({ 0.045, 0.035, 0.12 }, { -0.42, 0.07, -0.28 }, "Metal", { 214, 216, 214 }, { shadow = false })
			b:cyl(0.09, 0.03, { -0.25, 0.07, 0.24 }, "Metal", { 196, 200, 198 }, { shadow = false })
			-- molde vazio da peça que falta: contorno mais escuro no pano
			b:box({ 0.09, 0.006, 0.5 }, { 0.22, 0.056, 0 }, "Fabric", { 70, 86, 78 }, { shadow = false })
			b:cyl(0.2, 0.006, { 0.22, 0.056, -0.2 }, "Fabric", { 70, 86, 78 }, { shadow = false })
			b:cyl(0.14, 0.1, { 0.46, 0.1, 0.16 }, "Glass", { 140, 96, 52 }, { transparency = 0.2 })
		end,
	},
	cilindro_gas = {
		size = { 0.92, 2.7, 0.92 },
		grip = { 0, 1.1, 0 },
		turn = { 0, 180, 0 },
		build = function(b: B)
			b:cyl(0.86, 1.86, { 0, 0.98, 0 }, "Metal", { 116, 128, 132 })
			b:ball({ 0.86, 0.62, 0.86 }, { 0, 1.92, 0 }, "Metal", { 200, 194, 176 })
			b:cyl(0.92, 0.1, { 0, 0.05, 0 }, "Metal", DARK)
			b:cyl(0.24, 0.24, { 0, 2.32, 0 }, "Metal", BRASS)
			b:cyl(0.42, 0.06, { 0, 2.56, 0 }, "Metal", RED)
			b:cyl(0.07, 0.16, { 0, 2.48, 0 }, "Metal", STEEL)
			b:cyl(0.12, 0.22, { 0, 2.32, -0.18 }, "Metal", BRASS, { axis = "z" })
		end,
		detail = function(b: B)
			b:cyl(0.872, 0.14, { 0, 1.6, 0 }, "Metal", { 200, 194, 176 })
			local tag = b:box({ 0.56, 0.44, 0.012 }, { 0, 1.12, -0.436 }, "SmoothPlastic", PAPER, { shadow = false })
			text(b, tag, "NADA\n99,9%", INK, "Oswald", 160)
			b:box({ 0.3, 0.36, 0.012 }, { 0.12, 0.34, -0.43 }, "CorrodedMetal", RUST, { rot = { 0, -14, 0 }, shadow = false })
			b:cyl(0.875, 0.04, { 0, 0.5, 0 }, "CorrodedMetal", RUST)
		end,
	},
	ferramenta_sonda = {
		size = { 0.9, 0.9, 2.9 },
		grip = { 0, 0.42, 0.2 },
		build = function(b: B)
			b:cyl(0.42, 1.5, { 0, 0.44, 0.5 }, "Metal", DARK, { axis = "z" })
			b:cyl(0.56, 0.3, { 0, 0.44, 1.26 }, "Metal", STEEL, { axis = "z" })
			b:cyl(0.7, 0.34, { 0, 0.44, -0.36 }, "Metal", STEEL, { axis = "z" })
			-- três cones dentados da broca tricônica
			for index = 0, 2 do
				local a = math.rad(index * 120 + 90)
				b:ball({ 0.42, 0.42, 0.62 }, { math.cos(a) * 0.18, 0.44 + math.sin(a) * 0.18, -0.78 }, "DiamondPlate", { 110, 108, 104 })
			end
			b:ball({ 0.2, 0.2, 0.26 }, { 0, 0.44, -1.18 }, "Glass", { 206, 226, 232 }, { reflectance = 0.3 }) -- diamante intacto
			b:cyl(0.74, 0.1, { 0, 0.44, -0.16 }, "Metal", BRASS, { axis = "z" })
		end,
		detail = function(b: B)
			for index = 0, 2 do
				b:cyl(0.45, 0.06, { 0, 0.44, 0.1 + index * 0.36 }, "CorrodedMetal", RUST, { axis = "z" })
			end
			local plate = b:box({ 0.012, 0.16, 0.6 }, { 0.216, 0.44, 0.48 }, "Metal", BRASS, { shadow = false })
			b:label(plate, "Right", "POÇO ZERO — 212 m", { font = "Oswald", color = INK, pixels = 180, maxDistance = 16 })
			b:cyl(0.16, 0.2, { 0, 0.44, 1.42 }, "Metal", DARK, { axis = "z" })
		end,
	},
} :: { [string]: any }
