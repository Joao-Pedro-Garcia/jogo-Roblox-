--!strict
--[[
	Photo — fotografia em preto e branco desenhada com Frames. O mesmo id dá sempre a mesma foto.
	Quatro cenas: corredor, turma, porta entreaberta e leito. Sempre há alguém a mais, ou alguém a menos.
]]
local Client = script.Parent.Parent
local Components = require(Client.UI.Components)
local Rng = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Util.Rng)
local Theme = require(Client.UI.Theme)

local create = Components.create
local function grey(value: number): Color3
	-- cópia velha: o preto virou marrom e o branco, creme
	return Color3.fromRGB(34, 28, 22):Lerp(Color3.fromRGB(224, 212, 184), value)
end

local Photo = {}

local function block(parent: Instance, x: number, y: number, w: number, h: number, tone: number, props: any?): any
	local frame = create("Frame", {
		BackgroundColor3 = grey(tone),
		Position = UDim2.fromScale(x, y),
		Size = UDim2.fromScale(w, h),
	})
	for key, value in props or {} do
		frame[key] = value
	end
	frame.Parent = parent
	return frame
end

local function shade(frame: any, from: number, to: number, rotation: number)
	frame.BackgroundColor3 = Theme.Color.white
	create("UIGradient", { Rotation = rotation, Color = ColorSequence.new(grey(from), grey(to)), Parent = frame })
end

local function person(parent: Instance, x: number, base: number, height: number, tone: number, faceless: boolean)
	-- cabeça e ombros em proporção de retrato de repartição
	local body = block(parent, x, base - height * 0.68, height * 0.3, height * 0.68, tone, { AnchorPoint = Vector2.new(0.5, 0) })
	create("UICorner", { CornerRadius = UDim.new(0.3, 0), Parent = body })
	local head = block(parent, x, base - height * 0.96, height * 0.15, height * 0.27, if faceless then 0.42 else 0.7, {
		AnchorPoint = Vector2.new(0.5, 0),
	})
	create("UICorner", { CornerRadius = UDim.new(1, 0), Parent = head })
	if faceless then
		shade(head, 0.66, 0.2, 90)
	end
end

local function corridor(view: Instance, rng: any)
	shade(block(view, 0, 0, 1, 1, 0.3), 0.36, 0.1, 90)
	for depth = 1, 5 do
		local inset = 0.09 * depth
		local tone = 0.42 - depth * 0.065
		block(view, inset, inset * 0.82, 1 - inset * 2, 1 - inset * 1.64, tone, { ZIndex = depth + 1 })
		block(
			view,
			0.5 - 0.05 + depth * 0.004,
			inset * 0.82 + 0.012,
			0.1 - depth * 0.008,
			0.016,
			0.92 - depth * 0.08,
			{ ZIndex = depth + 2 }
		)
	end
	local layer = create("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 9, Parent = view })
	person(layer, 0.5 + rng:range(-0.04, 0.04), 0.62, 0.3, 0.06, true)
end

local function crowd(view: Instance, rng: any)
	shade(block(view, 0, 0, 1, 0.7, 0.5), 0.62, 0.44, 90)
	shade(block(view, 0, 0.66, 1, 0.34, 0.25), 0.34, 0.2, 90)
	local count = rng:int(5, 7)
	local extra = rng:int(2, count - 1)
	for index = 1, count do
		person(view, index / (count + 1), 0.86, rng:range(0.5, 0.58), rng:range(0.14, 0.52), index == extra)
	end
end

local function door(view: Instance, rng: any)
	shade(block(view, 0, 0, 1, 1, 0.5), 0.52, 0.32, 80)
	block(view, 0, 0.55, 1, 0.31, 0.3) -- barrado
	block(view, 0, 0.86, 1, 0.14, 0.18)
	local x = rng:range(0.36, 0.5)
	block(view, x - 0.015, 0.14, 0.25, 0.74, 0.12)
	block(view, x, 0.165, 0.22, 0.7, 0.03)
	block(view, x + 0.06, 0.165, 0.16, 0.7, 0.62) -- folha entreaberta
	block(view, x + 0.08, 0.5, 0.02, 0.03, 0.9, { ZIndex = 2 })
	block(view, x + 0.27, 0.3, 0.09, 0.055, 0.88) -- placa
	-- dedos na beirada
	for finger = 0, 3 do
		local tip = block(view, x + 0.045, 0.4 + finger * 0.026, 0.03, 0.018, 0.76, { ZIndex = 3 })
		create("UICorner", { CornerRadius = UDim.new(1, 0), Parent = tip })
	end
end

local function bed(view: Instance, rng: any)
	shade(block(view, 0, 0, 1, 0.62, 0.5), 0.6, 0.4, 90)
	shade(block(view, 0, 0.62, 1, 0.38, 0.3), 0.38, 0.2, 90)
	shade(block(view, 0.66, 0.08, 0.2, 0.3, 0.95), 0.98, 0.8, 90) -- janela
	block(view, 0.755, 0.08, 0.01, 0.3, 0.3)
	block(view, 0.66, 0.225, 0.2, 0.012, 0.3)
	block(view, 0.14, 0.38, 0.018, 0.44, 0.14)
	block(view, 0.7, 0.5, 0.018, 0.32, 0.14)
	block(view, 0.15, 0.58, 0.56, 0.13, 0.86) -- lençol esticado
	block(view, 0.17, 0.52, 0.13, 0.07, 0.95)
	-- marca funda de alguém que não está
	local dent = block(view, 0.34, 0.575, rng:range(0.24, 0.3), 0.045, 0.6)
	create("UICorner", { CornerRadius = UDim.new(1, 0), Parent = dent })
end

local SCENES = { corridor, crowd, door, bed }

function Photo.draw(id: string, props: any): any
	local seed = 7
	for _, byte in { string.byte(id, 1, -1) } do
		seed = (seed * 31 + byte) % 2147483647
	end
	local rng = Rng.new(seed)
	local frame = create("Frame", { Name = "Fotografia", BackgroundColor3 = grey(0.1) }, { Components.stroke(grey(0.05), 2) })
	-- 4:3 sempre; o desenho é em proporção e não pode esticar
	local view = create("Frame", {
		Name = "Cena",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		ClipsDescendants = true,
		BackgroundColor3 = grey(0.3),
		Parent = frame,
	}, { create("UIAspectRatioConstraint", { AspectRatio = 1.5 }) })
	SCENES[rng:int(1, #SCENES)](view, rng)
	create("ImageLabel", {
		Name = "Grao",
		BackgroundTransparency = 1,
		Image = Theme.Texture.noise,
		ImageTransparency = 0.86,
		ScaleType = Enum.ScaleType.Tile,
		TileSize = UDim2.fromOffset(128, 128),
		Size = UDim2.fromScale(1, 1),
		ZIndex = 20,
		Parent = view,
	})
	-- queimado nas bordas
	for _, rotation in { 0, 180 } do
		create("Frame", {
			BackgroundColor3 = grey(0),
			Size = UDim2.fromScale(1, 1),
			ZIndex = 21,
			Parent = view,
		}, {
			create("UIGradient", {
				Rotation = rotation,
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.4),
					NumberSequenceKeypoint.new(0.22, 1),
					NumberSequenceKeypoint.new(1, 1),
				}),
			}),
		})
	end
	for key, value in props do
		if key ~= "Parent" then
			frame[key] = value
		end
	end
	frame.Parent = props.Parent
	return frame
end

return Photo
