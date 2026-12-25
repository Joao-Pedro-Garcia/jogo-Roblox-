--!strict
--[[
	Fx — partículas e detritos curtos. Um conjunto fixo de emissores é reaproveitado; nada é criado durante o jogo.
	Texturas: só as embutidas de docs/EMBUTIDOS.md. Papel e vidro são peças de verdade (poucas), porque partícula
	quadrada de frente para a câmera não convence de perto.
	data: scale (tamanho), seconds (efeitos contínuos), color, count.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local C = require(script.Parent.Parent.Registry)
local Quality = require(script.Parent.Parent.Senses.Quality)
local Screen = require(script.Parent.Parent.Senses.Screen)

local TEXTURE = "rbxasset://textures/particles/"
local SMOKE = TEXTURE .. "smoke_main.dds"
local SPARK = TEXTURE .. "sparkles_main.dds"
local EMBER = TEXTURE .. "fire_sparks_main.dds"
local WAVE = TEXTURE .. "explosion01_shockwave_main.dds"
local DOT = "rbxasset://textures/smallWhiteCircle.png"

local AMOUNT = { low = 0.35, medium = 0.7, high = 1 } :: { [string]: number }
local DEBRIS_LIMIT = { low = 10, medium = 20, high = 34 } :: { [string]: number }
local SLOTS = 3 -- efeitos simultâneos do mesmo emissor antes de reaproveitar o mais antigo
local RANGE = 140
local FLASH_RANGE = 70
local GRAVITY = 32 -- queda dos detritos e das gotas; abaixo da gravidade do mundo para dar tempo de ver
local SHEET_FALL = 3.4 -- velocidade terminal de uma folha

type Curve = { { number } }
type Recipe = {
	texture: string,
	count: number, -- partículas por disparo
	rate: number?, -- por segundo, se houver `seconds`
	life: { number },
	size: Curve,
	alpha: Curve,
	speed: { number },
	spread: number,
	color: Color3,
	glow: number?, -- 0 = recebe a luz da cena; 1 = brilha sozinho
	gravity: number?,
	drag: number?,
	spin: number?,
	stretch: boolean?,
	tinted: boolean?, -- aceita data.color
}

local RECIPES: { [string]: { Recipe } } = {
	dust = {
		{
			texture = SMOKE,
			count = 9,
			rate = 7,
			life = { 1.8, 3.4 },
			size = { { 0, 0.5 }, { 1, 2.4 } },
			alpha = { { 0, 1 }, { 0.2, 0.84 }, { 1, 1 } },
			speed = { 0.4, 1.6 },
			spread = 70,
			color = Color3.fromRGB(176, 166, 146),
			gravity = -1.1,
			drag = 1.2,
			spin = 25,
		},
		{ -- grãos que se veem cair
			texture = DOT,
			count = 12,
			rate = 10,
			life = { 0.9, 1.7 },
			size = { { 0, 0.05 }, { 1, 0.03 } },
			alpha = { { 0, 0.35 }, { 0.8, 0.5 }, { 1, 1 } },
			speed = { 0.2, 1.4 },
			spread = 180,
			color = Color3.fromRGB(190, 180, 160),
			gravity = -7,
		},
	},
	sparks = {
		{
			texture = EMBER,
			count = 14,
			rate = 24,
			life = { 0.25, 0.7 },
			size = { { 0, 0.22 }, { 1, 0.04 } },
			alpha = { { 0, 0 }, { 0.7, 0.2 }, { 1, 1 } },
			speed = { 6, 15 },
			spread = 55,
			color = Color3.fromRGB(255, 206, 128),
			glow = 1,
			gravity = -GRAVITY,
			stretch = true,
		},
	},
	steam = {
		{
			texture = SMOKE,
			count = 14,
			rate = 22,
			life = { 0.7, 1.5 },
			size = { { 0, 0.35 }, { 1, 3 } },
			alpha = { { 0, 0.55 }, { 0.4, 0.8 }, { 1, 1 } },
			speed = { 6, 10 },
			spread = 12,
			color = Color3.fromRGB(222, 226, 224),
			gravity = 3,
			drag = 2.4,
			spin = 60,
		},
	},
	smoke = {
		{
			texture = SMOKE,
			count = 10,
			rate = 9,
			life = { 1.8, 3.2 },
			size = { { 0, 0.7 }, { 1, 3.6 } },
			alpha = { { 0, 1 }, { 0.15, 0.66 }, { 1, 1 } },
			speed = { 0.8, 2.2 },
			spread = 24,
			color = Color3.fromRGB(70, 68, 66),
			gravity = 1.4,
			drag = 0.8,
			spin = 35,
			tinted = true,
		},
	},
	flare = {
		{
			texture = EMBER,
			count = 8,
			rate = 26,
			life = { 0.3, 0.7 },
			size = { { 0, 0.16 }, { 1, 0.03 } },
			alpha = { { 0, 0 }, { 1, 1 } },
			speed = { 3, 8 },
			spread = 38,
			color = Color3.fromRGB(255, 118, 84),
			glow = 1,
			gravity = -14,
		},
		{
			texture = SMOKE,
			count = 3,
			rate = 7,
			life = { 1.4, 2.6 },
			size = { { 0, 0.3 }, { 1, 2.4 } },
			alpha = { { 0, 0.75 }, { 1, 1 } },
			speed = { 1.2, 2.4 },
			spread = 16,
			color = Color3.fromRGB(188, 118, 110),
			gravity = 1.6,
			spin = 40,
		},
	},
	ink = {
		{
			texture = SMOKE,
			count = 9,
			rate = 10,
			life = { 0.8, 1.6 },
			size = { { 0, 0.2 }, { 1, 1.3 } },
			alpha = { { 0, 0.25 }, { 1, 1 } },
			speed = { 0.6, 2 },
			spread = 90,
			color = Color3.fromRGB(16, 15, 20),
			gravity = -1.5,
			drag = 1.5,
			spin = 50,
		},
		{
			texture = DOT,
			count = 9,
			life = { 0.4, 0.8 },
			size = { { 0, 0.11 }, { 1, 0.05 } },
			alpha = { { 0, 0 }, { 0.8, 0 }, { 1, 1 } },
			speed = { 2, 5 },
			spread = 60,
			color = Color3.fromRGB(14, 13, 18),
			gravity = -GRAVITY,
		},
	},
	shock = {
		{
			texture = WAVE,
			count = 1,
			life = { 0.45, 0.45 },
			size = { { 0, 0.5 }, { 1, 11 } },
			alpha = { { 0, 0.72 }, { 1, 1 } },
			speed = { 0, 0 },
			spread = 0,
			color = Color3.fromRGB(206, 210, 206),
			tinted = true,
		},
	},
	lightBurst = {
		{
			texture = SPARK,
			count = 12,
			life = { 0.2, 0.55 },
			size = { { 0, 0.3 }, { 1, 0.05 } },
			alpha = { { 0, 0 }, { 1, 1 } },
			speed = { 5, 12 },
			spread = 80,
			color = Color3.fromRGB(255, 236, 198),
			glow = 1,
			gravity = -GRAVITY,
			tinted = true,
		},
		{
			texture = SMOKE,
			count = 2,
			life = { 1.2, 2 },
			size = { { 0, 0.4 }, { 1, 1.6 } },
			alpha = { { 0, 0.78 }, { 1, 1 } },
			speed = { 0.3, 0.8 },
			spread = 40,
			color = Color3.fromRGB(150, 148, 142),
			spin = 30,
		},
	},
	drip = {
		{
			texture = DOT,
			count = 1,
			life = { 0.9, 0.9 },
			size = { { 0, 0.02 }, { 0.12, 0.1 }, { 1, 0.1 } },
			alpha = { { 0, 0.2 }, { 1, 0.3 } },
			speed = { 0, 0 },
			spread = 0,
			color = Color3.fromRGB(150, 164, 166),
			gravity = -GRAVITY,
			stretch = true,
		},
	},
}
-- respingo da gota, disparado no piso quando ela chega
RECIPES._splash = {
	{
		texture = DOT,
		count = 5,
		life = { 0.18, 0.32 },
		size = { { 0, 0.05 }, { 1, 0.02 } },
		alpha = { { 0, 0.3 }, { 1, 1 } },
		speed = { 2, 4 },
		spread = 65,
		color = Color3.fromRGB(150, 164, 166),
		gravity = -GRAVITY,
	},
}

type Slot = { part: Part, emitters: { ParticleEmitter }, till: number, usedAt: number }
type Debris = {
	part: Part,
	velocity: Vector3,
	floor: number,
	sheet: boolean,
	phase: number,
	spin: Vector3,
	landed: number?,
	life: number,
}

local Fx = {} :: any

local folder: Instance
local pools: { [string]: { Slot } } = {}
local debris: { Debris } = {}
local spare: { Part } = {}
local glowPart: Part
local glow: PointLight
local glowState = { level = 0, seconds = 1, brightness = 0 }
local rayParams = RaycastParams.new()

local function hiddenPart(name: string): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.new(0.2, 0.2, 0.2)
	return part
end

local function curve(points: Curve, scale: number): NumberSequence
	local keys = {}
	for _, point in points do
		table.insert(keys, NumberSequenceKeypoint.new(point[1], point[2] * scale))
	end
	return NumberSequence.new(keys)
end

local function newSlot(kind: string): Slot
	local part = hiddenPart("Efeito_" .. kind)
	local emitters = {}
	for _, recipe in RECIPES[kind] do
		local e = Instance.new("ParticleEmitter")
		e.Enabled = false
		e.Texture = recipe.texture
		e.Rate = recipe.rate or 0
		e.Lifetime = NumberRange.new(recipe.life[1], recipe.life[2])
		e.Size = curve(recipe.size, 1)
		e.Transparency = curve(recipe.alpha, 1)
		e.Speed = NumberRange.new(recipe.speed[1], recipe.speed[2])
		e.SpreadAngle = Vector2.new(recipe.spread, recipe.spread)
		e.Color = ColorSequence.new(recipe.color)
		e.LightEmission = recipe.glow or 0
		-- fumaça que não recebe a luz da cena acende sozinha no escuro e entrega o truque
		e.LightInfluence = if recipe.glow then 0 else 1
		e.Acceleration = Vector3.new(0, recipe.gravity or 0, 0)
		e.Drag = recipe.drag or 0
		e.RotSpeed = NumberRange.new(-(recipe.spin or 0), recipe.spin or 0)
		e.Rotation = if recipe.spin then NumberRange.new(0, 360) else NumberRange.new(0)
		if recipe.stretch then
			e.Orientation = Enum.ParticleOrientation.VelocityParallel
			e.Squash = NumberSequence.new(1.2)
		end
		e.EmissionDirection = Enum.NormalId.Front -- a frente do CFrame é a direção do jato
		e.Parent = part
		table.insert(emitters, e)
	end
	part.Parent = folder
	return { part = part, emitters = emitters, till = 0, usedAt = 0 }
end

local function takeSlot(kind: string): Slot
	local pool = pools[kind]
	if not pool then
		pool = {}
		pools[kind] = pool
	end
	local now = os.clock()
	local oldest: Slot? = nil
	for _, slot in pool do
		if slot.till <= now and now - slot.usedAt > 1.5 then
			return slot
		end
		if not oldest or slot.usedAt < oldest.usedAt then
			oldest = slot
		end
	end
	if #pool < SLOTS or not oldest then
		local slot = newSlot(kind)
		table.insert(pool, slot)
		return slot
	end
	return oldest
end

local function burst(kind: string, where: CFrame, data: { [string]: any }): Slot
	local slot = takeSlot(kind)
	local amount = AMOUNT[Quality.level()] or 1
	local scale = if type(data.scale) == "number" then math.clamp(data.scale, 0.2, 4) else 1
	local seconds = if type(data.seconds) == "number" then math.clamp(data.seconds, 0, 120) else 0
	slot.part.CFrame = where
	slot.usedAt = os.clock()
	slot.till = slot.usedAt + seconds
	for index, recipe in RECIPES[kind] do
		local emitter = slot.emitters[index]
		emitter.Size = curve(recipe.size, scale)
		if recipe.tinted then
			emitter.Color = ColorSequence.new(if typeof(data.color) == "Color3" then data.color else recipe.color)
		end
		local count = if type(data.count) == "number" then data.count else recipe.count
		emitter:Emit(math.max(1, math.round(count * amount)))
		emitter.Rate = (recipe.rate or 0) * amount
		emitter.Enabled = seconds > 0 and recipe.rate ~= nil
	end
	return slot
end

-- ===== detritos (folhas e cacos) =====

local function floorBelow(position: Vector3): number
	local characters: { Instance } = { folder }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(characters, player.Character)
		end
	end
	rayParams.FilterDescendantsInstances = characters
	local hit = Workspace:Raycast(position, Vector3.new(0, -24, 0), rayParams)
	return if hit then hit.Position.Y else position.Y - 6
end

local function scatter(where: CFrame, count: number, sheet: boolean, color: Color3)
	local limit = DEBRIS_LIMIT[Quality.level()] or 20
	local total = math.max(2, math.round(count * (AMOUNT[Quality.level()] or 1)))
	local floor = floorBelow(where.Position)
	for _ = 1, total do
		if #debris >= limit then
			return
		end
		local part = table.remove(spare)
		if not part then
			part = hiddenPart("Detrito")
		end
		local p = part :: Part
		if sheet then
			p.Size = Vector3.new(0.72, 0.02, 1)
			p.Material = Enum.Material.SmoothPlastic
			p.Transparency = 0
		else
			p.Size = Vector3.new(0.08 + math.random() * 0.16, 0.03, 0.08 + math.random() * 0.12)
			p.Material = Enum.Material.Glass
			p.Transparency = 0.35
		end
		p.Color = color
		local out = Vector3.new(math.random() - 0.5, 0, math.random() - 0.5)
		p.CFrame = where * CFrame.new(out * 1.2) * CFrame.Angles(math.random() * 6, math.random() * 6, 0)
		p.Parent = folder
		table.insert(debris, {
			part = p,
			velocity = if sheet
				then out * 9 + Vector3.new(0, 3 + math.random() * 4, 0)
				else where.LookVector * (2 + math.random() * 4) + out * 8 + Vector3.new(0, math.random() * 3, 0),
			floor = floor,
			sheet = sheet,
			phase = math.random() * 6,
			spin = Vector3.new(math.random() * 8 - 4, math.random() * 8 - 4, math.random() * 8 - 4),
			landed = nil,
			life = if sheet then 6 else 4,
		})
	end
end

local function updateDebris(dt: number, now: number)
	for index = #debris, 1, -1 do
		local item = debris[index]
		local part = item.part
		local landed = item.landed
		if landed then
			local left = item.life - (now - landed)
			if left <= 0 then
				part.Parent = nil
				table.insert(spare, part)
				table.remove(debris, index)
			elseif left < 1 then
				part.Transparency = math.max(part.Transparency, 1 - left)
			end
			continue
		end
		local velocity = item.velocity - Vector3.new(0, GRAVITY * dt, 0)
		local turn = CFrame.Angles(item.spin.X * dt, item.spin.Y * dt, item.spin.Z * dt)
		if item.sheet then
			-- a folha plana: queda lenta, balanço de um lado para o outro
			velocity = Vector3.new(velocity.X * (1 - 1.8 * dt), math.max(velocity.Y, -SHEET_FALL), velocity.Z * (1 - 1.8 * dt))
			local sway = math.sin(now * 3.1 + item.phase)
			velocity += Vector3.new(math.cos(item.phase), 0, math.sin(item.phase)) * sway * 6 * dt
			turn = CFrame.Angles(sway * 1.4 * dt, item.spin.Y * 0.2 * dt, 0)
		end
		item.velocity = velocity
		local position = part.Position + velocity * dt
		if position.Y <= item.floor + 0.04 then
			item.landed = now
			local yaw = item.phase
			part.CFrame = CFrame.new(position.X, item.floor + 0.03, position.Z) * CFrame.Angles(0, yaw, 0)
		else
			part.CFrame = CFrame.new(position) * part.CFrame.Rotation * turn
		end
	end
end

-- ===== casos especiais =====

local function pulse(where: Vector3, color: Color3, brightness: number, range: number, seconds: number)
	if C.State.settings.reduceFlashes then
		brightness *= 0.35
		seconds *= 2.5 -- a mesma informação, sem o tranco
	end
	glowPart.Position = where
	glow.Color = color
	glow.Range = range
	glowState.level = 1
	glowState.brightness = brightness
	glowState.seconds = seconds
end

local function flash(where: CFrame, data: { [string]: any })
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local offset = where.Position - camera.CFrame.Position
	local distance = offset.Magnitude
	local color = if typeof(data.color) == "Color3" then data.color else Color3.fromRGB(244, 246, 255)
	pulse(where.Position, color, 7, 46, 0.35)
	if distance > FLASH_RANGE then
		return
	end
	-- quem dispara está atrás do próprio clarão; ofusca de verdade quem olha para ele
	local facing = if distance > 1.5 then math.max(0, offset.Unit:Dot(camera.CFrame.LookVector)) else 0.35
	local power = (1 - distance / FLASH_RANGE) * (0.15 + 0.85 * facing ^ 2)
	if C.State.settings.reduceFlashes then
		Screen.flash(math.min(power, 1) * 0.16, 0.9, color)
	else
		Screen.flash(math.min(power, 1) * 0.82, 0.55, color)
	end
end

local function drip(where: CFrame, data: { [string]: any })
	local floor = floorBelow(where.Position)
	local fall = math.sqrt(2 * math.max(where.Position.Y - floor, 0.5) / GRAVITY)
	local slot = burst("drip", CFrame.new(where.Position), data)
	slot.emitters[1].Lifetime = NumberRange.new(fall)
	task.delay(fall, function()
		burst("_splash", CFrame.new(where.Position.X, floor + 0.05, where.Position.Z) * CFrame.Angles(math.pi / 2, 0, 0), {})
	end)
end

local SPECIAL: { [string]: (CFrame, { [string]: any }) -> () } = {
	flash = flash,
	drip = drip,
	paper = function(where, data)
		scatter(where, data.count or 7, true, Color3.fromRGB(222, 212, 184))
	end,
	glass = function(where, data)
		scatter(where, data.count or 11, false, Color3.fromRGB(196, 214, 212))
	end,
	flare = function(where, data)
		burst("flare", where, data)
		pulse(where.Position, Color3.fromRGB(255, 84, 58), 4, 30, 0.8)
	end,
	lightBurst = function(where, data)
		burst("lightBurst", where, data)
		scatter(where, 4, false, Color3.fromRGB(214, 214, 204))
		pulse(where.Position, Color3.fromRGB(255, 240, 208), 5, 26, 0.18)
	end,
}

-- Direções "naturais": poeira cai do teto e vapor sobe, a não ser que o CFrame traga direção própria.
local function oriented(kind: string, where: CFrame): CFrame
	local flatLook = math.abs(where.LookVector.Y) < 0.5
	if kind == "dust" and flatLook then
		return CFrame.new(where.Position) * CFrame.Angles(-math.pi / 2, 0, 0)
	elseif (kind == "smoke" or kind == "flare" or kind == "sparks" or kind == "ink") and flatLook then
		return CFrame.new(where.Position) * CFrame.Angles(math.pi / 2, 0, 0)
	end
	return where
end

function Fx:emit(kind: string, where: CFrame, data: { [string]: any }?)
	local camera = Workspace.CurrentCamera
	if not camera or (where.Position - camera.CFrame.Position).Magnitude > RANGE then
		return
	end
	local options = data or {}
	local placed = oriented(kind, where)
	local special = SPECIAL[kind]
	if special then
		special(placed, options)
	elseif RECIPES[kind] then
		burst(kind, placed, options)
	else
		warn(`[Fx] efeito desconhecido: {kind}`)
	end
end

-- Para tudo que é contínuo (fim da expedição).
function Fx:_clear()
	for _, pool in pools do
		for _, slot in pool do
			slot.till = 0
			for _, emitter in slot.emitters do
				emitter.Enabled = false
				emitter:Clear()
			end
		end
	end
	for _, item in debris do
		item.part.Parent = nil
		table.insert(spare, item.part)
	end
	table.clear(debris)
	glowState.level = 0
end

function Fx:render(dt: number)
	local now = os.clock()
	for _, pool in pools do
		for _, slot in pool do
			if slot.till > 0 and now >= slot.till then
				slot.till = 0
				for _, emitter in slot.emitters do
					emitter.Enabled = false
				end
			end
		end
	end
	if #debris > 0 then
		updateDebris(dt, now)
	end
	if glowState.level > 0 or glow.Enabled then
		glow.Enabled = glowState.level > 0.01
		glow.Brightness = glowState.brightness * glowState.level ^ 2
		glowState.level = math.max(0, glowState.level - dt / glowState.seconds)
	end
end

function Fx:init()
	folder = Workspace:FindFirstChild("EfeitosLocais") or Instance.new("Folder")
	folder.Name = "EfeitosLocais"
	folder.Parent = Workspace
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	glowPart = hiddenPart("Lampejo")
	glow = Instance.new("PointLight")
	glow.Enabled = false
	glow.Shadows = false
	glow.Parent = glowPart
	glowPart.Parent = folder
	Net.listen("Fx", function(kind: any, data: any)
		if type(kind) ~= "string" or type(data) ~= "table" then
			return
		end
		local where: CFrame? = if typeof(data.cframe) == "CFrame"
			then data.cframe
			elseif typeof(data.position) == "Vector3" then CFrame.new(data.position)
			else nil
		if where then
			self:emit(kind, where, data)
		end
	end)
	Net.listen("Phase", function(phase: any)
		if phase == "base" then
			self:_clear()
		end
	end)
end

return Fx
