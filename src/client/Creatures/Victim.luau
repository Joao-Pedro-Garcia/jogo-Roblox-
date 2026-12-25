--!strict
--[[
	Victim — o corpo de quem foi capturado, encenado no cliente. Copia a aparência real da pessoa; esconder o corpo original é com o Veil.
	Cada peça é posta por cinemática direta lendo os Motor6D da cópia: serve para R15 e R6, sem animation ids.
	    victim:pose(raiz, { RightShoulder = CFrame.Angles(...) , Neck = ... })
	Nomes usados pelas cenas são os do R15; no R6 os equivalentes são traduzidos e o que não existe é ignorado.
]]
local Workspace = game:GetService("Workspace")
local Shell = require(script.Parent.Shell)

local Victim = {}
Victim.__index = Victim

local R6 = {
	Neck = "Neck",
	Waist = "RootJoint",
	LeftShoulder = "Left Shoulder",
	RightShoulder = "Right Shoulder",
	LeftHip = "Left Hip",
	RightHip = "Right Hip",
}
export type Pose = { [string]: CFrame }
type Limb = { part: BasePart, joint: Motor6D, name: string, parent: BasePart }

local function rad(x: number?, y: number?, z: number?): CFrame
	return CFrame.Angles(math.rad(x or 0), math.rad(y or 0), math.rad(z or 0))
end
Victim.rad = rad

-- poses-base; as cenas misturam a partir daqui
Victim.Poses = {
	stand = {
		LeftShoulder = rad(0, 0, -6),
		RightShoulder = rad(0, 0, 6),
	},
	-- erguido pela cabeça: ombros sobem, pernas pendem
	hang = {
		Neck = rad(14),
		Waist = rad(-6),
		LeftShoulder = rad(8, 0, -12),
		RightShoulder = rad(4, 0, 14),
		LeftElbow = rad(18),
		RightElbow = rad(26),
		LeftHip = rad(-8, 0, -3),
		RightHip = rad(6, 0, 4),
		LeftKnee = rad(-22),
		RightKnee = rad(-14),
		LeftAnkle = rad(-32),
		RightAnkle = rad(-30),
	},
	-- agarrando os pulsos de quem segura a cabeça
	grasp = {
		Neck = rad(16),
		LeftShoulder = rad(148, 0, 18),
		RightShoulder = rad(142, 0, -20),
		LeftElbow = rad(46),
		RightElbow = rad(52),
		LeftHip = rad(22),
		RightHip = rad(-12),
		LeftKnee = rad(-48),
		RightKnee = rad(-20),
	},
	lying = {
		LeftShoulder = rad(4, 0, -8),
		RightShoulder = rad(4, 0, 8),
		LeftElbow = rad(10),
		RightElbow = rad(10),
		LeftHip = rad(0, 0, -3),
		RightHip = rad(0, 0, 3),
		LeftAnkle = rad(-28),
		RightAnkle = rad(-28),
	},
	-- chapado na parede: só gira no plano, para poder ser achatado
	portrait = {
		Neck = rad(0, 0, 9),
		LeftShoulder = rad(0, 0, -72),
		RightShoulder = rad(0, 0, 104),
		LeftElbow = rad(0, 0, -34),
		RightElbow = rad(0, 0, 30),
		LeftHip = rad(0, 0, -14),
		RightHip = rad(0, 0, 9),
		LeftKnee = rad(0, 0, 8),
	},
	-- dobrado em volta dos joelhos
	folded = {
		Neck = rad(38),
		Waist = rad(-58),
		LeftShoulder = rad(76, 0, 12),
		RightShoulder = rad(76, 0, -12),
		LeftElbow = rad(64),
		RightElbow = rad(64),
		LeftHip = rad(116),
		RightHip = rad(116),
		LeftKnee = rad(-128),
		RightKnee = rad(-128),
	},
	-- levado pela mão esquerda, cabeça baixa
	led = {
		Neck = rad(24, 8, 0),
		Waist = rad(-5),
		LeftShoulder = rad(34, 0, -26),
		LeftElbow = rad(14),
		RightShoulder = rad(-4, 0, 5),
	},
	-- arrastado para cima por um braço
	yanked = {
		Neck = rad(-22, 14, 10),
		Waist = rad(12, 0, 8),
		LeftShoulder = rad(20, 0, -58),
		RightShoulder = rad(172, 0, -6),
		LeftElbow = rad(40),
		LeftHip = rad(-20, 0, -14),
		RightHip = rad(28, 0, 10),
		LeftKnee = rad(-34),
		RightKnee = rad(-62),
	},
} :: { [string]: Pose }

function Victim.blend(a: Pose, b: Pose, w: number): Pose
	if w <= 0 then
		return a
	elseif w >= 1 then
		return b
	end
	local out: Pose = {}
	for name, value in a do
		out[name] = value:Lerp(b[name] or CFrame.new(), w)
	end
	for name, value in b do
		if not a[name] then
			out[name] = CFrame.new():Lerp(value, w)
		end
	end
	return out
end

-- passo simples: `phase` em ciclos, `amount` 0..1
function Victim.walk(pose: Pose, phase: number, amount: number): Pose
	local out = table.clone(pose)
	local swing = math.sin(phase * math.pi * 2)
	local function add(name: string, value: CFrame)
		out[name] = (out[name] or CFrame.new()) * value
	end
	add("LeftHip", rad(28 * swing * amount))
	add("RightHip", rad(-28 * swing * amount))
	add("LeftKnee", rad(-30 * math.max(0, -swing) * amount))
	add("RightKnee", rad(-30 * math.max(0, swing) * amount))
	add("RightShoulder", rad(18 * swing * amount))
	return out
end

function Victim.new(character: Model, parent: Instance): any?
	local archivable = character.Archivable
	character.Archivable = true
	local copy = character:Clone()
	character.Archivable = archivable
	local root = copy and copy:FindFirstChild("HumanoidRootPart")
	if not copy or not root or not root:IsA("BasePart") then
		if copy then
			copy:Destroy()
		end
		return nil
	end
	copy.Name = "Vitima"
	for _, item in copy:GetDescendants() do
		if
			item:IsA("LuaSourceContainer")
			or item:IsA("Sound")
			or item:IsA("Animator")
			or item:IsA("ProximityPrompt")
			or item:IsA("Light")
			or item:IsA("ParticleEmitter")
			or item:IsA("Trail")
			or item:IsA("Beam")
			or item:IsA("BillboardGui")
		then
			item:Destroy()
		elseif item:IsA("Humanoid") then
			-- fica só pela roupa (Shirt/Pants precisam dele); não simula nada
			item.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			item.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
			item.EvaluateStateMachine = false
		elseif item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide, item.CanQuery, item.CanTouch = false, false, false
			item.LocalTransparencyModifier = 0
		elseif item:IsA("Decal") then
			item.LocalTransparencyModifier = 0
		end
	end
	local self: any = setmetatable({
		model = copy,
		character = character,
		root = root,
		order = {} :: { Limb },
		extras = {} :: { { part: BasePart, to: BasePart, offset: CFrame } },
		size = {} :: { [BasePart]: Vector3 },
		scaled = 1,
		flat = 0,
		alive = true,
	}, Victim)
	-- ordem pai → filho a partir da raiz
	local joints: { [Instance]: { Motor6D } } = {}
	for _, item in copy:GetDescendants() do
		if item:IsA("Motor6D") and item.Part0 and item.Part1 then
			local list = joints[item.Part0 :: Instance] or {}
			joints[item.Part0 :: Instance] = list
			table.insert(list, item)
		end
	end
	local queue: { BasePart }, placed = { root }, { [root] = true } :: { [BasePart]: boolean }
	local at = 1
	while queue[at] do
		local parentPart = queue[at]
		at += 1
		for _, joint in joints[parentPart] or {} do
			local part = joint.Part1 :: BasePart
			if not placed[part] then
				placed[part] = true
				table.insert(self.order, { part = part, joint = joint, name = joint.Name, parent = parentPart })
				table.insert(queue, part)
			end
		end
	end
	-- acessórios e cabelo seguem a peça mais próxima (normalmente a cabeça)
	for _, item in copy:GetDescendants() do
		if item:IsA("BasePart") then
			self.size[item] = item.Size
			if not placed[item] then
				local to: BasePart = root
				local weld = item:FindFirstChildWhichIsA("Weld")
				if weld and weld.Part0 and weld.Part1 then
					to = (if weld.Part0 == item then weld.Part1 else weld.Part0) :: BasePart
				elseif item:FindFirstAncestorWhichIsA("Accessory") then
					to = (copy:FindFirstChild("Head") or root) :: BasePart
				end
				table.insert(self.extras, { part = item, to = to, offset = to.CFrame:ToObjectSpace(item.CFrame) })
			end
		end
	end
	copy.Parent = parent
	return self
end

--[[ `root` = CFrame do HumanoidRootPart; `scale` encolhe tudo (gaveta); `flat` 0..1 achata no eixo Z (retrato). ]]
function Victim:pose(root: CFrame, pose: Pose, scale: number?, flat: number?)
	if not self.alive then
		return
	end
	local s, f = scale or 1, flat or 0
	if math.abs(s - self.scaled) > 0.01 or math.abs(f - self.flat) > 0.01 then
		self.scaled, self.flat = s, f
		local depth = 1 - 0.94 * f
		for part, size in self.size do
			if part.Parent then
				part.Size = (Vector3.new(size.X, size.Y, size.Z * depth) * s):Max(Vector3.new(0.02, 0.02, 0.02))
			end
		end
	end
	local squash = 1 - 0.94 * f
	local function placeIn(frame: CFrame): CFrame
		if s == 1 and f == 0 then
			return root * frame
		end
		local p = frame.Position
		return root * (CFrame.new(p.X * s, p.Y * s, p.Z * s * squash) * frame.Rotation)
	end
	-- em repouso, no espaço da raiz; escala e achatamento entram só na hora de colocar
	local frames: { [BasePart]: CFrame } = { [self.root] = CFrame.new() }
	for _, limb in self.order :: { Limb } do
		local turn = pose[limb.name]
		if not turn then
			for name, old in R6 do
				if old == limb.name then
					local value = pose[name]
					-- no R6 os motores têm eixos girados: leva o giro para o espaço deles
					turn = if value then limb.joint.C0.Rotation:Inverse() * value * limb.joint.C0.Rotation else nil
					break
				end
			end
		end
		local above = frames[limb.parent]
		frames[limb.part] = above * limb.joint.C0 * (turn or CFrame.new()) * limb.joint.C1:Inverse()
	end
	self.frames = frames
	local parts, targets = {}, {}
	for part, frame in frames do
		table.insert(parts, part)
		table.insert(targets, placeIn(frame))
	end
	for _, extra in self.extras do
		local base = frames[extra.to]
		if base then
			table.insert(parts, extra.part)
			table.insert(targets, placeIn(base * extra.offset))
		end
	end
	Workspace:BulkMoveTo(parts, targets, Enum.BulkMoveMode.FireCFrameChanged)
end

-- roupa em camadas é uma malha só, moldada ao corpo inteiro: presa ao tronco, esticaria atrás do braço que voa
function Victim:_dropLayers()
	if self.layersGone then
		return
	end
	self.layersGone = true
	for _, wrap in self.model:GetDescendants() do
		local part = if wrap:IsA("WrapLayer") then wrap.Parent else nil
		if part and part:IsA("BasePart") then
			for index = #self.extras, 1, -1 do
				if self.extras[index].part == part then
					table.remove(self.extras, index)
				end
			end
			self.size[part] = nil
			part:Destroy()
		end
	end
end

--[[ Arranca um membro ("LeftShoulder", "RightHip"...) inteiro, do encaixe para baixo. Devolve a peça solta (Shell), já com o vão nas duas pontas,
	ou nil se este corpo não tem esse encaixe. Precisa de ao menos uma pose antes. ]]
function Victim:detach(name: string, toss: Vector3, born: number, floor: number): any?
	local frames = self.frames
	if not self.alive or not frames then
		return nil
	end
	local first: Limb? = nil
	for _, limb in self.order :: { Limb } do
		if limb.name == name or limb.name == R6[name] then
			first = limb
			break
		end
	end
	if not first then
		return nil
	end
	self:_dropLayers()
	local top = first.part
	local taken: { [BasePart]: boolean } = { [top] = true }
	local order, extras = {}, {}
	for _, limb in self.order :: { Limb } do -- a ordem é pai -> filho
		if taken[limb.parent] or limb == first then
			taken[limb.part] = true
		else
			table.insert(order, limb)
		end
	end
	local parts, start = {}, top.CFrame
	local function give(part: BasePart, offset: CFrame)
		part.Size = self.size[part] -- de dentro do retrato ou da gaveta, volta ao tamanho de verdade
		part.LocalTransparencyModifier = 0
		self.size[part] = nil
		if self.colors then
			self.colors[part] = nil
		end
		table.insert(parts, { part = part, offset = offset })
	end
	local long = 0
	for part in taken do
		local offset = frames[top]:ToObjectSpace(frames[part])
		long = math.min(long, offset.Y)
		give(part, offset)
	end
	for _, extra in self.extras do
		if taken[extra.to] then
			give(extra.part, frames[top]:ToObjectSpace(frames[extra.to] * extra.offset))
		else
			table.insert(extras, extra)
		end
	end
	self.order, self.extras = order, extras
	local radius = math.clamp(math.min(top.Size.X, top.Size.Z) * 0.47, 0.2, 0.7)
	-- na peça: o vão fica na ponta de cima dela
	for _, item in Shell.socket(radius, self.model) do
		table.insert(parts, { part = item.part, offset = CFrame.new(0, top.Size.Y / 2, 0) * item.offset })
	end
	-- no corpo: na altura do encaixe, virado para fora
	local parent = first.parent
	local joint = first.joint.C0.Position
	local side = if string.find(name, "Shoulder")
		then Vector3.new(math.sign(joint.X) * parent.Size.X / 2, joint.Y, 0)
		else Vector3.new(joint.X, -parent.Size.Y / 2, 0)
	local face = if string.find(name, "Shoulder") then CFrame.new(side) * CFrame.Angles(0, 0, math.rad(90)) else CFrame.new(side)
	for _, item in Shell.socket(radius, self.model) do
		local full = item.part.Size
		self.size[item.part] = full
		item.part.Size = (Vector3.new(full.X, full.Y, full.Z * (1 - 0.94 * self.flat)) * self.scaled):Max(Vector3.new(0.02, 0.02, 0.02))
		item.part.LocalTransparencyModifier = self.faded or 0
		table.insert(self.extras, { part = item.part, to = parent, offset = face * item.offset })
	end
	-- centro da peça no meio do membro: gira como coisa oca, não como pêndulo
	local middle = CFrame.new(0, long / 2, 0)
	for _, item in parts do
		item.offset = middle:Inverse() * item.offset
	end
	self.pieces = self.pieces or {}
	local piece = Shell.new(parts, start * middle, toss, born, floor, math.min(top.Size.X, top.Size.Z), #self.pieces + 1)
	table.insert(self.pieces, piece)
	return piece
end

function Victim:tint(color: Color3, amount: number)
	if not self.colors then
		self.colors = {}
		for part in self.size do
			self.colors[part] = part.Color
		end
		-- textura de roupa não aceita tinta: guarda e o corpo vira silhueta fotográfica
		self.clothes = {}
		for _, item in self.model:GetDescendants() do
			if item:IsA("Clothing") or item:IsA("ShirtGraphic") then
				table.insert(self.clothes, { item = item, parent = item.Parent })
				item.Parent = nil
			end
		end
	end
	for part, base in self.colors do
		part.Color = (base :: Color3):Lerp(color, amount)
	end
end

-- de volta às cores e às roupas da pessoa, de uma vez: nunca há um instante de corpo sem roupa
function Victim:untint()
	for part, base in self.colors or {} do
		part.Color = base
	end
	for _, entry in self.clothes or {} do
		entry.item.Parent = entry.parent
	end
	self.colors, self.clothes = nil, nil
end

function Victim:fade(transparency: number)
	self.faded = transparency
	for part in self.size do
		part.LocalTransparencyModifier = transparency
		for _, face in part:GetChildren() do -- rosto clássico e estampas não seguem a peça sozinhos
			if face:IsA("Decal") then
				face.LocalTransparencyModifier = transparency
			end
		end
	end
end

function Victim:headAt(): Vector3
	local head = self.model:FindFirstChild("Head")
	return if head then (head :: BasePart).Position else self.root.Position + Vector3.new(0, 1.5, 0)
end

-- `keep`: deixa a cópia no mundo (o retrato na parede)
function Victim:destroy(keep: boolean?)
	if not self.alive then
		return
	end
	self.alive = false
	if not keep and self.pieces then
		-- ficam só os membros no chão; as roupas da cópia continuam valendo para eles
		for part in self.size do
			part:Destroy()
		end
	elseif not keep then
		self.model:Destroy()
	end
end

return Victim
