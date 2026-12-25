--!strict
-- Equipamentos da Requisição e peças achadas no mapa. Uso de 1950 a 1983: chapa pintada, baquelite, latão, etiqueta Dymo.
local Kitbash = require(script.Parent.Parent.Kitbash)

type B = Kitbash.Builder
local STEEL, DARK, BRASS = { 158, 160, 156 }, { 66, 68, 68 }, { 164, 132, 72 }
local RUBBER, BAKELITE, WOOD = { 38, 38, 38 }, { 46, 34, 28 }, { 112, 74, 44 }
local OCHRE, GREEN, RED = { 188, 142, 58 }, { 74, 100, 82 }, { 158, 48, 38 }
local PAPER, INK, GLASS = { 230, 221, 196 }, { 31, 28, 23 }, { 232, 226, 200 }
local RUST = { 118, 76, 52 }

-- Etiqueta Dymo na frente (-Z) do aparelho
local function dymo(b: B, text: string, at: { number }, w: number, rot: { number }?)
	local plate = b:box({ w, 0.09, 0.012 }, at, "SmoothPlastic", { 28, 30, 34 }, { rot = rot, shadow = false })
	b:label(plate, "Front", text, { font = "RobotoMono", color = { 236, 232, 222 }, pixels = 220, maxDistance = 12 })
end

local function pivot(part: Part, x: number, y: number, z: number)
	part:SetAttribute("Pivot", Vector3.new(x, y, z))
end

return {
	lanterna = {
		size = { 0.44, 0.44, 1.2 },
		grip = { 0, 0.22, 0.18 },
		light = "beam",
		build = function(b: B)
			b:cyl(0.28, 0.78, { 0, 0.22, 0.14 }, "Metal", STEEL, { axis = "z" })
			b:cyl(0.36, 0.14, { 0, 0.22, -0.3 }, "Metal", STEEL, { axis = "z" })
			b:cyl(0.44, 0.2, { 0, 0.22, -0.46 }, "Metal", DARK, { axis = "z" })
			local lens = b:cyl(0.36, 0.04, { 0, 0.22, -0.572 }, "Glass", GLASS, { axis = "z", name = "Lente", shadow = false })
			lens:SetAttribute("LightKind", "beam")
			b:cyl(0.31, 0.1, { 0, 0.22, 0.55 }, "Metal", DARK, { axis = "z" })
		end,
		detail = function(b: B)
			for index = 0, 3 do
				b:cyl(0.295, 0.045, { 0, 0.22, 0.06 + index * 0.1 }, "SmoothPlastic", RUBBER, { axis = "z" })
			end
			b:box({ 0.1, 0.05, 0.2 }, { 0, 0.375, -0.12 }, "SmoothPlastic", RED)
			b:cyl(0.295, 0.1, { 0, 0.22, 0.44 }, "Fabric", { 196, 188, 166 }, { axis = "z" }) -- esparadrapo segurando a tampa
			dymo(b, "Nº 9", { 0.142, 0.24, 0.0 }, 0.16, { 0, -90, 0 })
		end,
	},
	holofote = {
		size = { 0.92, 1.12, 1.14 },
		grip = { 0, 1.02, 0.12 },
		light = "flood",
		build = function(b: B)
			b:box({ 0.62, 0.44, 0.86 }, { 0, 0.22, 0.12 }, "Metal", OCHRE)
			b:cyl(0.9, 0.24, { 0, 0.55, -0.36 }, "Metal", DARK, { axis = "z" })
			b:cyl(0.56, 0.24, { 0, 0.55, -0.14 }, "Metal", DARK, { axis = "z" })
			local lens = b:cyl(0.8, 0.05, { 0, 0.55, -0.49 }, "Glass", GLASS, { axis = "z", name = "Lente", shadow = false })
			lens:SetAttribute("LightKind", "flood")
			b:box({ 0.12, 0.1, 0.72 }, { 0, 1.02, 0.12 }, "SmoothPlastic", RUBBER)
			b:box({ 0.08, 0.6, 0.08 }, { 0, 0.72, 0.42 }, "Metal", STEEL)
			b:box({ 0.08, 0.22, 0.08 }, { 0, 0.92, -0.2 }, "Metal", STEEL)
		end,
		detail = function(b: B)
			for _, x in { -0.2, 0, 0.2 } do
				b:box({ 0.025, 0.86, 0.025 }, { x, 0.55, -0.535 }, "Metal", STEEL, { shadow = false }) -- grade de proteção
			end
			b:box({ 0.64, 0.05, 0.88 }, { 0, 0.34, 0.12 }, "Metal", DARK)
			b:cyl(0.12, 0.1, { 0.2, 0.47, 0.4 }, "SmoothPlastic", RED)
			b:box({ 0.18, 0.12, 0.012 }, { -0.12, 0.12, 0.556 }, "CorrodedMetal", RUST, { shadow = false })
			dymo(b, "PÁTIO", { 0.316, 0.2, 0.2 }, 0.34, { 0, -90, 0 })
		end,
	},
	sinalizador = {
		size = { 0.2, 0.2, 1.12 },
		grip = { 0, 0.1, 0.24 },
		build = function(b: B)
			b:cyl(0.17, 0.82, { 0, 0.1, 0.1 }, "SmoothPlastic", RED, { axis = "z" })
			b:cyl(0.12, 0.14, { 0, 0.1, -0.38 }, "Cardboard", { 196, 176, 134 }, { axis = "z" })
			b:ball({ 0.13, 0.13, 0.16 }, { 0, 0.1, -0.48 }, "SmoothPlastic", { 92, 60, 48 }, { name = "Ponta" })
			b:cyl(0.2, 0.1, { 0, 0.1, 0.5 }, "SmoothPlastic", { 232, 224, 204 }, { axis = "z" })
		end,
		detail = function(b: B)
			b:cyl(0.176, 0.3, { 0, 0.1, 0.14 }, "SmoothPlastic", PAPER, { axis = "z" })
			b:cyl(0.18, 0.03, { 0, 0.1, -0.02 }, "SmoothPlastic", INK, { axis = "z" })
			b:cyl(0.18, 0.03, { 0, 0.1, 0.3 }, "SmoothPlastic", INK, { axis = "z" })
			b:cyl(0.02, 0.16, { 0, 0.17, 0.54 }, "Fabric", { 206, 194, 160 }, { axis = "x" }) -- cordão da tampa
		end,
	},
	lampiao = {
		size = { 0.74, 1.24, 0.74 },
		grip = { 0, 1.18, 0 },
		light = "lantern",
		build = function(b: B)
			b:cyl(0.72, 0.28, { 0, 0.14, 0 }, "Metal", GREEN)
			b:cyl(0.5, 0.08, { 0, 0.32, 0 }, "Metal", DARK)
			local lens = b:cyl(0.42, 0.42, { 0, 0.57, 0 }, "Glass", GLASS, { name = "Lente", shadow = false })
			lens:SetAttribute("LightKind", "lantern")
			b:cyl(0.6, 0.1, { 0, 0.83, 0 }, "Metal", GREEN)
			b:cyl(0.28, 0.12, { 0, 0.93, 0 }, "Metal", DARK)
			b:box({ 0.5, 0.05, 0.07 }, { 0, 1.18, 0 }, "SmoothPlastic", RUBBER)
			for _, x in { -0.28, 0.28 } do
				b:box({ 0.03, 0.36, 0.03 }, { x, 1.01, 0 }, "Metal", STEEL, { rot = { 0, 0, if x < 0 then -8 else 8 } })
			end
		end,
		detail = function(b: B)
			for index = 0, 3 do
				local a = math.rad(45 + index * 90)
				b:cyl(0.03, 0.44, { math.cos(a) * 0.25, 0.57, math.sin(a) * 0.25 }, "Metal", STEEL, { shadow = false })
			end
			b:cyl(0.13, 0.06, { 0.0, 0.16, -0.37 }, "SmoothPlastic", RUBBER, { axis = "z" })
			dymo(b, "BANCADA", { 0.0, 0.05, -0.362 }, 0.36)
		end,
	},
	radio = {
		size = { 0.46, 1.24, 0.3 },
		grip = { 0, 0.34, 0 },
		turn = { 12, 180, 0 },
		build = function(b: B)
			b:box({ 0.42, 0.76, 0.24 }, { 0, 0.38, 0 }, "Metal", GREEN)
			b:box({ 0.44, 0.1, 0.26 }, { 0, 0.72, 0 }, "SmoothPlastic", RUBBER)
			b:cyl(0.05, 0.46, { 0.14, 0.99, 0.02 }, "SmoothPlastic", RUBBER)
			b:box({ 0.32, 0.3, 0.02 }, { 0, 0.46, -0.126 }, "SmoothPlastic", BAKELITE)
			b:ball({ 0.06, 0.06, 0.05 }, { -0.12, 0.7, -0.13 }, "SmoothPlastic", { 110, 28, 22 }, { name = "Luz", shadow = false })
			b:box({ 0.04, 0.26, 0.12 }, { -0.225, 0.46, 0 }, "SmoothPlastic", RED) -- tecla de falar
		end,
		detail = function(b: B)
			for index = 0, 3 do
				b:box({ 0.28, 0.022, 0.012 }, { 0, 0.36 + index * 0.065, -0.139 }, "Metal", STEEL, { shadow = false })
			end
			b:cyl(0.1, 0.07, { -0.08, 0.8, 0.02 }, "SmoothPlastic", INK)
			b:cyl(0.07, 0.03, { 0.14, 1.215, 0.02 }, "SmoothPlastic", RED)
			b:box({ 0.43, 0.05, 0.25 }, { 0, 0.1, 0 }, "Leather", { 84, 56, 40 })
			dymo(b, "CÂMBIO!", { 0, 0.2, -0.127 }, 0.32)
		end,
	},
	vacuometro = {
		size = { 0.72, 1.0, 0.5 },
		grip = { 0, 0.2, 0.05 },
		turn = { 18, 180, 0 },
		build = function(b: B)
			b:box({ 0.66, 0.72, 0.36 }, { 0, 0.5, 0.02 }, "Metal", OCHRE)
			b:cyl(0.56, 0.06, { 0, 0.56, -0.18 }, "Metal", BRASS, { axis = "z" })
			b:cyl(0.5, 0.02, { 0, 0.56, -0.212 }, "SmoothPlastic", PAPER, { axis = "z", shadow = false })
			local needle = b:box({ 0.022, 0.2, 0.012 }, { 0, 0.62, -0.23 }, "SmoothPlastic", RED, { name = "Ponteiro", shadow = false })
			pivot(needle, 0, -0.1, 0)
			b:cyl(0.06, 0.025, { 0, 0.52, -0.232 }, "Metal", DARK, { axis = "z", shadow = false })
			b:cyl(0.18, 0.2, { 0, 0.1, 0.02 }, "SmoothPlastic", RUBBER)
			b:cyl(0.07, 0.16, { 0.2, 0.92, 0.02 }, "Metal", BRASS)
		end,
		detail = function(b: B)
			for index = -2, 2 do
				local a = math.rad(index * 32)
				b:box(
					{ 0.018, 0.05, 0.008 },
					{ math.sin(a) * 0.21, 0.52 + math.cos(a) * 0.21, -0.226 },
					"SmoothPlastic",
					if index == 2 then RED else INK,
					{ rot = { 0, 0, -index * 32 }, shadow = false }
				)
			end
			b:ball({ 0.12, 0.12, 0.12 }, { 0.2, 1.0 - 0.06, 0.02 }, "Glass", { 160, 190, 186 }, { transparency = 0.25, shadow = false })
			dymo(b, "FALTA", { 0, 0.24, -0.166 }, 0.3)
			b:box({ 0.2, 0.14, 0.012 }, { 0.2, 0.76, 0.205 }, "CorrodedMetal", RUST, { shadow = false })
		end,
	},
	sensor = {
		size = { 0.8, 1.1, 0.8 },
		grip = { 0, 0.72, 0.08 },
		build = function(b: B)
			for index = 0, 2 do
				local a = index * 120 + 90
				local r = math.rad(a)
				b:cyl(0.05, 0.66, { math.cos(r) * 0.19, 0.31, math.sin(r) * 0.19 }, "Metal", STEEL, {
					rot = { math.sin(r) * -32, 0, math.cos(r) * 32 },
				})
			end
			b:cyl(0.13, 0.1, { 0, 0.6, 0 }, "Metal", DARK)
			b:box({ 0.42, 0.32, 0.36 }, { 0, 0.8, 0.02 }, "Metal", GREEN)
			b:cyl(0.17, 0.06, { 0.06, 0.8, -0.18 }, "Metal", DARK, { axis = "z" })
			b:cyl(0.11, 0.03, { 0.06, 0.8, -0.216 }, "Glass", { 128, 24, 20 }, { axis = "z", name = "Feixe", shadow = false })
		end,
		detail = function(b: B)
			b:box({ 0.44, 0.04, 0.4 }, { 0, 0.98, 0 }, "Metal", DARK) -- pala contra a chuva
			b:cyl(0.02, 0.12, { -0.16, 1.04, 0.12 }, "Metal", STEEL)
			b:cyl(0.05, 0.02, { -0.13, 0.84, -0.165 }, "SmoothPlastic", OCHRE, { axis = "z", shadow = false })
			dymo(b, "SENSOR B", { 0, 0.68, -0.168 }, 0.34)
		end,
	},
	pe_de_cabra = {
		size = { 0.24, 0.32, 1.28 },
		grip = { 0, 0.06, 0.3 },
		build = function(b: B)
			b:box({ 0.1, 0.1, 1.0 }, { 0, 0.06, 0.08 }, "Metal", DARK)
			b:box({ 0.1, 0.1, 0.2 }, { 0, 0.115, -0.47 }, "Metal", DARK, { rot = { 38, 0, 0 } })
			b:box({ 0.12, 0.17, 0.08 }, { 0, 0.21, -0.55 }, "Metal", DARK)
			for _, x in { -0.04, 0.04 } do
				b:wedge({ 0.045, 0.06, 0.13 }, { x, 0.28, -0.52 }, "Metal", STEEL)
			end
			b:wedge({ 0.13, 0.07, 0.16 }, { 0, 0.05, 0.56 }, "Metal", STEEL, { rot = { 0, 180, 0 } })
		end,
		detail = function(b: B)
			b:box({ 0.108, 0.108, 0.42 }, { 0, 0.06, 0.28 }, "Metal", RED) -- resto da pintura vermelha, gasta pela mão
			b:box({ 0.112, 0.112, 0.05 }, { 0, 0.06, 0.18 }, "CorrodedMetal", RUST, { shadow = false })
			b:box({ 0.112, 0.112, 0.08 }, { 0, 0.06, -0.24 }, "CorrodedMetal", RUST, { shadow = false })
		end,
	},
	gazua = {
		size = { 0.8, 0.12, 0.62 },
		grip = { 0, 0.04, -0.1 },
		turn = { 40, 180, 0 },
		build = function(b: B)
			b:box({ 0.78, 0.04, 0.58 }, { 0, 0.02, 0 }, "Leather", { 92, 58, 38 })
			b:box({ 0.78, 0.03, 0.22 }, { 0, 0.055, -0.17 }, "Leather", { 74, 46, 32 })
			for index = 0, 4 do
				local x = -0.28 + index * 0.14
				b:box({ 0.03, 0.02, 0.44 - index * 0.03 }, { x, 0.06, 0.02 }, "Metal", STEEL, { shadow = false })
			end
		end,
		detail = function(b: B)
			for index = 0, 4 do
				local x = -0.28 + index * 0.14
				b:box({ 0.03 + index * 0.008, 0.02, 0.035 }, { x + 0.012, 0.062, 0.25 - index * 0.015 }, "Metal", BRASS, { shadow = false })
			end
			b:cyl(0.05, 0.6, { 0.38, 0.05, 0 }, "Leather", { 60, 38, 28 }, { axis = "z" })
		end,
	},
	kit_reparo = {
		size = { 1.12, 0.78, 0.56 },
		grip = { 0, 0.72, 0 },
		build = function(b: B)
			b:box({ 1.1, 0.4, 0.52 }, { 0, 0.2, 0 }, "Metal", GREEN)
			b:box({ 1.12, 0.12, 0.54 }, { 0, 0.44, 0 }, "Metal", { 60, 82, 68 })
			b:cyl(0.09, 0.5, { 0, 0.72, 0 }, "Wood", WOOD, { axis = "x" })
			for _, x in { -0.27, 0.27 } do
				b:box({ 0.05, 0.24, 0.05 }, { x, 0.61, 0 }, "Metal", STEEL)
			end
			for _, x in { -0.34, 0.34 } do
				b:box({ 0.12, 0.16, 0.04 }, { x, 0.38, -0.28 }, "Metal", STEEL)
			end
		end,
		detail = function(b: B)
			b:cyl(0.07, 0.24, { -0.42, 0.56, 0.14 }, "SmoothPlastic", RED, { rot = { 0, 0, 58 } }) -- chave de fenda sobre a tampa
			b:cyl(0.025, 0.3, { -0.2, 0.52, 0.14 }, "Metal", STEEL, { axis = "x" })
			b:cyl(0.16, 0.1, { 0.38, 0.55, 0.1 }, "SmoothPlastic", INK)
			b:box({ 0.2, 0.14, 0.012 }, { 0.42, 0.1, -0.264 }, "CorrodedMetal", RUST, { shadow = false })
			dymo(b, "MANUTENÇÃO", { 0, 0.22, -0.266 }, 0.46)
		end,
	},
	alicate = {
		size = { 0.56, 0.18, 1.3 },
		grip = { 0, 0.08, 0.3 },
		build = function(b: B)
			for _, side in { -1, 1 } do
				b:cyl(0.075, 0.72, { side * 0.13, 0.08, 0.16 }, "Metal", RED, { axis = "z", rot = { 0, side * 12, 0 } })
				b:cyl(0.105, 0.26, { side * 0.21, 0.08, 0.5 }, "SmoothPlastic", RUBBER, { axis = "z", rot = { 0, side * 12, 0 } })
				b:box({ 0.1, 0.09, 0.26 }, { side * 0.075, 0.08, -0.47 }, "Metal", DARK, { rot = { 0, side * -14, 0 } })
			end
			b:box({ 0.24, 0.14, 0.2 }, { 0, 0.08, -0.26 }, "Metal", STEEL)
		end,
		detail = function(b: B)
			for _, x in { -0.07, 0.07 } do
				b:cyl(0.07, 0.17, { x, 0.085, -0.26 }, "Metal", BRASS)
			end
			b:box({ 0.03, 0.095, 0.2 }, { 0, 0.08, -0.5 }, "Metal", { 200, 200, 196 }, { shadow = false }) -- fio de corte
			b:box({ 0.12, 0.012, 0.08 }, { 0.05, 0.155, -0.25 }, "CorrodedMetal", RUST, { shadow = false })
		end,
	},
	calco = {
		size = { 0.62, 0.42, 0.8 },
		grip = { 0, 0.16, 0.1 },
		build = function(b: B)
			b:wedge({ 0.26, 0.24, 0.76 }, { -0.15, 0.12, 0 }, "Wood", { 146, 104, 62 })
			b:wedge({ 0.26, 0.24, 0.76 }, { 0.15, 0.12, 0 }, "Wood", { 128, 90, 54 })
			b:wedge({ 0.26, 0.2, 0.7 }, { 0.02, 0.26, 0.03 }, "Wood", { 156, 116, 72 }, { rot = { -17, 4, 0 } })
		end,
		detail = function(b: B)
			b:box({ 0.58, 0.025, 0.05 }, { 0, 0.25, 0.32 }, "Fabric", { 190, 176, 140 })
			for _, x in { -0.29, 0.29 } do
				b:box({ 0.025, 0.24, 0.05 }, { x, 0.13, 0.32 }, "Fabric", { 190, 176, 140 }) -- barbante que prende o feixe
			end
			b:box({ 0.12, 0.05, 0.012 }, { -0.15, 0.1, 0.384 }, "SmoothPlastic", RED, { shadow = false })
		end,
	},
	metronomo = {
		size = { 0.66, 1.12, 0.6 },
		grip = { 0, 0.22, 0 },
		turn = { 8, 180, 0 },
		mechanism = true,
		build = function(b: B)
			b:box({ 0.66, 0.14, 0.6 }, { 0, 0.07, 0 }, "Wood", { 82, 48, 32 })
			-- corpo piramidal em três andares: lê como metrônomo de longe
			b:box({ 0.54, 0.34, 0.44 }, { 0, 0.31, 0.04 }, "Wood", { 104, 60, 38 })
			b:box({ 0.42, 0.32, 0.34 }, { 0, 0.64, 0.07 }, "Wood", { 104, 60, 38 })
			b:box({ 0.3, 0.24, 0.24 }, { 0, 0.92, 0.1 }, "Wood", { 104, 60, 38 })
			b:box({ 0.2, 0.74, 0.02 }, { 0, 0.56, -0.19 }, "SmoothPlastic", PAPER, { shadow = false })
			local rod = b:box({ 0.03, 0.8, 0.02 }, { 0, 0.62, -0.215 }, "Metal", STEEL, { name = "Haste", shadow = false })
			local weight = b:box({ 0.14, 0.12, 0.05 }, { 0, 0.8, -0.225 }, "Metal", BRASS, { name = "Peso", shadow = false })
			for part, offset in { [rod] = -0.4, [weight] = -0.58 } :: { [Part]: number } do
				part:SetAttribute("Turn", Vector3.new(0, 0, 26))
				part:SetAttribute("Time", 0.5)
				pivot(part, 0, offset, 0)
			end
		end,
		detail = function(b: B)
			for index = 0, 5 do
				b:box({ 0.12, 0.012, 0.01 }, { 0, 0.34 + index * 0.1, -0.202 }, "SmoothPlastic", INK, { shadow = false })
			end
			b:cyl(0.05, 0.12, { 0.31, 0.3, 0.04 }, "Metal", BRASS, { axis = "x" })
			b:box({ 0.03, 0.16, 0.1 }, { 0.33, 0.3, 0.04 }, "Metal", BRASS) -- borboleta da corda
		end,
	},
	flash = {
		size = { 0.62, 1.16, 0.6 },
		grip = { 0, 0.32, 0.12 },
		build = function(b: B)
			b:cyl(0.22, 0.66, { 0, 0.33, 0.12 }, "Metal", STEEL)
			b:box({ 0.26, 0.24, 0.3 }, { 0, 0.74, 0.08 }, "SmoothPlastic", BAKELITE)
			b:cyl(0.6, 0.07, { 0, 0.86, -0.17 }, "Metal", { 206, 206, 200 }, { axis = "z", name = "Refletor", reflectance = 0.25 })
			b:cyl(0.34, 0.14, { 0, 0.86, -0.09 }, "Metal", STEEL, { axis = "z" })
			b:ball({ 0.16, 0.16, 0.2 }, { 0, 0.86, -0.26 }, "Glass", { 226, 232, 236 }, { shadow = false })
		end,
		detail = function(b: B)
			for index = 0, 2 do
				b:cyl(0.235, 0.05, { 0, 0.12 + index * 0.14, 0.12 }, "SmoothPlastic", RUBBER)
			end
			b:cyl(0.08, 0.06, { 0.1, 0.89, 0.12 }, "SmoothPlastic", RED)
			b:box({ 0.2, 0.05, 0.03 }, { 0, 0.74, 0.245 }, "Metal", STEEL)
			dymo(b, "3 DISPAROS", { 0.135, 0.72, 0.08 }, 0.26, { 0, -90, 0 })
		end,
	},
	cracha = {
		size = { 0.6, 0.06, 0.92 },
		grip = { 0, 0.02, -0.3 },
		turn = { -90, 0, 0 }, -- erguido: a foto olha para quem vem, não para quem segura
		build = function(b: B)
			b:box({ 0.58, 0.03, 0.8 }, { 0, 0.02, -0.04 }, "SmoothPlastic", { 216, 210, 188 })
			b:box({ 0.58, 0.012, 0.17 }, { 0, 0.038, 0.26 }, "SmoothPlastic", GREEN, { shadow = false })
			b:box({ 0.26, 0.012, 0.3 }, { -0.12, 0.038, -0.02 }, "SmoothPlastic", { 128, 116, 96 }, { shadow = false })
			b:box({ 0.16, 0.05, 0.12 }, { 0, 0.035, 0.4 }, "Metal", STEEL)
		end,
		detail = function(b: B)
			b:cyl(0.12, 0.012, { -0.12, 0.05, 0.05 }, "SmoothPlastic", { 196, 184, 158 }, { shadow = false }) -- rosto desbotado
			b:box({ 0.2, 0.012, 0.09 }, { -0.12, 0.05, -0.1 }, "SmoothPlastic", { 214, 208, 190 }, { shadow = false })
			b:box({ 0.2, 0.012, 0.03 }, { 0.15, 0.038, 0.06 }, "SmoothPlastic", INK, { shadow = false })
			b:box({ 0.2, 0.012, 0.03 }, { 0.15, 0.038, -0.02 }, "SmoothPlastic", INK, { shadow = false })
			local strip = b:box({ 0.52, 0.13, 0.008 }, { 0, 0.048, 0.26 }, "SmoothPlastic", GREEN, { rot = { 90, 0, 0 }, shadow = false })
			b:label(strip, "Front", "INSTITUTO NONADA", { font = "Oswald", color = PAPER, pixels = 220, maxDistance = 14 })
			local year = b:box(
				{ 0.5, 0.13, 0.008 },
				{ 0, 0.04, -0.32 },
				"SmoothPlastic",
				{ 216, 210, 188 },
				{ rot = { 90, 0, 0 }, shadow = false }
			)
			b:label(year, "Front", "VÁLIDO ATÉ 1976", { font = "SpecialElite", color = RED, pixels = 220, maxDistance = 14 })
		end,
	},
	carimbo = {
		size = { 0.62, 0.72, 0.4 },
		grip = { 0, 0.5, 0 },
		build = function(b: B)
			b:box({ 0.6, 0.08, 0.36 }, { 0, 0.05, 0 }, "SmoothPlastic", RED)
			b:box({ 0.6, 0.12, 0.36 }, { 0, 0.14, 0 }, "Wood", WOOD)
			b:cyl(0.13, 0.26, { 0, 0.32, 0 }, "Wood", { 82, 48, 32 })
			b:ball({ 0.26, 0.28, 0.26 }, { 0, 0.56, 0 }, "Wood", { 82, 48, 32 })
		end,
		detail = function(b: B)
			b:cyl(0.17, 0.04, { 0, 0.22, 0 }, "Metal", BRASS)
			b:cyl(0.15, 0.03, { 0, 0.44, 0 }, "Metal", BRASS)
			b:box({ 0.62, 0.02, 0.38 }, { 0, 0.02, 0 }, "SmoothPlastic", { 96, 24, 20 }, { shadow = false })
			dymo(b, "PRESENTE", { 0, 0.15, -0.187 }, 0.4)
		end,
	},
	bandagem = {
		size = { 0.92, 0.72, 0.42 },
		grip = { 0, 0.66, 0 },
		build = function(b: B)
			b:box({ 0.9, 0.54, 0.38 }, { 0, 0.27, 0 }, "Metal", { 214, 208, 188 })
			b:box({ 0.92, 0.04, 0.4 }, { 0, 0.38, 0 }, "Metal", STEEL)
			b:box({ 0.34, 0.06, 0.08 }, { 0, 0.67, 0 }, "SmoothPlastic", BAKELITE)
			for _, x in { -0.15, 0.15 } do
				b:box({ 0.04, 0.12, 0.05 }, { x, 0.6, 0 }, "Metal", STEEL)
			end
			b:cyl(0.32, 0.012, { 0, 0.2, -0.194 }, "SmoothPlastic", GREEN, { axis = "z", shadow = false })
		end,
		detail = function(b: B)
			-- cruz verde: farmácia brasileira, não emblema protegido
			b:box({ 0.2, 0.06, 0.012 }, { 0, 0.2, -0.204 }, "SmoothPlastic", PAPER, { shadow = false })
			b:box({ 0.06, 0.2, 0.012 }, { 0, 0.2, -0.205 }, "SmoothPlastic", PAPER, { shadow = false })
			b:box({ 0.1, 0.1, 0.03 }, { 0, 0.39, -0.205 }, "Metal", BRASS)
			b:cyl(0.2, 0.14, { 0.3, 0.61, 0.02 }, "Fabric", { 232, 226, 208 })
			b:box({ 0.16, 0.1, 0.012 }, { -0.34, 0.08, -0.194 }, "CorrodedMetal", RUST, { shadow = false })
		end,
	},
	pilhas = {
		size = { 0.56, 0.62, 0.3 },
		grip = { 0, 0.3, 0 },
		build = function(b: B)
			for index, x in { -0.14, 0.14 } do
				b:cyl(0.25, 0.5, { x, 0.27, 0 }, "SmoothPlastic", if index == 1 then { 178, 52, 40 } else { 164, 46, 36 })
				b:cyl(0.24, 0.05, { x, 0.545, 0 }, "Metal", BRASS)
				b:cyl(0.09, 0.05, { x, 0.595, 0 }, "Metal", STEEL)
			end
			b:box({ 0.54, 0.14, 0.27 }, { 0, 0.28, 0 }, "SmoothPlastic", PAPER)
		end,
		detail = function(b: B)
			local band = b:box({ 0.5, 0.12, 0.012 }, { 0, 0.28, -0.14 }, "SmoothPlastic", PAPER, { shadow = false })
			b:label(band, "Front", "1,5 V · GRANDE", { font = "Oswald", color = INK, pixels = 220, maxDistance = 12 })
			b:cyl(0.254, 0.03, { -0.14, 0.05, 0 }, "Metal", STEEL)
			b:cyl(0.254, 0.03, { 0.14, 0.05, 0 }, "CorrodedMetal", { 120, 140, 116 }) -- vazamento seco
		end,
	},
	fusivel = {
		size = { 0.34, 0.66, 0.34 },
		grip = { 0, 0.3, 0 },
		build = function(b: B)
			b:cyl(0.16, 0.12, { 0, 0.06, 0 }, "Metal", BRASS)
			b:cyl(0.3, 0.34, { 0, 0.29, 0 }, "SmoothPlastic", { 226, 222, 208 })
			b:cyl(0.22, 0.12, { 0, 0.51, 0 }, "SmoothPlastic", { 226, 222, 208 })
			b:cyl(0.17, 0.08, { 0, 0.61, 0 }, "Metal", STEEL)
			b:ball({ 0.09, 0.05, 0.09 }, { 0, 0.64, 0 }, "SmoothPlastic", { 188, 60, 44 }, { shadow = false }) -- indicador
		end,
		detail = function(b: B)
			b:cyl(0.31, 0.03, { 0, 0.18, 0 }, "SmoothPlastic", { 70, 96, 128 })
			local band = b:box({ 0.2, 0.1, 0.012 }, { 0, 0.31, -0.152 }, "SmoothPlastic", { 226, 222, 208 }, { shadow = false })
			b:label(band, "Front", "63 A", { font = "Oswald", color = INK, pixels = 260, maxDistance = 12 })
			b:box({ 0.02, 0.24, 0.012 }, { 0.1, 0.3, -0.118 }, "SmoothPlastic", { 150, 140, 120 }, { rot = { 0, -42, 8 }, shadow = false })
		end,
	},
	chave_ambulancia = {
		size = { 0.36, 0.08, 0.92 },
		grip = { 0, 0.03, 0.26 },
		build = function(b: B)
			b:box({ 0.24, 0.05, 0.4 }, { 0, 0.03, 0.24 }, "Leather", { 122, 66, 40 })
			b:cyl(0.17, 0.025, { 0, 0.035, -0.02 }, "Metal", STEEL)
			b:cyl(0.2, 0.04, { 0, 0.03, -0.12 }, "Metal", BRASS)
			b:box({ 0.06, 0.035, 0.3 }, { 0, 0.03, -0.3 }, "Metal", BRASS)
			b:box({ 0.06, 0.035, 0.05 }, { 0.05, 0.03, -0.42 }, "Metal", BRASS)
		end,
		detail = function(b: B)
			b:box({ 0.05, 0.035, 0.04 }, { 0.05, 0.03, -0.33 }, "Metal", BRASS)
			b:cyl(0.05, 0.03, { 0, 0.045, 0.06 }, "Metal", STEEL)
			local tag = b:box({ 0.22, 0.14, 0.008 }, { 0, 0.06, 0.27 }, "Leather", { 122, 66, 40 }, { rot = { 90, 0, 0 }, shadow = false })
			b:label(tag, "Front", "DEVOLVER AO CLAVICULÁRIO", { font = "Oswald", color = PAPER, pixels = 260, maxDistance = 10 })
			b:box({ 0.245, 0.012, 0.012 }, { 0, 0.058, 0.42 }, "Fabric", PAPER, { shadow = false })
		end,
	},
	chave_porta = {
		size = { 0.36, 0.08, 0.86 },
		grip = { 0, 0.03, 0.24 },
		build = function(b: B)
			b:cyl(0.24, 0.045, { 0, 0.03, 0.0 }, "Metal", STEEL)
			b:box({ 0.06, 0.04, 0.4 }, { 0, 0.03, -0.24 }, "Metal", STEEL)
			b:box({ 0.12, 0.04, 0.05 }, { 0.07, 0.03, -0.4 }, "Metal", STEEL)
			b:box({ 0.09, 0.04, 0.05 }, { 0.06, 0.03, -0.31 }, "Metal", STEEL)
			b:cyl(0.32, 0.035, { 0, 0.03, 0.27 }, "Metal", BRASS) -- plaqueta com o número
		end,
		detail = function(b: B)
			local plate = b:box({ 0.2, 0.13, 0.006 }, { 0, 0.053, 0.27 }, "Metal", BRASS, { rot = { 90, 0, 0 }, shadow = false })
			b:label(plate, "Front", "Nº", { font = "Oswald", color = INK, pixels = 260, maxDistance = 10 })
			b:cyl(0.09, 0.05, { 0, 0.032, 0.02 }, "Metal", DARK)
			b:box({ 0.03, 0.03, 0.14 }, { 0.03, 0.05, 0.1 }, "Fabric", { 190, 176, 140 })
		end,
	},
} :: { [string]: any }
