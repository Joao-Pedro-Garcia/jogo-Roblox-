--!strict
--[[
	Lamps — corpo das luminárias. Uma Light por luminária, sem sombra no servidor: quem decide brilho e sombra é o cliente.
	`y` da LightDef é a altura do teto (ou do ponto de luz, em luminária baixa); o corpo pende dela.
]]
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared.Types)
local Make = require(script.Parent.Make)

type Shape = (make: Make.Make, model: Model, at: CFrame, glow: Color3, live: boolean) -> BasePart
type Fixture = { class: string, angle: number?, brightness: number, build: Shape }

local LOW_LAMP = 6 -- abaixo disto a luminária é de mesa ou de pé
local DARK_GLASS = Color3.fromRGB(92, 92, 86)
local ENAMEL = Color3.fromRGB(198, 196, 182)
local STEEL = Color3.fromRGB(84, 88, 88)
local BLACK_IRON = Color3.fromRGB(48, 48, 46)
local BRASS = Color3.fromRGB(150, 118, 64)

local function diffuser(make: Make.Make, model: Model, size: Vector3, at: CFrame, glow: Color3, live: boolean, shape: string?): BasePart
	return make:box(
		model,
		size,
		at,
		if live then "Neon" else "SmoothPlastic",
		if live then glow:Lerp(Color3.new(1, 1, 1), 0.35) else DARK_GLASS,
		{ name = "Difusor", shape = shape }
	)
end

local Fixtures: { [string]: Fixture } = {
	tube = {
		class = "PointLight",
		brightness = 1.1,
		build = function(make, model, at, glow, live)
			make:box(model, Vector3.new(4.2, 0.22, 0.9), at * CFrame.new(0, -0.11, 0), "Metal", ENAMEL)
			return diffuser(make, model, Vector3.new(3.8, 0.16, 0.42), at * CFrame.new(0, -0.3, 0), glow, live)
		end,
	},
	panel = {
		class = "SurfaceLight",
		angle = 150,
		brightness = 1.5,
		build = function(make, model, at, glow, live)
			make:box(model, Vector3.new(3.4, 0.16, 3.4), at * CFrame.new(0, -0.05, 0), "Metal", ENAMEL)
			return diffuser(make, model, Vector3.new(3, 0.12, 3), at * CFrame.new(0, -0.14, 0), glow, live)
		end,
	},
	bulb = {
		class = "PointLight",
		brightness = 1,
		build = function(make, model, at, glow, live)
			make:box(model, Vector3.new(0.07, 1.7, 0.07), at * CFrame.new(0, -0.85, 0), "Rubber", BLACK_IRON)
			make:box(
				model,
				Vector3.new(0.3, 0.26, 0.26),
				at * CFrame.new(0, -1.75, 0) * CFrame.Angles(0, 0, math.rad(90)),
				"Metal",
				BRASS,
				{
					shape = "cyl",
				}
			)
			return diffuser(make, model, Vector3.new(0.46, 0.6, 0.46), at * CFrame.new(0, -2.1, 0), glow, live, "ball")
		end,
	},
	cage = {
		class = "PointLight",
		brightness = 1,
		build = function(make, model, at, glow, live)
			make:box(model, Vector3.new(0.24, 1, 1), at * CFrame.new(0, -0.12, 0) * CFrame.Angles(0, 0, math.rad(90)), "Metal", STEEL, {
				shape = "cyl",
			})
			for index = 0, 1 do
				make:box(
					model,
					Vector3.new(0.86, 0.86, 0.06),
					at * CFrame.new(0, -0.62, 0) * CFrame.Angles(0, math.rad(index * 90), 0),
					"Metal",
					BLACK_IRON,
					{ transparency = 0.55 }
				)
			end
			return diffuser(make, model, Vector3.new(0.56, 0.8, 0.56), at * CFrame.new(0, -0.6, 0), glow, live, "ball")
		end,
	},
	industrial = {
		class = "SpotLight",
		angle = 140,
		brightness = 2,
		build = function(make, model, at, glow, live)
			make:box(model, Vector3.new(0.1, 1.5, 0.1), at * CFrame.new(0, -0.75, 0), "Metal", BLACK_IRON)
			make:box(model, Vector3.new(0.5, 0.9, 0.9), at * CFrame.new(0, -1.6, 0) * CFrame.Angles(0, 0, math.rad(90)), "Metal", STEEL, {
				shape = "cyl",
			})
			make:box(model, Vector3.new(0.36, 2.1, 2.1), at * CFrame.new(0, -1.95, 0) * CFrame.Angles(0, 0, math.rad(90)), "Metal", STEEL, {
				shape = "cyl",
			})
			return diffuser(
				make,
				model,
				Vector3.new(0.12, 1.7, 1.7),
				at * CFrame.new(0, -2.15, 0) * CFrame.Angles(0, 0, math.rad(90)),
				glow,
				live,
				"cyl"
			)
		end,
	},
	lamp = {
		class = "PointLight",
		brightness = 0.9,
		build = function(make, model, at, glow, live)
			-- pendente com cúpula de pano
			make:box(model, Vector3.new(0.08, 2, 0.08), at * CFrame.new(0, -1, 0), "Metal", BRASS)
			make:box(model, Vector3.new(0.9, 1.9, 1.9), at * CFrame.new(0, -2.3, 0) * CFrame.Angles(0, 0, math.rad(90)), "Fabric", glow, {
				shape = "cyl",
				transparency = 0.25,
			})
			return diffuser(make, model, Vector3.new(0.7, 0.7, 0.7), at * CFrame.new(0, -2.5, 0), glow, live, "ball")
		end,
	},
	emergency = {
		class = "PointLight",
		brightness = 1.4,
		build = function(make, model, at, glow, live)
			-- caixa de bateria na parede com cúpula vermelha
			make:box(model, Vector3.new(1.3, 0.75, 0.4), at * CFrame.new(0, 0.1, 0), "Metal", ENAMEL)
			return diffuser(make, model, Vector3.new(0.8, 0.46, 0.5), at * CFrame.new(0, -0.42, -0.1), glow, live, "ball")
		end,
	},
}

local function tableLamp(make: Make.Make, model: Model, at: CFrame, glow: Color3, live: boolean): BasePart
	make:box(model, Vector3.new(0.12, 1.1, 0.12), at * CFrame.new(0, -0.55, 0), "Metal", BRASS)
	make:box(model, Vector3.new(0.7, 1.2, 1.2), at * CFrame.new(0, 0.05, 0) * CFrame.Angles(0, 0, math.rad(90)), "Fabric", glow, {
		shape = "cyl",
		transparency = 0.3,
	})
	return diffuser(make, model, Vector3.new(0.5, 0.5, 0.5), at, glow, live, "ball")
end

local Lamps = {}

function Lamps.build(make: Make.Make, def: Types.LightDef, room: Types.Room?): Model
	local fixture = Fixtures[def.fixture] or Fixtures.bulb
	local model = Instance.new("Model")
	model.Name = "Luminaria_" .. def.id
	model:SetAttribute("LightId", def.id)
	model:SetAttribute("Mode", def.mode)
	model:SetAttribute("Room", def.roomId)
	model:SetAttribute("Fixture", def.fixture)
	model:SetAttribute("Circuit", def.circuit)
	local glow = Color3.fromRGB(
		math.clamp(math.round(def.color[1]), 0, 255),
		math.clamp(math.round(def.color[2]), 0, 255),
		math.clamp(math.round(def.color[3]), 0, 255)
	)
	local live = def.mode == "on" or def.mode == "flicker"
	local at = CFrame.new(def.x, def.y, def.z) * CFrame.Angles(0, math.rad(def.rot), 0)
	local low = room and def.fixture == "lamp" and def.y - room.floorY < LOW_LAMP
	local glass = if low then tableLamp(make, model, at, glow, live) else fixture.build(make, model, at, glow, live)
	local light: any = Instance.new(fixture.class)
	light.Name = "Luz"
	light.Color = glow
	light.Brightness = def.brightness * fixture.brightness
	light.Range = math.clamp(def.range, 4, 60)
	light.Shadows = false
	light.Enabled = live
	if fixture.class ~= "PointLight" then
		light.Angle = fixture.angle or 120
		-- o cilindro deitado tem o eixo X local para cima: "para baixo" nele é a face Left
		light.Face = if fixture.class == "SpotLight" then Enum.NormalId.Left else Enum.NormalId.Bottom
	end
	light.Parent = glass
	model.PrimaryPart = glass
	CollectionService:AddTag(model, "Luminaria")
	model.Parent = make.folders[def.roomId] or make.root
	return model
end

return Lamps
