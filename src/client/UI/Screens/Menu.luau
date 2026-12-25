--!strict
--[[
	Menu — o cartaz da Norma nº 1 pregado na parede do Depósito 9 e, ao lado, o cartão de ponto de quem chegou.
	É a primeira coisa que se vê; depois disso, a mesma tela serve de pausa (tecla M).
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Client = script.Parent.Parent.Parent
local C = require(Client.Registry)
local Components = require(Client.UI.Components)
local Logic = require(Client.UI.BaseLogic)
local Parts = require(Client.UI.BaseParts)
local Theme = require(Client.UI.Theme)

local create, text = Components.create, Components.text
local Color, Text, Space = Theme.Color, Theme.Text, Theme.Space

local POSTER = Vector2.new(430, 624)
local CARD_WIDTH, CARD_HEIGHT = 420, 520
local PUNCH_TIME = 0.85 -- o carimbo precisa ser visto antes de o cartão sair da frente
local GAP = 46

local punched = false -- nesta sessão, já bateu o ponto?

local CREDITS = {
	{ "Um jogo de", "Instituto Nonada de Física do Vazio" },
	{ "Textos, salas, criaturas e sons", "Feitos para este jogo" },
	{ "Letras", "Special Elite, Oswald, Highway, Kalam e Roboto, do acervo do Roblox" },
	{
		"Aviso de conteúdo",
		"Terror psicológico, escuridão, perseguição e sustos leves. Há luzes piscantes e clarões: use “Reduzir clarões” para trocá-los por mudanças lentas. Nas mortes, o corpo se parte como louça oca: nunca há sangue. Em Ajustes, “Cenas mais leves” desliga isso.",
	},
	{
		"Aviso de ficção",
		"O Instituto, as pessoas e os documentos são inventados. Qualquer semelhança com repartição real é coincidência.",
	},
	{ "Nada aqui é pago com dinheiro", "Vales e tempo de casa só se ganham em expedição." },
}

-- ===== cartaz =====
-- Pictograma de placa: { x, y, largura, altura, giro, raio } em pontos do cartaz
local WORKER = {
	{ 170, 436, 30, 30, 0, 15 }, -- cabeça
	{ 170, 487, 42, 62, 0, 12 }, -- tronco
	{ 145, 492, 12, 62, 8, 6 }, -- braço solto
	{ 200, 489, 12, 60, -34, 6 }, -- braço dado
	{ 160, 541, 16, 62, 0, 7 },
	{ 180, 541, 16, 62, 0, 7 },
}
-- quem segura a outra mão: um pouco alto demais, um braço comprido demais, quase da cor do papel
local COMPANION = {
	{ 276, 416, 30, 32, -8, 15 },
	{ 278, 482, 50, 88, 0, 16 },
	{ 239, 484, 11, 82, 38, 6 },
	{ 307, 480, 11, 70, -5, 6 },
	{ 268, 547, 15, 56, 0, 7 },
	{ 288, 547, 15, 56, 0, 7 },
}
local function figure(parent: Instance, cuts: { { number } }, color: Color3)
	for _, cut in cuts do
		create("Frame", {
			BackgroundColor3 = color,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(cut[1], cut[2]),
			Size = UDim2.fromOffset(cut[3], cut[4]),
			Rotation = cut[5],
			ZIndex = 4,
			Parent = parent,
		}, { create("UICorner", { CornerRadius = UDim.new(0, cut[6]) }) })
	end
end

local function poster(parent: Instance, factor: number): any
	local frame = create("Frame", {
		Name = "Cartaz",
		BackgroundColor3 = Color3.fromRGB(232, 218, 180),
		AnchorPoint = Vector2.new(0, 0.5),
		Size = UDim2.fromOffset(POSTER.X, POSTER.Y),
		Rotation = -1.3,
		Active = true,
	}, {
		create("UIScale", { Scale = factor }),
		Components.stroke(Color.inkSoft, 1, 0.4),
	})
	create("Frame", {
		Name = "Sombra",
		BackgroundColor3 = Color.shadow,
		BackgroundTransparency = 0.6,
		Position = UDim2.fromOffset(7, 9),
		Size = UDim2.fromScale(1, 1),
		ZIndex = 0,
		Parent = frame,
	})
	local sheet = create("Frame", {
		Name = "Impresso",
		BackgroundColor3 = Color3.fromRGB(236, 223, 188),
		Size = UDim2.fromScale(1, 1),
		ZIndex = 1,
		Parent = frame,
	}, {
		create("UIGradient", {
			Rotation = 64,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color.white),
				ColorSequenceKeypoint.new(0.6, Color3.fromRGB(240, 232, 214)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(204, 186, 150)),
			}),
		}),
	})
	-- faixa de cabeçalho impressa em verde institucional
	create("Frame", { BackgroundColor3 = Color.green, Size = UDim2.new(1, 0, 0, 66), ZIndex = 2, Parent = sheet })
	local function print(
		value: string,
		style: string,
		size: number,
		color: Color3,
		y: number,
		height: number,
		align: string?,
		x: number?
	): any
		return text({
			style = style,
			size = size,
			color = color,
			text = value,
			align = align or "Center",
			auto = false,
			TextWrapped = false,
			Position = UDim2.fromOffset(x or 0, y),
			Size = UDim2.new(1, -2 * (x or 0), 0, height),
			ZIndex = 5,
			Parent = sheet,
		})
	end
	print("INSTITUTO NONADA DE FÍSICA DO VAZIO", "title", 24, Color.paperLight, 7, 28)
	print("SERVIÇO DE SEGURANÇA DO TRABALHO", "label", 16, Color.paperLight, 37, 20)
	print("NORMA Nº 1", "title", 26, Color.stamp, 78, 30, "Left", 26)
	print("1971", "title", 26, Color.stamp, 78, 30, "Right", 26)
	Components.rule({
		color = Color.stamp,
		thickness = 3,
		Position = UDim2.fromOffset(26, 112),
		Size = UDim2.new(1, -52, 0, 3),
		ZIndex = 5,
		Parent = sheet,
	})
	print("NÃO SAIA", "title", 92, Color.ink, 116, 98, "Left", 24)
	print("COM", "title", 38, Color.ink, 222, 40, "Left", 26)
	print("AS", "title", 38, Color.ink, 258, 40, "Left", 26)
	print("MÃOS", "title", 104, Color.stamp, 206, 104, "Left", 100)
	print("VAZIAS", "title", 104, Color.stamp, 298, 104, "Left", 24)

	-- chão da placa e as duas figuras de mãos dadas
	create("Frame", {
		BackgroundColor3 = Color.ink,
		Position = UDim2.fromOffset(26, 572),
		Size = UDim2.new(1, -52, 0, 3),
		ZIndex = 5,
		Parent = sheet,
	})
	figure(sheet, COMPANION, Color3.fromRGB(207, 190, 150))
	figure(sheet, WORKER, Color.ink)
	print("Quem sai de mãos vazias sai de mãos dadas.", "type", 17, Color.ink, 582, 26)

	-- desgaste: grão do papel, dobras de quem o tirou da gaveta, tachinhas
	create("ImageLabel", {
		BackgroundTransparency = 1,
		Image = Theme.Texture.noise,
		ImageColor3 = Color.coffee,
		ImageTransparency = 0.88,
		ScaleType = Enum.ScaleType.Tile,
		TileSize = UDim2.fromOffset(200, 200),
		Size = UDim2.fromScale(1, 1),
		ZIndex = 6,
		Parent = sheet,
	})
	for _, fold in { 0.335, 0.668 } do
		create("Frame", {
			BackgroundColor3 = Color.white,
			BackgroundTransparency = 0.72,
			Position = UDim2.fromScale(0, fold),
			Size = UDim2.new(1, 0, 0, 1),
			ZIndex = 6,
			Parent = sheet,
		})
		create("Frame", {
			BackgroundColor3 = Color.coffee,
			BackgroundTransparency = 0.8,
			Position = UDim2.new(0, 0, fold, 1),
			Size = UDim2.new(1, 0, 0, 2),
			ZIndex = 6,
			Parent = sheet,
		})
	end
	for _, corner in { Vector2.new(0, 0), Vector2.new(1, 0), Vector2.new(0, 1), Vector2.new(1, 1) } do
		create("Frame", {
			Name = "Tachinha",
			BackgroundColor3 = Color.metal,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(corner.X, if corner.X == 0 then 12 else -12, corner.Y, if corner.Y == 0 then 12 else -12),
			Size = UDim2.fromOffset(12, 12),
			ZIndex = 7,
			Parent = sheet,
		}, { create("UICorner", { CornerRadius = UDim.new(1, 0) }), Components.stroke(Color.shadow, 1.5, 0.35) })
	end
	frame.Parent = parent
	return frame
end

-- ===== cartão de ponto =====
local function flashesText(): string
	return `Reduzir clarões: {if C.State.settings.reduceFlashes then "SIM" else "NÃO"}`
end

local function scenesText(): string
	return `Cenas mais leves: {if C.State.settings.lightScenes then "SIM" else "NÃO"}`
end

local function compose(host: any, ctx: any, trove: Parts.Trove): any
	local viewport = Components.viewport()
	local room = Components.room()
	local handle: any = {}
	local playing = C.State:inExpedition()
	local height = math.min(CARD_HEIGHT, room.Y)
	local factor = math.min(1, room.Y / (POSTER.Y + 8))
	local stage = create("Frame", {
		Name = "Mural",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(POSTER.X * factor + GAP + CARD_WIDTH, math.max(POSTER.Y * factor, height)),
		Parent = host,
	})
	poster(stage, factor).Position = UDim2.fromScale(0, 0.5)

	local frame, content = Components.paper({
		kind = "form",
		clip = not viewport.compact,
		padding = if viewport.compact then Space.m else Space.l,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(CARD_WIDTH, height),
		Active = true,
		Parent = stage,
	})
	local busy = false
	local page: (string) -> ()

	local function leave()
		if busy then
			return
		end
		if punched or playing then
			ctx.close()
			return
		end
		busy = true
		punched = true
		Components.sound("ponto_bater")
		local stamp = Components.stamp({
			text = "Presente",
			sub = "turno da noite",
			size = 44,
			Rotation = -11,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.62, 0.3),
			ZIndex = 20,
			Parent = frame,
		})
		Components.slam(stamp)
		trove:delay(PUNCH_TIME, ctx.close)
	end

	local function cardPage()
		local gap = if viewport.compact then 6 else 10
		local list = Components.stack({ gap = gap, Parent = content })
		text({
			style = "label",
			size = Text.micro,
			color = Color.inkSoft,
			text = "DEPÓSITO 9 · RECOLHIMENTO DE ACERVO · 1997",
			LayoutOrder = 1,
			Parent = list,
		})
		Components.heading("CARTÃO DE PONTO", { size = if viewport.compact then 26 else 34, LayoutOrder = 2, Parent = list })
		Components.rule({ double = true, LayoutOrder = 3, Parent = list })
		local xp = Logic.number(Parts.profile(), "xp")
		local loaded = Parts.profile() ~= nil
		Components.field({ label = "FUNCIONÁRIO(A)", value = Players.LocalPlayer.DisplayName, LayoutOrder = 4, Parent = list })
		local rank = Components.field({
			label = "FUNÇÃO",
			value = if loaded then Logic.rank(xp).name else "Localizando sua ficha…",
			LayoutOrder = 5,
			Parent = list,
		})
		Parts.onProfile(trove, function()
			if rank.Parent then
				Components.setField(rank, Logic.rank(Logic.number(Parts.profile(), "xp")).name)
			end
		end)
		local status = C.State:status()
		local main = Components.button({
			Name = "BaterPonto",
			text = if playing then "Voltar ao trabalho" elseif punched then "Voltar ao depósito" else "Bater o ponto",
			style = "plate",
			size = 28,
			sound = "ui_confirma",
			Size = UDim2.new(1, 0, 0, Components.tap(if viewport.compact then 54 else 66)),
			LayoutOrder = 6,
			onActivate = leave,
			Parent = list,
		})
		if playing and (status == "absent" or status == "extracted") then
			-- quem já saiu (ou já não consta) pode esperar no depósito
			Components.button({
				Name = "Retornar",
				text = "Esperar no Depósito 9",
				size = Text.small,
				LayoutOrder = 7,
				onActivate = function()
					Net.send("ReturnToBase")
					ctx.close()
				end,
				Parent = list,
			})
		end
		local pair = create("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, Components.tap(44)),
			LayoutOrder = 8,
			Parent = list,
		})
		local function half(index: number, label: string, onActivate: () -> ())
			Components.button({
				Name = "Botao_" .. index,
				text = label,
				Position = UDim2.new((index - 1) / 2, if index == 1 then 0 else 5, 0, 0),
				Size = UDim2.new(0.5, -5, 1, 0),
				onActivate = onActivate,
				Parent = pair,
			})
		end
		half(1, "Ajustes", function()
			C.UI:open("Settings")
		end)
		half(2, "Créditos", function()
			page("credits")
		end)
		Components.rule({ thickness = 1, color = Color.line, LayoutOrder = 9, Parent = list })
		text({
			style = "label",
			size = Text.small,
			color = Color.inkSoft,
			text = "Contém terror, sustos, luzes piscantes e corpos que se partem como louça, sem sangue.",
			LayoutOrder = 10,
			Parent = list,
		})
		local flashes = Components.button({
			Name = "ReduzirClaroes",
			text = flashesText(),
			size = Text.small,
			Size = UDim2.new(1, 0, 0, Components.tap(36)),
			LayoutOrder = 11,
			onActivate = function()
				C.State:setSetting("reduceFlashes", not C.State.settings.reduceFlashes)
			end,
			Parent = list,
		})
		local scenes = Components.button({
			Name = "CenasLeves",
			text = scenesText(),
			size = Text.small,
			Size = UDim2.new(1, 0, 0, Components.tap(36)),
			LayoutOrder = 12,
			onActivate = function()
				C.State:setSetting("lightScenes", not C.State.settings.lightScenes)
			end,
			Parent = list,
		})
		trove:add(C.State.Changed:Connect(function(key: string)
			if key == "settings" and flashes.Parent then
				Components.setText(flashes, flashesText())
				Components.setText(scenes, scenesText())
			end
		end))
		return main
	end

	local function creditsPage()
		Components.heading("CRÉDITOS E AVISOS", { size = if viewport.compact then 24 else 30, Parent = content })
		local foot = Components.tap(44)
		local list = Components.list({
			gap = 12,
			Position = UDim2.fromOffset(0, 44),
			Size = UDim2.new(1, 0, 1, -(44 + foot + 10)),
			Parent = content,
		})
		for index, credit in CREDITS do
			local block = Components.stack({ gap = 1, LayoutOrder = index, Size = UDim2.new(1, -Space.s, 0, 0) })
			text({
				style = "label",
				size = Text.small,
				color = Color.inkSoft,
				text = Components.upper(credit[1]),
				LayoutOrder = 1,
				Parent = block,
			})
			text({ size = Text.small + 1, text = credit[2], LayoutOrder = 2, Parent = block })
			block.Parent = list
		end
		return Components.button({
			Name = "Voltar",
			text = "Voltar ao cartão",
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.new(1, 0, 0, foot),
			onActivate = function()
				page("card")
			end,
			Parent = content,
		})
	end

	local current = "card"
	function page(name: string)
		current = name
		Components.clear(content)
		handle.focus = if name == "credits" then creditsPage() else cardPage()
		Components.focus(handle.focus)
	end
	page("card")

	handle.back = function(): boolean?
		if current == "credits" then
			page("card")
			return true
		end
		-- na chegada, só se sai da tela batendo o ponto (clique no fundo não conta)
		return not punched and not playing
	end
	return handle
end

return {
	transition = "none",
	sound = "",
	dim = 0.4,
	build = function(host: any, _data: any, ctx: any): any
		return Parts.screen(host, ctx, function(trove)
			return compose(host, ctx, trove)
		end)
	end,
}
