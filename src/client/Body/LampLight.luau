--!strict
--[[
	LampLight — a luz que sai de um aparelho na mão. Serve ao jogador local (sai perto dos olhos, com atraso de pulso)
	e aos colegas (sai da lente). Facho = miolo forte + coroa larga e fraca, para a borda morrer aos poucos.
]]
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Progress = require(Shared.Config.Progress)
local Spring = require(script.Parent.Spring)

local LampLight = {} :: any
LampLight.__index = LampLight

export type Frame = {
	kind: string, -- "beam" | "flood" | "lantern" | "dark"
	eye: CFrame,
	lens: CFrame,
	lensPart: BasePart?,
	battery: number,
	lamp: string?, -- cosmético da cor do facho
	quality: string,
}
type Beam = { angle: number, range: number, brightness: number, haloAngle: number, haloRange: number, halo: number, glow: number }

local BEAMS: { [string]: Beam } = {
	beam = { angle = 44, range = 60, brightness = 3.1, haloAngle = 84, haloRange = 30, halo = 0.6, glow = 0.22 },
	flood = { angle = 92, range = 52, brightness = 2.9, haloAngle = 130, haloRange = 34, halo = 0.7, glow = 0.35 },
	lantern = { angle = 0, range = 0, brightness = 0, haloAngle = 0, haloRange = 0, halo = 0, glow = 1.7 },
	dark = { angle = 0, range = 0, brightness = 0, haloAngle = 0, haloRange = 0, halo = 0, glow = 0 },
}
local GLOW_RANGE = 9
local LANTERN_RANGE = 27
local EYE_OFFSET = Vector3.new(0.34, -0.36, -0.15) -- perto da mão, mas dentro do raio do corpo: não atravessa parede
local AIM_AT = 26 -- studs à frente em que o facho cruza o centro da visão
local WEAK_BATTERY = 0.15
local OLD_BATTERY = 0.35 -- daqui para baixo a luz amarela e enfraquece
local LIT_NEON = 0.35 -- quanto da cor vira branco na lente acesa

function LampLight.lampColor(id: string?): Color3
	local cosmetic = Progress.Cosmetics[id or "lamp_padrao"] or Progress.Cosmetics.lamp_padrao
	return Color3.fromRGB(cosmetic.color[1], cosmetic.color[2], cosmetic.color[3])
end

-- Brilho relativo pela carga: firme, depois cansa, depois falha em soluços. Função pura.
function LampLight.power(battery: number, now: number): number
	if battery <= 0 then
		return 0
	end
	local base = if battery < OLD_BATTERY then 0.55 + 0.45 * battery / OLD_BATTERY else 1
	if battery >= WEAK_BATTERY then
		return base
	end
	local weak = 1 - battery / WEAK_BATTERY
	local slow = math.noise(now * 2.3, 11.5) -- quando falha
	local fast = math.noise(now * 21, 4.2) -- como falha
	local dip = if slow > 0.18 - 0.2 * weak then 0.45 + 0.55 * math.abs(fast) * 2 else 1
	return base * math.clamp(dip + fast * 0.12 * weak, 0.05, 1)
end

function LampLight.new(parent: Instance, isLocal: boolean): any
	local part = Instance.new("Part")
	part.Name = "Facho"
	part.Size = Vector3.one * 0.1
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	local function spot(name: string): SpotLight
		local light = Instance.new("SpotLight")
		light.Name = name
		light.Face = Enum.NormalId.Front
		light.Enabled = false
		light.Parent = part
		return light
	end
	local self = setmetatable({
		part = part,
		isLocal = isLocal,
		core = spot("Miolo"),
		halo = spot("Coroa"),
		glow = Instance.new("PointLight"),
		_pitch = Spring.new(0, 3.1, 0.68),
		_yaw = Spring.new(0, 3.1, 0.68),
		_last = nil :: CFrame?,
		_lens = nil :: BasePart?,
	}, LampLight) :: any
	self.glow.Name = "Clarao"
	self.glow.Enabled = false
	self.glow.Shadows = false
	self.glow.Parent = part
	part.Parent = parent
	return self
end

local lensMemory: { [BasePart]: { material: Enum.Material, color: Color3, transparency: number } } = setmetatable({}, { __mode = "k" }) :: any
local function lightLens(lens: BasePart?, color: Color3?)
	if not lens then
		return
	end
	local memory = lensMemory[lens]
	if not memory then
		memory = { material = lens.Material, color = lens.Color, transparency = lens.Transparency }
		lensMemory[lens] = memory
	end
	lens.Material = if color then Enum.Material.Neon else memory.material
	lens.Color = color or memory.color
	lens.Transparency = if color then 0 else memory.transparency
end

function LampLight:update(dt: number, frame: Frame?)
	local lens = if frame then frame.lensPart else nil
	if self._lens and self._lens ~= lens then
		lightLens(self._lens, nil)
	end
	self._lens = lens
	local beam = frame and BEAMS[frame.kind]
	if not frame or not beam then
		self.core.Enabled = false
		self.halo.Enabled = false
		self.glow.Enabled = false
		self._last = nil
		return
	end
	local power = LampLight.power(frame.battery, os.clock())
	local color = LampLight.lampColor(frame.lamp)
	if frame.battery < OLD_BATTERY then
		color = color:Lerp(Color3.fromRGB(255, 176, 96), 0.45 * (1 - frame.battery / OLD_BATTERY))
	end
	lightLens(lens, if power > 0 then color:Lerp(Color3.new(1, 1, 1), LIT_NEON):Lerp(Color3.new(0.2, 0.15, 0.1), 1 - power) else nil)

	if self.isLocal then
		-- o pulso atrasa meio passo atrás dos olhos
		local eye = frame.eye
		local last = self._last or eye
		self._last = eye
		local pitch, yaw = last:ToObjectSpace(eye):ToOrientation()
		self._pitch.position -= pitch
		self._yaw.position -= yaw
		local lagPitch = math.clamp(self._pitch:step(dt), -0.3, 0.3)
		local lagYaw = math.clamp(self._yaw:step(dt), -0.4, 0.4)
		local origin = eye:PointToWorldSpace(EYE_OFFSET)
		local aim = (eye * CFrame.fromOrientation(lagPitch, lagYaw, 0)):PointToWorldSpace(Vector3.new(0, 0, -AIM_AT))
		self.part.CFrame = if frame.kind == "lantern" then CFrame.new(frame.lens.Position) else CFrame.lookAt(origin, aim)
	else
		self.part.CFrame = frame.lens
	end

	local isBeam = beam.brightness > 0
	self.core.Enabled = isBeam and power > 0
	self.halo.Enabled = isBeam and power > 0
	if isBeam then
		self.core.Angle = beam.angle
		self.core.Range = beam.range
		self.core.Brightness = beam.brightness * power
		self.core.Color = color
		self.core.Shadows = frame.quality ~= "low" and (self.isLocal or self.shadows == true)
		self.halo.Angle = beam.haloAngle
		self.halo.Range = beam.haloRange
		self.halo.Brightness = beam.halo * power
		self.halo.Color = color
		self.halo.Shadows = false
	end
	self.glow.Enabled = beam.glow > 0 and power > 0
	self.glow.Range = if frame.kind == "lantern" then LANTERN_RANGE else GLOW_RANGE
	self.glow.Brightness = beam.glow * power
	self.glow.Color = color
	self.glow.Shadows = frame.kind == "lantern" and self.isLocal and frame.quality == "high"
end

function LampLight:destroy()
	lightLens(self._lens, nil)
	self.part:Destroy()
end

return LampLight
