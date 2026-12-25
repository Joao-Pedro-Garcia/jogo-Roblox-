--!strict
--[[
	Make — oficina comum da estrutura: cria peças em coordenadas LOCAIS do mapa, conta quantas já existem e devolve o
	controle ao motor em fatias curtas, para a montagem não congelar quem está na descida.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local Facilities = require(Shared.Config.Facilities)
local Sectors = require(Shared.Config.Sectors)
local Rng = require(Shared.Util.Rng)
local Types = require(Shared.Types)

export type Triple = { number }
export type Extra = {
	name: string?,
	collide: boolean?,
	query: boolean?,
	shadow: boolean?,
	transparency: number?,
	reflectance: number?,
	shape: string?, -- "cyl" (eixo X) | "ball" (elipsoide por SpecialMesh) | "wedge"
}
export type TextOptions = {
	font: string?,
	color: Triple?,
	pixels: number?,
	face: string?,
	name: string?,
	transparency: number?,
	distance: number?,
	light: number?,
	size: UDim2?,
	at: UDim2?,
	alignX: string?,
	lineHeight: number?,
}
export type Make = {
	layout: Types.Layout,
	origin: CFrame,
	facility: any,
	root: Folder,
	folders: { [number]: Folder },
	count: number,
	rng: (self: Make, label: string) -> Rng.Rng,
	folder: (self: Make, name: string) -> Folder,
	box: (self: Make, parent: Instance, size: Vector3, at: CFrame, material: string, color: Color3, extra: Extra?) -> BasePart,
	weld: (self: Make, leaf: BasePart, size: Vector3, offset: CFrame, material: string, color: Color3, extra: Extra?) -> BasePart,
	text: (self: Make, part: BasePart, text: string, options: TextOptions?) -> TextLabel,
	wall: (self: Make, color: Triple, shade: number?) -> Color3,
	floor: (self: Make, color: Triple, shade: number?) -> Color3,
	cell: (self: Make, tx: number, tz: number) -> number,
	roomAt: (self: Make, x: number, z: number) -> number,
	surface: (self: Make, room: Types.Room) -> Sectors.Sector,
	breathe: (self: Make) -> (),
}

local SLICE = 0.006 -- segundos de trabalho por fatia
local CHECK_EVERY = 24 -- peças entre consultas ao relógio
local TILE = Balance.TILE

-- salas secretas pegam emprestada a pele de outro setor; "vao" é o preto absoluto
local SECRET_SKIN: { [string]: string } = {
	sec_quarto44 = "enfermaria",
	sec_deposito1983 = "manutencao",
	sec_maquete = "administracao",
	sec_jantar = "secreta",
	sec_vao = "secreta",
}

local Make = {} :: any
Make.__index = Make

function Make.new(layout: Types.Layout, origin: CFrame, root: Folder): Make
	local self: any = setmetatable({
		layout = layout,
		origin = origin,
		facility = Facilities[layout.facility],
		root = root,
		folders = {},
		count = 0,
		_since = 0,
		_slice = os.clock(),
	}, Make)
	return self
end

function Make:breathe()
	if os.clock() - self._slice > SLICE then
		task.wait()
		self._slice = os.clock()
	end
end

function Make:rng(label: string)
	return Rng.new(self.layout.seed):fork(label)
end

function Make:folder(name: string): Folder
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = self.root
	return folder
end

local function shade(color: Triple, tint: Triple, k: number): Color3
	local function channel(index: number): number
		return math.clamp(math.round(color[index] * tint[index] * k), 0, 255)
	end
	return Color3.fromRGB(channel(1), channel(2), channel(3))
end

function Make:wall(color: Triple, k: number?): Color3
	return shade(color, self.facility.tint.wall, k or 1)
end

function Make:floor(color: Triple, k: number?): Color3
	return shade(color, self.facility.tint.floor, k or 1)
end

local function raw(size: Vector3, material: string, color: Color3, extra: any): any
	local shape = extra.shape
	local part: any = Instance.new(if shape == "wedge" then "WedgePart" else "Part")
	if shape == "cyl" then
		part.Shape = Enum.PartType.Cylinder
	elseif shape == "ball" then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = part
	end
	part.Name = extra.name or "Estrutura"
	part.CanCollide = extra.collide == true
	part.CanTouch = false
	part.CanQuery = if extra.query ~= nil then extra.query else extra.collide == true
	part.CastShadow = extra.shadow == true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Material = (Enum.Material :: any)[material]
	part.Color = color
	part.Transparency = extra.transparency or 0
	part.Reflectance = extra.reflectance or 0
	part.Size = size
	return part
end

function Make:box(parent: Instance, size: Vector3, at: CFrame, material: string, color: Color3, extra: Extra?): BasePart
	local part = raw(size, material, color, extra or {})
	part.Anchored = true
	part.CFrame = self.origin * at
	part.Parent = parent
	self.count += 1
	self._since += 1
	if self._since >= CHECK_EVERY then
		self._since = 0
		self:breathe()
	end
	return part
end

-- Detalhe preso à folha por Weld: quando o cliente gira a folha ancorada, maçaneta e visor vão junto sem código extra.
function Make:weld(leaf: BasePart, size: Vector3, offset: CFrame, material: string, color: Color3, extra: Extra?): BasePart
	local part = raw(size, material, color, extra or {})
	part.Anchored = false
	part.Massless = true
	part.CFrame = leaf.CFrame * offset
	local weld = Instance.new("Weld")
	weld.Part0 = leaf
	weld.Part1 = part
	weld.C0 = offset
	weld.Parent = part
	part.Parent = leaf
	self.count += 1
	return part
end

function Make:text(part: BasePart, text: string, options: TextOptions?): TextLabel
	local o: any = options or {}
	local face = (Enum.NormalId :: any)[o.face or "Front"]
	local gui: SurfaceGui? = nil
	-- várias linhas na mesma face dividem uma SurfaceGui só
	for _, child in part:GetChildren() do
		if child:IsA("SurfaceGui") and child.Face == face then
			gui = child
		end
	end
	if not gui then
		local created = Instance.new("SurfaceGui")
		created.Name = "Texto"
		created.Face = face
		created.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		created.PixelsPerStud = o.pixels or 50
		created.LightInfluence = o.light or 1
		created.MaxDistance = o.distance or 90
		created.Parent = part
		gui = created
	end
	local label = Instance.new("TextLabel")
	label.Name = o.name or "Rotulo"
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Size = o.size or UDim2.fromScale(1, 1)
	label.Position = o.at or UDim2.fromScale(0, 0)
	label.Font = (Enum.Font :: any)[o.font or "Highway"]
	label.TextColor3 = if o.color then Color3.fromRGB(o.color[1], o.color[2], o.color[3]) else Color3.fromRGB(28, 26, 22)
	label.TextTransparency = o.transparency or 0
	label.Text = text
	label.TextScaled = true
	label.TextWrapped = true
	label.TextXAlignment = (Enum.TextXAlignment :: any)[o.alignX or "Center"]
	label.Parent = gui
	return label
end

function Make:cell(tx: number, tz: number): number
	local layout = self.layout
	if tx < 1 or tz < 1 or tx > layout.width or tz > layout.depth then
		return 0
	end
	return layout.grid[(tx - 1) * layout.depth + tz] or 0
end

function Make:roomAt(x: number, z: number): number
	return self:cell(math.floor(x / TILE) + 1, math.floor(z / TILE) + 1)
end

function Make:surface(room: Types.Room): Sectors.Sector
	return Sectors[SECRET_SKIN[room.typeId] or room.sector] or Sectors.circulacao
end

return Make
