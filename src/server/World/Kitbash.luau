--!strict
--[[
	Kitbash — ajudante para montar objetos com peças nativas do Roblox.
	Coordenadas do OBJETO: origem no centro da base; +Y sobe; frente em -Z. Tudo ancorado.
	Só o `collider` (invisível) colide: o detalhe não custa física nem prende o jogador.
	    b:box({2, 0.2, 1}, {0, 3, 0}, "Wood", {120, 80, 50})
	    b:cyl(diametro, altura, {x, y, z}, "Metal", cor, { axis = "x" })
]]
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Rng = require(Shared.Util.Rng)

export type Triple = { number }
export type Extra = {
	rot: Triple?, -- graus, ordem X, Y, Z
	name: string?,
	transparency: number?,
	reflectance: number?,
	shadow: boolean?,
	collide: boolean?,
	query: boolean?,
	axis: string?, -- cilindro: "y" (padrão), "x", "z"
	neon: boolean?,
	parent: Instance?,
}
export type Palette = {
	tint: Triple, -- multiplicador da instalação
	wood: Triple,
	woodDark: Triple,
	metal: Triple,
	metalDark: Triple,
	enamel: Triple,
	paint: Triple,
	paper: Triple,
	rust: Triple,
	fabric: Triple,
	leather: Triple,
	plastic: Triple,
	brass: Triple,
	glass: Triple,
	rubber: Triple,
}
export type Builder = {
	model: Model,
	base: CFrame, -- mundo
	rng: Rng.Rng,
	palette: Palette,
	prop: any, -- Types.Prop (ou { kind, variant, text, data } em objetos avulsos)
	def: any, -- PropDefs.Def ou nil
	box: (self: Builder, size: Triple, at: Triple, material: string, color: Triple, extra: Extra?) -> Part,
	cyl: (self: Builder, diameter: number, height: number, at: Triple, material: string, color: Triple, extra: Extra?) -> Part,
	ball: (self: Builder, size: Triple, at: Triple, material: string, color: Triple, extra: Extra?) -> Part,
	wedge: (self: Builder, size: Triple, at: Triple, material: string, color: Triple, extra: Extra?) -> Part,
	collider: (self: Builder, size: Triple?, at: Triple?) -> Part, -- sem argumentos: usa as medidas de PropDefs
	label: (self: Builder, part: BasePart, face: string, text: string, options: { [string]: any }?) -> TextLabel,
	light: (self: Builder, part: BasePart, kind: string, options: { [string]: any }) -> Light,
	wear: (self: Builder, color: Triple, amount: number?) -> Triple, -- variação de desgaste
	chance: (self: Builder, probability: number) -> boolean,
	tag: (self: Builder, name: string) -> (),
}

local Kitbash = {} :: any
Kitbash.__index = Kitbash

Kitbash.Palette = {
	tint = { 1, 1, 1 },
	wood = { 112, 80, 52 },
	woodDark = { 72, 50, 34 },
	metal = { 138, 142, 142 },
	metalDark = { 74, 78, 80 },
	enamel = { 206, 204, 190 },
	paint = { 108, 132, 116 },
	paper = { 224, 214, 186 },
	rust = { 118, 76, 52 },
	fabric = { 142, 134, 116 },
	leather = { 84, 56, 40 },
	plastic = { 60, 60, 58 },
	brass = { 164, 132, 72 },
	glass = { 176, 196, 192 },
	rubber = { 40, 40, 40 },
} :: Palette

function Kitbash.new(name: string, base: CFrame, options: { [string]: any }?): Builder
	local o: any = options or {}
	local model = Instance.new("Model")
	model.Name = name
	local self: any = setmetatable({
		model = model,
		base = base,
		rng = o.rng or Rng.new(o.variant or 1),
		palette = o.palette or Kitbash.Palette,
		prop = o.prop or { kind = name, variant = o.variant or 1 },
		def = o.def,
	}, Kitbash)
	return self
end

local function color3(c: Triple, tint: Triple?): Color3
	local k = tint or { 1, 1, 1 }
	return Color3.fromRGB(
		math.clamp(math.round(c[1] * k[1]), 0, 255),
		math.clamp(math.round(c[2] * k[2]), 0, 255),
		math.clamp(math.round(c[3] * k[3]), 0, 255)
	)
end
Kitbash.color3 = color3

function Kitbash:_part(shape: string, size: Vector3, at: Triple, material: string, color: Triple, extra: Extra?): Part
	local e: any = extra or {}
	local part: any = Instance.new(if shape == "wedge" then "WedgePart" else "Part")
	if shape == "cyl" then
		part.Shape = Enum.PartType.Cylinder
	elseif shape == "ball" then
		-- esfera achatável: malha especial, senão o Roblox força os três eixos iguais
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = part
	end
	part.Name = e.name or "Peca"
	part.Anchored = true
	part.CanCollide = e.collide == true
	part.CanTouch = false
	part.CanQuery = e.query == true or e.collide == true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Size = size
	local cframe = CFrame.new(at[1], at[2], at[3])
	if e.rot then
		cframe *= CFrame.Angles(math.rad(e.rot[1]), math.rad(e.rot[2]), math.rad(e.rot[3]))
	end
	if shape == "cyl" then
		local axis = e.axis or "y"
		if axis == "y" then
			cframe *= CFrame.Angles(0, 0, math.rad(90))
		elseif axis == "z" then
			cframe *= CFrame.Angles(0, math.rad(90), 0)
		end
	end
	part.CFrame = self.base * cframe
	part.Material = (Enum.Material :: any)[if e.neon then "Neon" else material]
	part.Color = color3(color, if e.neon then nil else self.palette.tint)
	part.Transparency = e.transparency or 0
	part.Reflectance = e.reflectance or 0
	local biggest = math.max(size.X, size.Y, size.Z)
	part.CastShadow = if e.shadow ~= nil then e.shadow else (biggest >= 1.4 and (e.transparency or 0) < 0.5)
	part.Parent = e.parent or self.model
	return part
end

function Kitbash:box(size, at, material, color, extra)
	return self:_part("box", Vector3.new(size[1], size[2], size[3]), at, material, color, extra)
end
function Kitbash:wedge(size, at, material, color, extra)
	return self:_part("wedge", Vector3.new(size[1], size[2], size[3]), at, material, color, extra)
end
function Kitbash:ball(size, at, material, color, extra)
	return self:_part("ball", Vector3.new(size[1], size[2], size[3]), at, material, color, extra)
end
function Kitbash:cyl(diameter, height, at, material, color, extra)
	return self:_part("cyl", Vector3.new(height, diameter, diameter), at, material, color, extra)
end

function Kitbash:collider(size, at)
	local def = self.def
	local s = size or (if def then { def.w, def.h, def.d } else { 1, 1, 1 })
	local p = at or { 0, s[2] / 2, 0 }
	local part = self:_part("box", Vector3.new(s[1], s[2], s[3]), p, "SmoothPlastic", { 128, 128, 128 }, {
		name = "Colisor",
		transparency = 1,
		collide = true,
		shadow = false,
	})
	self.model.PrimaryPart = part
	return part
end

function Kitbash:label(part, face, text, options)
	local o: any = options or {}
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Texto"
	gui.Face = (Enum.NormalId :: any)[face]
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = o.pixels or 60
	gui.LightInfluence = o.lightInfluence or 1
	gui.Brightness = o.brightness or 1
	gui.MaxDistance = o.maxDistance or 60
	local label = Instance.new("TextLabel")
	label.Name = "Rotulo"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = if o.background then 0 else 1
	if o.background then
		label.BackgroundColor3 = color3(o.background)
	end
	label.BorderSizePixel = 0
	label.Font = (Enum.Font :: any)[o.font or "Oswald"]
	label.TextColor3 = color3(o.color or { 30, 28, 24 })
	label.Text = text
	label.TextWrapped = true
	if o.size then
		label.TextSize = o.size
	else
		label.TextScaled = true
	end
	if o.alignX then
		label.TextXAlignment = (Enum.TextXAlignment :: any)[o.alignX]
	end
	if o.alignY then
		label.TextYAlignment = (Enum.TextYAlignment :: any)[o.alignY]
	end
	label.Rotation = o.rotation or 0
	label.TextTransparency = o.transparency or 0
	label.Parent = gui
	gui.Parent = part
	return label
end

function Kitbash:light(part, kind, options)
	local light: any = Instance.new(kind) -- "PointLight" | "SpotLight" | "SurfaceLight"
	light.Color = color3(options.color or { 255, 230, 190 })
	light.Brightness = options.brightness or 1
	light.Range = options.range or 16
	light.Shadows = options.shadows == true
	if kind ~= "PointLight" then
		light.Angle = options.angle or 90
		light.Face = (Enum.NormalId :: any)[options.face or "Bottom"]
	end
	light.Parent = part
	return light
end

function Kitbash:wear(color, amount)
	local a = amount or 0.12
	local k = 1 + self.rng:range(-a, a * 0.5)
	return { color[1] * k, color[2] * k, color[3] * k }
end

function Kitbash:chance(probability)
	return self.rng:chance(probability)
end

function Kitbash:tag(name)
	CollectionService:AddTag(self.model, name)
end

-- Fecha o objeto: garante PrimaryPart e devolve o Model (ainda sem Parent).
function Kitbash:finish(): Model
	if not self.model.PrimaryPart then
		local first = self.model:FindFirstChildWhichIsA("BasePart")
		if first then
			self.model.PrimaryPart = first
		end
	end
	return self.model
end

return Kitbash
