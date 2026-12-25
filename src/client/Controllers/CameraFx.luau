--!strict
--[[
	CameraFx — tudo o que mexe na câmera por cima da câmera padrão do Roblox.
	A câmera padrão lê o próprio olhar do quadro anterior; por isso o efeito é DESFEITO antes dela rodar (senão a inclinação se acumularia).
	Balanço preso à distância andada, nunca ao tempo: parou, parou. Tudo multiplicado por settings.headBob.
]]
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local C = require(script.Parent.Parent.Registry)
local Spring = require(script.Parent.Parent.Body.Spring)

local player = Players.LocalPlayer

local STRIDE = 5.4 -- studs por ciclo completo (dois passos) andando
local STRIDE_RUN = 7.6
local BOB_UP = 0.075 -- studs
local BOB_SIDE = 0.05
local BOB_ROLL = math.rad(0.35)
local BOB_PITCH = math.rad(0.3)
local TURN_ROLL = math.rad(1.1) -- inclinação máxima ao virar
local STRAFE_ROLL = math.rad(1.2)
local BREATH_HZ, BREATH_TIRED_HZ = 0.23, 0.62
local BREATH_PITCH = math.rad(0.16)
local LAND_KICK = 0.055 -- por stud/s de queda
local MAX_ROLL = math.rad(3.2) -- limites anti-enjoo
local MAX_PITCH = math.rad(4)
local MAX_OFFSET = 0.4
local MAX_SHAKE_ANGLE = math.rad(2.4)
local RUN_FOV = 6
local TIRED_FOV = -2
local PULL_ROLL = math.rad(2)
local TELEPORT_STEP = 12 -- studs num quadro: foi teleporte, não passo
local MAX_LOOK_PITCH = math.rad(60)
local DEFAULT_BLEND = 0.45

local CameraFx: any = {
	phase = 0, -- fase do passo em radianos (as mãos usam a mesma)
	gait = 0, -- 0..1 quanto do balanço está ativo
	_applied = nil :: CFrame?,
	_base = nil :: CFrame?,
	_lastPosition = nil :: Vector3?,
	_lastYaw = 0,
	_roll = Spring.new(0, 1.6, 0.9),
	_bump = Spring.new(0, 2.6, 0.55), -- pouso
	_kick = Spring.new(Vector3.zero, 3.2, 0.7),
	_gait = Spring.new(0, 1.8, 1),
	_fov = Spring.new(0, 1.5, 1),
	_shakes = {} :: { { amount: number, seconds: number, at: number } },
	_fovs = {} :: { { delta: number, seconds: number, at: number } },
	_fall = 0,
	_grounded = true,
	_breath = 0,
	_scene = nil :: any,
	_out = nil :: any,
}

local function smooth(x: number): number
	local t = math.clamp(x, 0, 1)
	return t * t * t * (t * (t * 6 - 15) + 10)
end
CameraFx.smooth = smooth

function CameraFx:shake(amount: number, seconds: number)
	if amount > 0 and seconds > 0 then
		table.insert(self._shakes, { amount = math.min(amount, 1), seconds = seconds, at = os.clock() })
	end
end

-- Coice em graus: a mola devolve a mira sozinha
function CameraFx:kick(pitch: number, yaw: number)
	self._kick:impulse(Vector3.new(math.rad(pitch), math.rad(yaw), 0) * (2 * math.pi * self._kick.frequency))
end

function CameraFx:fov(delta: number, seconds: number)
	table.insert(self._fovs, { delta = delta, seconds = math.max(seconds, 0.05), at = os.clock() })
end

function CameraFx:active(): boolean
	return self._scene ~= nil
end

function CameraFx:cinematic(fn: ((t: number, dt: number) -> CFrame)?, blend: number?)
	local camera = Workspace.CurrentCamera
	if fn then
		self:_undo()
		self._out = nil
		self._scene = {
			fn = fn,
			at = os.clock(),
			from = camera.CFrame,
			blend = math.max(blend or DEFAULT_BLEND, 0),
		}
		self._applied = nil
		camera.CameraType = Enum.CameraType.Scriptable
	elseif self._scene then
		self:_leave(blend or DEFAULT_BLEND)
	end
end

function CameraFx:_leave(blend: number)
	local camera = Workspace.CurrentCamera
	local from = camera.CFrame
	self._scene = nil
	camera.CameraType = Enum.CameraType.Custom
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		camera.CameraSubject = humanoid
	end
	-- devolve o olhar para onde a cena apontava, sem virada brusca nem cabeça torta
	local pitch, yaw = from:ToOrientation()
	camera.CFrame = CFrame.new(from.Position) * CFrame.fromOrientation(math.clamp(pitch, -MAX_LOOK_PITCH, MAX_LOOK_PITCH), yaw, 0)
	self._applied = nil
	self._out = if blend > 0 then { from = from, at = os.clock(), blend = blend } else nil
end

function CameraFx:_undo()
	local camera = Workspace.CurrentCamera
	if self._applied and self._base and camera and camera.CFrame:FuzzyEq(self._applied, 1e-3) then
		camera.CFrame = self._base
	end
	self._applied = nil
end

function CameraFx:init()
	RunService:BindToRenderStep("NonadaCameraDesfaz", Enum.RenderPriority.First.Value + 1, function()
		if not self._scene then
			self:_undo()
		end
	end)
	-- corpo novo: qualquer cena que tenha ficado presa devolve a câmera
	player.CharacterAdded:Connect(function()
		if self._scene then
			self:_leave(0)
		end
		self._lastPosition = nil
	end)
end

function CameraFx:_renderScene(dt: number): boolean
	local scene = self._scene
	if not scene then
		return false
	end
	local t = os.clock() - scene.at
	local ok, result = pcall(scene.fn, t, dt)
	if self._scene ~= scene then
		return self._scene ~= nil -- a própria cena trocou ou encerrou
	end
	if not ok or typeof(result) ~= "CFrame" or result ~= result then
		if not ok then
			warn("[CameraFx] a cena falhou e a câmera voltou ao jogador: " .. tostring(result))
		end
		self:_leave(DEFAULT_BLEND)
		return false
	end
	local camera = Workspace.CurrentCamera
	if camera.CameraType ~= Enum.CameraType.Scriptable then
		camera.CameraType = Enum.CameraType.Scriptable
	end
	local alpha = if scene.blend > 0 then smooth(t / scene.blend) else 1
	local final = scene.from:Lerp(result, alpha) * self:_shakeCFrame(C.State.settings.headBob)
	camera.CFrame = final
	camera.Focus = final * CFrame.new(0, 0, -8)
	camera.FieldOfView = math.clamp(C.State.settings.fov + self:_extraFov(), 30, 110)
	return true
end

function CameraFx:_extraFov(): number
	local now, total = os.clock(), 0
	for index = #self._fovs, 1, -1 do
		local entry = self._fovs[index]
		local t = (now - entry.at) / entry.seconds
		if t >= 1 then
			table.remove(self._fovs, index)
		else
			-- entra em 15% do tempo e volta devagar
			total += entry.delta * (if t < 0.15 then smooth(t / 0.15) else 1 - smooth((t - 0.15) / 0.85))
		end
	end
	return total
end

function CameraFx:_shakeCFrame(scale: number): CFrame
	local now, power = os.clock(), 0
	for index = #self._shakes, 1, -1 do
		local entry = self._shakes[index]
		local t = (now - entry.at) / entry.seconds
		if t >= 1 then
			table.remove(self._shakes, index)
		else
			power += entry.amount * (1 - t) * (1 - t)
		end
	end
	power = math.min(power, 1) * scale
	if power <= 0.001 then
		return CFrame.identity
	end
	-- ruído de Perlin: tremor contínuo, sem o serrilhado de número aleatório por quadro
	local a = math.noise(now * 13, 0.3, 7) * MAX_SHAKE_ANGLE * power
	local b = math.noise(now * 12, 4.1, 3) * MAX_SHAKE_ANGLE * power
	local r = math.noise(now * 10, 9.7, 1) * MAX_SHAKE_ANGLE * power
	return CFrame.new(math.noise(now * 11, 2, 5) * 0.12 * power, math.noise(now * 14, 6, 5) * 0.12 * power, 0) * CFrame.Angles(a, b, r)
end

function CameraFx:render(dt: number)
	if self:_renderScene(dt) then
		return
	end
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local base = camera.CFrame
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local scale = math.clamp(C.State.settings.headBob, 0, 1)
	local move: any = C.Movement
	local offset, pitch, roll = Vector3.zero, 0, 0

	if humanoid and root then
		-- fase do passo pela distância horizontal percorrida
		local position = root.Position
		local last = self._lastPosition or position
		self._lastPosition = position
		local delta = Vector3.new(position.X - last.X, 0, position.Z - last.Z)
		local distance = delta.Magnitude
		local grounded = humanoid.FloorMaterial ~= Enum.Material.Air
		if distance < TELEPORT_STEP and grounded then
			local stride = if move.stance == "run" then STRIDE_RUN else STRIDE
			self.phase = (self.phase + distance / stride * 2 * math.pi) % (4 * math.pi)
		end
		self._gait.target = if grounded and move.moving then math.clamp(move.speed / 10, 0.35, 1.35) else 0
		self.gait = self._gait:step(dt)
		local gait = self.gait
		offset = Vector3.new(math.cos(self.phase) * BOB_SIDE, -math.abs(math.sin(self.phase)) * BOB_UP * 2 + BOB_UP, 0) * gait
		pitch += math.sin(self.phase * 2) * BOB_PITCH * gait
		roll += math.cos(self.phase) * BOB_ROLL * gait

		-- pouso
		local vertical = root.AssemblyLinearVelocity.Y
		if grounded and not self._grounded and self._fall < -8 then
			self._bump:impulse(math.max(self._fall, -45) * LAND_KICK)
		end
		self._grounded = grounded
		self._fall = if grounded then 0 else math.min(self._fall, vertical)

		-- inclinação ao virar e ao andar de lado
		local _, yaw = base:ToOrientation()
		local turn = (yaw - self._lastYaw + math.pi) % (2 * math.pi) - math.pi
		self._lastYaw = yaw
		local rate = if dt > 0 then math.clamp(turn / dt / 4, -1, 1) else 0
		local side = base.RightVector:Dot(root.AssemblyLinearVelocity) / 16
		self._roll.target = rate * TURN_ROLL - math.clamp(side, -1, 1) * STRAFE_ROLL
		local direction, strength = move:pulling()
		if direction then
			-- a mão puxa o ombro: o mundo pende para o lado dela
			self._roll.target -= base.RightVector:Dot(direction.Unit) * PULL_ROLL * strength
		end

		-- respiração: mais funda e rápida sem fôlego
		local tired = 1 - move.stamina
		self._breath = (self._breath + dt * (BREATH_HZ + (BREATH_TIRED_HZ - BREATH_HZ) * tired)) % 1
		pitch += math.sin(self._breath * 2 * math.pi) * BREATH_PITCH * (1 + tired * 3)
		self._fov.target = (if move.stance == "run" then RUN_FOV else 0) + (if move.exhausted then TIRED_FOV else 0)
	else
		self._gait.target = 0
		self.gait = self._gait:step(dt)
		self._roll.target = 0
		self._fov.target = 0
	end
	roll += self._roll:step(dt)
	local bump = self._bump:step(dt)
	offset += Vector3.new(0, bump * 0.35, 0)
	pitch += bump * 0.12
	local kick = self._kick:step(dt)

	if offset.Magnitude > MAX_OFFSET then
		offset = offset.Unit * MAX_OFFSET
	end
	local effect = CFrame.new(offset * scale)
		* CFrame.Angles(
			math.clamp(pitch + kick.X, -MAX_PITCH, MAX_PITCH) * scale,
			kick.Y * scale,
			math.clamp(roll, -MAX_ROLL, MAX_ROLL) * scale
		)
		* self:_shakeCFrame(scale)
	local final = base * effect
	if self._out then
		local out = self._out
		local t = (os.clock() - out.at) / out.blend
		if t >= 1 then
			self._out = nil
		else
			final = out.from:Lerp(final, smooth(t))
		end
	end
	self._base = base
	self._applied = final
	camera.CFrame = final
	camera.FieldOfView = math.clamp(C.State.settings.fov + self._fov:step(dt) * scale + self:_extraFov(), 30, 110)
end

return CameraFx
