--!strict
--[[
	Theme — papelaria do Instituto Nonada. Cores, fontes, tamanhos e espaços em um só lugar (GDD seção 9).
	Tamanhos estão em "pontos de projeto" (tela de 1280x720); Components.scale() ajusta para cada aparelho.
]]
local Theme = {}

local rgb = Color3.fromRGB

Theme.Color = {
	paper = rgb(230, 221, 196), -- #E6DDC4
	paperLight = rgb(240, 233, 213),
	paperDark = rgb(206, 194, 162),
	kraft = rgb(176, 146, 104), -- pasta, envelope, etiqueta
	kraftDark = rgb(132, 104, 70),
	ink = rgb(31, 28, 23), -- #1F1C17
	inkSoft = rgb(82, 74, 60),
	inkFaint = rgb(132, 121, 98),
	line = rgb(150, 138, 110), -- fios do formulário
	stamp = rgb(166, 58, 43), -- #A63A2B
	stampDark = rgb(116, 36, 27),
	green = rgb(63, 91, 77), -- #3F5B4D
	greenDark = rgb(38, 58, 49),
	greenLight = rgb(122, 154, 136),
	amber = rgb(232, 163, 61), -- #E8A33D
	amberDim = rgb(140, 92, 30),
	crt = rgb(18, 14, 8),
	crtEdge = rgb(46, 42, 34),
	pen = rgb(38, 54, 104), -- azul de caneta esferográfica
	marker = rgb(236, 206, 92), -- marca-texto
	dymo = rgb(26, 24, 22), -- fita preta
	dymoRed = rgb(142, 34, 28),
	dymoBlue = rgb(36, 58, 92),
	dymoGreen = rgb(38, 74, 54),
	dymoText = rgb(244, 240, 228),
	metal = rgb(142, 144, 138),
	black = rgb(0, 0, 0),
	white = rgb(255, 255, 255),
	shadow = rgb(12, 9, 5),
	coffee = rgb(112, 72, 36),
	tape = rgb(224, 206, 148),
}

Theme.Font = {
	type = Enum.Font.SpecialElite, -- texto datilografado
	title = Enum.Font.Oswald, -- títulos e placas
	sign = Enum.Font.Highway, -- sinalização
	hand = Enum.Font.Kalam, -- manuscrito
	terminal = Enum.Font.RobotoMono, -- CRT âmbar
	label = Enum.Font.RobotoCondensed, -- rótulo miúdo impresso em formulário
	dymo = Enum.Font.Oswald,
}

-- `micro` só para enfeite (rodapé de formulário); nada essencial abaixo de `small`.
Theme.Text = { micro = 13, small = 16, body = 19, lead = 22, title = 30, big = 42, huge = 64 }

Theme.Space = { xs = 4, s = 8, m = 14, l = 22, xl = 34 }

Theme.Line = { hair = 1, rule = 1.5, frame = 2.5 }

Theme.Time = { quick = 0.12, slide = 0.32, slow = 0.6 }

Theme.Touch = { target = 44 } -- lado mínimo de alvo de toque, em pixels reais

Theme.Layout = {
	reference = Vector2.new(1280, 720),
	minScale = 0.8, -- abaixo disso o texto deixa de ser legível no celular; o layout é que se adapta
	maxScale = 2.25,
	compactHeight = 600, -- altura de projeto abaixo da qual a tela é "compacta" (celular deitado)
	compactWidth = 900,
	sideMargin = 78, -- no modo compacto, deixa livre o botão do Roblox no canto superior
	edgeMargin = 10,
}

-- Texturas embutidas do cliente (docs/EMBUTIDOS.md). Nenhuma imagem externa.
Theme.Texture = {
	noise = "rbxasset://textures/noise.dds",
	glow = "rbxasset://textures/glow.png",
	gradient = "rbxasset://textures/gradient.png",
	shadow = "rbxasset://textures/shadowblurmask.png",
}

-- Ordem das camadas (DisplayOrder dos ScreenGui)
Theme.Layer = { vignette = 1, hud = 5, touch = 6, screen = 20, caption = 40, toast = 45, fade = 60 }

Theme.Toast = {
	info = { back = Theme.Color.paper, ink = Theme.Color.ink },
	good = { back = Theme.Color.paper, ink = Theme.Color.green },
	bad = { back = Theme.Color.paper, ink = Theme.Color.stamp },
	story = { back = Theme.Color.crt, ink = Theme.Color.amber },
}

function Theme.fromList(list: { number }): Color3
	return rgb(list[1], list[2], list[3])
end

return Theme
