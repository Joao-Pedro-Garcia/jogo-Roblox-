--!strict
-- Papéis, fita, foto, impresso e cartaz de norma. Folhas deitadas: a leitura é feita de quem está do lado -Z.
local Kitbash = require(script.Parent.Parent.Kitbash)

type B = Kitbash.Builder
local PAPER, OLD, INK = { 230, 221, 196 }, { 208, 194, 158 }, { 58, 54, 48 }
local STAMP, GREEN, BLACK = { 166, 58, 43 }, { 63, 91, 77 }, { 26, 26, 26 }
local TEXT_PIXELS = 220 -- folhas têm menos de 1 stud: precisa de densidade para a letra não virar borrão

-- Folha deitada com a face escrita para cima. A peça é girada em X: a face Front vira o lado de cima e o alto do texto fica em +Z.
local function sheet(b: B, w: number, d: number, at: { number }, color: { number }, yaw: number?, thickness: number?): Part
	return b:box({ w, d, thickness or 0.02 }, at, "SmoothPlastic", color, { rot = { 90, 0, yaw or 0 }, shadow = false })
end

-- Linhas datilografadas: larguras vindas da semente, para dois papéis nunca serem idênticos.
local function lines(b: B, count: number, width: number, z0: number, step: number, y: number, color: { number })
	for index = 1, count do
		local w = width * b.rng:range(0.55, 1)
		b:box({ w, 0.006, 0.022 }, { (width - w) / 2, y, z0 - (index - 1) * step }, "SmoothPlastic", color, { shadow = false })
	end
end

local function flat(b: B, w: number, d: number, at: { number }, text: string, color: { number }, font: string, ink: { number })
	local plate = sheet(b, w, d, at, color, 0, 0.008)
	b:label(plate, "Front", text, { font = font, color = ink, pixels = TEXT_PIXELS, maxDistance = 14 })
end

return {
	doc_form = {
		size = { 0.72, 0.05, 0.96 },
		grip = { 0, 0.02, -0.3 },
		turn = { 68, 180, 0 },
		build = function(b: B)
			sheet(b, 0.72, 0.96, { 0, 0.012, 0 }, PAPER)
			b:box({ 0.64, 0.008, 0.13 }, { 0, 0.026, 0.38 }, "SmoothPlastic", GREEN, { shadow = false })
			b:box({ 0.62, 0.006, 0.3 }, { 0, 0.024, -0.02 }, "SmoothPlastic", OLD, { shadow = false })
		end,
		detail = function(b: B)
			flat(b, 0.6, 0.11, { 0, 0.034, 0.38 }, "INSTITUTO NONADA", GREEN, "Oswald", PAPER)
			lines(b, 4, 0.56, 0.24, 0.13, 0.03, INK)
			b:box(
				{ 0.2, 0.006, 0.12 },
				{ 0.19, 0.026, -0.36 },
				"SmoothPlastic",
				STAMP,
				{ rot = { 0, 12, 0 }, transparency = 0.25, shadow = false }
			)
			b:box({ 0.05, 0.02, 0.16 }, { -0.26, 0.035, 0.44 }, "Metal", { 150, 150, 146 }, { shadow = false })
		end,
	},
	doc_memo = {
		size = { 0.7, 0.05, 0.62 },
		grip = { 0, 0.02, -0.2 },
		turn = { 68, 180, 0 },
		build = function(b: B)
			sheet(b, 0.7, 0.62, { 0, 0.012, 0 }, OLD)
			b:box({ 0.7, 0.008, 0.02 }, { 0, 0.025, 0.16 }, "SmoothPlastic", STAMP, { shadow = false })
		end,
		detail = function(b: B)
			flat(b, 0.5, 0.1, { 0.04, 0.026, 0.235 }, "MEMORANDO", OLD, "SpecialElite", INK)
			lines(b, 4, 0.56, 0.08, 0.08, 0.026, INK)
			b:cyl(0.13, 0.004, { -0.2, 0.026, -0.21 }, "SmoothPlastic", { 150, 112, 70 }, { transparency = 0.45, shadow = false })
		end,
	},
	doc_handwritten = {
		size = { 0.66, 0.07, 0.86 },
		grip = { 0, 0.02, -0.26 },
		turn = { 68, 180, 0 },
		build = function(b: B)
			-- folha dobrada em três e reaberta: os terços não assentam
			for index = -1, 1 do
				b:box(
					{ 0.66, 0.014, 0.29 },
					{ 0, 0.025, index * 0.285 },
					"SmoothPlastic",
					PAPER,
					{ rot = { index * 5, 0, 0 }, shadow = false }
				)
			end
		end,
		detail = function(b: B)
			for index = 1, 6 do
				local w = 0.54 * b.rng:range(0.6, 1)
				b:box(
					{ w, 0.006, 0.016 },
					{ (0.54 - w) / 2, 0.05, 0.36 - index * 0.105 },
					"SmoothPlastic",
					{ 44, 58, 112 },
					{ rot = { 0, b.rng:range(-2.5, 2.5), 0 }, shadow = false }
				)
			end
		end,
	},
	doc_tape = {
		size = { 0.66, 0.12, 0.44 },
		grip = { 0, 0.05, -0.1 },
		turn = { 62, 180, 0 },
		build = function(b: B)
			b:box({ 0.66, 0.1, 0.42 }, { 0, 0.05, 0 }, "SmoothPlastic", { 52, 48, 44 })
			b:box({ 0.56, 0.01, 0.24 }, { 0, 0.103, 0.05 }, "SmoothPlastic", PAPER, { shadow = false })
			b:box({ 0.3, 0.012, 0.1 }, { 0, 0.107, 0.02 }, "SmoothPlastic", BLACK, { shadow = false })
		end,
		detail = function(b: B)
			b:cyl(0.075, 0.016, { -0.13, 0.108, 0.02 }, "SmoothPlastic", { 224, 220, 208 }, { shadow = false })
			b:cyl(0.075, 0.016, { 0.13, 0.108, 0.02 }, "SmoothPlastic", { 224, 220, 208 }, { shadow = false })
			flat(b, 0.5, 0.075, { 0, 0.112, 0.125 }, "NÃO GRAVAR POR CIMA", PAPER, "Kalam", { 44, 58, 112 })
			b:box({ 0.36, 0.02, 0.07 }, { 0, 0.102, -0.17 }, "SmoothPlastic", { 40, 36, 34 }, { shadow = false })
		end,
	},
	doc_photo = {
		size = { 0.62, 0.05, 0.74 },
		grip = { 0, 0.02, -0.24 },
		turn = { 68, 180, 0 },
		build = function(b: B)
			sheet(b, 0.62, 0.74, { 0, 0.012, 0 }, { 226, 220, 204 })
			b:box({ 0.52, 0.008, 0.5 }, { 0, 0.026, 0.06 }, "SmoothPlastic", { 86, 80, 70 }, { shadow = false })
		end,
		detail = function(b: B)
			-- corredor em perspectiva e um grupo de pé: dá para contar as pessoas
			b:box({ 0.2, 0.006, 0.26 }, { 0, 0.031, 0.1 }, "SmoothPlastic", { 146, 138, 120 }, { shadow = false })
			b:box({ 0.52, 0.006, 0.1 }, { 0, 0.031, -0.13 }, "SmoothPlastic", { 60, 55, 48 }, { shadow = false })
			for index = 1, 4 do
				local x = -0.25 + index * 0.1
				b:box(
					{ 0.05, 0.006, 0.17 },
					{ x, 0.036, 0 },
					"SmoothPlastic",
					if index == 4 then BLACK else { 196, 188, 168 },
					{ shadow = false }
				)
				b:cyl(
					0.045,
					0.006,
					{ x, 0.037, 0.105 },
					"SmoothPlastic",
					if index == 4 then BLACK else { 206, 196, 176 },
					{ shadow = false }
				)
			end
		end,
	},
	doc_terminal = {
		size = { 0.92, 0.1, 0.8 },
		grip = { 0, 0.04, -0.24 },
		turn = { 68, 180, 0 },
		build = function(b: B)
			-- formulário contínuo da impressora, dobrado em sanfona
			b:box({ 0.92, 0.06, 0.78 }, { 0, 0.03, 0 }, "SmoothPlastic", { 214, 208, 188 })
			sheet(b, 0.92, 0.78, { 0, 0.07, 0.005 }, { 232, 228, 212 }, 0)
			for index = 0, 2 do
				b:box({ 0.74, 0.006, 0.1 }, { 0, 0.084, 0.26 - index * 0.25 }, "SmoothPlastic", { 176, 204, 178 }, { shadow = false })
			end
		end,
		detail = function(b: B)
			for _, x in { -0.42, 0.42 } do
				b:box({ 0.02, 0.006, 0.76 }, { x, 0.084, 0 }, "SmoothPlastic", { 150, 144, 126 }, { shadow = false })
			end
			flat(b, 0.68, 0.09, { 0, 0.092, 0.27 }, "> SISTEMA DE ACERVO 7.2", { 176, 204, 178 }, "RobotoMono", INK)
			lines(b, 4, 0.66, 0.14, 0.125, 0.09, INK)
		end,
	},
	poster_rule = {
		size = { 2.1, 2.9, 0.14 },
		grip = { 0, 1.4, 0 },
		turn = { 0, 180, 0 },
		build = function(b: B, options: any)
			b:box({ 2.1, 2.9, 0.06 }, { 0, 1.45, 0.03 }, "Wood", { 72, 50, 34 })
			local page = b:box({ 1.94, 2.74, 0.03 }, { 0, 1.45, -0.012 }, "SmoothPlastic", PAPER, { shadow = false })
			b:box({ 1.94, 0.5, 0.012 }, { 0, 2.57, -0.03 }, "SmoothPlastic", GREEN, { shadow = false })
			-- a folha é o suporte do texto: "Rotulo" é o que o jogo preenche com a norma sorteada
			b:label(page, "Front", options.text or "NORMAS DE SEGURANÇA", {
				font = "Oswald",
				color = INK,
				pixels = 90,
				maxDistance = 45,
			})
			local label = page:FindFirstChildWhichIsA("SurfaceGui") :: SurfaceGui?
			local text = label and label:FindFirstChild("Rotulo") :: TextLabel?
			if text then
				text.Size = UDim2.fromScale(0.84, 0.58)
				text.Position = UDim2.fromScale(0.08, 0.25)
			end
		end,
		detail = function(b: B)
			local band = b:box({ 1.8, 0.4, 0.01 }, { 0, 2.57, -0.04 }, "SmoothPlastic", GREEN, { shadow = false })
			b:label(band, "Front", "INSTITUTO NONADA · NORMAS", { font = "Oswald", color = PAPER, pixels = 90, maxDistance = 45 })
			local foot = b:box({ 1.7, 0.22, 0.01 }, { 0, 0.27, -0.032 }, "SmoothPlastic", PAPER, { shadow = false })
			b:label(
				foot,
				"Front",
				"COMISSÃO INTERNA DE SEGURANÇA — 1971",
				{ font = "SpecialElite", color = STAMP, pixels = 90, maxDistance = 30 }
			)
			for _, corner in { { -0.9, 2.75 }, { 0.9, 2.75 }, { -0.9, 0.15 }, { 0.9, 0.15 } } do
				b:cyl(0.09, 0.04, { corner[1], corner[2], -0.045 }, "Metal", { 164, 132, 72 }, { axis = "z", shadow = false })
			end
			b:box({ 0.5, 0.34, 0.006 }, { 0.66, 0.42, -0.03 }, "SmoothPlastic", { 176, 148, 96 }, { transparency = 0.5, shadow = false }) -- umidade
		end,
	},
} :: { [string]: any }
