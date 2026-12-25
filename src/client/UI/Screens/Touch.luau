--!strict
--[[
	Touch — botões de celular. O analógico e o olhar são os do Roblox; aqui só entra o que é deste jogo.
	Cantos: polegar direito tem usar/correr/agachar em arco; papel e rádio ficam no alto, longe do gesto de olhar.
]]
local Client = script.Parent.Parent.Parent
local C = require(Client.Registry)
local Components = require(Client.UI.Components)
local Theme = require(Client.UI.Theme)
local create = Components.create
local Color = Theme.Color

type Key = { action: string, label: string, x: number, y: number, size: number, hold: boolean?, color: Color3? }
-- distância do canto inferior direito, em pontos de projeto
local KEYS: { Key } = {
	{ action = "UsePrimary", label = "USAR", x = 112, y = 214, size = 84, color = Color.stamp },
	{ action = "Run", label = "CORRER", x = 210, y = 150, size = 66 },
	{ action = "Crouch", label = "AGACHAR", x = 38, y = 296, size = 62 },
	{ action = "UseSecondary", label = "MODO", x = 34, y = 218, size = 58 },
	{ action = "Drop", label = "LARGAR", x = 128, y = 306, size = 58 },
}
local TOP: { Key } = {
	{ action = "Clipboard", label = "PRANCHETA", x = 0, y = 0, size = 0 },
	{ action = "Radio", label = "RÁDIO", x = 0, y = 0, size = 0 },
	{ action = "Menu", label = "MENU", x = 0, y = 0, size = 0 },
}

return {
	kind = "overlay",
	layer = Theme.Layer.touch,
	transition = "none",
	sound = "",
	build = function(host: any, _data: any, ctx: any): any
		local held: { [string]: boolean } = {}
		local faces: { [string]: any } = {}
		for _, key in KEYS do
			local side = math.max(key.size, Components.tap(key.size))
			local button = create("TextButton", {
				Name = key.action,
				Text = "",
				AutoButtonColor = false,
				Selectable = false,
				AnchorPoint = Vector2.new(1, 1),
				Position = UDim2.new(1, -key.x, 1, -(key.y - side)),
				Size = UDim2.fromOffset(side, side),
				BackgroundColor3 = key.color or Color.shadow,
				BackgroundTransparency = 0.5,
				Parent = host,
			}, {
				create("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
				create("UIStroke", { Color = Color.paperDark, Thickness = 1.5, Transparency = 0.35 }),
				create("TextLabel", {
					BackgroundTransparency = 1,
					Size = UDim2.fromScale(1, 1),
					Font = Theme.Font.title,
					Text = key.label,
					TextSize = 14,
					TextColor3 = Color.paperLight,
				}),
			})
			faces[key.action] = button
			local touch: InputObject? = nil
			local function release()
				if held[key.action] then
					held[key.action] = nil
					touch = nil
					button.BackgroundTransparency = 0.5
					(C.Input :: any):press(key.action, false)
				end
			end
			ctx.trove:connect(button.InputBegan, function(input: InputObject)
				if
					held[key.action]
					or (input.UserInputType ~= Enum.UserInputType.Touch and input.UserInputType ~= Enum.UserInputType.MouseButton1)
				then
					return
				end
				held[key.action], touch = true, input
				button.BackgroundTransparency = 0.15
				(C.Input :: any):press(key.action, true)
			end)
			ctx.trove:connect(button.InputEnded, function(input: InputObject)
				if input == touch then
					release()
				end
			end)
			ctx.trove:add(release)
		end
		local bar = create("Frame", {
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0, 0),
			Position = UDim2.fromOffset(8, 6),
			Size = UDim2.fromOffset(380, Components.tap(36)),
			Parent = host,
		}, { Components.layout(true, 6) })
		for index, key in TOP do
			Components.button({
				text = key.label,
				style = "dymo",
				size = 15,
				sound = "",
				LayoutOrder = index,
				Size = UDim2.fromOffset(if index == 1 then 118 else 82, Components.tap(36)),
				onActivate = function()
					(C.Input :: any):press(key.action, true);
					(C.Input :: any):press(key.action, false)
				end,
				Parent = bar,
			})
		end
		return {
			update = function() end,
			render = function()
				local scene = C.CameraFx:active()
				host.Visible = not scene
				-- correr e agachar são alternados no toque: mostram o estado
				faces.Run.BackgroundTransparency = if C.Movement.stance == "run" then 0.1 elseif held.Run then 0.15 else 0.5
				faces.Crouch.BackgroundTransparency = if C.Movement.stance == "crouch" then 0.1 elseif held.Crouch then 0.15 else 0.5
				local hand = C.State:hand()
				faces.UsePrimary.Visible = hand ~= nil
				faces.UseSecondary.Visible = hand ~= nil
				faces.Drop.Visible = hand ~= nil or (C.State.inventory and C.State.inventory.carry ~= nil)
			end,
		}
	end,
}
