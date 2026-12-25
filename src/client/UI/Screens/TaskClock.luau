--!strict
--[[
	TaskClock — relógio de parede parado. A pessoa escolhe entre quatro horários; os ponteiros correm até a escolha e só
	então o pedido vai ao servidor, que decide se era a hora do ocorrido.
	data = { taskId, stepId, data = { options = { "HH:MM" x4 }, start|time = "HH:MM" } }
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage:WaitForChild("Shared").Net)
local Client = script.Parent.Parent.Parent
local Theme = require(Client.UI.Theme)
local Components = require(Client.UI.Components)

local create, text = Components.create, Components.text
local Color, Text = Theme.Color, Theme.Text

local TURN_SECONDS = 0.9
local CONFIRM_DELAY = 0.35

local TaskClock = { sound = "relogio_acertar" }

-- Ângulos dos ponteiros para "HH:MM": a hora avança junto com os minutos, como num relógio de verdade.
function TaskClock.angles(time: string): (number, number)
	local hours, minutes = time:match("^(%d+):(%d+)$")
	local h, m = tonumber(hours) or 0, tonumber(minutes) or 0
	return (h % 12 + m / 60) * 30, m * 6
end

local function hand(parent: Instance, width: number, length: number, color: Color3, order: number): Frame
	local pivot = create("Frame", {
		Name = "Ponteiro",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		ZIndex = order,
		Parent = parent,
	}, {
		create("Frame", {
			BackgroundColor3 = color,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 0.56),
			Size = UDim2.new(0, width, length, 0),
		}),
	})
	return pivot :: Frame
end

function TaskClock.build(host: Frame, panel: any, ctx: any): any
	panel = panel or {}
	local data = panel.data or {}
	local compact = Components.viewport().compact
	local frame, content = Components.panel(host, { kind = "memo", tape = true, width = 720, height = 440, padding = Theme.Space.l })

	local size = if compact then 270 else 330
	local face = create("Frame", {
		Name = "Mostrador",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 4, 0.5, 0),
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = Color.paperLight,
		Parent = content,
	}, { create("UICorner", { CornerRadius = UDim.new(1, 0) }), Components.stroke(Color.greenDark, 9) })
	for hour = 1, 12 do
		local angle = math.rad(hour * 30 - 90)
		text({
			auto = false,
			style = "title",
			size = if hour % 3 == 0 then 30 else 21,
			align = "Center",
			text = tostring(hour),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5 + math.cos(angle) * 0.4, 0.5 + math.sin(angle) * 0.4),
			Size = UDim2.fromOffset(44, 34),
			Parent = face,
		})
	end
	text({
		auto = false,
		style = "label",
		size = Text.micro,
		color = Color.inkSoft,
		align = "Center",
		text = "NONADA",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.68),
		Size = UDim2.fromOffset(90, 18),
		Parent = face,
	})
	local hourHand, minuteHand = hand(face, 9, 0.31, Color.ink, 3), hand(face, 5, 0.43, Color.ink, 4)
	create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(18, 18),
		BackgroundColor3 = Color.stamp,
		ZIndex = 5,
		Parent = face,
	}, { create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	local h, m = TaskClock.angles(data.time or data.start or "11:42")
	hourHand.Rotation, minuteHand.Rotation = h, m

	local side =
		Components.stack({ gap = 9, Position = UDim2.fromOffset(size + 26, 0), Size = UDim2.new(1, -(size + 26), 0, 0), Parent = content })
	Components.heading("Acertar o relógio", { size = 25, Size = UDim2.new(1, -110, 0, 0), LayoutOrder = 1, Parent = side })
	text({
		size = Text.small,
		color = Color.inkSoft,
		text = "Todos os relógios na hora do ocorrido.",
		LayoutOrder = 2,
		Parent = side,
	})
	local buttons: { any } = {}
	local sent = false
	for index, option in data.options or {} do
		local button = Components.button({
			Name = "Hora_" .. index,
			text = option,
			size = 24,
			LayoutOrder = 2 + index,
			Size = UDim2.new(1, 0, 0, Components.tap(if compact then 46 else 54)),
			sound = "relogio_acertar",
			onActivate = function(button)
				if sent then
					return
				end
				sent = true
				for _, other in buttons do
					Components.setEnabled(other, other == button)
				end
				Components.setSelected(button, true)
				local toHour, toMinute = TaskClock.angles(option)
				-- sempre para a frente: ninguém atrasa relógio do Instituto
				toHour += math.ceil((hourHand.Rotation - toHour) / 360) * 360
				toMinute += math.ceil((minuteHand.Rotation - toMinute) / 360) * 360
				Components.tween(hourHand, TURN_SECONDS, { Rotation = toHour })
				Components.tween(minuteHand, TURN_SECONDS, { Rotation = toMinute + 360 })
				ctx.trove:delay(TURN_SECONDS + CONFIRM_DELAY, function()
					Net.send("TaskInput", tostring(panel.taskId), tostring(panel.stepId), option)
					ctx.close()
				end)
			end,
			Parent = side,
		})
		table.insert(buttons, button)
	end
	Components.closeButton(frame, ctx.close)
	return { focus = buttons[1] }
end

return TaskClock
