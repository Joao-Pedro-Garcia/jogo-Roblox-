--!strict
--[[
	Hud — o mínimo: um crachá que desbota (Presença), a fita do que está na mão, quem precisa de socorro e onde se está.
	Nada de barras permanentes: fôlego e bateria só aparecem quando importam, e o ponto da mira some com as mãos ocupadas de papel.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Artifacts = require(Shared.Config.Artifacts)
local Balance = require(Shared.Config.Balance)
local Struggle = require(Shared.Config.Struggle)
local Creatures = require(Shared.Config.Creatures)
local Items = require(Shared.Config.Items) :: any
local Client = script.Parent.Parent.Parent
local C = require(Client.Registry)
local Components = require(Client.UI.Components)
local NameMask = require(Client.Body.NameMask)
local Rooms = require(Client.Senses.Rooms)
local Theme = require(Client.UI.Theme)

local create, text = Components.create, Components.text
local Color, Text = Theme.Color, Theme.Text
local player = Players.LocalPlayer

local ROOM_SHOW = 3.2 -- segundos com o nome da sala na tela
local TAPE_SHOW = 3.5 -- a fita do bolso aparece ao trocar e depois se recolhe
local HOW: { [string]: string } = {
	surdina = "Três barulhos fortes, um depois do outro, perto dela",
	plantonista = "Siga a maca. Soltem as duas correias do leito",
	observado = "Apaguem as lanternas perto do retrato e puxem",
	arquivista = "Ache a gaveta com a inicial. Escute as batidas",
	acompanhante = "Está de cara para a parede, no fundo. Ponha algo na mão",
	inquilino = "Devolva na porta do quarto um objeto recolhido",
}
local WAIT: { [string]: string } = {
	surdina = "Nenhum som sai. Precisam fazer barulho por você.",
	plantonista = "Precisam soltar as duas correias.",
	observado = "Precisam apagar as luzes para tirar você daqui.",
	arquivista = "Precisam achar a gaveta com a sua inicial.",
	acompanhante = "Precisam pôr um objeto na sua mão.",
	inquilino = "Precisam devolver alguma coisa a este quarto.",
}

local function nameOf(id: string): string
	local def = Items[id] or Artifacts[id]
	return if def then def.name else id
end

local function build(host: any, _data: any, ctx: any): any
	local trove = ctx.trove
	local compact = Components.viewport().compact

	-- ponto da mira: um grão de poeira, só para as mãos saberem onde vão
	local dot = create("Frame", {
		Name = "Mira",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(4, 4),
		BackgroundColor3 = Color.paperLight,
		BackgroundTransparency = 0.45,
		Parent = host,
	}, { create("UICorner", { CornerRadius = UDim.new(1, 0) }) })

	-- ===== crachá =====
	local badge = create("Frame", {
		Name = "Cracha",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, if compact then 6 else 18, 1, if compact then -150 else -18),
		Size = UDim2.fromOffset(if compact then 124 else 150, if compact then 54 else 66),
		BackgroundColor3 = Color.paper,
		Rotation = -1.2,
		Parent = host,
	}, { create("UIStroke", { Color = Color.kraftDark, Transparency = 0.4 }) })
	create("Frame", { BackgroundColor3 = Color.green, Size = UDim2.new(1, 0, 0, 5), Parent = badge })
	local photo = create("Frame", {
		Name = "Foto",
		BackgroundColor3 = Color.kraft,
		Position = UDim2.fromOffset(7, 11),
		Size = UDim2.fromOffset(if compact then 30 else 38, if compact then 37 else 47),
		ClipsDescendants = true,
		Parent = badge,
	})
	local shoulders = create("Frame", {
		BackgroundColor3 = Color.ink,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.66),
		Size = UDim2.fromScale(0.86, 0.6),
		Parent = photo,
	}, { create("UICorner", { CornerRadius = UDim.new(0.45, 0) }) })
	local face = create("Frame", {
		BackgroundColor3 = Color.ink,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.fromScale(0.42, 0.4),
		Parent = photo,
	}, { create("UICorner", { CornerRadius = UDim.new(0.5, 0) }) })
	local left = if compact then 44 else 53
	local name = text({
		size = Text.small,
		auto = false,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(left, 10),
		Size = UDim2.new(1, -left - 4, 0, 20),
		Parent = badge,
	})
	local presence = text({
		style = "label",
		size = Text.micro,
		color = Color.inkSoft,
		auto = false,
		TextWrapped = false,
		Position = UDim2.fromOffset(left, 29),
		Size = UDim2.new(1, -left - 4, 0, 16),
		Parent = badge,
	})
	local marks = {}
	for index = 1, Balance.Presence or 3 do
		marks[index] = create("Frame", {
			BackgroundColor3 = Color.ink,
			Position = UDim2.fromOffset(left + (index - 1) * 17, if compact then 45 else 49),
			Size = UDim2.fromOffset(13, 5),
			Parent = badge,
		})
	end

	-- ===== fôlego: um fio que só existe enquanto falta ar =====
	local breath = create("Frame", {
		Name = "Folego",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 34),
		Size = UDim2.fromOffset(120, 2),
		BackgroundColor3 = Color.paperLight,
		BackgroundTransparency = 1,
		Parent = host,
	})

	-- ===== o que está na mão e nos bolsos =====
	local tape = create("Frame", {
		Name = "Bolsos",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, if compact then -8 else -18),
		Size = UDim2.fromOffset(560, 74),
		Parent = host,
	})
	local pockets = create("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 40), Parent = tape }, {
		Components.layout(true, 5, { HorizontalAlignment = Enum.HorizontalAlignment.Center }),
	})
	local held = Components.dymo({
		text = "",
		size = if compact then Text.small else 18,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
	})
	held.Parent = tape
	local battery = create("Frame", {
		Name = "Carga",
		BackgroundColor3 = Color.amber,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 3),
		ZIndex = 3,
		Parent = held,
	})
	local slots: { any } = {}
	local tapeUntil = 0

	local function refreshHand()
		local snapshot = C.State.inventory
		if not snapshot then
			return
		end
		local stack = snapshot.carry or C.State:hand()
		local label = if stack then nameOf(stack.id) else "MÃOS VAZIAS"
		if stack and stack.uses and stack.uses > 1 then
			label ..= ` ×{stack.uses}`
		end
		Components.setDymo(held, label, if stack then Color.dymo else Color.dymoRed)
		for _, slot in slots do
			slot:Destroy()
		end
		table.clear(slots)
		local selected = (C.State :: any):selected()
		for index, item in snapshot.slots :: { any } do
			local on = index == selected
			local pocket = create("TextButton", {
				Name = "Bolso" .. index,
				Text = "",
				AutoButtonColor = false,
				Selectable = false,
				LayoutOrder = index,
				Size = UDim2.fromOffset(if compact then 62 else 78, 38),
				BackgroundColor3 = if on then Color.paper else Color.shadow,
				BackgroundTransparency = if on then 0 elseif item then 0.35 else 0.65,
				Parent = pockets,
			})
			text({
				style = "label",
				size = 12,
				color = if on then Color.stamp else Color.paperDark,
				text = tostring(index),
				Position = UDim2.fromOffset(4, 1),
				Size = UDim2.fromOffset(12, 12),
				auto = false,
				Parent = pocket,
			})
			if item then
				text({
					style = "label",
					size = 12,
					align = "Center",
					auto = false,
					color = if on then Color.ink else Color.paper,
					text = nameOf(item.id),
					Position = UDim2.fromOffset(3, 10),
					Size = UDim2.new(1, -6, 1, -11),
					Parent = pocket,
				})
			end
			pocket.Activated:Connect(function()
				(C.State :: any):select(if on then 0 else index)
			end)
			table.insert(slots, pocket)
		end
		if snapshot.weight > snapshot.maxWeight * 0.85 then
			local heavy = text({
				style = "label",
				size = Text.small,
				color = if snapshot.weight > snapshot.maxWeight then Color.stamp else Color.amber,
				auto = false,
				TextWrapped = false,
				text = string.format("%.1f kg", snapshot.weight):gsub("%.", ","),
				Size = UDim2.fromOffset(58, 38),
				LayoutOrder = 99,
				Parent = pockets,
			})
			table.insert(slots, heavy)
		end
		tapeUntil = os.clock() + TAPE_SHOW
	end

	-- ===== o lugar =====
	local place = create("Frame", {
		Name = "Lugar",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, if compact then 54 else 74),
		Size = UDim2.fromOffset(520, 60),
		Parent = host,
	})
	local placeName = text({ style = "title", size = 30, color = Color.paperLight, align = "Center", TextTransparency = 1, Parent = place })
	local placeSector = text({
		style = "label",
		size = Text.small,
		color = Color.paperDark,
		align = "Center",
		TextTransparency = 1,
		Position = UDim2.fromOffset(0, 36),
		Parent = place,
	})
	local seenRooms: { [number]: boolean } = {}
	local placeAt = -99

	-- ===== quem foi levado =====
	local calls = create("Frame", {
		Name = "Chamados",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, if compact then -8 else -20, 0, if compact then 48 else 20),
		Size = UDim2.fromOffset(if compact then 240 else 300, 300),
		Parent = host,
	}, { Components.layout(false, 8, { HorizontalAlignment = Enum.HorizontalAlignment.Right }) })
	local cards: { [number]: any } = {}

	-- ===== eu fui levado =====
	local waiting = create("Frame", {
		Name = "Espera",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, if compact then -20 else -46),
		Size = UDim2.fromOffset(560, 70),
		Visible = false,
		Parent = host,
	})
	local waitText = text({ size = Text.lead, color = Color.paperLight, align = "Center", Parent = waiting })
	local waitTrack = create("Frame", {
		BackgroundColor3 = Color.paperDark,
		BackgroundTransparency = 0.7,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.fromOffset(300, 2),
		Parent = waiting,
	})
	local waitFill = create("Frame", { BackgroundColor3 = Color.stamp, Size = UDim2.fromScale(1, 1), Parent = waitTrack })

	-- ===== primeira vez: uma nota a lápis por vez =====
	local note = text({
		Name = "Nota",
		style = "hand",
		size = Text.lead,
		color = Color.paperLight,
		align = "Left",
		TextTransparency = 1,
		TextStrokeTransparency = 1,
		AnchorPoint = Vector2.new(0, 0),
		Position = UDim2.fromOffset(if compact then 10 else 24, if compact then 60 else 90),
		Size = UDim2.fromOffset(if compact then 270 else 360, 0),
		Parent = host,
	})
	-- cada nota espera a situação dela; `limit` = segundos em que aparece de qualquer jeito
	local notes: { { line: string, limit: number, when: (elapsed: number) -> boolean } } = {}
	local noteAt = -99
	local expeditions = C.State.profile and C.State.profile.stats and C.State.profile.stats.expeditions or 0
	local function vacancy(): number
		local state = ReplicatedStorage:FindFirstChild("State")
		local value = state and state:GetAttribute("Vacancy")
		return if type(value) == "number" then value else 0
	end
	local function alone(): boolean
		local me = player.Character and player.Character.PrimaryPart
		if not me or #Players:GetPlayers() < 2 then
			return false
		end
		for _, other in Players:GetPlayers() do
			local root = other ~= player and other.Character and other.Character.PrimaryPart
			if root and (root.Position - me.Position).Magnitude < 45 then
				return false
			end
		end
		return true
	end
	local function carrying(): number
		local count = 0
		for _, stack in C.State.inventory.slots do
			if stack then
				count += 1
			end
		end
		return count
	end
	if expeditions < 2 then
		local began = carrying()
		notes = {
			{
				line = "Papéis dizem quem, onde e o quê. Tudo que lerem vai para a prancheta: {Clipboard}.",
				limit = 9,
				when = function()
					return false
				end,
			},
			{
				line = "Fiquem com alguma coisa na mão. Qualquer coisa. "
					.. (if C.Input.device == "touch" then "Toque num bolso para trocar." else "Os bolsos trocam de 1 a 6."),
				limit = 70,
				when = function()
					return player:GetAttribute("Hand") == nil or player:GetAttribute("Hand") == ""
				end,
			},
			{
				line = "{Run} corre e faz barulho. {Crouch} agacha e não faz. Os dois têm quem escute.",
				limit = 60,
				when = function()
					local root = player.Character and player.Character.PrimaryPart
					return root ~= nil and root.AssemblyLinearVelocity.Magnitude > 13
				end,
			},
			{
				line = "Isso vale vales lá em cima. E cada objeto que sai deixa um vazio aqui embaixo.",
				limit = 200,
				when = function()
					return carrying() > began
				end,
			},
			{ line = "{Radio} abre o rádio. Chamem uns aos outros pelo nome.", limit = 220, when = alone },
			{
				line = "Se algo grande parar e olhar para você, não corra: afaste-se ANDANDO.",
				limit = 130,
				when = function()
					return vacancy() >= 14
				end,
			},
			{
				line = "São duas saídas. A oficial só abre com uma lacuna preenchida ou uma tarefa feita.",
				limit = 260,
				when = function()
					return vacancy() >= 30
				end,
			},
		}
	end
	trove:spawn(function()
		local clock = 0
		while #notes > 0 do
			task.wait(1)
			clock += 1
			if os.clock() - noteAt >= 18 and clock >= 9 then
				for index, item in notes do
					if clock >= item.limit or item.when(clock) then
						note.Text = (
							string.gsub(item.line, "{(%w+)}", function(action: string)
								return C.Input:label(action)
							end)
						)
						noteAt = os.clock()
						table.remove(notes, index)
						break
					end
				end
			end
		end
	end)

	-- ===== dados =====
	local function refreshBadge()
		local mask = player:GetAttribute("NameMask")
		name.Text = NameMask.apply(player.DisplayName, if type(mask) == "number" then mask else 0)
		local value = player:GetAttribute("Presence")
		local left3 = if type(value) == "number" then value else 3
		presence.Text = if left3 <= 0 then "ÚLTIMA CHANCE" else "PRESENÇA"
		presence.TextColor3 = if left3 <= 0 then Color.stamp else Color.inkSoft
		local fade = math.clamp(1 - left3 / 3, 0, 1) * 0.82
		face.BackgroundTransparency, shoulders.BackgroundTransparency = fade, fade
		for index, mark in marks do
			mark.BackgroundTransparency = if index <= left3 then 0 else 0.82
		end
	end
	for _, key in { "NameMask", "Presence" } do
		trove:connect(player:GetAttributeChangedSignal(key), refreshBadge)
	end
	trove:connect(C.State.Changed, function(key: string)
		if key == "inventory" or key == "hand" then
			refreshHand()
		end
	end)
	refreshBadge()
	refreshHand()

	local function refreshRoom()
		local id = Rooms.current()
		if not id or seenRooms[id] then
			return
		end
		local folder = Rooms.folder(id)
		local label = folder and folder:GetAttribute("Label")
		if type(label) ~= "string" or label == "" then
			return
		end
		seenRooms[id] = true
		placeName.Text = Components.upper(label)
		placeSector.Text = Components.upper(Rooms.sector(id).name)
		placeAt = os.clock()
	end
	trove:connect(player:GetAttributeChangedSignal("RoomId"), refreshRoom)

	local slow = 0
	local function render(dt: number)
		local now = os.clock()
		local status = C.State:status()
		local active = status == "active"
		local scene = C.CameraFx:active()
		dot.Visible = active and not scene
		badge.Visible = not scene
		tape.Visible = active and not scene

		local stamina = C.Movement.stamina or 1
		local lack = math.clamp((0.98 - stamina) * 6, 0, 1)
		breath.Size = UDim2.fromOffset(120 * stamina, 2)
		breath.BackgroundTransparency = 1 - 0.6 * lack * (if scene then 0 else 1)
		breath.BackgroundColor3 = if stamina < 0.2 then Color.stamp else Color.paperLight

		pockets.Visible = compact or now < tapeUntil
		local charge = player:GetAttribute("Battery")
		local stack = C.State:hand()
		local def = stack and Items[stack.id]
		battery.Visible = def ~= nil and def.battery ~= nil
		if type(charge) == "number" then
			battery.Size = UDim2.new(math.clamp(charge, 0, 1), 0, 0, 3)
			battery.BackgroundColor3 = if charge < 0.15 then Color.stamp else Color.amber
		end

		local since = now - placeAt
		local alpha = if since < 0.5 then since / 0.5 elseif since < ROOM_SHOW then 1 else math.max(0, 1 - (since - ROOM_SHOW) / 0.8)
		placeName.TextTransparency = 1 - 0.85 * alpha
		placeSector.TextTransparency = 1 - 0.7 * alpha

		local noted = now - noteAt
		local shown = if noted < 0.6 then noted / 0.6 elseif noted < 11 then 1 else math.max(0, 1 - (noted - 11) / 1.2)
		note.TextTransparency = 1 - 0.92 * shown
		note.TextStrokeTransparency = 1 - 0.45 * shown

		slow -= dt
		if slow > 0 then
			return
		end
		slow = 0.15
		if not seenRooms[Rooms.current() or 0] then
			refreshRoom()
		end
		local mine = false
		local present: { [number]: boolean } = {}
		for _, item in (C.CaptureView :: any):list() do
			if item.userId == player.UserId then
				mine = true
				if item.solo then
					local rule = Struggle.Of[item.kind]
					local key = if C.Input.device == "touch" then "Toque na tela" else C.Input:label("UsePrimary")
					local cue = ""
					if rule.now then
						local go = if rule.mode == "escuro"
							then Struggle.dark(rule, item.t)
							elseif rule.mode == "tres" then item.batch < 3 or item.t - item.last >= rule.gap
							else item.t - item.last >= rule.gap
						cue = "  " .. (if go then rule.now else rule.wait :: string)
					end
					local pulled = player:GetAttribute("Struggle")
					waitText.Text = `{rule.text}{if rule.mode == "parado" then "" else ` [{key}]`}{cue} · {math.ceil(item.left)} s`
					waitFill.Size = UDim2.fromScale(math.clamp(if type(pulled) == "number" then pulled else 0, 0, 1), 1)
				else
					waitText.Text = WAIT[item.kind] or "Espere."
					waitFill.Size = UDim2.fromScale(math.clamp(item.left / Creatures[item.kind].hold, 0, 1), 1)
				end
				continue
			end
			local who = Players:GetPlayerByUserId(item.userId)
			if not who then
				continue
			end
			present[item.userId] = true
			local card = cards[item.userId]
			if not card then
				local frame = create("Frame", {
					BackgroundColor3 = Color.paper,
					Size = UDim2.new(1, 0, 0, if compact then 62 else 72),
					Rotation = 0.7,
					Parent = calls,
				}, { create("UIStroke", { Color = Color.stamp, Thickness = 1.5 }) })
				local who3 = text({
					style = "title",
					size = 19,
					color = Color.stamp,
					auto = false,
					TextWrapped = false,
					Position = UDim2.fromOffset(10, 4),
					Size = UDim2.new(1, -20, 0, 22),
					Parent = frame,
				})
				text({
					size = Text.small - 1,
					text = HOW[item.kind],
					auto = false,
					valign = "Top",
					Position = UDim2.fromOffset(10, 26),
					Size = UDim2.new(1, -20, 1, -30),
					Parent = frame,
				})
				local bar = create("Frame", {
					BackgroundColor3 = Color.stamp,
					AnchorPoint = Vector2.new(0, 1),
					Position = UDim2.fromScale(0, 1),
					Size = UDim2.new(1, 0, 0, 4),
					Parent = frame,
				})
				card = { frame = frame, title = who3, bar = bar }
				cards[item.userId] = card
				Components.sound("ui_papel")
			end
			local distance = (Workspace.CurrentCamera.CFrame.Position - item.position).Magnitude
			local direction = Workspace.CurrentCamera.CFrame:PointToObjectSpace(item.position)
			local arrow = if math.abs(direction.X) < math.abs(direction.Z) * 0.6
				then (if direction.Z < 0 then "↑" else "↓")
				elseif direction.X > 0 then "→"
				else "←"
			card.title.Text = `{Components.upper(who.DisplayName)}  {arrow} {math.floor(distance / 3)} m · {math.ceil(item.left)} s`
			card.bar.Size = UDim2.new(math.clamp(item.left / Creatures[item.kind].hold, 0, 1), 0, 0, 4)
		end
		waiting.Visible = mine
		for userId, card in cards do
			if not present[userId] then
				card.frame:Destroy()
				cards[userId] = nil
			end
		end
	end
	return { render = render, update = function() end }
end

return { kind = "overlay", layer = Theme.Layer.hud, transition = "none", sound = "", build = build }
