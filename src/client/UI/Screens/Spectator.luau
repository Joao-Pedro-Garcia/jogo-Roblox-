--!strict
-- Plateia: quem se está seguindo, trocar de colega e o único gesto que resta (piscar uma lâmpada).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Net = require(ReplicatedStorage:WaitForChild("Shared").Net)
local Client = script.Parent.Parent.Parent
local C = require(Client.Registry)
local Components = require(Client.UI.Components)
local Theme = require(Client.UI.Theme)
local create, text = Components.create, Components.text
local Color, Text = Theme.Color, Theme.Text
local player = Players.LocalPlayer
local COOLDOWN = 45

return {
	kind = "overlay",
	layer = Theme.Layer.hud,
	transition = "none",
	sound = "",
	build = function(host: any, data: any, _ctx: any): any
		local compact = Components.viewport().compact
		local absent = player:GetAttribute("Status") == "absent"
		local card = create("Frame", {
			Name = "Plateia",
			BackgroundColor3 = Color.paper,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -14),
			Size = UDim2.fromOffset(if compact then 520 else 640, if compact then 78 else 92),
			Rotation = -0.4,
			Active = true,
			Parent = host,
		}, { create("UIStroke", { Color = Color.kraftDark, Transparency = 0.4 }) })
		local stamp = Components.stamp({
			text = if absent then "AUSENTE" else "SAIU",
			color = if absent then Color.stamp else Color.green,
			size = 24,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 14, 0.5, 0),
		})
		stamp.Parent = card
		text({
			style = "label",
			size = Text.small,
			color = Color.inkSoft,
			text = "ACOMPANHANDO",
			auto = false,
			Position = UDim2.fromOffset(166, 12),
			Size = UDim2.fromOffset(170, 16),
			Parent = card,
		})
		local name = text({
			style = "title",
			size = 24,
			auto = false,
			TextWrapped = false,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Position = UDim2.fromOffset(166, 30),
			Size = UDim2.fromOffset(if compact then 130 else 200, 30),
			Parent = card,
		})
		local tap = Components.tap(40)
		local row = create("Frame", {
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -12, 0.5, 0),
			Size = UDim2.fromOffset(if compact then 214 else 262, tap),
			Parent = card,
		}, { Components.layout(true, 6, { HorizontalAlignment = Enum.HorizontalAlignment.Right }) })
		local swap = Components.button({
			text = "Outro",
			size = Text.small,
			Size = UDim2.fromOffset(if compact then 66 else 80, tap),
			LayoutOrder = 1,
			onActivate = function()
				(C :: any).Spectator:cycle(1)
			end,
			Parent = row,
		})
		local ready = 0
		local blink = Components.button({
			text = "Piscar a luz",
			style = "plate",
			size = Text.small,
			Size = UDim2.fromOffset(if compact then 130 else 162, tap),
			LayoutOrder = 2,
			Visible = absent,
			onActivate = function()
				if os.clock() >= ready then
					ready = os.clock() + COOLDOWN;
					(C :: any).Spectator:signal()
				end
			end,
			Parent = row,
		})
		if not absent then
			Components.button({
				text = "Voltar à base",
				style = "plate",
				size = Text.small,
				Size = UDim2.fromOffset(if compact then 130 else 162, tap),
				LayoutOrder = 3,
				onActivate = function()
					Net.send("ReturnToBase")
				end,
				Parent = row,
			})
		end
		local function update(next: any)
			local who = next and next.target
			name.Text = if who then who.DisplayName else "ninguém"
			Components.setEnabled(swap, (next and next.count or 0) > 1)
		end
		update(data)
		local last = -1
		return {
			update = update,
			render = function()
				local left = math.max(0, math.ceil(ready - os.clock()))
				if left ~= last then
					last = left
					Components.setText(blink, if left > 0 then `Aguarde {left} s` else "Piscar a luz")
					Components.setEnabled(blink, left == 0)
				end
			end,
		}
	end,
}
