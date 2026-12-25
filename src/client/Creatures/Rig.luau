--!strict
--[[
	Rig — junta os dados de Creatures/Rigs, o Animator e as peças visíveis de uma criatura.
	Só existe no cliente. As peças são ancoradas e movidas em lote (BulkMoveTo): sem física, sem réplica, sem custo no servidor.
]]
local Workspace = game:GetService("Workspace")
local Animator = require(script.Parent.Animator)
local MeshLoader = require(script.Parent.MeshLoader)

local Rig = {}
Rig.__index = Rig

type Entry = { part: BasePart, joint: number, offset: CFrame, size: Vector3, transparency: number, name: string }

local FILES = {
	surdina = "Surdina",
	plantonista = "Plantonista",
	observado = "Observado",
	arquivista = "Arquivista",
	acompanhante = "Acompanhante",
	inquilino = "Inquilino",
}
local compiled: { [string]: any } = {}

local function angles(rot: { number }?): CFrame
	return if rot then CFrame.fromEulerAnglesXYZ(math.rad(rot[1]), math.rad(rot[2]), math.rad(rot[3])) else CFrame.new()
end

function Rig.compile(kind: string): any
	local known = compiled[kind]
	if known then
		return known
	end
	local data: any = (require :: any)(script.Parent.Rigs[FILES[kind]])
	local rig: any = {
		kind = kind,
		height = data.height,
		count = #data.joints,
		names = {},
		index = {},
		parent = {},
		rest = {},
		limit = {},
		bones = {},
		segments = {},
	}
	for index, joint in data.joints do
		local parent = if joint.parent then rig.index[joint.parent] else 0
		assert(parent, `{kind}: {joint.name} vem antes do pai`)
		rig.names[index], rig.index[joint.name], rig.parent[index] = joint.name, index, parent
		rig.rest[index] = CFrame.new(joint.offset[1], joint.offset[2], joint.offset[3]) * angles(joint.rot)
		rig.limit[index] = if joint.limit then math.rad(joint.limit) else math.pi
		if parent > 0 and not rig.bones[joint.parent] then
			rig.bones[joint.parent] = rig.rest[index].Position.Magnitude
		end
	end
	for _, segment in data.segments do
		table.insert(rig.segments, {
			name = segment.name,
			joint = rig.index[segment.joint],
			offset = CFrame.new(segment.offset[1], segment.offset[2], segment.offset[3]) * angles(segment.rot),
			size = Vector3.new(segment.size[1], segment.size[2], segment.size[3]),
			shape = segment.shape,
			material = segment.material,
			color = segment.color,
			transparency = segment.transparency or 0,
		})
	end
	compiled[kind] = rig
	return rig
end

local function inert(part: BasePart)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
end

local function native(segment: any): (BasePart, CFrame)
	local part = Instance.new("Part")
	local offset = segment.offset
	part.Size = segment.size
	if segment.shape == "ball" then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = part
	elseif segment.shape == "cyl" then
		-- cilindro do Roblox deita no X; os dados falam em eixo Y
		part.Shape = Enum.PartType.Cylinder
		part.Size = Vector3.new(segment.size.Y, segment.size.X, segment.size.Z)
		offset *= CFrame.Angles(0, 0, math.pi / 2)
	elseif segment.shape == "wedge" then
		part:Destroy()
		local wedge = Instance.new("WedgePart")
		wedge.Size = segment.size
		part = wedge :: any
	end
	part.Material = (Enum.Material :: any)[segment.material]
	part.Color = Color3.fromRGB(segment.color[1], segment.color[2], segment.color[3])
	part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	return part, offset
end

-- repouso de cada junta no espaço da raiz (a malha é cortada por ele) e a junta de cada segmento
local function layoutOf(rig: any): ({ [string]: CFrame }, { [string]: string })
	local rest: { [string]: CFrame }, jointOf: { [string]: string } = {}, {}
	for index, name in rig.names do
		local above = rig.parent[index]
		rest[name] = if above > 0 then rest[rig.names[above]] * rig.rest[index] else rig.rest[index]
	end
	for _, segment in rig.segments do
		jointOf[segment.name] = rig.names[segment.joint]
	end
	return rest, jointOf
end

-- monta as malhas durante a descida, uma criatura por vez, para nenhuma aparecer "de peças" na frente do jogador
function Rig.preload()
	task.spawn(function()
		for kind, file in FILES do
			local rest, jointOf = layoutOf(Rig.compile(kind))
			MeshLoader.request(file, rest, jointOf, function() end)
			task.wait(0.35)
		end
	end)
end

function Rig.new(kind: string, seed: number, parent: Instance): any
	local rig = Rig.compile(kind)
	local model = Instance.new("Model")
	model.Name = FILES[kind]
	local self: any = setmetatable({
		kind = kind,
		rig = rig,
		body = Animator.new(rig, seed),
		model = model,
		entries = {} :: { Entry },
		parts = {} :: { BasePart },
		frames = {} :: { CFrame },
		root = CFrame.new(),
		shown = 1,
		scaled = 1,
		alive = true,
	}, Rig)
	for _, segment in rig.segments do
		local part, offset = native(segment)
		inert(part)
		part.Name = segment.name
		part.Transparency = segment.transparency
		part.CastShadow = segment.size.X * segment.size.Y * segment.size.Z > 0.6
		part.Parent = model
		table.insert(self.entries, {
			part = part,
			joint = segment.joint,
			offset = offset,
			size = part.Size,
			transparency = segment.transparency,
			name = segment.name,
		})
		table.insert(self.parts, part)
	end
	model.Parent = parent
	local rest, jointOf = layoutOf(rig)
	MeshLoader.request(FILES[kind], rest, jointOf, function(set)
		if self.alive then
			self:_wear(set)
		end
	end)
	return self
end

-- troca as peças nativas pela malha própria, uma a uma; o que não tem malha fica como está
function Rig:_wear(set: any)
	for name, piece in set do
		local joint = self.rig.index[piece.joint]
		if joint then
			local part = piece.template:Clone()
			inert(part)
			part.Name = name
			local slot: Entry? = nil
			for _, entry in self.entries do
				if entry.name == name then
					slot = entry
					break
				end
			end
			if slot then
				slot.part:Destroy()
				slot.part, slot.offset, slot.size, slot.joint = part, piece.offset, part.Size, joint
			else
				table.insert(self.entries, {
					part = part,
					joint = joint,
					offset = piece.offset,
					size = part.Size,
					transparency = part.Transparency,
					name = name,
				})
			end
			part.Transparency = 1 - (1 - part.Transparency) * self.shown
			part.Parent = self.model
		end
	end
	table.clear(self.parts)
	table.clear(self.frames)
	for index, entry in self.entries do
		self.parts[index] = entry.part
	end
	self.scaled = 1
end

--[[ avança a animação e põe as peças no lugar. `visible` 0..1 multiplica o que a própria criatura decide. ]]
function Rig:step(input: any, visible: number?): { string }
	local body = self.body
	table.clear(body.events)
	body:step(input)
	self.root = input.root
	local shown = body.visible * (visible or 1)
	if math.abs(shown - self.shown) > 0.004 or (shown ~= self.shown and (shown <= 0 or shown >= 1)) then
		self.shown = shown
		for _, entry in self.entries do
			entry.part.Transparency = 1 - (1 - entry.transparency) * shown
		end
	end
	if shown > 0.003 then
		local scale = body.scale
		if math.abs(scale - self.scaled) > 0.01 then
			self.scaled = scale
			for _, entry in self.entries do
				entry.part.Size = (entry.size * scale):Max(Vector3.new(0.05, 0.05, 0.05))
			end
		end
		local root, world = input.root, body.world
		for index, entry in self.entries do
			local at = world[entry.joint] * entry.offset
			if scale ~= 1 then
				at = CFrame.new(at.Position * scale) * at.Rotation
			end
			self.frames[index] = root * at
		end
		Workspace:BulkMoveTo(self.parts, self.frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
	return body.events
end

-- junta em coordenadas de mundo ("head", "handR"...)
function Rig:joint(name: string): CFrame
	local index = self.rig.index[name]
	return if index then self.root * self.body.world[index] else self.root * CFrame.new(0, self.rig.height * 0.7, 0)
end

function Rig:destroy()
	self.alive = false
	self.model:Destroy()
end

return Rig
