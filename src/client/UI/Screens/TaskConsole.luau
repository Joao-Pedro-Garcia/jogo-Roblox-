--!strict
--[[
	TaskConsole — console de transmissão. Botão giratório de frequência: arrastar em volta (mouse/dedo), roda do mouse,
	setas (Shift = passo largo) ou direcional/analógico do controle. TRANSMITIR envia a frequência; quem confere é o servidor.
	data = { taskId, stepId, data = { min?, max?, current? } }
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Net = require(ReplicatedStorage:WaitForChild("Shared").Net)
local Client = script.Parent.Parent.Parent
local C = require(Client.Registry)
local Format = require(Client.UI.Format)
local Theme = require(Client.UI.Theme)
local Components = require(Client.UI.Components)

local create, text = Components.create, Components.text
local Color, Text = Theme.Color, Theme.Text

local MIN, MAX, STEP = 87.4, 107.9, 0.1 -- faixa de FM usada pelo Instituto
local PER_TURN = 6 -- MHz por volta completa do botão
local COARSE = 1
local STICK_DEADZONE, STICK_SPEED = 0.2, 6 -- MHz por segundo no fim do curso
local HOLD_DELAY, HOLD_RATE = 0.35, 0.045 -- repetição ao segurar a seta
local SEND_COOLDOWN = 1.2
local PANEL_COLOR = Color3.fromRGB(70, 78, 70)

local TaskConsole = { sound = "console_sintonia" }

function TaskConsole.snap(value: number, min: number, max: number): number
	return math.clamp(math.round(value / STEP) * STEP, min, max)
end

function TaskConsole.build(host: Frame, panel: any, ctx: any): any
	panel = panel or {}
	local data = panel.data or {}
	local min, max = data.min or MIN, data.max or MAX
	local value = TaskConsole.snap(tonumber(data.current) or (min + max) / 2, min, max)
	local compact = Components.viewport().compact

	local body = create("Frame", {
		Name = "Console",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		BackgroundColor3 = PANEL_COLOR,
		Parent = host,
	}, {
		create("UICorner", { CornerRadius = UDim.new(0, 5) }),
		Components.stroke(Color.black, 3),
		create("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color.white, Color3.fromRGB(168, 168, 164)) }),
	})
	Components.fit(body, 820, 470)
	for _, at in { Vector2.new(0, 0), Vector2.new(1, 0), Vector2.new(0, 1), Vector2.new(1, 1) } do
		-- parafusos do painel
		create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(at.X, 12 - at.X * 24, at.Y, 12 - at.Y * 24),
			Size = UDim2.fromOffset(11, 11),
			BackgroundColor3 = Color.metal,
			Parent = body,
		}, { create("UICorner", { CornerRadius = UDim.new(1, 0) }), Components.stroke(Color.black, 1, 0.3) })
	end
	Components.dymo({ text = "Transmissor", size = Text.small, Position = UDim2.fromOffset(28, 16), Parent = body })

	-- visor âmbar com escala
	local screen = create("Frame", {
		Name = "Visor",
		BackgroundColor3 = Color.crt,
		Position = UDim2.fromOffset(28, 62),
		Size = UDim2.new(1, -56, 0, if compact then 104 else 126),
		ClipsDescendants = true,
		Parent = body,
	}, { Components.stroke(Color.black, 4) })
	local digits = text({
		auto = false,
		style = "terminal",
		size = if compact then 48 else 60,
		color = Color.amber,
		align = "Center",
		Size = UDim2.new(1, 0, 0.62, 0),
		Parent = screen,
	})
	local ruler = create("Frame", {
		Name = "Escala",
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 16, 0.62, 0),
		Size = UDim2.new(1, -32, 0.34, 0),
		Parent = screen,
	})
	for mark = math.ceil(min), math.floor(max) do
		local tall = mark % 5 == 0
		create("Frame", {
			BackgroundColor3 = Color.amberDim,
			Position = UDim2.fromScale((mark - min) / (max - min), 0),
			Size = UDim2.new(0, if tall then 2 else 1, if tall then 0.45 else 0.25, 0),
			Parent = ruler,
		})
		if tall then
			text({
				auto = false,
				style = "terminal",
				size = Text.micro,
				color = Color.amberDim,
				align = "Center",
				text = tostring(mark),
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.fromScale((mark - min) / (max - min), 1),
				Size = UDim2.fromOffset(40, 15),
				Parent = ruler,
			})
		end
	end
	local pointer = create("Frame", {
		Name = "Agulha",
		BackgroundColor3 = Color.stamp,
		AnchorPoint = Vector2.new(0.5, 0),
		Size = UDim2.new(0, 3, 0.62, 0),
		ZIndex = 3,
		Parent = ruler,
	})

	-- botão giratório
	local diameter = if compact then 168 else 210
	local knob = create("TextButton", {
		Name = "Sintonia",
		Text = "",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.3, 0, 1, if compact then -14 else -28),
		Size = UDim2.fromOffset(diameter, diameter),
		BackgroundColor3 = Color3.fromRGB(34, 34, 32),
		Parent = body,
	}, { create("UICorner", { CornerRadius = UDim.new(1, 0) }), Components.stroke(Color.metal, 5) })
	local turner = create("Frame", {
		Name = "Giro",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		Parent = knob,
	})
	for notch = 0, 330, 30 do
		local angle = math.rad(notch - 90)
		create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5 + math.cos(angle) * 0.43, 0.5 + math.sin(angle) * 0.43),
			Size = UDim2.fromOffset(6, 14),
			Rotation = notch,
			BackgroundColor3 = if notch == 0 then Color.amber else Color3.fromRGB(86, 88, 82),
			Parent = turner,
		})
	end
	create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.24),
		Size = UDim2.fromScale(0.16, 0.16),
		BackgroundColor3 = Color3.fromRGB(16, 16, 15),
		Parent = turner,
	}, { create("UICorner", { CornerRadius = UDim.new(1, 0) }) })

	local side = create("Frame", {
		Name = "Comandos",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0.56, 0, 1, if compact then -14 else -28),
		Size = UDim2.new(0.44, -28, 0, diameter),
		Parent = body,
	})
	local note = text({
		style = "type",
		size = Text.small,
		color = Color.paperLight,
		text = "O medidor mostra a frequência certa. Ela muda a cada 45 segundos.",
		Parent = side,
	})

	local lastTick = 0
	local function show()
		digits.Text = Format.frequency(value) .. " MHz"
		pointer.Position = UDim2.fromScale((value - min) / (max - min), 0)
		turner.Rotation = (value - min) / PER_TURN * 360
	end
	local raw = value
	local function set(to: number)
		raw = math.clamp(to, min, max)
		local snapped = TaskConsole.snap(raw, min, max)
		if math.abs(snapped - value) > STEP / 2 then
			value = snapped
			local now = os.clock()
			if now - lastTick > 0.06 then
				lastTick = now
				Components.sound("console_sintonia", { volume = 0.35, speed = 0.8 + (value - min) / (max - min) * 0.5 })
			end
			show()
		end
	end
	show()

	-- arrastar: soma a variação do ângulo do ponteiro em volta do centro, então dá para dar várias voltas
	local dragging: InputObject? = nil
	local lastAngle = 0
	local function angleOf(input: InputObject): number
		local center = knob.AbsolutePosition + knob.AbsoluteSize / 2
		return math.deg(math.atan2(input.Position.Y - center.Y, input.Position.X - center.X))
	end
	ctx.trove:connect(knob.InputBegan, function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = input
			lastAngle = angleOf(input)
		end
	end)
	ctx.trove:connect(UserInputService.InputChanged, function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseWheel then
			set(value + math.sign(input.Position.Z) * STEP)
		elseif
			dragging
			and (
				input == dragging
				or (input.UserInputType == Enum.UserInputType.MouseMovement and dragging.UserInputType == Enum.UserInputType.MouseButton1)
			)
		then
			local angle = angleOf(input)
			local delta = (angle - lastAngle + 180) % 360 - 180
			lastAngle = angle
			set(raw + delta / 360 * PER_TURN)
		end
	end)
	ctx.trove:connect(UserInputService.InputEnded, function(input: InputObject)
		if dragging and (input == dragging or input.UserInputType == dragging.UserInputType) then
			dragging = nil
			raw = value
		end
	end)

	-- teclado e controle
	local held = { direction = 0, since = 0, last = 0 }
	local DIRECTIONS: { [Enum.KeyCode]: number } = {
		[Enum.KeyCode.Left] = -1,
		[Enum.KeyCode.A] = -1,
		[Enum.KeyCode.DPadLeft] = -1,
		[Enum.KeyCode.Right] = 1,
		[Enum.KeyCode.D] = 1,
		[Enum.KeyCode.DPadRight] = 1,
	}
	local stick = 0
	local nextSend = 0
	local function send()
		local now = os.clock()
		if now < nextSend then
			return
		end
		nextSend = now + SEND_COOLDOWN
		Components.sound("radio_ptt")
		Net.send("TaskInput", tostring(panel.taskId), tostring(panel.stepId), math.round(value * 10) / 10)
		note.Text = `Transmitindo em {Format.frequency(value)} MHz…`
	end
	ctx.trove:connect(UserInputService.InputBegan, function(input: InputObject)
		local direction = DIRECTIONS[input.KeyCode]
		if direction then
			held.direction, held.since, held.last = direction, os.clock(), 0
			local coarse = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
			set(value + direction * (if coarse then COARSE else STEP))
		elseif input.KeyCode == Enum.KeyCode.Return then
			send()
		end
	end)
	ctx.trove:connect(UserInputService.InputEnded, function(input: InputObject)
		if DIRECTIONS[input.KeyCode] == held.direction then
			held.direction = 0
		end
	end)
	ctx.trove:connect(UserInputService.InputChanged, function(input: InputObject)
		if input.KeyCode == Enum.KeyCode.Thumbstick2 then
			stick = if math.abs(input.Position.X) > STICK_DEADZONE then input.Position.X else 0
		end
	end)

	local row = create("Frame", {
		Name = "Passos",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, -Components.tap(50) - 10),
		Size = UDim2.new(1, 0, 0, Components.tap(42)),
		Parent = side,
	}, { Components.layout(true, 8) })
	for index, step in { -STEP, STEP } do
		-- ajuste fino para quem não quer (ou não pode) girar
		Components.button({
			Name = if step < 0 then "Menos" else "Mais",
			text = if step < 0 then "− 0,1" else "+ 0,1",
			style = "dymo",
			Selectable = true,
			LayoutOrder = index,
			Size = UDim2.new(0.5, -4, 1, 0),
			onActivate = function()
				set(value + step)
			end,
			Parent = row,
		})
	end
	local transmit = Components.button({
		Name = "Transmitir",
		text = "Transmitir",
		style = "plate",
		size = 22,
		hint = if C.Input.device == "keyboard" then "ENTER" else nil,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, Components.tap(50)),
		onActivate = send,
		Parent = side,
	})
	local close = Components.button({
		Name = "Fechar",
		text = "Largar",
		style = "dymo",
		size = Text.small,
		hint = if C.Input.device ~= "touch" then C.Input:label("Back") else nil,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -28, 0, 9),
		Size = UDim2.fromOffset(if C.Input.device == "touch" then 104 else 136, Components.tap(40)),
		onActivate = ctx.close,
		Parent = body,
	})
	close.ZIndex = 3
	return {
		focus = transmit,
		render = function(dt: number)
			if stick ~= 0 then
				set(raw + stick * math.abs(stick) * STICK_SPEED * dt)
			elseif held.direction ~= 0 then
				local now = os.clock()
				if now - held.since > HOLD_DELAY and now - held.last > HOLD_RATE then
					held.last = now
					set(value + held.direction * STEP)
				end
			end
		end,
	}
end

return TaskConsole
