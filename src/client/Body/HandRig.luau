--!strict
--[[
	HandRig — um braço articulado feito de peças: manga, punho, palma, polegar e quatro dedos de três falanges.
	Tudo é calculado como mão DIREITA e espelhado para a esquerda no fim; assim existe uma anatomia só.

	Espaço da mão: origem no pulso, dedos para -Z, dorso para +Y, polegar para -X.
	O mesmo esqueleto serve às mãos do jogador e à mão pálida do Acompanhante (outras proporções).
]]
local HandRig = {} :: any
HandRig.__index = HandRig

export type Finger = { base: Vector3, lengths: { number }, width: number, yaw: number }
export type Spec = {
	fingers: { Finger }, -- polegar, indicador, médio, anelar, mínimo
	palm: Vector3,
	wrist: number, -- diâmetro
	sleeve: number, -- diâmetro da manga no punho
	upper: number, -- comprimento do braço
	fore: number, -- comprimento do antebraço
	bare: number, -- quanto de pele aparece antes da manga
	knuckle: number, -- quanto a junta é mais grossa que a falange
	nail: number, -- comprimento da unha
}
export type Look = { skin: Color3, nail: Color3, sleeve: Color3, cuff: Color3, watch: boolean? }
export type Pose = {
	hand: CFrame, -- no espaço em que a mão é desenhada (câmera), sempre como se fosse a direita
	shoulder: Vector3,
	pole: Vector3, -- para que lado o cotovelo aponta
	curl: { number }, -- 5 valores 0..1
	joints: Vector3?, -- peso de cada junta (base, meio, ponta) no fechamento
	thumbIn: number, -- 0 polegar solto ao lado, 1 atravessado na palma
	spread: number, -- 0..1 dedos abertos
}

local CURL = Vector3.new(85, 100, 62) -- graus de cada junta com o dedo todo fechado
local THUMB_CURL = Vector3.new(24, 42, 55)
local DEFAULT_JOINTS = Vector3.one
local SIDEWAYS = CFrame.Angles(0, math.rad(90), 0) -- cilindro do Roblox corre no eixo X

HandRig.Human = {
	fingers = {
		{ base = Vector3.new(-0.115, -0.03, -0.09), lengths = { 0.15, 0.11, 0.085 }, width = 0.088, yaw = 0 },
		{ base = Vector3.new(-0.108, 0, -0.335), lengths = { 0.14, 0.09, 0.07 }, width = 0.073, yaw = 5 },
		{ base = Vector3.new(-0.036, 0.009, -0.35), lengths = { 0.155, 0.1, 0.075 }, width = 0.076, yaw = 1 },
		{ base = Vector3.new(0.037, 0.004, -0.34), lengths = { 0.145, 0.093, 0.072 }, width = 0.072, yaw = -3 },
		{ base = Vector3.new(0.102, -0.01, -0.312), lengths = { 0.112, 0.072, 0.062 }, width = 0.063, yaw = -8 },
	},
	palm = Vector3.new(0.27, 0.095, 0.3),
	wrist = 0.19,
	sleeve = 0.31,
	upper = 1.2,
	fore = 1.12,
	bare = 0.16,
	knuckle = 1.12,
	nail = 0.045,
} :: Spec

-- Comprida demais, fina demais, articulações salientes: uma mão que cresceu procurando outra
HandRig.Pale = {
	fingers = {
		{ base = Vector3.new(-0.1, -0.03, -0.12), lengths = { 0.22, 0.2, 0.17 }, width = 0.066, yaw = 0 },
		{ base = Vector3.new(-0.092, 0, -0.42), lengths = { 0.27, 0.2, 0.15 }, width = 0.058, yaw = 5 },
		{ base = Vector3.new(-0.031, 0.008, -0.44), lengths = { 0.3, 0.225, 0.16 }, width = 0.059, yaw = 1 },
		{ base = Vector3.new(0.031, 0.004, -0.43), lengths = { 0.285, 0.215, 0.155 }, width = 0.056, yaw = -3 },
		{ base = Vector3.new(0.088, -0.01, -0.39), lengths = { 0.23, 0.17, 0.135 }, width = 0.05, yaw = -8 },
	},
	palm = Vector3.new(0.225, 0.075, 0.39),
	wrist = 0.125,
	sleeve = 0.4,
	upper = 2.4,
	fore = 2.2,
	bare = 0.62,
	knuckle = 1.38,
	nail = 0.085,
} :: Spec

local function piece(name: string, shape: Enum.PartType, size: Vector3, color: Color3, material: Enum.Material): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = shape
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Massless = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Material = material
	part.Color = color
	part.Size = size
	return part
end

-- Espelho no plano YZ: x troca de sinal e a rotação vira M·R·M
function HandRig.mirror(cf: CFrame): CFrame
	local x, y, z, a, b, c, d, e, f, g, h, i = cf:GetComponents()
	return CFrame.new(-x, y, z, a, -b, -c, -d, e, f, -g, h, i)
end

-- Cotovelo por dois ossos: devolve o ponto do cotovelo e um ombro ajustado para o braço nunca esticar demais. Função pura.
function HandRig.elbow(shoulder: Vector3, wrist: Vector3, upper: number, fore: number, pole: Vector3): (Vector3, Vector3)
	local line = wrist - shoulder
	local reach = (upper + fore) * 0.985
	if line.Magnitude > reach then
		shoulder = wrist - line.Unit * reach
		line = wrist - shoulder
	end
	local distance = math.max(line.Magnitude, math.abs(upper - fore) + 0.01, 0.05)
	local axis = if line.Magnitude > 1e-4 then line.Unit else Vector3.zAxis * -1
	local along = (upper * upper - fore * fore + distance * distance) / (2 * distance)
	local height = math.sqrt(math.max(0, upper * upper - along * along))
	local side = pole - axis * pole:Dot(axis)
	side = if side.Magnitude > 1e-4 then side.Unit else Vector3.yAxis * -1
	return shoulder + axis * along + side * height, shoulder
end

local function between(a: Vector3, b: Vector3): CFrame
	local direction = b - a
	if direction.Magnitude < 1e-4 then
		return CFrame.new(a)
	end
	local up = if math.abs(direction.Unit.Y) > 0.97 then Vector3.xAxis else Vector3.yAxis
	return CFrame.lookAt((a + b) / 2, b, up)
end

function HandRig.new(spec: Spec, look: Look, left: boolean, parent: Instance): any
	local self: any = setmetatable({ spec = spec, left = left, parts = {}, _skin = {}, _sleeve = {}, _index = 0 }, HandRig)
	local model = Instance.new("Model")
	model.Name = if left then "BracoEsquerdo" else "BracoDireito"
	self.model = model
	local skinMaterial = Enum.Material.SmoothPlastic
	local function add(name: string, shape: Enum.PartType, size: Vector3, color: Color3, material: Enum.Material, list: { Part }?): Part
		local part = piece(name, shape, size, color, material)
		part.Parent = model
		table.insert(self.parts, part)
		if list then
			table.insert(list, part)
		end
		return part
	end
	local skin, sleeve = self._skin, self._sleeve
	-- a ordem de criação aqui é a mesma ordem de escrita em solve()
	local palm = spec.palm
	add("Palma", Enum.PartType.Block, palm, look.skin, skinMaterial, skin)
	add("DorsoCurvo", Enum.PartType.Cylinder, Vector3.new(palm.Z * 0.96, palm.Y * 1.5, palm.Y * 1.5), look.skin, skinMaterial, skin)
	add("Tenar", Enum.PartType.Ball, Vector3.one * palm.Y * 1.55, look.skin, skinMaterial, skin)
	add("Hipotenar", Enum.PartType.Ball, Vector3.one * palm.Y * 1.35, look.skin, skinMaterial, skin)
	for index, finger in spec.fingers do
		local names = { "Polegar", "Indicador", "Medio", "Anelar", "Minimo" }
		for segment = 1, 3 do
			local width = finger.width * (1 - 0.09 * (segment - 1))
			local knuckle = Vector3.one * width * spec.knuckle
			add(names[index] .. "Junta" .. segment, Enum.PartType.Ball, knuckle, look.skin, skinMaterial, skin)
			add(
				names[index] .. segment,
				Enum.PartType.Cylinder,
				Vector3.new(finger.lengths[segment], width, width),
				look.skin,
				skinMaterial,
				skin
			)
		end
		add(names[index] .. "Ponta", Enum.PartType.Ball, Vector3.one * finger.width * 0.82, look.skin, skinMaterial, skin)
		add("Unha" .. index, Enum.PartType.Block, Vector3.new(finger.width * 0.56, 0.012, spec.nail), look.nail, skinMaterial)
	end
	add("Pulso", Enum.PartType.Cylinder, Vector3.new(spec.bare + 0.12, spec.wrist, spec.wrist), look.skin, skinMaterial, skin)
	add("Punho", Enum.PartType.Cylinder, Vector3.new(0.13, spec.sleeve * 1.08, spec.sleeve * 1.08), look.cuff, Enum.Material.Fabric)
	add("Botao", Enum.PartType.Cylinder, Vector3.new(0.02, 0.05, 0.05), look.nail, skinMaterial)
	add("Manga1", Enum.PartType.Cylinder, Vector3.one, look.sleeve, Enum.Material.Fabric, sleeve)
	add("Manga2", Enum.PartType.Cylinder, Vector3.one, look.sleeve, Enum.Material.Fabric, sleeve)
	add("Cotovelo", Enum.PartType.Ball, Vector3.one * spec.sleeve * 1.28, look.sleeve, Enum.Material.Fabric, sleeve)
	add(
		"Manga3",
		Enum.PartType.Cylinder,
		Vector3.new(spec.upper, spec.sleeve * 1.3, spec.sleeve * 1.3),
		look.sleeve,
		Enum.Material.Fabric,
		sleeve
	)
	if look.watch then
		add(
			"Pulseira",
			Enum.PartType.Cylinder,
			Vector3.new(0.07, spec.wrist * 1.1, spec.wrist * 1.1),
			Color3.fromRGB(28, 27, 25),
			Enum.Material.Rubber
		)
		add("Mostrador", Enum.PartType.Block, Vector3.new(0.12, 0.03, 0.1), Color3.fromRGB(92, 104, 88), Enum.Material.SmoothPlastic)
	end
	local fore = spec.fore - spec.bare
	self._sleeveLengths = { fore * 0.5, fore * 0.5 }
	self.parts[#self.parts - (if look.watch then 5 else 3)].Size = Vector3.new(fore * 0.5, spec.sleeve, spec.sleeve)
	self.parts[#self.parts - (if look.watch then 4 else 2)].Size = Vector3.new(fore * 0.5, spec.sleeve * 1.16, spec.sleeve * 1.16)
	self._watch = look.watch == true
	model.Parent = parent
	return self
end

function HandRig:recolor(skinColor: Color3, sleeveColor: Color3)
	for _, part in self._skin do
		part.Color = skinColor
	end
	for _, part in self._sleeve do
		part.Color = sleeveColor
	end
end

-- Escreve a pose em `cframes` (paralelo a `parts`), já no mundo: space é a câmera.
function HandRig:solve(space: CFrame, pose: Pose, parts: { BasePart }, cframes: { CFrame })
	local spec = self.spec
	local left = self.left
	local list = self.parts
	local cursor = 0
	local function put(cf: CFrame)
		cursor += 1
		table.insert(parts, list[cursor])
		table.insert(cframes, space * (if left then HandRig.mirror(cf) else cf))
	end
	local hand = pose.hand
	local palm = spec.palm
	local joints = pose.joints or DEFAULT_JOINTS
	put(hand * CFrame.new(0, 0, -palm.Z / 2 - 0.03))
	put(hand * CFrame.new(0, 0, -palm.Z / 2 - 0.03) * SIDEWAYS)
	put(hand * CFrame.new(-palm.X * 0.36, -palm.Y * 0.28, -palm.Z * 0.34))
	put(hand * CFrame.new(palm.X * 0.36, -palm.Y * 0.22, -palm.Z * 0.36))
	for index, finger in spec.fingers do
		local curl = math.clamp(pose.curl[index], -0.15, 1.1)
		local cf, bend
		if index == 1 then
			local inward = math.clamp(pose.thumbIn, 0, 1)
			local yaw = 46 + (4 - 46) * inward
			local pitch = -12 + (-58 + 12) * inward
			cf = hand
				* CFrame.new(finger.base)
				* CFrame.Angles(0, math.rad(yaw), 0)
				* CFrame.Angles(math.rad(pitch), 0, 0)
				* CFrame.Angles(0, 0, math.rad(55))
			bend = THUMB_CURL
		else
			cf = hand
				* CFrame.new(finger.base)
				* CFrame.Angles(0, math.rad(finger.yaw * (0.35 + pose.spread * 1.6) * (1 - math.max(curl, 0) * 0.7)), 0)
			bend = CURL
		end
		local angles = { bend.X * joints.X, bend.Y * joints.Y, bend.Z * joints.Z }
		for segment = 1, 3 do
			cf *= CFrame.Angles(math.rad(-angles[segment] * curl), 0, 0)
			local length = finger.lengths[segment]
			put(cf)
			put(cf * CFrame.new(0, 0, -length / 2) * SIDEWAYS)
			cf *= CFrame.new(0, 0, -length)
		end
		put(cf)
		put(cf * CFrame.new(0, finger.width * 0.4, spec.nail * 0.35))
	end

	local wrist = hand.Position
	local elbow, shoulder = HandRig.elbow(pose.shoulder, wrist, spec.upper, spec.fore, pose.pole)
	local fore = between(elbow, wrist) -- -Z aponta para a mão
	local direction = fore.LookVector
	local function onFore(fromWrist: number): CFrame
		return fore.Rotation + (wrist - direction * fromWrist)
	end
	put(onFore(spec.bare / 2) * SIDEWAYS)
	put(onFore(spec.bare + 0.06) * SIDEWAYS)
	put(onFore(spec.bare + 0.06) * CFrame.new(0, spec.sleeve * 0.55, 0) * CFrame.Angles(0, 0, math.rad(90)))
	local lengths = self._sleeveLengths
	put(onFore(spec.bare + lengths[1] / 2) * SIDEWAYS)
	put(onFore(spec.bare + lengths[1] + lengths[2] / 2) * SIDEWAYS)
	put(CFrame.new(elbow))
	put(between(shoulder, elbow) * SIDEWAYS)
	if self._watch then
		put(onFore(spec.bare * 0.72) * SIDEWAYS)
		put(onFore(spec.bare * 0.72) * CFrame.new(0, spec.wrist * 0.57, 0))
	end
end

function HandRig:setVisible(visible: boolean)
	for _, part in self.parts do
		part.LocalTransparencyModifier = if visible then 0 else 1
	end
end

function HandRig:destroy()
	self.model:Destroy()
end

return HandRig
