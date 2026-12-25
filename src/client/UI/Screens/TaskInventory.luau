--!strict
--[[
	TaskInventory — etiqueta de patrimônio amarrada ao objeto. Confere-se o número com a relação na prancheta; o que não
	consta recebe BAIXA. A baixa pede confirmação, porque a errada custa Vacância.
	data = { taskId, stepId, data = { tag, name } }
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage:WaitForChild("Shared").Net)
local Client = script.Parent.Parent.Parent
local C = require(Client.Registry)
local Theme = require(Client.UI.Theme)
local Components = require(Client.UI.Components)

local create, text = Components.create, Components.text
local Color, Text = Theme.Color, Theme.Text

local ACTION = "baixa"
local STAMP_SECONDS = 0.7

local TaskInventory = { sound = "ui_papel" }

function TaskInventory.build(host: Frame, panel: any, ctx: any): any
	panel = panel or {}
	local data = panel.data or {}
	local frame, content = Components.panel(host, { kind = "kraft", width = 560, height = 400, padding = Theme.Space.l, stain = true })
	-- ilhó e barbante da etiqueta
	create("Frame", {
		Name = "Ilho",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(30, 34),
		Size = UDim2.fromOffset(26, 26),
		BackgroundColor3 = Color.shadow,
		ZIndex = 6,
		Parent = frame,
	}, { create("UICorner", { CornerRadius = UDim.new(1, 0) }), Components.stroke(Color.metal, 4) })
	create("Frame", {
		Name = "Barbante",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromOffset(14, 30),
		Size = UDim2.fromOffset(3, 78),
		Rotation = -24,
		BackgroundColor3 = Color.tape,
		ZIndex = 7,
		Parent = frame,
	})
	local list = Components.stack({ gap = 9, Position = UDim2.fromOffset(38, 0), Size = UDim2.new(1, -38, 0, 0), Parent = content })
	text({
		style = "label",
		size = Text.micro + 1,
		color = Color.ink,
		text = "INSTITUTO NONADA · PATRIMÔNIO",
		LayoutOrder = 1,
		Parent = list,
	})
	Components.heading(tostring(data.tag or "SEM NÚMERO"), { size = 50, LayoutOrder = 2, Parent = list })
	Components.rule({ double = true, LayoutOrder = 3, Parent = list })
	text({ style = "hand", size = 26, color = Color.pen, text = tostring(data.name or ""), LayoutOrder = 4, Parent = list })
	local note = text({
		size = Text.small,
		text = "Confira o número com a relação do inventário, na prancheta. Dê baixa só no que não consta.",
		LayoutOrder = 5,
		Parent = list,
	})

	local height = Components.tap(48)
	local row = create("Frame", {
		Name = "Botoes",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, height),
		Parent = content,
	}, { Components.layout(true, 10) })
	local sure, sent = false, false
	local discharge: any
	discharge = Components.button({
		Name = "DarBaixa",
		text = "Dar baixa",
		style = "stamp",
		size = 22,
		LayoutOrder = 1,
		Size = UDim2.new(0.5, -5, 1, 0),
		onActivate = function()
			if sent then
				return
			end
			if not sure then
				sure = true
				Components.setText(discharge, "Confirmar baixa")
				note.Text = "Baixa errada deixa um vazio no lugar. Tem certeza?"
				note.TextColor3 = Color.stampDark
				return
			end
			sent = true
			Components.setEnabled(discharge, false)
			local stamp = Components.stamp({
				text = "Baixa",
				size = 54,
				color = Color.stampDark,
				Rotation = -12,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.66, 0.44),
				ZIndex = 9,
				Parent = frame,
			})
			Components.slam(stamp)
			Net.send("TaskInput", tostring(panel.taskId), tostring(panel.stepId), ACTION)
			ctx.trove:delay(STAMP_SECONDS, ctx.close)
		end,
		Parent = row,
	})
	local leave = Components.button({
		Name = "Deixar",
		text = "Deixar como está",
		size = Text.body,
		LayoutOrder = 2,
		hint = if C.Input.device ~= "touch" then C.Input:label("Back") else nil,
		sound = "ui_papel",
		Size = UDim2.new(0.5, -5, 1, 0),
		onActivate = ctx.close,
		Parent = row,
	})
	return { focus = leave }
end

return TaskInventory
