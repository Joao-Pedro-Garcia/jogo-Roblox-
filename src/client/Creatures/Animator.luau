--!strict
--[[
	Animator — movimento procedural das seis criaturas. Puro: só CFrame e Vector3, sem serviços (roda no Lune).

	Cada criatura tem duas funções:
	  controls(self, state, t, input) -> controles   intenção (inclinação, alvo das mãos, olhar...) em números e Vector3
	  apply(self, c, input)                          corpo: junta a junta, molas de atraso, IK de dois ossos
	A mistura entre estados acontece nos CONTROLES, antes do IK: por isso nunca há membro quebrado no meio da transição.
	Espaço de trabalho = espaço da raiz (chão, frente -Z). Pés vivem no espaço do MUNDO enquanto plantados: não patinam.
]]
export type Compiled = {
	kind: string,
	height: number,
	count: number,
	names: { string },
	index: { [string]: number },
	parent: { number },
	rest: { CFrame },
	limit: { number },
	bones: { [string]: number }, -- comprimento até a junta filha principal
	segments: {
		{
			name: string,
			joint: number,
			offset: CFrame,
			size: Vector3,
			shape: string,
			material: string,
			color: { number },
			transparency: number,
		}
	},
}
export type Controls = { [string]: any }
export type Input = {
	dt: number,
	clock: number, -- tempo contínuo, para respiração
	root: CFrame, -- chão da criatura no mundo
	velocity: Vector3, -- studs/s no mundo
	state: string,
	time: number, -- segundos desde StateAt
	look: Vector3?, -- ponto do mundo para onde a atenção vai
	hold: Vector3?, -- mundo: mão da vítima (Acompanhante)
	ground: ((position: Vector3) -> number?)?,
	ceiling: number?, -- altura do forro acima da raiz
	duck: number?, -- 0..1: vão de porta à frente
	ahead: number?, -- studs livres à frente (maca)
	half: Vector3?, -- meia medida da sala (Inquilino)
	door: Vector3?, -- mundo: vão da porta (Inquilino)
	controls: Controls?, -- captura: substitui controles
	weight: number?, -- 0..1 do que veio em `controls`
}
type Foot = {
	name: string,
	home: Vector3,
	plant: Vector3,
	yaw: number,
	from: Vector3,
	fromYaw: number,
	u: number, -- 1 = plantado
	time: number,
	pitch: number,
	position: Vector3,
}
export type Body = {
	rig: Compiled,
	seed: number,
	pose: { CFrame },
	world: { CFrame }, -- por junta, no espaço da raiz
	visible: number, -- 0..1
	scale: number,
	events: { string }, -- "step", "type", "plim", "key", "shutter", "tap" desde a última leitura
	step: (self: Body, input: Input) -> (),
	at: (self: Body, joint: string) -> CFrame, -- espaço da raiz
	[any]: any,
}

local Animator = {}
local V3, CF, rad = Vector3.new, CFrame.new, math.rad
local ZERO, UP, IDENTITY = V3(0, 0, 0), V3(0, 1, 0), CFrame.new()
local TAU = math.pi * 2
local SPRING_STEP = 0.35 -- fração de radiano por subpasso: mantém a mola estável a 15 quadros/s

local function A(x: number, y: number?, z: number?): CFrame
	return CFrame.Angles(rad(x), rad(y or 0), rad(z or 0))
end
local function clamp01(x: number): number
	return math.clamp(x, 0, 1)
end
local function smooth(x: number): number
	x = clamp01(x)
	return x * x * (3 - 2 * x)
end
local function ramp(t: number, from: number, to: number): number
	return smooth((t - from) / (to - from))
end
-- sobe rápido, passa um pouco do ponto e assenta: peso de quem para
local function settle(t: number, frequency: number, damping: number): number
	if t <= 0 then
		return 0
	end
	return 1 - math.exp(-damping * t) * math.cos(TAU * frequency * t)
end
local function lerp(a: any, b: any, w: number): any
	return a + (b - a) * w
end
local function hash(n: number): number
	local x = math.sin(n * 127.1 + 311.7) * 43758.5453
	return x - math.floor(x)
end
-- ruído de valor suave em -1..1: respiração e hesitação sem cara de seno
local function noise(seed: number, x: number): number
	local i = math.floor(x)
	local f = x - i
	f = f * f * (3 - 2 * f)
	local a, b = hash(i + seed * 17.13), hash(i + 1 + seed * 17.13)
	return (a + (b - a) * f) * 2 - 1
end
-- respiração: inspira em 40% do ciclo, solta devagar, pausa
local function breath(clock: number, period: number): number
	local x = (clock / period) % 1
	return if x < 0.38 then smooth(x / 0.38) elseif x < 0.86 then 1 - smooth((x - 0.38) / 0.48) else 0
end
local function flat(v: Vector3): Vector3
	return V3(v.X, 0, v.Z)
end
local function basis(y: Vector3, z: Vector3): CFrame
	y = y.Unit
	local side = z - y * z:Dot(y)
	if side.Magnitude < 1e-4 then
		side = if math.abs(y.X) < 0.9 then V3(1, 0, 0) - y * y.X else V3(0, 0, 1) - y * y.Z
	end
	z = side.Unit
	return CFrame.fromMatrix(ZERO, y:Cross(z), y, z)
end
-- mão: para onde apontam os dedos e para onde olha a palma
local function hand(fingers: Vector3, palm: Vector3): CFrame
	return basis(-fingers, -palm)
end
Animator.smooth, Animator.ramp, Animator.settle, Animator.noise, Animator.breath = smooth, ramp, settle, noise, breath
Animator.hand, Animator.hash, Animator.clamp01 = hand, hash, clamp01

function Animator.blend(a: Controls, b: Controls, w: number): Controls
	if w >= 1 then
		return b
	end
	local out: Controls = table.clone(b)
	for key, value in b do
		local other = a[key]
		if other ~= nil and typeof(other) == typeof(value) and type(value) ~= "boolean" then
			out[key] = lerp(other, value, w)
		end
	end
	return out
end

-- ===== corpo =====
local Body = {} :: any
Body.__index = Body

function Body:spring(key: string, target: any, frequency: number, damping: number, dt: number): any
	local s = self.springs[key]
	if not s then
		s = { x = target, v = target * 0 }
		self.springs[key] = s
	end
	local w = TAU * frequency
	local steps = math.clamp(math.ceil(w * dt / SPRING_STEP), 1, 12)
	local h = dt / steps
	for _ = 1, steps do
		s.v += ((target - s.x) * (w * w) - s.v * (2 * damping * w)) * h
		s.x += s.v * h
	end
	return s.x
end

function Body:kick(key: string, velocity: any)
	local s = self.springs[key]
	if s then
		s.v += velocity
	end
end

function Body:set(name: string, transform: CFrame)
	self.pose[self.rig.index[name]] = transform
end
function Body:at(name: string): CFrame
	return self.world[self.rig.index[name]]
end
-- giro escrito nos eixos do PAI, para juntas cujo repouso já é girado
function Body:turn(name: string, rotation: CFrame)
	local rest = self.rig.rest[self.rig.index[name]].Rotation
	self.pose[self.rig.index[name]] = rest:Inverse() * rotation * rest
end

function Body:solve()
	local rig: Compiled = self.rig
	local world, pose = self.world, self.pose
	for index = 1, rig.count do
		local transform = pose[index]
		local limit = rig.limit[index]
		if limit < math.pi then
			local axis, angle = transform:ToAxisAngle()
			if angle > limit then
				transform = CF(transform.Position) * CFrame.fromAxisAngle(axis, limit)
				pose[index] = transform
			end
		end
		local parent = rig.parent[index]
		world[index] = if parent > 0 then world[parent] * rig.rest[index] * transform else rig.rest[index] * transform
	end
end

-- frame do pai já com o repouso da junta: base para calcular a transformação local
function Body:frame(name: string): CFrame
	local rig: Compiled = self.rig
	local index = rig.index[name]
	local parent = rig.parent[index]
	return if parent > 0 then self.world[parent] * rig.rest[index] else rig.rest[index]
end

--[[
	IK de dois ossos no espaço da raiz. `pole` = lado para onde o cotovelo/joelho salta.
	bend = 1: articulação salta para trás da palma (cotovelo); -1: para a frente (joelho). Mantém o eixo do osso igual ao do repouso.
]]
function Body:reach(upper: string, lower: string, tip: string, target: Vector3, pole: Vector3, bend: number, tipRotation: CFrame?)
	local rig: Compiled = self.rig
	local base = self:frame(upper)
	local origin = base.Position
	local a, b = rig.rest[rig.index[lower]].Position.Magnitude, rig.rest[rig.index[tip]].Position.Magnitude
	local delta = target - origin
	if delta.Magnitude < 1e-3 then
		delta = V3(0, -1e-3, 0)
	end
	local distance = math.clamp(delta.Magnitude, math.abs(a - b) + 0.05, a + b - 0.02)
	local direction = delta.Unit
	local side = pole - direction * pole:Dot(direction)
	if side.Magnitude < 1e-3 then
		side = direction:Cross(V3(1, 0, 0.01))
	end
	side = side.Unit
	local along = (a * a + distance * distance - b * b) / (2 * distance)
	local out = math.sqrt(math.max(0, a * a - along * along))
	local elbow = origin + direction * along + side * out
	local wrist = origin + direction * distance
	local z = side * bend
	local upperWorld = basis(origin - elbow, z) + origin
	local lowerWorld = basis(elbow - wrist, z) + elbow
	self:set(upper, CFrame.new() * (base:Inverse() * upperWorld).Rotation)
	self:set(lower, (upperWorld.Rotation:Inverse() * lowerWorld.Rotation))
	local index = rig.index
	self.world[index[upper]], self.world[index[lower]] = upperWorld, lowerWorld
	local tipBase = lowerWorld * rig.rest[index[tip]]
	local rotation = if tipRotation then tipBase.Rotation:Inverse() * tipRotation.Rotation else IDENTITY
	self:set(tip, rotation)
	self.world[index[tip]] = tipBase * rotation
	return wrist
end

-- vira a frente (-Z) da junta para um ponto da raiz; `limit` da junta corta o excesso no solve
function Body:aim(name: string, target: Vector3, weight: number, extra: CFrame?, up: Vector3?)
	local base = self:frame(name)
	local direction = target - base.Position
	local rotation = IDENTITY
	if direction.Magnitude > 0.05 and weight > 0 then
		local z = -direction.Unit
		local x = (up or UP):Cross(z)
		if x.Magnitude > 0.05 then
			x = x.Unit
			local wanted = CFrame.fromMatrix(ZERO, x, z:Cross(x), z)
			rotation = IDENTITY:Lerp(base.Rotation:Inverse() * wanted, clamp01(weight))
		end
	end
	self:set(name, rotation * (extra or IDENTITY))
end

-- ===== passos =====
export type GaitSpec = {
	feet: { { name: string, home: Vector3 } },
	step: number, -- comprimento do passo a passo lento
	stepGain: number, -- cresce com a velocidade
	swing: number, -- segundos no ar em passo lento
	lift: number,
	slack: number, -- quanto a base pode sair do lugar parado antes de reacomodar o pé
	pairs: number?, -- quantos pés podem estar no ar ao mesmo tempo
}

function Body:gait(spec: GaitSpec, input: Input)
	local root = input.root
	local yaw = math.atan2(-root.LookVector.X, -root.LookVector.Z)
	local velocity = flat(input.velocity)
	local speed = velocity.Magnitude
	local direction = if speed > 0.05 then velocity / speed else ZERO
	local feet: { Foot } = self.feet
	local function floor(position: Vector3): Vector3
		local y = input.ground and input.ground(position)
		return V3(position.X, y or root.Position.Y, position.Z)
	end
	if #feet == 0 then
		for index, def in spec.feet do
			-- começa com um pé adiante: ninguém nasce em posição de sentido
			local lead = direction * spec.step * (if index % 2 == 0 then 0.3 else -0.25)
			local at = floor(root * def.home + lead)
			feet[index] = {
				name = def.name,
				home = def.home,
				plant = at,
				yaw = yaw,
				from = at,
				fromYaw = yaw,
				u = 1,
				time = spec.swing,
				pitch = 0,
				position = at,
			}
		end
	end
	local length = spec.step + spec.stepGain * speed
	local stance = length / math.max(speed, 0.3)
	local swingTime = math.clamp(stance * 0.62, 0.16, spec.swing)
	local airborne = 0
	for _, foot in feet do
		if foot.u < 1 then
			airborne += 1
		end
	end
	local worst, worstError = nil :: Foot?, 0
	for _, foot in feet do
		local home = root * foot.home
		if foot.u < 1 then
			foot.u = math.min(1, foot.u + input.dt / foot.time)
			local left = (1 - foot.u) * foot.time
			local landing = floor(home + velocity * left + direction * length * 0.5)
			local u = foot.u
			-- sai devagar do chão, cruza rápido, pousa pesado
			local travel = smooth(u ^ 0.85)
			local height = math.sin(math.pi * u ^ 0.8) * spec.lift * math.min(1, 0.45 + (landing - foot.from).Magnitude / spec.step * 0.55)
			foot.position = foot.from:Lerp(landing, travel) + UP * height
			local turn = (yaw - foot.fromYaw + math.pi) % TAU - math.pi
			foot.yaw = foot.fromYaw + turn * travel
			foot.pitch = if u < 0.45 then -34 * math.sin(math.pi * u / 0.45) else 16 * math.sin(math.pi * (u - 0.45) / 0.55)
			if foot.u >= 1 then
				foot.plant, foot.position, foot.pitch = landing, landing, 0
				foot.yaw = yaw
				table.insert(self.events, "step")
			end
		else
			foot.position = foot.plant
			local gap = flat(home - foot.plant)
			local behind = if speed > 0.3 then gap:Dot(direction) / (length * 0.5) else gap.Magnitude / spec.slack
			local sideways = (gap - direction * gap:Dot(direction)).Magnitude / (spec.slack * 1.2)
			local twist = math.abs((yaw - foot.yaw + math.pi) % TAU - math.pi) / 0.6
			local need = math.max(behind, sideways, twist)
			-- calcanhar descola no fim do apoio
			foot.pitch = if speed > 0.3 then -14 * clamp01((behind - 0.55) / 0.45) else 0
			if need > worstError then
				worst, worstError = foot, need
			end
			if gap.Magnitude > length * 2.4 then
				-- teleporte ou queda de quadros: recoloca sem animar
				foot.plant = floor(home)
				foot.position = foot.plant
			end
		end
	end
	if worst and worstError >= 1 and airborne < (spec.pairs or 1) then
		worst.from, worst.fromYaw, worst.u, worst.time = worst.plant, worst.yaw, 0, swingTime
	end
	return feet
end

-- altura de quadril que as pernas alcançam: o corpo sobe e desce por geometria, não por seno
function Body:hipCeiling(hipNames: { string }, length: number, ankle: number, input: Input): number
	local best = math.huge
	for index, foot in self.feet :: { Foot } do
		local at = input.root:PointToObjectSpace(foot.position)
		local hip = self.hipOffsets[hipNames[index]]
		local away = V3(at.X - hip.X, 0, at.Z - hip.Z).Magnitude
		local reachable = math.sqrt(math.max(0.2, length * length - away * away))
		if foot.u >= 1 then
			best = math.min(best, at.Y + ankle + reachable - hip.Y)
		end
	end
	return best
end

function Body:plantLegs(names: { string }, ankle: number, input: Input, pole: Vector3)
	local yawRoot = math.atan2(-input.root.LookVector.X, -input.root.LookVector.Z)
	for index, foot in self.feet :: { Foot } do
		local side = names[index]
		local at = input.root:PointToObjectSpace(foot.position)
		local rotation = CFrame.Angles(0, foot.yaw - yawRoot, 0) * A(foot.pitch)
		-- calcanhar no ar gira em torno da ponta: sobe o tornozelo
		local rise = math.sin(rad(math.max(0, -foot.pitch))) * 0.9
		self:reach("thigh" .. side, "shin" .. side, "foot" .. side, at + V3(0, ankle + rise, 0), pole, -1, rotation)
	end
end

-- pano: atrasa contra a velocidade e responde ao joelho que empurra
function Body:cloth(name: string, input: Input, trail: number, push: number, frequency: number)
	local v = input.root:VectorToObjectSpace(input.velocity)
	local flutter = noise(self.seed + #name, input.clock * 0.7) * 1.6
	local target = V3(-v.Z * -trail + push + flutter, 0, v.X * -trail + flutter * 0.6)
	local angle = self:spring("cloth" .. name, target, frequency, 0.32, input.dt)
	self:turn(name, A(math.clamp(angle.X, -70, 70), 0, math.clamp(angle.Z, -45, 45)))
end

function Body:kneePush(side: string): number
	local knee = self:at("shin" .. side).Position - self:at("thigh" .. side).Position
	return math.clamp(math.deg(math.atan2(-knee.Z, -knee.Y)), 0, 70)
end

local Kinds: { [string]: any } = {}

-- ===== SURDINA: desliza em passos longos e lentos; mãos em concha; a cabeça inclina para o som =====
local SURDINA_GAIT: GaitSpec = {
	feet = { { name = "L", home = V3(-0.42, 0, 0.1) }, { name = "R", home = V3(0.42, 0, -0.1) } },
	step = 2.6,
	stepGain = 0.16,
	swing = 0.95,
	lift = 0.34,
	slack = 0.9,
}
Kinds.surdina = {
	speed = { drift = 3.2, stalk = 5.5, leave = 4, recoil = -4 },
	blend = { drift = 0.9, listen = 0.55, stalk = 0.7, recoil = 0.16, capture = 0.35, stunned = 0.2 },
	controls = function(self: any, state: string, t: number, input: Input): Controls
		local n, clock = self.seed, input.clock
		local c: Controls = {
			hip = -0.12,
			lean = 5,
			roll = 0,
			twist = 0,
			cupL = 1,
			cupR = 1,
			curl = 24,
			flare = 0,
			handL = V3(-1.4, 7, -2.4),
			handR = V3(1.4, 7, -2.4),
			gripL = 0,
			gripR = 0,
			look = 0.55,
			headRoll = 12 * noise(n, clock * 0.16) + 5,
			headPitch = -6,
			feelL = V3(
				-0.8 + 0.5 * noise(n + 1, clock * 0.5),
				5.9 + 0.7 * noise(n + 2, clock * 0.42),
				-2.6 - 0.5 * noise(n + 3, clock * 0.55)
			),
			feelR = V3(
				0.85 + 0.5 * noise(n + 4, clock * 0.46),
				6.3 + 0.7 * noise(n + 5, clock * 0.38),
				-2.9 - 0.5 * noise(n + 6, clock * 0.6)
			),
			breath = 1,
		}
		if state == "listen" then
			-- congela o tateio no ar, depois descola uma das conchas e gira a cabeça para dentro dela
			local open = settle(t - 0.25, 0.7, 3.2)
			c.lean, c.hip = 11 * settle(t, 0.6, 3), -0.35
			c.headRoll, c.headPitch = 27 * open, -12
			c.flare = 0.75 * open
			c.curl = 12
			c.feelL, c.feelR = V3(-0.9, 6.5, -2.9), V3(1.1, 7.3 + 0.35 * ramp(t, 0.5, 1.4), -2.5)
			c.breath = 0.25
			c.look = 0.9
		elseif state == "stalk" then
			c.hip, c.lean, c.look, c.headPitch, c.headRoll = -0.85, 21, 1, -14, 8 * noise(n, clock * 0.3)
			c.cupL, c.cupR = 0.86, 0.78
			c.curl = 38
			c.feelL += V3(0.1, -0.2, -0.9)
			c.feelR += V3(-0.1, 0.1, -0.75)
			c.twist = 5 * noise(n + 9, clock * 0.4)
		elseif state == "recoil" or state == "stunned" then
			-- o barulho dói: mãos se fecham sobre a cabeça, tronco foge para trás e torce
			local hit = math.exp(-1.3 * t)
			c.lean, c.hip = -17 - 9 * hit, -0.7
			c.twist = 24 * hit * math.cos(5.2 * t) + 9
			c.headRoll = -20 * hit * math.cos(7.1 * t) - 9
			c.headPitch, c.look, c.curl, c.flare = 22, 0, 62, -0.55
			c.feelL, c.feelR = V3(-0.75, 7.6, -1.1), V3(0.55, 8, -0.95)
		elseif state == "spawn" or state == "leave" then
			local rise = if state == "spawn" then settle(t, 0.32, 1.7) else 1 - ramp(t, 0, 2.2)
			c.hip, c.lean = -2.6 * (1 - rise) - 0.12, 5 + 40 * (1 - rise)
			c.headPitch, c.look = 30 * (1 - rise), 0.55 * rise
			c.cupL, c.cupR = ramp(rise, 0.2, 0.9), ramp(rise, 0.35, 1)
			c.handL, c.handR = V3(-1.3, 2.6, -1.4), V3(1.2, 2.2, -1.6)
		elseif state == "capture" then
			c.lean, c.look, c.headPitch, c.hip = 16, 0, 12, -0.5
			c.cupL, c.cupR, c.gripL, c.gripR = 0, 0, 1, 1
			c.handL, c.handR = V3(-0.95, 6.4, -3.1), V3(0.95, 6.4, -3.1)
			c.feelL, c.feelR = V3(-0.7, 5.2, -2.8), V3(0.7, 4.9, -2.8)
			c.curl = 34
		end
		return c
	end,
	apply = function(self: any, c: Controls, input: Input)
		local dt = input.dt
		local duck = self:spring("duck", input.duck or 0, 1, 1, dt)
		self:gait(SURDINA_GAIT, input)
		local swinging = 0
		for index, foot in self.feet do
			if foot.u < 1 then
				swinging = if index == 1 then 1 else -1
			end
		end
		local sway = self:spring("sway", swinging * 0.2, 0.55, 0.8, dt)
		local wanted = math.min(5.2 + c.hip - duck * 1.5, self:hipCeiling({ "thighL", "thighR" }, 4.93, 0.35, input))
		local hip = self:spring("hip", wanted, 1.6, 0.9, dt)
		local inhale = breath(input.clock, 5.6) * c.breath
		local lean = self:spring("lean", c.lean + duck * 26, 0.9, 0.62, dt)
		self:set("hips", CF(sway, hip - 5.2, 0) * A(-lean * 0.35, c.twist * 0.4, -sway * 9 + c.roll))
		self:set("spine1", A(-lean * 0.3, c.twist * 0.25, sway * 9))
		self:set("spine2", A(-lean * 0.25 + inhale * 1.6, c.twist * 0.25, sway * 7) * CF(0, inhale * 0.06, 0))
		self:set("chest", A(-lean * 0.2 + inhale * 2.2, c.twist * 0.3, 0))
		self:solve()
		local headTilt = self:spring("tilt", V3(c.headPitch - duck * 18, 0, c.headRoll), 0.75, 0.55, dt)
		self:set("neck", A(lean * 0.45, 0, headTilt.Z * 0.4))
		self:solve()
		local gaze = if input.look then input.root:PointToObjectSpace(input.look) else V3(0, 6, -12)
		gaze = self:spring("gaze", gaze, 0.7, 0.75, dt)
		self:aim("head", gaze, c.look, A(headTilt.X, 0, headTilt.Z * 0.8))
		self:solve()

		local head = self:at("head")
		for index, side in { "L", "R" } do
			local s = if side == "L" then -1 else 1
			local cup, grip = c["cup" .. side], c["grip" .. side]
			-- concha: atrás da orelha, dedos para cima e para fora, palma para a frente
			local flare = c.flare * (if side == "R" then 1 else 0.35)
			local tremble = 0.05 * noise(self.seed + index * 7, input.clock * 1.9)
			local ear = head * V3((1.02 + flare * 0.45) * s, 0.05 + tremble, 0.55)
			local cupRotation = head.Rotation * hand(V3((0.42 + flare * 0.4) * s, 1, 0.3 - c.flare * 0.2), V3(-0.55 * s, 0.1, -1))
			local free = c["hand" .. side]
			local freeRotation = hand(V3(-0.15 * s, 0.35 - grip * 0.15, -1), V3(-1 * s, 0, -0.25))
			local target = self:spring("wrist" .. side, free:Lerp(ear, smooth(cup)), 2.4, 0.8, dt)
			local pole = V3(s, if cup > 0.5 then 0.15 else -0.5, 0.35):Lerp(V3(0.35 * s, -1, 0.6), duck)
			self:reach("arm" .. side, "fore" .. side, "hand" .. side, target, pole, 1, freeRotation:Lerp(cupRotation, smooth(cup)))
			for finger = 1, 4 do
				local own = 5 * noise(self.seed + finger * 3 + index * 11, input.clock * 0.6)
				local bend = self:spring(`curl{side}{finger}`, c.curl + own, 1.5 - finger * 0.12, 0.6, dt)
				self:set(`finger{side}{finger}`, A(bend * 0.7))
				self:set(`tip{side}{finger}`, A(bend))
			end
			self:set("thumb" .. side, A(c.curl * 0.4))
			-- tateio: o pulso chega primeiro, a ponta chega depois
			local reach = self:spring("feel" .. side, c["feel" .. side], 1.1, 0.5, dt)
			local lag = self:spring("feelLag" .. side, reach, 0.6, 0.7, dt)
			local droop = (reach - lag) * 0.8
			self:reach(
				"feel" .. side,
				"feelFore" .. side,
				"feelHand" .. side,
				reach,
				V3(0.8 * s, -1, 0.3),
				1,
				hand(V3(-droop.X, -0.35 - droop.Y, -1), V3(0, -1, 0.2))
			)
		end
		self:plantLegs({ "L", "R" }, 0.35, input, V3(0, 0, -1))
		self:cloth("skirtFL", input, 0.6, self:kneePush("L") * 0.75, 0.8)
		self:cloth("skirtFR", input, 0.6, self:kneePush("R") * 0.75, 0.72)
		self:cloth("skirtBL", input, 2.4, -2, 0.62)
		self:cloth("skirtBR", input, 2.7, -3, 0.55)
	end,
}

-- ===== PLANTONISTA: curvado, empurra a maca; para, confere, anota; dobra-se nas portas =====
local PLANTONISTA_GAIT: GaitSpec = {
	feet = { { name = "L", home = V3(-0.8, 0, 1) }, { name = "R", home = V3(0.8, 0, 0.8) } },
	step = 2.2,
	stepGain = 0.17,
	swing = 0.62,
	lift = 0.42,
	slack = 0.8,
}
local GURNEY_REST, GURNEY_REACH = 4.7, 7.7 -- centro da maca; ponta dela
Kinds.plantonista = {
	speed = { round = 6.5, investigate = 6.5, chase = 13.2, carry = 9, leave = 6.5 },
	blend = { chase = 0.4, inspect = 0.7, badge = 0.6, force = 0.35, admit = 0.8, capture = 0.45, carry = 0.7 },
	controls = function(self: any, state: string, t: number, input: Input): Controls
		local n, clock = self.seed, input.clock
		local c: Controls = {
			hip = -0.2,
			lean = 0,
			twist = 0,
			push = 0,
			railL = 1,
			railR = 1,
			handL = V3(-1.2, 4.5, -2.2),
			handR = V3(1.2, 4.5, -2.2),
			dirL = V3(0, -0.2, -1),
			dirR = V3(0, -0.2, -1),
			palmL = V3(0, -1, 0),
			palmR = V3(0, -1, 0),
			look = 0.35,
			pitch = 0,
			roll = 3 * noise(n, clock * 0.2),
			grip = 62,
			sheet = 0,
		}
		if state == "inspect" then
			-- larga um lado da barra, ergue a mão como prancheta e rabisca; depois confere em volta
			local up, write = ramp(t, 0.35, 0.95), ramp(t, 1.1, 1.35) * (1 - ramp(t, 3, 3.3))
			c.railR, c.railL = 1 - up, 1 - ramp(t, 0.15, 0.7)
			c.handL = V3(-0.45, 5.9, -2.1)
			c.dirL, c.palmL = V3(0.9, 0.15, -0.5), V3(0, 1, 0.45)
			local stroke = math.floor(t * 9)
			c.handR = V3(
				0.35 + write * (0.28 * ((t * 1.3) % 1) - 0.1),
				6.15 + write * 0.09 * hash(stroke),
				-2.05 + write * 0.08 * hash(stroke + 3)
			)
			c.dirR, c.palmR = V3(-0.7, -0.5, -0.5), V3(-0.2, -1, 0.2)
			c.grip = 48
			c.lean, c.pitch, c.look = -7 * up, -24 * write, 0.35 + 0.6 * ramp(t, 3, 3.6)
			c.twist = 16 * ramp(t, 3, 3.7) * noise(n + 3, t * 0.7)
		elseif state == "investigate" then
			c.lean, c.hip, c.look, c.pitch = 7, -0.45, 0.95, 6
			c.railL = 1 - 0.0 * t
			c.railR = 1 - ramp(t, 0.2, 0.9)
			c.handR = V3(1.55, 5.6 + 0.3 * noise(n + 1, clock * 0.5), -3)
			c.dirR, c.palmR, c.grip = V3(0.1, 0.35, -1), V3(-0.3, -0.7, -0.5), 30
			c.twist = 13 * noise(n + 2, clock * 0.45)
		elseif state == "chase" then
			c.lean, c.hip, c.push, c.look, c.pitch, c.grip = 17, -0.7, 0.75, 1, 12, 78
			c.twist = 5 * noise(n + 2, clock * 1.4)
		elseif state == "force" then
			-- recua, segura, joga o ombro: um golpe a cada 1,2 s
			local cycle = (t % 1.2) / 1.2
			local wind = ramp(cycle, 0, 0.45)
			local blow = ramp(cycle, 0.45, 0.56) * (1 - ramp(cycle, 0.62, 1))
			c.lean, c.hip = -9 * wind + 34 * blow, -0.5 - 0.3 * blow
			c.twist, c.push, c.railL, c.railR = -22 * wind + 38 * blow, -1.4, 0, 0
			c.handL, c.handR = V3(-1.3, 6.4, -2.2 - 1.3 * blow), V3(1.2, 6.9, -2 + 0.6 * wind - 2.1 * blow)
			c.dirL, c.dirR = V3(0, 0.9, -0.5), V3(0, 0.9, -0.5)
			c.palmL, c.palmR = V3(0, 0.2, -1), V3(0, 0.2, -1)
			c.grip, c.look, c.pitch = 14, 0.4, 10
		elseif state == "alert" then
			-- a cabeça vira antes do corpo; endireita-se, enorme, e a mão larga a maca
			local rise = settle(t, 0.7, 3)
			c.lean, c.hip, c.look, c.pitch = -6 * rise, 0.25 * rise, 1, -8 * rise
			c.railR = 1 - ramp(t, 0.35, 0.9)
			c.handR, c.dirR, c.palmR = V3(1.5, 5.2, -2.2), V3(0.1, 0.2, -1), V3(-0.4, -0.6, -0.5)
			c.grip = 26
			c.roll = 9 * ramp(t, 0.2, 0.8)
		elseif state == "badge" then
			-- aproxima o rosto do crachá, inclina para um lado, para o outro
			local near = settle(t, 0.5, 2.6)
			c.lean, c.hip, c.look, c.pitch = 21 * near, -1.1 * near, 1, -4
			c.roll = 17 * math.sin(math.min(t, 6) * 1.15) * ramp(t, 0.5, 1.1)
			c.railR = 1 - near
			c.handR, c.dirR, c.palmR = V3(0.55, 6.1, -2.7), V3(-0.55, 0.8, -0.2), V3(-0.4, 0.3, 1)
			c.grip = 55
		elseif state == "carry" then
			c.lean, c.look, c.pitch = 3, 0.15, -12
			c.railR = 1 - ramp(t, 0.4, 1.2)
			c.handR, c.dirR, c.palmR = V3(0.45, 4.05 + 0.05 * noise(n + 4, clock), -2.95), V3(-0.2, -0.15, -1), V3(0, -1, 0)
			c.grip = 18
			c.sheet = 1
		elseif state == "admit" then
			local pull = ramp((t % 2.4) / 2.4, 0.1, 0.35) * (1 - ramp((t % 2.4) / 2.4, 0.6, 0.95))
			c.lean, c.hip = 9 + 7 * pull, -0.5
			c.railL, c.railR = 0, 0
			c.handL, c.handR = V3(-1.25, 3.6 + 0.8 * pull, -2.9 + 0.7 * pull), V3(1.25, 3.7 + 0.5 * pull, -3.2 + 0.9 * pull)
			c.grip, c.look, c.pitch, c.sheet, c.twist = 58, 0.5, -14, 1, -9 * pull
		elseif state == "spawn" or state == "leave" then
			c.lean = if state == "spawn" then 24 * (1 - ramp(t, 0, 1.8)) else 0
			c.hip = if state == "spawn" then -1.4 * (1 - settle(t, 0.4, 2.2)) - 0.2 else -0.2
		elseif state == "stunned" then
			local hit = math.exp(-1.6 * t)
			c.lean, c.twist, c.pitch, c.railR = -14 * hit, 20 * hit, 24 * hit, 1 - hit
			c.handR, c.dirR, c.palmR = V3(0.7, 8, -2.4), V3(-0.8, 0.6, 0), V3(0, 0, 1)
		elseif state == "capture" then
			c.railL, c.railR, c.lean, c.hip, c.look = 0, 0, 14, -0.7, 0.9
			c.handL, c.handR = V3(-1.1, 4.6, -3), V3(1.1, 4.4, -3.1)
			c.grip, c.push = 30, 1
		end
		return c
	end,
	apply = function(self: any, c: Controls, input: Input)
		local dt = input.dt
		local duck = self:spring("duck", input.duck or 0, 0.9, 1, dt)
		self:gait(PLANTONISTA_GAIT, input)
		local side = 0
		for index, foot in self.feet do
			if foot.u < 1 then
				side = if index == 1 then 1 else -1
			end
		end
		local sway = self:spring("sway", side * 0.34, 0.95, 0.6, dt) -- o peso cai na perna de apoio
		local wanted = math.min(5.1 + c.hip - duck * 1.35, self:hipCeiling({ "thighL", "thighR" }, 4.7, 0.42, input))
		local hip = self:spring("hip", wanted, 2.3, 0.7, dt)
		local lean = self:spring("lean", c.lean + duck * 24, 1.1, 0.6, dt)
		local twist = self:spring("twist", c.twist + sway * 11, 1, 0.6, dt)
		local inhale = breath(input.clock, 4.4)
		self:set("hips", CF(sway, hip - 5.1, 0) * A(-lean * 0.25, twist * 0.35, -sway * 7))
		self:set("spine1", A(-lean * 0.3, twist * 0.2, sway * 7))
		self:set("spine2", A(-lean * 0.3 + inhale * 1.2, twist * 0.25, sway * 5) * CF(0, inhale * 0.05, 0))
		self:set("chest", A(-lean * 0.15 + inhale * 1.8, twist * 0.3, 0))
		self:solve()
		local nod = self:spring("nod", V3(c.pitch, 0, c.roll), 1.3, 0.55, dt)
		self:set("neck", A(lean * 0.35 + nod.X * 0.3 - duck * 8, 0, nod.Z * 0.3))
		self:solve()
		local gaze = if input.look then input.root:PointToObjectSpace(input.look) else V3(0, 4, -12)
		self:aim("head", self:spring("gaze", gaze, 0.9, 0.7, dt), c.look, A(nod.X * 0.7, 0, nod.Z))

		-- a maca chega antes, sai atrasada e desvia de parede encostando no corpo
		local ahead = input.ahead or math.huge
		local squeeze = clamp01((GURNEY_REACH - ahead) / 4.5)
		local v = input.root:VectorToObjectSpace(input.velocity)
		local slide =
			self:spring("gurney", V3(squeeze * 2.35, 0, squeeze * 4 - c.push * 0.55 - math.min(0.5, v.Magnitude * 0.03)), 1.4, 0.85, dt)
		local swing = self:spring("gurneyYaw", -v.X * 2.2 + twist * 0.25, 0.8, 0.5, dt)
		local gurney = CF(slide.X, 0, slide.Z) * CF(0, 0, 2.95) * A(0, swing, 0) * CF(0, 0, -2.95)
		self:set("gurney", gurney)
		self.wheelSpin = (self.wheelSpin or 0) - v.Z * -1 * dt / 0.31
		local along = self:spring("casters", V3(v.X, 0, v.Z), 1.2, 0.5, dt)
		for index = 1, 4 do
			-- rodízio aponta para onde anda; a roda 2 é a que range: treme
			local wobble = if index == 2 then 9 * noise(self.seed, input.clock * 7) * clamp01(v.Magnitude / 4) else 0
			local yaw = if along.Magnitude > 0.4 then math.deg(math.atan2(-along.X, -along.Z)) else self.casterYaw or 0
			self.casterYaw = yaw
			self:set("fork" .. index, A(0, math.clamp(yaw, -170, 170) + wobble, 0))
			self:set("wheel" .. index, CFrame.Angles(-(self.wheelSpin % TAU), 0, 0))
		end
		self:set("sheetHem", CF(0, 0.32 * c.sheet, 0) * A(0, 0, 0))
		self:solve()
		local rail = self:at("gurney")
		for _, name in { "L", "R" } do
			local s = if name == "L" then -1 else 1
			local held = smooth(c["rail" .. name])
			local onRail = rail * V3(0.88 * s, 3.72, 3.35)
			local free = self:spring("hand" .. name, c["hand" .. name], 1.9, 0.62, dt)
			local rotation = hand(c["dir" .. name], c["palm" .. name]):Lerp(rail.Rotation * hand(V3(0, -0.45, -1), V3(0, -1, 0.35)), held)
			self:reach("arm" .. name, "fore" .. name, "hand" .. name, free:Lerp(onRail, held), V3(1.15 * s, -0.35, 0.75), 1, rotation)
			self:set("grip" .. name, A(lerp(c.grip, 72, held)))
		end
		self:plantLegs({ "L", "R" }, 0.42, input, V3(0, 0.1, -1))
		self:cloth("coatFL", input, 0.5, self:kneePush("L") * 0.8, 1)
		self:cloth("coatFR", input, 0.5, self:kneePush("R") * 0.8, 0.92)
		self:cloth("coatBL", input, 2.3, -3, 0.75)
		self:cloth("coatBR", input, 2.6, -4, 0.68)
		-- papel e chaves pendem na vertical seja qual for o ângulo da cabeça
		for _, hanging in { { "ecgL", 0.85, 2.6 }, { "ecgR", 1.05, 3.1 }, { "keys", 1.9, 4 } } :: { any } do
			local upright = self:frame(hanging[1]).Rotation:Inverse()
			local drag =
				self:spring("hang" .. hanging[1], V3(v.Z * hanging[3] + side * 5, 0, v.X * -hanging[3] + side * 7), hanging[2], 0.16, dt)
			self:set(hanging[1], upright * A(math.clamp(drag.X, -60, 60), 0, math.clamp(drag.Z, -50, 50)))
		end
		if side ~= self.lastSide and side ~= 0 then
			table.insert(self.events, "keys")
		end
		self.lastSide = side
	end,
}

-- ===== OBSERVADO: não se move; MUDA. Poses em cortes secos, tudo no plano =====
-- ângulos no plano (graus): braço, antebraço, mão por lado; tronco; cabeça; pernas
local OBSERVADO_POSES: { { [string]: number } } = {
	{ armL = -14, foreL = 8, handL = 4, armR = 16, foreR = -6, handR = -8, trunk = 0, head = 0, legL = -4, legR = 5, spread = 0.7 },
	{ armL = -38, foreL = 74, handL = -20, armR = 12, foreR = -4, handR = 6, trunk = 5, head = -12, legL = -6, legR = 9, spread = 1 },
	{ armL = -22, foreL = -10, handL = 12, armR = 150, foreR = 22, handR = 14, trunk = -7, head = 14, legL = -9, legR = 3, spread = 1.5 },
	{ armL = -78, foreL = 86, handL = 30, armR = 82, foreR = -92, handR = -26, trunk = 2, head = 6, legL = -10, legR = 10, spread = 1.7 },
	{ armL = -9, foreL = 3, handL = -14, armR = 34, foreR = -118, handR = 40, trunk = -4, head = 21, legL = -3, legR = 12, spread = 0.9 },
	{ armL = -118, foreL = -34, handL = 0, armR = 121, foreR = 38, handR = 0, trunk = 3, head = -5, legL = -13, legR = 14, spread = 2 },
}
Animator.ObservadoPoses = #OBSERVADO_POSES
local RUSH_CUT = 0.09 -- segundos por corte durante a investida
Kinds.observado = {
	speed = {},
	blend = {}, -- sem mistura: é fotografia
	controls = function(self: any, state: string, t: number, input: Input): Controls
		local n = self.seed
		local function shot(index: number): Controls
			return table.clone(OBSERVADO_POSES[index]) :: any
		end
		local c: Controls
		if state == "rush" then
			local cut = math.floor(t / RUSH_CUT)
			c = shot(({ 4, 6, 3, 6 })[cut % 4 + 1])
			c.grow = 1.02 + 0.1 * hash(cut + n)
			c.tilt = (hash(cut * 3 + n) - 0.5) * 16
			c.cut = cut
		elseif state == "closer" then
			c = shot(3 + math.floor(hash(n + self.shots * 1.7) * 4))
			c.grow, c.tilt = 1.03, 0
		elseif state == "burned" then
			-- superexposto: dobra-se sobre a lente, falhando
			local cut = math.floor(t / 0.13)
			c = shot(4)
			c.armL, c.armR, c.foreL, c.foreR = -118, 118, 122, -122
			c.trunk, c.head, c.grow = 14 + 8 * hash(cut), 24, 1 - 0.12 * ramp(t, 0, 1.2)
			c.tilt = (hash(cut + n) - 0.5) * 10
			c.fade = if hash(cut * 2.3) > 0.25 + 0.7 * ramp(t, 0.2, 1.4) then 0 else 1
		elseif state == "capture" then
			c = shot(6)
			c.grow, c.tilt = 1.05, 0
		else
			c = shot(1 + math.floor(hash(n * 3.1 + self.shots) * 5))
			c.grow, c.tilt = 1, 0
		end
		c.fade = if state == "hidden" then 1 else c.fade or 0
		-- entre cortes só o grão do filme: o quadro inteiro escorrega um fio
		local frame = math.floor(input.clock * 12)
		c.jitter = if hash(frame + n) > 0.82 then (hash(frame * 1.3) - 0.5) * 0.05 else 0
		return c
	end,
	apply = function(self: any, c: Controls, input: Input)
		if c.cut ~= self.lastCut then
			self.lastCut = c.cut
			table.insert(self.events, "shutter")
		end
		self.visible = 1 - c.fade
		self.scale = c.grow
		self:set("hips", CF(c.jitter, 0, 0) * A(0, 0, c.tilt))
		self:set("spine", A(0, 0, c.trunk))
		self:set("chest", A(0, 0, c.trunk * 0.7))
		self:set("neck", A(0, 0, c.head * 0.4 - c.trunk))
		self:set("head", A(0, 0, c.head * 0.6))
		for _, side in { "L", "R" } do
			local s = if side == "L" then -1 else 1
			self:set("arm" .. side, A(0, 0, c["arm" .. side] - c.trunk))
			self:set("fore" .. side, A(0, 0, c["fore" .. side]))
			self:set("hand" .. side, A(0, 0, c["hand" .. side]))
			for finger = 1, 4 do
				self:set(`finger{side}{finger}`, A(0, 0, (finger - 2.5) * 8 * (c.spread - 1)))
			end
			-- o tronco inclina, os pés não: perna compensa
			self:set("thigh" .. side, A(0, 0, c["leg" .. side] - c.tilt))
			self:set("shin" .. side, A(0, 0, -c["leg" .. side] * 0.8))
			self:set("foot" .. side, A(0, 0, -c["leg" .. side] * 0.2))
			_ = s
		end
		-- a pupila é a única coisa que se move entre um corte e outro
		local gaze = if input.look then input.root:PointToObjectSpace(input.look) else V3(0, 5, -10)
		local aim = V3(math.clamp(gaze.X * 0.04, -0.28, 0.28), math.clamp((gaze.Y - 7) * 0.05, -0.3, 0.3), 0)
		self:set("iris", CFrame.new(self:spring("iris", aim, 3, 0.8, input.dt)))
		self:solve()
		-- pés no chão em qualquer pose
		local lowest = math.min(self:at("footL").Position.Y, self:at("footR").Position.Y)
		self:set("hips", CF(c.jitter, 0.15 - lowest, 0) * A(0, 0, c.tilt))
	end,
}

-- ===== ARQUIVISTA: seis braços folheiam cada um no seu tempo; entra e sai de gavetas =====
local ARQUIVISTA_GAIT: GaitSpec = {
	feet = {
		{ name = "1", home = V3(-1.45, 0, -0.7) },
		{ name = "2", home = V3(1.45, 0, -0.7) },
		{ name = "3", home = V3(-1.45, 0, 0.95) },
		{ name = "4", home = V3(1.45, 0, 0.95) },
	},
	step = 0.7,
	stepGain = 0.05,
	swing = 0.22,
	lift = 0.22,
	slack = 0.45,
	pairs = 2,
}
local TYPE_BEAT = 0.42 -- segundos entre teclas; a cada TYPE_LINE teclas, volta do carro
local TYPE_LINE = 9
-- onde cada braço trabalha: gaveta correspondente
local ARQUIVISTA_WORK = {
	V3(-1.25, 3.75, -1.95),
	V3(1.25, 3.75, -1.95),
	V3(-1.5, 2.75, -2.05),
	V3(1.5, 2.75, -2.05),
	V3(-1.35, 1.7, -2),
	V3(1.35, 1.7, -2),
}
Kinds.arquivista = {
	speed = {},
	blend = { sort = 0.5, type = 0.45, travel = 0.25, hidden = 0.1, capture = 0.35 },
	controls = function(self: any, state: string, t: number, input: Input): Controls
		local n, clock = self.seed, input.clock
		local c: Controls = {
			look = 0.35,
			pitch = -10,
			roll = 6 * noise(n, clock * 0.25),
			lean = 3,
			sink = 0,
			shrink = 1,
			fade = 0,
			crane = 0,
			rattle = 0,
			jaw = 0,
		}
		for index = 1, 6 do
			-- folhear: mergulha na gaveta, três beliscadas de ficha, puxa uma, leva à altura do rosto, devolve
			local period = 2.7 + 0.45 * index % 1.3 + 0.35 * hash(index + n)
			local x = (clock / period + hash(index * 5 + n)) % 1
			local dip = ramp(x, 0, 0.12) * (1 - ramp(x, 0.52, 0.64))
			local flick = if x > 0.14 and x < 0.5 then math.abs(((x - 0.14) / 0.12) % 1 - 0.35) else 0
			local lift = ramp(x, 0.56, 0.72) * (1 - ramp(x, 0.86, 1))
			local work = ARQUIVISTA_WORK[index]
			local s = if index % 2 == 1 then -1 else 1
			c["hand" .. index] = work
				+ V3(0.12 * s * flick, 0.42 - 0.38 * dip + flick * 0.16, -0.25 + dip * 0.12)
				+ V3(-0.35 * s, 5.2 - work.Y, -0.5) * lift * (if index <= 2 then 0.75 else 0.3)
			c["point" .. index] = -1 + 1.3 * lift
			c["curl" .. index] = 14 + 46 * flick + 30 * lift
			c["drawer" .. index] = 0.75 + 0.16 * dip
		end
		if state == "type" then
			-- quatro mãos param no ar; duas batem à máquina no próprio peito, letra por letra do nome de alguém
			local beat = t / TYPE_BEAT
			local key = math.floor(beat)
			local press = 1 - clamp01((beat - key) / 0.35)
			local ret = key % TYPE_LINE == TYPE_LINE - 1
			for index = 1, 6 do
				local s = if index % 2 == 1 then -1 else 1
				c["drawer" .. index] = if index <= 2 then 0.55 else 0.15
				if index <= 2 then
					local mine = key % 2 == index - 1 and not ret
					local col = (hash(key + n) - 0.5) * 0.75
					c["hand" .. index] = V3(0.42 * s + col * 0.6, 4.05 - (if mine then 0.22 * press else -0.12), -2.1)
					c["point" .. index], c["curl" .. index] = -1, 26
					if ret and index == 2 then
						c.hand2 = V3(1.25 - 1.9 * smooth((beat - key) * 1.6), 4.45, -2.1)
					end
				else
					c["hand" .. index] =
						V3((2.3 + 0.25 * (index % 3)) * s, 3.4 + 0.75 * (index - 4.5) * 0.4 + 0.12 * noise(n + index, clock * 0.5), -1.15)
					c["point" .. index], c["curl" .. index] = 0.2, 34
				end
			end
			c.look, c.pitch, c.lean = 0.95, 5 * press - 4, 7
			c.roll = 9 * (hash(key * 0.5 + n) - 0.5) + (if ret then 12 * smooth(beat - key) else 0)
			c.jaw, c.crane = 14 * press, 0.35
			c.key = key
			c.bell = ret
		elseif state == "travel" or state == "hidden" or state == "leave" then
			-- recolhe os braços em leque, encurta o pescoço e é engolida de costas pela gaveta
			local fold = if state == "hidden" then 1 else ramp(t, 0, 0.75)
			for index = 1, 6 do
				local late = ramp(fold, 0.08 * (index - 1), 0.5 + 0.08 * (index - 1))
				local s = if index % 2 == 1 then -1 else 1
				c["hand" .. index] = (c["hand" .. index] :: Vector3):Lerp(V3(0.35 * s, 3.2 - index * 0.2, -1.3), late)
				c["drawer" .. index] = 0.9 * (1 - late)
			end
			c.pitch, c.look, c.lean = -34 * fold, 0, 24 * fold
			c.shrink, c.sink = 1 - 0.86 * ramp(t, 0.35, 1.15), ramp(t, 0.35, 1.15)
			c.fade = if state == "hidden" then 1 else ramp(t, 1.05, 1.2)
		elseif state == "spawn" then
			local out = settle(t, 0.55, 3)
			c.shrink, c.sink = math.max(0.14, math.min(1.06, 0.14 + 0.86 * out)), 1 - clamp01(out)
			c.lean, c.rattle = 20 * (1 - clamp01(out)), 1 - ramp(t, 0.3, 1.4)
		elseif state == "stunned" then
			local hit = math.exp(-1.5 * t)
			c.rattle, c.crane, c.pitch, c.lean, c.look = hit, -0.6 * hit, 30 * hit, -12 * hit, 0
			for index = 1, 6 do
				c["drawer" .. index] = 1 - 0.7 * hit
				c["hand" .. index] += V3(0, 1.4 * hit, 0.8 * hit)
			end
		elseif state == "capture" then
			c.look, c.pitch, c.lean, c.crane = 0.9, -12, 10, 0.7
			for index = 1, 6 do
				local s = if index % 2 == 1 then -1 else 1
				c["hand" .. index] = V3(0.75 * s, 4.6 - 0.75 * math.floor((index - 1) / 2), -3.2)
				c["point" .. index], c["curl" .. index] = -0.1, 58
			end
		end
		return c
	end,
	apply = function(self: any, c: Controls, input: Input)
		local dt, clock = input.dt, input.clock
		if c.key ~= nil and c.key ~= self.lastKey then
			self.lastKey = c.key
			table.insert(self.events, if c.bell then "plim" else "type")
		end
		self.visible, self.scale = 1 - c.fade, c.shrink
		self:gait(ARQUIVISTA_GAIT, input)
		local rock = 0
		for index, foot in self.feet do
			if foot.u < 1 then
				rock += (if index % 2 == 1 then 1 else -1)
			end
		end
		local tilt = self:spring("tilt", rock * 2.6, 1.8, 0.45, dt) -- móvel pesado gingando sobre os pés
		local lean = self:spring("lean", c.lean, 1.2, 0.6, dt)
		local shake = c.rattle * 2.4 * noise(self.seed, clock * 21)
		self:set("base", CF(0, 0, c.sink * 0.8))
		self:set("trunk", CF(0, math.abs(tilt) * 0.02, 0) * A(-lean * 0.4, shake, tilt + shake))
		self:solve()
		-- o pescoço alcança antes do tronco e a cabeça chega por último
		local crane = self:spring("crane", c.crane, 1, 0.55, dt)
		local gaze = if input.look then input.root:PointToObjectSpace(input.look) else V3(0, 3, -6)
		gaze = self:spring("gaze", gaze, 1.1, 0.65, dt)
		local yaw = math.clamp(math.deg(math.atan2(-gaze.X, -gaze.Z)), -80, 80) * c.look
		local late = self:spring("neckYaw", yaw, 0.7, 0.6, dt)
		self:set("collar", A(-lean * 0.3, late * 0.12, -tilt * 0.8))
		self:set("neck1", A(-22 * crane - lean * 0.3, late * 0.22, 0) * CF(0, crane * 0.25, 0))
		self:set("neck2", A(-8 * crane, late * 0.24, c.roll * 0.25) * CF(0, crane * 0.2, 0))
		self:set("neck3", A(26 * crane + lean * 0.4, late * 0.2, c.roll * 0.3))
		self:solve()
		local nod = self:spring("nod", V3(c.pitch, 0, c.roll), 2.1, 0.5, dt)
		self:aim("head", gaze, c.look * 0.85, A(nod.X, 0, nod.Z))
		self:set("jaw", A(-c.jaw + 3 * noise(self.seed + 2, clock * 1.6)))
		for index = 1, 6 do
			local open = self:spring("drawer" .. index, c["drawer" .. index], 2.6, 0.6, dt)
			self:set("drawer" .. index, CF(c.rattle * 0.06 * noise(index, clock * 25), 0, -math.max(0, open)))
		end
		self:solve()
		for index = 1, 6 do
			local s = if index % 2 == 1 then -1 else 1
			local level = math.floor((index - 1) / 2)
			local target = self:spring("hand" .. index, c["hand" .. index], 2.6 - 0.2 * level, 0.6, dt)
			local pole = V3(1.2 * s, 0.75 - level * 0.7, 0.55)
			local rotation = hand(V3(-0.12 * s, c["point" .. index], -0.55), V3(-0.35 * s, 0, 1))
			self:reach("arm" .. index, "fore" .. index, "hand" .. index, target, pole, 1, rotation)
			self:set("fingers" .. index, A(self:spring("curl" .. index, c["curl" .. index], 4, 0.5, dt)))
		end
		for index, foot in self.feet do
			local at = input.root:PointToObjectSpace(foot.position)
			local hip = self:frame("leg" .. index).Position
			local delta = at - hip
			self:set(
				"leg" .. index,
				self:frame("leg" .. index).Rotation:Inverse() * basis(-delta, V3(0, 0, 1)) * CF(0, 0.75 - delta.Magnitude, 0)
			)
		end
	end,
}

-- ===== ACOMPANHANTE: anda de lado, de mão erguida, no ritmo da vítima =====
local ACOMPANHANTE_GAIT: GaitSpec = {
	feet = { { name = "L", home = V3(-0.42, 0, 0.1) }, { name = "R", home = V3(0.42, 0, 0) } },
	step = 1.25,
	stepGain = 0.085,
	swing = 0.4,
	lift = 0.2,
	slack = 0.5,
}
Kinds.acompanhante = {
	speed = { follow = 8, hold = 6, lead = 7, mimic = 5 },
	blend = { follow = 0.6, hold = 0.5, lead = 0.9, mimic = 0.8, hidden = 0.1, capture = 0.5 },
	controls = function(self: any, state: string, t: number, input: Input): Controls
		local n, clock = self.seed, input.clock
		local c: Controls = {
			hip = -0.05,
			lean = 0,
			side = 0,
			yaw = 0,
			hand = V3(1.5, 4.1 + 0.12 * noise(n, clock * 0.7), -2.9),
			hold = 0,
			open = 1,
			look = 0.8,
			pitch = 8,
			roll = 9 + 5 * noise(n + 1, clock * 0.22),
			fade = 0,
			stoop = 0,
			tug = 0,
		}
		if state == "follow" then
			-- corpo de lado, só a mão e o rosto apontam para a pessoa
			c.yaw, c.side = 34, 4
			c.hand = V3(1.1 + 0.1 * noise(n + 3, clock * 2.2), 4.25 + 0.16 * noise(n + 4, clock * 1.7), -3.7)
		elseif state == "hold" then
			c.yaw, c.side, c.hold, c.open, c.roll = 58, 7, 1, 0, 15
			c.tug = 0.12 * math.max(0, noise(n + 5, clock * 0.6))
		elseif state == "lead" then
			-- vira-se para o escuro e puxa: peso para trás do próprio passo, rosto ainda na vítima
			c.yaw, c.side, c.lean, c.hold, c.open, c.look = 148, -9, 9, 1, 0, 0.7
			c.tug, c.roll = 0.32 + 0.16 * noise(n + 5, clock * 0.8), 18
		elseif state == "mimic" then
			-- finge ser colega: endireita, guarda o braço comprido, copia uma postura de gente
			c.lean, c.hip, c.stoop, c.look, c.pitch, c.roll = -26, 0.1, -1, 0, -34, 2
			c.hand, c.open = V3(1.05, 1.5, -0.5), 0.25
		elseif state == "hidden" then
			c.fade = 1
		elseif state == "spawn" then
			c.hip, c.lean, c.pitch = -1.3 * (1 - settle(t, 0.4, 2)), 30 * (1 - ramp(t, 0.1, 1.6)), 8 - 40 * (1 - ramp(t, 0.6, 2))
			c.hand = V3(1.1, 2.4, -1.8):Lerp(c.hand, ramp(t, 0.9, 2.2))
		elseif state == "leave" or state == "stunned" then
			-- largaram a mão dele: recolhe o braço devagar contra o peito e baixa o rosto
			local sad = ramp(t, 0.2, 1.8)
			c.hand = c.hand:Lerp(V3(0.1, 3.7, -1.5), sad)
			c.lean, c.pitch, c.open, c.look, c.roll = 14 * sad, 8 - 44 * sad, 1 - sad, 0.8 * (1 - sad), 9
			c.fade = if state == "leave" then ramp(t, 2.2, 3.4) else 0
		elseif state == "capture" then
			c.yaw, c.hold, c.open, c.look, c.roll, c.side = 90, 1, 0, 1, 16, 6
		end
		return c
	end,
	apply = function(self: any, c: Controls, input: Input)
		local dt = input.dt
		self.visible = 1 - c.fade
		self:gait(ACOMPANHANTE_GAIT, input)
		local swinging = 0
		for index, foot in self.feet do
			if foot.u < 1 then
				swinging = if index == 1 then 1 else -1
			end
		end
		local sway = self:spring("sway", swinging * 0.16, 1.3, 0.5, dt)
		local wanted = math.min(2.5 + c.hip, self:hipCeiling({ "thighL", "thighR" }, 2.15, 0.2, input))
		local hip = self:spring("hip", wanted, 2.4, 0.7, dt)
		local lean = self:spring("lean", c.lean, 1, 0.6, dt)
		-- os pés andam para onde vai; o tronco vira para quem ele acompanha
		local yaw = self:spring("yaw", c.yaw, 0.8, 0.75, dt)
		local inhale = breath(input.clock, 3.8)
		self:set("hips", CF(sway, hip - 2.5, 0) * A(-lean * 0.3, yaw * 0.25, -sway * 16 + c.side * 0.3))
		self:set("spine1", A(-lean * 0.25 + inhale, yaw * 0.2, sway * 12 + c.side * 0.3))
		self:set("spine2", A(-lean * 0.25 + inhale * 1.5, yaw * 0.2, sway * 8 + c.side * 0.4))
		self:set("chest", A(-lean * 0.2, yaw * 0.12, -sway * 10))
		self:set("neck", A(lean * 0.3, 0, 0))
		self:solve()
		local nod = self:spring("nod", V3(c.pitch, 0, c.roll), 1.1, 0.5, dt)
		local gaze = if input.look then input.root:PointToObjectSpace(input.look) else V3(0, 6.5, -4)
		self:aim("head", self:spring("gaze", gaze, 1, 0.7, dt), c.look, A(nod.X, 0, nod.Z))
		-- mão: presa à da vítima ou estendida, tremendo de leve
		local free = self:spring("hand", c.hand, 1.5, 0.55, dt)
		local target = free
		if input.hold then
			target = free:Lerp(input.root:PointToObjectSpace(input.hold), smooth(self:spring("hold", c.hold, 1.6, 1, dt)))
		end
		self:solve()
		local shoulder = self:frame("armR").Position
		local toward = target - shoulder
		toward = if toward.Magnitude > 0.1 then toward.Unit else V3(0, 0, -1)
		target -= toward * c.tug
		self:reach(
			"armR",
			"foreR",
			"handR",
			target - toward * 0.55,
			V3(0.5, -1, 0.4),
			1,
			hand(toward + V3(0, 0.18 * c.open, 0), V3(-0.9, 0.35 * c.open, 0) + toward * 0.05)
		)
		for finger = 1, 4 do
			local curl = lerp(68, 13 + 6 * noise(self.seed + finger, input.clock * 1.4), c.open)
			self:set("fingerR" .. finger, A(self:spring("finger" .. finger, curl, 2.2 - finger * 0.2, 0.6, dt), 0, 0))
		end
		self:set("thumbR", A(lerp(42, 0, c.open)))
		-- braço curto: pende e balança atrasado
		local v = input.root:VectorToObjectSpace(input.velocity)
		local swing = self:spring("swing", V3(v.Z * 2.2 - swinging * 12, 0, v.X * -1.6 - 4), 0.95, 0.35, dt)
		self:set("armL", A(-lean * 0.4 + 16 + swing.X, 0, -6 + swing.Z))
		self:set("foreL", A(20 + swing.X * 0.4))
		local cuff = self:spring("cuff", swing, 1.3, 0.2, dt)
		self:set("cuffL", A(math.clamp(cuff.X * 1.4, -70, 70), 0, cuff.Z))
		self:plantLegs({ "L", "R" }, 0.2, input, V3(0, 0, -1))
		self:cloth("coatFL", input, 0.6, self:kneePush("L") * 0.6, 1.2)
		self:cloth("coatFR", input, 0.6, self:kneePush("R") * 0.6, 1.1)
		self:cloth("coatBL", input, 2.2, -2, 0.95)
		self:cloth("coatBR", input, 2.5, -2, 0.85)
	end,
}

-- ===== INQUILINO: dobrado no forro, desdobra os membros um a um =====
local INQUILINO_HEIGHT = 7.1
local INQUILINO_DEPTH = 1.95 -- da junta "core" até a superfície do forro (carapaça amassada contra ele)
Kinds.inquilino = {
	speed = {},
	blend = { settled = 1.1, tell = 0.3, reach = 0.18, travel = 0.4, hidden = 0.1, capture = 0.3 },
	controls = function(self: any, state: string, t: number, input: Input): Controls
		local n, clock = self.seed, input.clock
		local half = input.half or V3(5, 0, 5)
		local x, z = math.clamp(half.X - 0.35, 2.6, 7), math.clamp(half.Z - 0.35, 2.6, 7)
		local ceiling = input.ceiling or (INQUILINO_HEIGHT + INQUILINO_DEPTH)
		local c: Controls = {
			rise = 0,
			droop = 0,
			look = 0.5,
			roll = 10 * noise(n, clock * 0.13),
			pitch = 0,
			heave = 1,
			shell = 0,
			fade = 0,
			crouch = 0,
			-- escoras assimétricas: duas no chão, duas nas paredes, uma no canto do teto
			hand1 = V3(-1.7, ceiling * 0.42, -math.min(z, 3.8)),
			hand2 = V3(2.1, ceiling * 0.34, -math.min(z, 4.3)),
			hand3 = V3(-x, ceiling * 0.5, -0.9),
			hand4 = V3(math.min(x, 4.6), 0.35, 0.8),
			hand5 = V3(-math.min(x, 4.4), 0.35, math.min(z, 3.4)),
			hand6 = V3(x, ceiling * 0.62, math.min(z, 3)),
			hand7 = V3(0.9, ceiling * 0.3, z),
			curl = 26,
		}
		for index = 1, 7 do
			c["unfold" .. index] = 1
		end
		if state == "settled" then
			for index = 1, 7 do
				-- chega e desdobra: cada membro espera o estalo do anterior
				c["unfold" .. index] = settle(t - 0.32 * index, 0.8, 4.2)
			end
			local tap = (clock * 0.55 + hash(n)) % 5
			c.tap = if tap < 1 then math.floor(tap * 4) else 0
			c.rise = 1 - ramp(t, 0, 0.9)
		elseif state == "tell" then
			-- aviso: prende a respiração, a cabeça gira em três trancos para a porta, um braço se recolhe
			c.heave, c.look, c.droop = 0.1, (math.floor(clamp01(t / 0.9) * 3)) / 3, 0.35
			c.roll = 24 * (if t < 0.4 then 1 else -0.4)
			c.hand1 = V3(-2.6, ceiling * 0.72, -1.2)
			c.hand2 = V3(2.6, ceiling * 0.66, -0.9)
			c.curl, c.crouch = 52, 0.4
		elseif state == "reach" then
			-- dispara além do alvo, crava, arrasta de volta
			local shoot = settle(t - 0.05, 1.6, 7)
			local drag = ramp(t, 0.55, 1.5)
			local goal = if input.door then input.root:PointToObjectSpace(input.door) else V3(0, 3.2, -8)
			c.hand1 = V3(-2.6, ceiling * 0.72, -1.2):Lerp(goal + V3(-0.7, 0.5, 0), shoot):Lerp(V3(-1.5, 4, -3.2), drag)
			c.hand2 = V3(2.6, ceiling * 0.66, -0.9):Lerp(goal + V3(0.8, -0.4, 0.6), settle(t - 0.17, 1.4, 6)):Lerp(V3(1.5, 3.5, -3), drag)
			c.look, c.droop, c.heave, c.crouch, c.curl = 1, 0.7, 0.2, 1, if t < 0.5 then 8 else 60
		elseif state == "travel" or state == "hidden" or state == "leave" or state == "spawn" then
			local out = if state == "spawn" then 1 - ramp(t, 0.2, 1.6) else ramp(t, 0.3, 2.4)
			for index = 1, 7 do
				local mine = if state == "spawn"
					then settle(t - 0.3 * index, 0.8, 4.2)
					else 1 - ramp(t, 0.22 * index - 0.2, 0.22 * index + 0.35)
				c["unfold" .. index] = mine
			end
			c.rise, c.droop, c.look = if state == "hidden" then 1.6 else out * 1.6, -0.5 * out, 0
			c.fade = if state == "hidden" then 1 elseif state == "spawn" then 0 else ramp(t, 2.3, 2.6)
		elseif state == "stunned" then
			local hit = math.exp(-1.2 * t)
			c.crouch, c.roll, c.droop, c.look = -0.8 * hit, 40 * hit * math.cos(6 * t), -0.5 * hit, 0
		elseif state == "capture" then
			c.look, c.droop, c.crouch, c.curl = 1, 0.9, 0.8, 58
			c.hand1, c.hand2 = V3(-1.1, 4.2, -3.2), V3(1.1, 3.8, -3.2)
		end
		return c
	end,
	apply = function(self: any, c: Controls, input: Input)
		local dt, clock = input.dt, input.clock
		local ceiling = input.ceiling or (INQUILINO_HEIGHT + INQUILINO_DEPTH)
		self.visible = 1 - c.fade
		local heave = breath(clock, 6.8) * c.heave
		local crouch = self:spring("crouch", c.crouch, 1.1, 0.5, dt)
		local height = ceiling - INQUILINO_DEPTH - crouch * 0.55 - heave * 0.14 + c.rise * 4
		local y = self:spring("height", height, 1.5, 0.75, dt)
		self:set(
			"core",
			CF(0, y - INQUILINO_HEIGHT, -crouch * 0.4)
				* A(-crouch * 5, 2.5 * noise(self.seed, clock * 0.1), 2 * noise(self.seed + 1, clock * 0.12))
		)
		self:set("spineF", A(-6 * crouch + heave * 2.4, 0, 0))
		self:set("spineB", A(4 * crouch - heave * 1.8, 0, 0))
		-- os móveis chegam atrasados e rangem fora do tempo do corpo
		local shell = self:spring("shell", V3(heave * 3 + crouch * 7, 0, noise(self.seed + 5, clock * 0.17) * 3), 0.8, 0.25, dt)
		self:set("shell", A(shell.X, 0, shell.Z))
		local droop = self:spring("droop", c.droop, 0.9, 0.5, dt)
		local roll = self:spring("roll", c.roll, 1.7, 0.4, dt)
		self:set("neck1", A(droop * 16, 0, roll * 0.25) * CF(0, droop * 0.35, 0))
		self:set("neck2", A(-droop * 22, 0, roll * 0.35) * CF(0, droop * 0.3, 0))
		self:solve()
		local gaze = if input.look then input.root:PointToObjectSpace(input.look) else V3(0, 4, -12)
		self:aim("head", self:spring("gaze", gaze, 1.4, 0.6, dt), c.look, A(c.pitch, 0, roll), V3(0, -1, 0))
		local hung = self:frame("lamp").Rotation:Inverse()
		local lamp = self:spring("lamp", V3(crouch * 18 + shell.X * 2, 0, shell.Z * 3), 0.7, 0.08, dt)
		self:set("lamp", hung * A(lamp.X, 0, lamp.Z))
		self:solve()
		for index = 1, 7 do
			local open = c["unfold" .. index]
			local shoulder = self:frame("arm" .. index).Position
			local s = if shoulder.X < 0 then -1 else 1
			-- dobrado: punho colado ao corpo, cotovelo para fora, como aranha seca
			local folded = V3(shoulder.X * 0.7, shoulder.Y - 0.6, shoulder.Z * 0.75)
			local goal = folded:Lerp(c["hand" .. index], open)
			local quick = if index <= 2 then 3.4 else 1.7
			local target = self:spring("hand" .. index, goal, quick, if index <= 2 then 0.55 else 0.7, dt)
			if c.tap == index and c.tap > 0 and self.lastTap ~= clock // 1 then
				self.lastTap = clock // 1
				table.insert(self.events, "tap")
			end
			local touchesFloor = c["hand" .. index].Y < 1
			local fingers = if index <= 2
				then (target - shoulder)
				elseif touchesFloor then V3(0.7 * s, -0.25, -0.3)
				else V3(0.25 * s, 0.9, -0.2)
			local palm = if index <= 2 then V3(-0.8 * s, -0.5, 0.2) elseif touchesFloor then V3(0, -1, 0) else V3(s, 0, 0.15)
			local pole = V3(0.9 * s, 0.55, if index <= 4 then -0.25 else 0.5)
			self:reach("arm" .. index, "fore" .. index, "hand" .. index, target, pole, 1, hand(fingers, palm))
			local tapping = if c.tap == index then 30 * math.max(0, math.sin(clock * 9)) else 0
			self:set("claw" .. index, A((if index <= 2 then c.curl else 10) + tapping + 40 * (1 - clamp01(open))))
		end
	end,
}
Animator.Kinds = Kinds

-- ===== ciclo =====
local DEFAULT_BLEND = 0.45
function Body:step(input: Input)
	local kind = Kinds[self.rig.kind]
	if input.state ~= self.state or input.time + 0.25 < self.stateTime then
		self.shots += 1
		self.from, self.blendAt = self.last, 0
		self.blendTime = if kind.blend[input.state]
			then kind.blend[input.state]
			elseif self.rig.kind == "observado" then 0
			else DEFAULT_BLEND
		if self.state and self.rig.kind == "observado" and input.state ~= "hidden" then
			table.insert(self.events, "shutter")
		end
		self.state, self.lastKey = input.state, nil
	end
	self.stateTime = input.time
	self.blendAt += input.dt
	self.visible, self.scale = 1, 1
	local c = kind.controls(self, input.state, input.time, input)
	if input.controls then
		local w = input.weight or 1
		for key, value in input.controls do
			local own = c[key]
			c[key] = if own ~= nil and typeof(own) == typeof(value) and w < 1 then lerp(own, value, w) else value
		end
	end
	if self.from and self.blendTime > 0 and self.blendAt < self.blendTime then
		c = Animator.blend(self.from, c, smooth(self.blendAt / self.blendTime))
	end
	self.last = c
	kind.apply(self, c, input)
	self:solve()
end

function Animator.new(rig: Compiled, seed: number): Body
	local hipOffsets = {}
	for name, index in rig.index do
		if string.sub(name, 1, 5) == "thigh" then
			-- deslocamento da articulação da coxa em relação ao quadril, no repouso
			local parent = rig.parent[index]
			hipOffsets[name] = rig.rest[index].Position + V3(rig.rest[parent].Position.X, 0, rig.rest[parent].Position.Z)
		end
	end
	return setmetatable({
		rig = rig,
		seed = seed % 97,
		pose = table.create(rig.count, IDENTITY),
		world = table.create(rig.count, IDENTITY),
		springs = {},
		feet = {},
		events = {},
		hipOffsets = hipOffsets,
		shots = 0,
		stateTime = 0,
		blendAt = 0,
		blendTime = 0,
		visible = 1,
		scale = 1,
	}, Body) :: any
end

return Animator
