--!strict
--[[
	Radio — o rádio de mão da equipe. O botão da esquerda é um seletor giratório de canal (grupos de mensagem);
	girar traz as frases daquele grupo, em arco, do lado. Dezoito frases, nunca mais de cinco por vez.
	Mouse: clicar ou rodar a roda. Teclado: setas/A-D giram, 1–6 falam. Controle: LB/RB giram, direcional escolhe.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local Net = require(Shared.Net)
local RadioConfig = require(Shared.Config.Radio)
local Client = script.Parent.Parent.Parent
local C = require(Client.Registry)
local Theme = require(Client.UI.Theme)
local Components = require(Client.UI.Components)

local create, text = Components.create, Components.text
local Color, Text = Theme.Color, Theme.Text
local player = Players.LocalPlayer

local GROUPS = {
	{ id = "achado", label = "ACHADO" },
	{ id = "pedido", label = "PEDIDO" },
	{ id = "aviso", label = "AVISO" },
	{ id = "chamada", label = "CHAMADA" },
	{ id = "nome", label = "PELO NOME" },
}
local SWEEP = 216 -- graus entre a primeira e a última posição do seletor
local NAME_GROUP = 5
local ARC = 46 -- quanto as frases das pontas recuam para acompanhar a curva do botão
local RANGE_COLOR = Color3.fromRGB(54, 58, 52)
local LOG_LINES = 3
local KEYS = { Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four, Enum.KeyCode.Five, Enum.KeyCode.Six }

local Radio = { sound = "radio_ptt", dim = 0.3 }
local lastGroup = 3
local nextSend = 0 -- espera entre mensagens vale mesmo fechando e abrindo o rádio

function Radio.angle(index: number): number
	return -SWEEP / 2 + SWEEP * (index - 1) / (#GROUPS - 1)
end

function Radio.lines(group: string): { any }
	local lines = {}
	for _, line in RadioConfig.Lines :: any do
		if line.group == group then
			table.insert(lines, line)
		end
	end
	table.sort(lines, function(a, b)
		return a.order < b.order
	end)
	return lines
end

local function hasRadio(): boolean
	for _, stack in C.State.inventory.slots do
		if stack and (stack :: any).id == "radio" then
			return true
		end
	end
	return false
end

local function mutedFor(): number
	local untilTime = player:GetAttribute("MutedUntil")
	return if type(untilTime) == "number" then math.max(0, untilTime - Workspace:GetServerTimeNow()) else 0
end

local function colleagues(): { Player }
	local list = {}
	for _, other in Players:GetPlayers() do
		if other ~= player and other:GetAttribute("Phase") == "expedition" and other:GetAttribute("Status") ~= "extracted" then
			table.insert(list, other)
		end
	end
	table.sort(list, function(a, b)
		return a.UserId < b.UserId
	end)
	return list
end

function Radio.build(host: Frame, _data: any, ctx: any): any
	local compact = Components.viewport().compact
	local body = create("Frame", {
		Name = "Aparelho",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		BackgroundColor3 = RANGE_COLOR,
		Parent = host,
	}, {
		create("UICorner", { CornerRadius = UDim.new(0, 10) }),
		Components.stroke(Color.black, 3),
		create("UIGradient", {
			Rotation = 80,
			Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(150, 150, 150)),
		}),
	})
	Components.fit(body, 860, 480)
	-- grade do alto-falante
	local grille = create("Frame", {
		Name = "AltoFalante",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(22, 18),
		Size = UDim2.new(0.38, -40, 0, 34),
		Parent = body,
	})
	for row = 0, 3 do
		create("Frame", {
			BackgroundColor3 = Color.black,
			BackgroundTransparency = 0.25,
			Position = UDim2.fromOffset(0, row * 9),
			Size = UDim2.new(1, 0, 0, 4),
			Parent = grille,
		}, { create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	end
	local plate = Components.dymo({ text = "Equipe de recolhimento", size = 15, Position = UDim2.new(0.38, 14, 0, 18), Parent = body })
	plate.Visible = not compact

	-- seletor giratório
	local dial = if compact then 132 else 168
	local center = UDim2.new(0.19, 0, 0.5, if compact then 4 else 0)
	local knob = create("TextButton", {
		Name = "Seletor",
		Text = "",
		Selectable = false,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = center,
		Size = UDim2.fromOffset(dial, dial),
		BackgroundColor3 = Color3.fromRGB(30, 30, 28),
		Parent = body,
	}, { create("UICorner", { CornerRadius = UDim.new(1, 0) }), Components.stroke(Color3.fromRGB(96, 98, 92), 4) })
	local needle = create("Frame", {
		Name = "Ponteiro",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		Rotation = Radio.angle(lastGroup),
		Parent = knob,
	}, {
		create("Frame", {
			BackgroundColor3 = Color.amber,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 8),
			Size = UDim2.fromOffset(7, dial * 0.3),
		}),
	})
	for groove = 0, 150, 30 do
		create("Frame", {
			BackgroundColor3 = Color3.fromRGB(58, 58, 54),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(dial * 0.36, 3),
			Rotation = groove,
			Parent = knob,
		})
	end

	local lines = create("Frame", {
		Name = "Frases",
		BackgroundTransparency = 1,
		Position = UDim2.new(0.38, 14, 0, if compact then 16 else 58),
		Size = UDim2.new(0.62, -34, 1, if compact then -108 else -160),
		Parent = body,
	})
	local footer = create("Frame", {
		Name = "Visor",
		BackgroundColor3 = Color.crt,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0.38, 14, 1, -16),
		Size = UDim2.new(0.62, -34, 0, 72),
		Parent = body,
	}, { Components.stroke(Color.black, 2), Components.padding(5, 10) })
	local display = text({
		auto = false,
		style = "terminal",
		size = Text.small - 1,
		color = Color.amber,
		valign = "Top",
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Size = UDim2.fromScale(1, 1),
		Parent = footer,
	})
	local status = text({
		auto = false,
		style = "type",
		size = Text.small,
		color = Color.paperLight,
		align = "Center",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.19, 0, 1, -12),
		Size = UDim2.new(0.38, -20, 0, 42),
		Parent = body,
	})

	local group = lastGroup
	local buttons: { any } = {}
	local markers: { any } = {}
	local muted = false

	local function send(line: any, target: Player?)
		local wait = nextSend - os.clock()
		if muted or wait > 0 then
			Components.sound("ui_nega")
			return
		end
		nextSend = os.clock() + (if target then Balance.Radio.callNameCooldown else Balance.Radio.cooldown)
		if target then
			Net.send("RadioSend", line.id, target.UserId)
		else
			Net.send("RadioSend", line.id)
		end
		Components.sound("radio_fim")
		ctx.close()
	end

	local function draw()
		Components.clear(lines)
		table.clear(buttons)
		local entries: { { label: string, line: any, target: Player? } } = {}
		if group == NAME_GROUP then
			local call = Radio.lines(GROUPS[NAME_GROUP].id)[1]
			for _, other in colleagues() do
				table.insert(entries, { label = other.DisplayName, line = call, target = other })
			end
			if #entries == 0 then
				text({
					size = Text.body,
					color = Color.paperLight,
					text = "Não há mais ninguém para chamar.",
					Position = UDim2.fromScale(0, 0.4),
					Parent = lines,
				})
			end
		else
			for _, line in Radio.lines(GROUPS[group].id) do
				table.insert(entries, { label = line.text, line = line })
			end
		end
		local height = lines.AbsoluteSize.Y / Components.viewport().scale
		if height < 1 then
			height = 300
		end
		local step = math.min(62, height / math.max(#entries, 1))
		local size = math.max(40, math.min(step - 6, 54))
		for index, entry in entries do
			local spread = if #entries > 1 then (index - 1) / (#entries - 1) * 2 - 1 else 0
			local indent = (1 - math.sqrt(1 - spread * spread * 0.95)) * ARC
			local button = Components.button({
				Name = "Frase_" .. (if entry.target then tostring(entry.target.UserId) else entry.line.id),
				text = entry.label,
				style = "dymo",
				size = Text.body - 1,
				align = "Left",
				sound = "radio_ptt",
				hint = if C.Input.device == "keyboard" then tostring(index) else nil,
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.new(0, ARC - indent, 0.5, (index - (#entries + 1) / 2) * step),
				Size = UDim2.new(1, -(ARC - indent), 0, size),
				onActivate = function()
					send(entry.line, entry.target)
				end,
				Parent = lines,
			})
			Components.setEnabled(button, not muted)
			table.insert(buttons, button)
		end
		for index, marker in markers do
			marker.TextColor3 = if index == group then Color.amber else Color.paperDark
		end
	end

	local function turn(to: number)
		to = math.clamp(to, 1, #GROUPS)
		if to == group then
			return
		end
		group, lastGroup = to, to
		Components.sound("console_sintonia", { volume = 0.4 })
		Components.tween(needle, Theme.Time.quick, { Rotation = Radio.angle(to) }, Enum.EasingStyle.Back)
		draw()
		Components.focus(buttons[1])
	end

	for index, item in GROUPS do
		local angle = math.rad(Radio.angle(index) - 90)
		local radius = dial / 2 + (if compact then 28 else 36)
		-- rótulos em volta do botão; cada um também é clicável
		local marker = create("TextButton", {
			Name = "Canal_" .. item.id,
			Selectable = false,
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = center + UDim2.fromOffset(math.cos(angle) * radius * 1.12, math.sin(angle) * radius),
			Size = UDim2.fromOffset(86, Components.tap(34)),
			Font = Theme.Font.title,
			TextSize = Text.small,
			TextColor3 = Color.paperDark,
			Text = item.label,
			Parent = body,
		})
		marker.Activated:Connect(function()
			turn(index)
		end)
		markers[index] = marker
	end
	knob.Activated:Connect(function()
		turn(group % #GROUPS + 1)
	end)

	if C.Input.device == "touch" then
		-- no toque não há tecla de voltar: o botão ocupa o lugar do alto-falante
		grille.Visible = false
		Components.button({
			Name = "Fechar",
			text = "Fechar",
			style = "dymo",
			size = Text.small,
			Position = UDim2.fromOffset(16, 12),
			Size = UDim2.fromOffset(104, Components.tap(38)),
			onActivate = ctx.close,
			Parent = body,
		})
	end

	ctx.trove:connect(UserInputService.InputBegan, function(input: InputObject)
		local key = input.KeyCode
		if key == Enum.KeyCode.Left or key == Enum.KeyCode.A or key == Enum.KeyCode.ButtonL1 then
			turn(group - 1)
		elseif key == Enum.KeyCode.Right or key == Enum.KeyCode.D or key == Enum.KeyCode.ButtonR1 then
			turn(group + 1)
		end
		local index = table.find(KEYS, key)
		if index and buttons[index] then
			local entry = buttons[index]
			local list = if group == NAME_GROUP then colleagues() else Radio.lines(GROUPS[group].id)
			if entry and list[index] then
				if group == NAME_GROUP then
					send(Radio.lines(GROUPS[NAME_GROUP].id)[1], list[index] :: any)
				else
					send(list[index])
				end
			end
		end
	end)
	ctx.trove:connect(UserInputService.InputChanged, function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseWheel then
			turn(group - math.sign(input.Position.Z))
		end
	end)

	local clock = 1
	local function tick()
		local left = mutedFor()
		local now = left > 0
		if now ~= muted then
			muted = now
			for _, button in buttons do
				Components.setEnabled(button, not muted)
			end
		end
		local log = (C.UI :: any).radioLog or {}
		local shown = {}
		for index = math.max(1, #log - LOG_LINES + 1), #log do
			table.insert(shown, "> " .. log[index].from .. ": " .. log[index].text)
		end
		display.Text = if muted
			then `SEM VOZ\nA voz volta em {math.ceil(left)} s.`
			elseif #shown == 0 then "> …"
			else table.concat(shown, "\n")
		status.Text = if muted
			then "Nenhum som sai."
			elseif nextSend > os.clock() then "Aguarde o canal…"
			elseif hasRadio() then "Rádio no bolso: a equipe inteira ouve."
			else "Sem rádio: só quem está perto ouve."
	end
	draw()
	tick()
	task.defer(function()
		-- a altura real só existe depois do primeiro layout
		if lines.Parent then
			draw()
			Components.focus(buttons[1])
		end
	end)
	return {
		focus = buttons[1],
		render = function(dt: number)
			clock += dt
			if clock >= 0.25 then
				clock = 0
				tick()
			end
		end,
	}
end

return Radio
