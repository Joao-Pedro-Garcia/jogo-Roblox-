--!strict
-- Peças anômalas e fragmentos. Cada uma quase parece comum; o detalhe errado é o que faz olhar duas vezes.
local Kitbash = require(script.Parent.Parent.Kitbash)

type B = Kitbash.Builder
local STEEL, DARK, BRASS = { 158, 160, 156 }, { 58, 60, 62 }, { 164, 132, 72 }
local RUBBER, WALNUT = { 38, 38, 38 }, { 84, 52, 34 }
local CREAM, RED, INK, PAPER = { 214, 206, 182 }, { 158, 48, 38 }, { 31, 28, 23 }, { 230, 221, 196 }
local VOID = { 0, 0, 0 } -- Neon preto: não reflete nada, parece recorte na imagem

-- Etiqueta de tombamento com a regra da peça: barbante e cartão, sempre legível ao examinar
local function tag(b: B, rule: string, at: { number }, rot: { number }?)
	local card = b:box({ 0.5, 0.2, 0.012 }, at, "SmoothPlastic", PAPER, { rot = rot, shadow = false })
	b:label(card, "Front", rule, { font = "SpecialElite", color = RED, pixels = 260, maxDistance = 14 })
end

-- Três fragmentos do mesmo objeto: cascas claras em volta de um miolo que não devolve luz. `cut` muda por onde ele se partiu.
local function fragment(cut: number, numeral: string)
	return {
		size = { 0.9, 0.86, 0.8 },
		grip = { 0, 0.3, 0.1 },
		build = function(b: B)
			b:ball({ 0.52, 0.52, 0.52 }, { 0, 0.42, 0 }, "SmoothPlastic", VOID, { neon = true, name = "Miolo", shadow = false })
			for index = 0, 3 do
				local a = math.rad(cut + index * 84)
				b:wedge(
					{ 0.3, 0.42, 0.16 },
					{ math.cos(a) * 0.29, 0.42 + math.sin(index * 1.9 + cut) * 0.1, math.sin(a) * 0.27 },
					"Marble",
					{ 226, 220, 206 },
					{ rot = { index * 24 - 30, -cut - index * 84 + 90, index * 40 } }
				)
			end
			b:wedge({ 0.34, 0.2, 0.3 }, { 0.04, 0.1, 0.02 }, "Marble", { 206, 198, 182 }, { rot = { 0, cut, 0 } })
		end,
		detail = function(b: B)
			for index = 0, 2 do
				local a = math.rad(cut + 40 + index * 120)
				b:box(
					{ 0.05, 0.3, 0.03 },
					{ math.cos(a) * 0.27, 0.46, math.sin(a) * 0.27 },
					"Neon",
					{ 236, 214, 170 },
					{ rot = { 12, -cut - 40 - index * 120, index * 30 }, transparency = 0.35, shadow = false }
				)
			end
			tag(b, "NÃO CONSTA · " .. numeral, { 0.1, 0.12, -0.36 }, { 18, 8, 0 })
		end,
	}
end

return {
	pote_silencio = {
		size = { 0.72, 1.06, 0.72 },
		grip = { 0, 0.4, 0 },
		turn = { 0, 180, 0 },
		build = function(b: B)
			b:cyl(0.68, 0.72, { 0, 0.37, 0 }, "Glass", { 186, 206, 200 }, { transparency = 0.55 })
			b:cyl(0.5, 0.56, { 0, 0.34, 0 }, "SmoothPlastic", VOID, { neon = true, name = "Silencio", shadow = false })
			b:cyl(0.52, 0.12, { 0, 0.79, 0 }, "Glass", { 186, 206, 200 }, { transparency = 0.4 })
			b:cyl(0.6, 0.14, { 0, 0.91, 0 }, "Metal", BRASS)
			b:cyl(0.7, 0.05, { 0, 0.025, 0 }, "SmoothPlastic", RUBBER)
		end,
		detail = function(b: B)
			-- tampa presa por arame e lacrada com cera
			b:box({ 0.74, 0.03, 0.04 }, { 0, 1.0, 0 }, "Metal", STEEL)
			for _, x in { -0.35, 0.35 } do
				b:box({ 0.03, 0.26, 0.04 }, { x, 0.88, 0 }, "Metal", STEEL)
			end
			b:cyl(0.18, 0.05, { 0.05, 1.01, -0.02 }, "SmoothPlastic", { 132, 30, 26 })
			tag(b, "NÃO ABRIR", { 0, 0.46, -0.35 })
		end,
	},
	vela_escura = {
		size = { 0.54, 1.12, 0.6 },
		grip = { 0, 0.14, 0.2 },
		light = "dark",
		build = function(b: B)
			b:cyl(0.5, 0.05, { 0, 0.025, 0 }, "Metal", BRASS)
			b:cyl(0.22, 0.12, { 0, 0.1, 0 }, "Metal", BRASS)
			b:cyl(0.17, 0.56, { 0, 0.42, 0 }, "SmoothPlastic", { 52, 48, 50 })
			b:cyl(0.02, 0.08, { 0, 0.74, 0 }, "SmoothPlastic", CREAM)
			local flame = b:ball(
				{ 0.13, 0.3, 0.13 },
				{ 0, 0.92, 0 },
				"SmoothPlastic",
				VOID,
				{ neon = true, name = "Chama", shadow = false }
			)
			flame:SetAttribute("LightKind", "dark")
			b:cyl(0.16, 0.04, { 0, 0.09, 0.24 }, "Metal", BRASS, { axis = "x" })
		end,
		detail = function(b: B)
			-- a cera escorre para cima
			b:cyl(0.05, 0.16, { 0.08, 0.72, 0.02 }, "SmoothPlastic", { 52, 48, 50 })
			b:cyl(0.04, 0.1, { -0.07, 0.72, -0.04 }, "SmoothPlastic", { 52, 48, 50 })
			b:ball({ 0.22, 0.4, 0.22 }, { 0, 0.92, 0 }, "ForceField", { 40, 36, 60 }, { transparency = 0.6, shadow = false })
			tag(b, "APAGAR DE DIA", { 0, 0.14, -0.27 }, { 24, 0, 0 })
		end,
	},
	telefone_vivo = {
		size = { 1.1, 0.86, 0.98 },
		grip = { 0, 0.3, 0.1 },
		turn = { 0, 180, 0 },
		mechanism = true,
		build = function(b: B)
			b:box({ 0.94, 0.24, 0.9 }, { 0, 0.14, 0 }, "SmoothPlastic", { 34, 32, 32 })
			b:wedge({ 0.86, 0.32, 0.72 }, { 0, 0.4, 0.02 }, "SmoothPlastic", { 34, 32, 32 })
			b:cyl(0.52, 0.05, { 0, 0.42, -0.16 }, "Metal", BRASS, { rot = { -24, 0, 0 } })
			-- disco de carne pálida: ninguém disca, ele atende
			b:cyl(0.42, 0.06, { 0, 0.43, -0.17 }, "SmoothPlastic", { 214, 186, 164 }, { rot = { -24, 0, 0 }, shadow = false })
			for index, spec in
				{
					{ { 0.86, 0.12, 0.18 }, { 0, 0.74, 0.24 } },
					{ { 0.24, 0.17, 0.25 }, { -0.42, 0.66, 0.24 } },
					{ { 0.24, 0.17, 0.25 }, { 0.42, 0.66, 0.24 } },
				} :: { any }
			do
				local part = b:box(spec[1], spec[2], "SmoothPlastic", { 26, 24, 24 }, { name = "Gancho" .. index })
				part:SetAttribute("Slide", Vector3.new(0, 0.07, 0)) -- o fone pula no gancho enquanto toca
				part:SetAttribute("Time", 0.08)
			end
		end,
		detail = function(b: B)
			for index = 0, 5 do
				local a = math.rad(index * 60)
				b:cyl(
					0.07,
					0.012,
					{ math.cos(a) * 0.14, 0.462 + math.sin(a) * 0.057, -0.18 + math.sin(a) * 0.128 },
					"SmoothPlastic",
					INK,
					{ rot = { -24, 0, 0 }, shadow = false }
				)
			end
			b:cyl(0.05, 0.1, { 0, 0.12, 0.47 }, "SmoothPlastic", RUBBER, { axis = "z" }) -- toco do fio, arrancado
			tag(b, "ATÉ O 3º TOQUE", { 0, 0.14, -0.462 })
		end,
	},
	relogio_atrasado = {
		size = { 1.0, 1.28, 0.6 },
		grip = { 0, 0.3, 0 },
		turn = { 0, 180, 0 },
		mechanism = true,
		build = function(b: B)
			b:box({ 0.98, 0.12, 0.56 }, { 0, 0.06, 0 }, "Wood", { 52, 34, 26 })
			b:box({ 0.8, 0.94, 0.42 }, { 0, 0.58, 0.02 }, "Wood", WALNUT)
			b:wedge({ 0.42, 0.18, 0.42 }, { -0.21, 1.14, 0.02 }, "Wood", { 52, 34, 26 }, { rot = { 0, -90, 0 } })
			b:wedge({ 0.42, 0.18, 0.42 }, { 0.21, 1.14, 0.02 }, "Wood", { 52, 34, 26 }, { rot = { 0, 90, 0 } })
			b:cyl(0.56, 0.03, { 0, 0.76, -0.2 }, "SmoothPlastic", PAPER, { axis = "z", shadow = false })
			for _, hand in { { "PonteiroHora", 0.14, 0.04, 6 }, { "PonteiroMinuto", 0.22, 0.025, 72 } } :: { any } do
				local part = b:box({ hand[3], hand[2], 0.012 }, { 0, 0.76 + hand[2] / 2, -0.225 }, "SmoothPlastic", INK, {
					name = hand[1],
					shadow = false,
				})
				part:SetAttribute("Spin", Vector3.new(0, 0, -hand[4])) -- anda para trás
				part:SetAttribute("Pivot", Vector3.new(0, -hand[2] / 2, 0))
			end
			b:box({ 0.36, 0.3, 0.02 }, { 0, 0.3, -0.196 }, "SmoothPlastic", VOID, { neon = true, shadow = false })
			b:cyl(0.16, 0.03, { 0.05, 0.27, -0.22 }, "Metal", BRASS, { axis = "z", shadow = false })
		end,
		detail = function(b: B)
			b:cyl(0.62, 0.02, { 0, 0.76, -0.19 }, "Metal", BRASS, { axis = "z" })
			b:box({ 0.02, 0.18, 0.012 }, { 0.03, 0.38, -0.215 }, "Metal", BRASS, { rot = { 0, 0, 12 }, shadow = false })
			tag(b, "NÃO DAR CORDA", { 0, 0.07, -0.29 })
		end,
	},
	espelho_vazio = {
		size = { 1.9, 2.8, 0.6 },
		grip = { 0, 0.9, 0 },
		turn = { 0, 180, 0 },
		build = function(b: B)
			b:box({ 1.5, 2.6, 0.1 }, { 0, 1.42, 0.02 }, "Wood", { 96, 68, 36 })
			-- a superfície não devolve quem olha: preta, sem brilho nenhum
			b:box({ 1.24, 2.32, 0.03 }, { 0, 1.42, -0.045 }, "SmoothPlastic", VOID, { neon = true, name = "Vidro", shadow = false })
			b:cyl(0.62, 0.09, { 0, 2.62, 0.0 }, "Wood", { 122, 90, 48 }, { axis = "z" })
			for _, x in { -0.6, 0.6 } do
				b:box({ 0.12, 0.14, 0.58 }, { x, 0.07, 0 }, "Wood", { 72, 50, 28 })
			end
			b:box({ 0.8, 1.7, 0.18 }, { 0.62, 1.96, 0.0 }, "Fabric", { 150, 142, 122 }, { rot = { 0, 0, 3 } }) -- pano que devia cobrir tudo
			b:box({ 0.5, 0.9, 0.22 }, { 0.7, 0.8, 0.0 }, "Fabric", { 138, 130, 110 }, { rot = { 0, 0, -5 } })
		end,
		detail = function(b: B)
			for _, x in { -0.69, 0.56 } do
				b:box({ 0.06, 2.36, 0.05 }, { x, 1.42, -0.05 }, "Wood", { 150, 114, 62 })
			end
			b:cyl(0.24, 0.05, { 0, 2.62, -0.06 }, "Metal", BRASS, { axis = "z" })
			tag(b, "TRANSPORTAR COBERTO", { -0.34, 0.24, -0.09 })
		end,
	},
	chave_nenhuma = {
		size = { 0.4, 0.09, 1.12 },
		grip = { 0, 0.03, 0.34 },
		build = function(b: B)
			-- argola tripla, haste longa demais, dentes nos dois sentidos
			b:cyl(0.36, 0.045, { 0, 0.03, 0.34 }, "Metal", { 116, 108, 96 })
			b:cyl(0.2, 0.05, { 0, 0.032, 0.34 }, "SmoothPlastic", VOID, { neon = true, shadow = false })
			b:cyl(0.07, 0.7, { 0, 0.04, -0.14 }, "Metal", { 116, 108, 96 }, { axis = "z" })
			for index, spec in { { 0.1, -0.46 }, { -0.09, -0.38 }, { 0.12, -0.3 }, { -0.07, -0.22 } } do
				b:box({ 0.14, 0.04, 0.045 }, { spec[1] * 0.9, 0.04, spec[2] }, "Metal", { 116, 108, 96 }, { rot = { 0, 0, index * 8 } })
			end
		end,
		detail = function(b: B)
			b:cyl(0.12, 0.05, { 0, 0.04, 0.14 }, "Metal", BRASS, { axis = "z" })
			b:cyl(0.11, 0.05, { 0, 0.04, -0.06 }, "Metal", BRASS, { axis = "z" })
			local card = b:box({ 0.34, 0.16, 0.008 }, { 0, 0.07, 0.36 }, "SmoothPlastic", PAPER, { rot = { 90, 0, 14 }, shadow = false })
			b:label(card, "Front", "USO ÚNICO", { font = "SpecialElite", color = RED, pixels = 260, maxDistance = 14 })
		end,
	},
	boneca_ramal = {
		size = { 0.72, 1.24, 0.56 },
		grip = { 0, 0.42, 0 },
		build = function(b: B)
			b:cyl(0.62, 0.36, { 0, 0.24, 0 }, "Fabric", { 104, 60, 58 })
			b:cyl(0.42, 0.34, { 0, 0.54, 0 }, "Fabric", { 122, 72, 68 })
			b:ball({ 0.44, 0.48, 0.42 }, { 0, 0.92, -0.02 }, "SmoothPlastic", { 224, 204, 184 })
			b:ball({ 0.5, 0.44, 0.46 }, { 0, 1.0, 0.05 }, "Fabric", { 74, 48, 34 })
			for _, side in { -1, 1 } do
				b:cyl(0.11, 0.42, { side * 0.27, 0.5, -0.04 }, "Fabric", { 224, 204, 184 }, { rot = { 14, 0, side * 24 } })
				b:cyl(0.13, 0.2, { side * 0.13, 0.06, -0.14 }, "Leather", { 44, 32, 28 }, { axis = "z" })
			end
		end,
		detail = function(b: B)
			b:cyl(0.07, 0.02, { -0.09, 0.95, -0.22 }, "SmoothPlastic", INK, { axis = "z", shadow = false }) -- olho de botão
			b:box({ 0.08, 0.02, 0.012 }, { 0.09, 0.95, -0.225 }, "SmoothPlastic", INK, { shadow = false }) -- o outro, costurado
			-- no lugar da boca, os furos de um bocal de telefone
			b:cyl(0.13, 0.02, { 0, 0.81, -0.2 }, "SmoothPlastic", { 36, 34, 34 }, { axis = "z", shadow = false })
			b:box({ 0.44, 0.08, 0.44 }, { 0, 0.72, 0 }, "Fabric", CREAM)
			tag(b, "RAMAL 44", { 0, 0.42, -0.26 }, { 10, 0, 0 })
		end,
	},
	pedra_morna = {
		size = { 1.1, 0.8, 0.94 },
		grip = { 0, 0.3, 0 },
		build = function(b: B)
			b:ball({ 1.0, 0.72, 0.84 }, { 0, 0.37, 0 }, "Slate", { 88, 74, 66 })
			b:ball({ 0.7, 0.6, 0.62 }, { 0.16, 0.42, -0.06 }, "Slate", { 98, 80, 70 }, { rot = { 0, 30, 18 } })
			b:ball({ 0.58, 0.44, 0.6 }, { -0.22, 0.3, 0.08 }, "Slate", { 78, 66, 60 }, { rot = { 12, -20, 0 } })
			-- brasa funda: aparece só nas fendas
			b:box(
				{ 0.5, 0.05, 0.05 },
				{ -0.04, 0.44, -0.385 },
				"Neon",
				{ 196, 84, 40 },
				{ rot = { 0, 6, 24 }, transparency = 0.25, shadow = false }
			)
			b:box(
				{ 0.3, 0.04, 0.05 },
				{ 0.2, 0.32, -0.385 },
				"Neon",
				{ 176, 70, 34 },
				{ rot = { 0, -10, -40 }, transparency = 0.3, shadow = false }
			)
		end,
		detail = function(b: B)
			b:box(
				{ 0.34, 0.05, 0.05 },
				{ -0.1, 0.7, 0.05 },
				"Neon",
				{ 176, 70, 34 },
				{ rot = { 0, 50, 6 }, transparency = 0.35, shadow = false }
			)
			b:box({ 0.03, 0.76, 0.86 }, { 0.3, 0.38, 0 }, "Fabric", { 190, 176, 140 }) -- cinta da balança
			tag(b, "PESAR DE HORA EM HORA", { 0.06, 0.16, -0.43 }, { 16, 0, 0 })
		end,
	},
	fita_ontem = {
		size = { 0.92, 0.2, 0.64 },
		grip = { 0, 0.08, 0.1 },
		turn = { 55, 180, 0 },
		mechanism = true,
		build = function(b: B)
			b:box({ 0.9, 0.15, 0.6 }, { 0, 0.075, 0 }, "SmoothPlastic", { 66, 58, 50 })
			b:box({ 0.76, 0.012, 0.34 }, { 0, 0.156, 0.07 }, "SmoothPlastic", PAPER, { shadow = false })
			b:box({ 0.44, 0.014, 0.15 }, { 0, 0.16, 0.02 }, "SmoothPlastic", VOID, { neon = true, shadow = false })
			for _, x in { -0.16, 0.16 } do
				local reel = b:box({ 0.1, 0.02, 0.04 }, { x, 0.17, 0.02 }, "SmoothPlastic", CREAM, { name = "Carretel", shadow = false })
				reel:SetAttribute("Spin", Vector3.new(0, -160, 0)) -- roda ao contrário
				b:cyl(0.12, 0.016, { x, 0.164, 0.02 }, "SmoothPlastic", CREAM, { shadow = false })
			end
		end,
		detail = function(b: B)
			local title = b:box({ 0.66, 0.1, 0.006 }, { 0, 0.168, 0.18 }, "SmoothPlastic", PAPER, { rot = { 90, 0, 0 }, shadow = false })
			b:label(title, "Front", "ONTEM — LADO B", { font = "Kalam", color = { 44, 58, 112 }, pixels = 240, maxDistance = 14 })
			-- fita puxada para fora, enrolada no próprio estojo
			b:box({ 0.3, 0.012, 0.03 }, { 0.3, 0.02, -0.31 }, "SmoothPlastic", { 70, 42, 32 }, { rot = { 0, 24, 0 }, shadow = false })
			b:box({ 0.24, 0.012, 0.03 }, { 0.08, 0.02, -0.3 }, "SmoothPlastic", { 70, 42, 32 }, { rot = { 0, -30, 0 }, shadow = false })
			for _, corner in { -0.4, 0.4 } do
				b:cyl(0.05, 0.02, { corner, 0.152, -0.24 }, "Metal", DARK, { shadow = false })
			end
		end,
	},
	cadeira_visita = {
		size = { 1.7, 2.95, 1.75 },
		grip = { 0, 1.3, 0.1 },
		build = function(b: B)
			for _, x in { -0.68, 0.68 } do
				b:cyl(0.12, 1.3, { x, 0.65, -0.68 }, "Wood", WALNUT)
				b:cyl(0.13, 2.8, { x, 1.4, 0.7 }, "Wood", WALNUT, { rot = { 3, 0, 0 } })
			end
			b:box({ 1.6, 0.14, 1.6 }, { 0, 1.32, 0 }, "Wood", WALNUT)
			b:box({ 1.46, 0.16, 1.42 }, { 0, 1.44, -0.02 }, "Fabric", { 92, 104, 72 })
			b:box({ 1.3, 0.22, 0.12 }, { 0, 2.74, 0.76 }, "Wood", WALNUT)
			b:box({ 1.2, 0.84, 0.1 }, { 0, 2.14, 0.72 }, "Fabric", { 92, 104, 72 }, { rot = { 3, 0, 0 } })
		end,
		detail = function(b: B)
			-- o estofado guarda o peso de alguém
			b:ball({ 0.9, 0.05, 0.8 }, { 0, 1.525, 0 }, "Fabric", { 74, 84, 58 }, { shadow = false })
			b:box({ 1.3, 0.08, 0.08 }, { 0, 0.5, -0.68 }, "Wood", WALNUT)
			for _, x in { -0.68, 0.68 } do
				b:box({ 0.08, 0.08, 1.3 }, { x, 0.62, 0 }, "Wood", WALNUT)
			end
			b:box({ 0.4, 0.02, 0.3 }, { 0.42, 1.53, -0.5 }, "Fabric", { 176, 160, 118 }, { rot = { 0, 14, 0 }, shadow = false })
			tag(b, "SEMPRE OFERECER", { -0.3, 1.3, -0.82 })
		end,
	},
	fragmento_a = fragment(10, "I"),
	fragmento_b = fragment(52, "II"),
	fragmento_c = fragment(96, "III"),
} :: { [string]: any }
