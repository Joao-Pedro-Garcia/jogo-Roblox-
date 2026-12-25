--!strict
--[[
	Movement — andar, correr, agachar, fôlego e o puxão do Acompanhante, por cima do controle padrão do Roblox.
	O personagem é simulado por este cliente; o servidor confere a velocidade e mede o ruído a partir da postura.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local Progress = require(Shared.Config.Progress)
local Net = require(Shared.Net)
local C = require(script.Parent.Parent.Registry)
local Pull = require(script.Parent.Parent.Body.Pull)
local Stamina = require(script.Parent.Parent.Body.Stamina)

local player = Players.LocalPlayer
local MOVE = Balance.Move

local CROUCH_HIP_DROP = 1.1 -- studs que o quadril desce (Crew3D dobra os joelhos dos colegas na mesma medida)
local CROUCH_HIP_MIN = 0.35 -- abaixo disso o R15 raspa no chão
local CROUCH_EYE_DROP = 1.75 -- descida total dos olhos
local CROUCH_RATE = 7 -- 1/s, rapidez da transição
local ACCEL_RATE = 9 -- 1/s, resposta da velocidade (evita arranque de robô)
local STANCE_STABLE = 0.12 -- a postura precisa durar isso antes de ir ao servidor
local STANCE_GAP = 0.16 -- intervalo mínimo entre envios (limite do Net: 8/s)
local LOOK_GAP = 0.1 -- olhar a 10 Hz enquanto muda
local LOOK_KEEPALIVE = 0.5
local LOOK_COS = math.cos(math.rad(1.2))
local MOVING_SPEED = 1.2 -- studs/s abaixo disso conta como parado
local BACKWARD_DOT = -0.25 -- não se corre de costas
local JUMP_HEIGHT = 3.2
local CARRY_DRAIN = 1.5 -- correr com peso nas duas mãos cansa mais
local BREATH_AUDIBLE = 0.55 -- abaixo deste fôlego a respiração começa a aparecer

local Movement: any = {
	stamina = 1,
	stance = "walk",
	speed = 0, -- velocidade horizontal real, studs/s
	moving = false,
	crouch = 0, -- 0..1, suavizado
	exhausted = false,
	CROUCH_HIP_DROP = CROUCH_HIP_DROP,
	_locks = {} :: { [string]: boolean },
	_breath = Stamina.new(),
	_pull = Pull.new(),
	_pullDirection = nil :: Vector3?,
	_pullStrength = 0,
	_walkSpeed = MOVE.walk,
	_sentStance = "walk",
	_pendingStance = "walk",
	_pendingAt = 0,
	_sentStanceAt = 0,
	_sentLook = Vector3.zero,
	_sentLookAt = 0,
	_controls = nil :: any,
	_humanoid = nil :: Humanoid?,
	_root = nil :: BasePart?,
	_standHip = nil :: number?,
	_command = Vector3.zero,
}

function Movement:lock(reason: string, locked: boolean)
	self._locks[reason] = if locked then true else nil
end

function Movement:locked(): boolean
	return next(self._locks) ~= nil or C.Input:captured()
end

function Movement:pull(direction: Vector3?, strength: number)
	self._pullDirection = if direction and direction.Magnitude > 1e-3 then Vector3.new(direction.X, 0, direction.Z) else nil
	self._pullStrength = if self._pullDirection then math.clamp(strength, 0, 1) else 0
end

-- Direção atual do puxão, para câmera e mãos se inclinarem junto
function Movement:pulling(): (Vector3?, number)
	return self._pullDirection, self._pullStrength
end

function Movement:_upgrade(id: string): number
	local profile = C.State.profile
	local upgrades = profile and profile.upgrades
	return if type(upgrades) == "table" then tonumber(upgrades[id]) or 0 else 0
end

function Movement:_attach(character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	local root = character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	if not humanoid or not root or player.Character ~= character then
		return
	end
	self._humanoid = humanoid
	self._root = root
	self._standHip = nil
	self.crouch = 0
	self._walkSpeed = MOVE.walk
	self._breath = Stamina.new()
	local input: any = C.Input
	input:release("Crouch")
	input:release("Run")
end

function Movement:init()
	player.CharacterAdded:Connect(function(character: Model)
		self:_attach(character)
	end)
	player.CharacterRemoving:Connect(function()
		self._humanoid = nil
		self._root = nil
	end)
end

function Movement:start()
	if player.Character then
		task.spawn(function()
			self:_attach(player.Character :: Model)
		end)
	end
	-- o módulo padrão do Roblox diz para onde a pessoa QUER ir, em qualquer aparelho
	task.spawn(function()
		local scripts = player:WaitForChild("PlayerScripts")
		local module = scripts:WaitForChild("PlayerModule", 20)
		if module and module:IsA("ModuleScript") then
			local ok, controls = pcall(function()
				return (require(module) :: any):GetControls()
			end)
			if ok then
				self._controls = controls
			end
		end
	end)
	-- logo depois do controle padrão mandar mover: o puxão reescreve a ordem com a deriva somada
	RunService:BindToRenderStep("NonadaPuxao", Enum.RenderPriority.Input.Value + 1, function(dt: number)
		self:_steer(dt)
	end)
end

-- Vetor desejado no mundo, |v| <= 1
function Movement:_wish(): Vector3
	local humanoid = self._humanoid
	if not humanoid then
		return Vector3.zero
	end
	if self._controls then
		local ok, vector = pcall(function()
			return self._controls:GetMoveVector()
		end)
		if ok and typeof(vector) == "Vector3" then
			local camera = Workspace.CurrentCamera
			local _, yaw = camera.CFrame:ToOrientation()
			local world = CFrame.Angles(0, yaw, 0):VectorToWorldSpace(Vector3.new(vector.X, 0, vector.Z))
			return if world.Magnitude > 1 then world.Unit else world
		end
	end
	return humanoid.MoveDirection
end

function Movement:_steer(dt: number)
	local humanoid = self._humanoid
	if not humanoid then
		return
	end
	if self:locked() then
		self._command = Vector3.zero
		if self._pullStrength <= 0 then
			player:Move(Vector3.zero, false)
			return
		end
	else
		self._command = self:_wish()
	end
	local final = Pull.step(self._pull, dt, self._command, self._pullDirection, self._pullStrength)
	if self._pullStrength > 0 then
		player:Move(final, false)
	end
end

function Movement:_updateStance(now: number, stance: string)
	self.stance = stance
	if stance ~= self._pendingStance then
		self._pendingStance = stance
		self._pendingAt = now
	end
	if stance ~= self._sentStance and now - self._pendingAt >= STANCE_STABLE and now - self._sentStanceAt >= STANCE_GAP then
		self._sentStance = stance
		self._sentStanceAt = now
		Net.send("Stance", stance)
	end
end

function Movement:_sendLook(now: number)
	if now - self._sentLookAt < LOOK_GAP then
		return
	end
	local look = Workspace.CurrentCamera.CFrame.LookVector
	if look:Dot(self._sentLook) > LOOK_COS and now - self._sentLookAt < LOOK_KEEPALIVE then
		return
	end
	self._sentLook = look
	self._sentLookAt = now
	Net.send("Look", look)
end

function Movement:_updateBreath()
	local strain = math.clamp((BREATH_AUDIBLE - self.stamina) / BREATH_AUDIBLE, 0, 1)
	if strain > 0 and not self._breathLoop then
		self._breathLoop = C.Audio:loop("respiracao_loop", nil, { volume = 0 })
	end
	local handle = self._breathLoop
	if handle then
		if strain > 0 then
			handle:volume(strain, 0.4)
		else
			handle:stop(1.2)
			self._breathLoop = nil
		end
	end
end

function Movement:render(dt: number)
	local now = os.clock()
	local humanoid = self._humanoid
	local root = self._root
	if not humanoid or not root or not root.Parent or humanoid.Health <= 0 then
		self.speed = 0
		self.moving = false
		return
	end
	local velocity = root.AssemblyLinearVelocity
	self.speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
	self.moving = self.speed > MOVING_SPEED

	local locked = self:locked()
	local status = C.State:status()
	local inventory = C.State.inventory
	local carrying = inventory.carry ~= nil
	local wish = self._command
	local wishes = wish.Magnitude > 0.1

	-- correr
	local forward = Workspace.CurrentCamera.CFrame.LookVector
	local flat = Vector3.new(forward.X, 0, forward.Z)
	local backward = wishes and flat.Magnitude > 0.05 and wish.Unit:Dot(flat.Unit) < BACKWARD_DOT
	local crouching = C.Input:down("Crouch") and not locked
	local wantsRun = C.Input:down("Run") and wishes and not crouching and not backward and not locked and status == "active"
	local running = wantsRun and Stamina.canRun(self._breath)
	if C.Input.device ~= "keyboard" and C.Input:down("Run") and not wishes then
		(C.Input :: any):release("Run") -- em controle e toque, correr é alternado: parar desliga
	end

	local rules = {
		max = MOVE.stamina * (1 + Progress.Upgrades.folego.step * self:_upgrade("folego")),
		drain = MOVE.staminaDrain * (if carrying then CARRY_DRAIN else 1),
		regen = MOVE.staminaRegen,
		minToRun = MOVE.staminaMinToRun,
	}
	local wasExhausted = self._breath.exhausted
	Stamina.step(self._breath, dt, running and self.moving, self.moving, rules)
	self.stamina = self._breath.value
	self.exhausted = self._breath.exhausted
	if self.exhausted and not wasExhausted then
		C.Audio:play("respiracao_cansada");
		(C.Input :: any):release("Run")
	end
	self:_updateBreath()

	-- velocidade
	local target = if crouching then MOVE.crouch elseif running then MOVE.run else MOVE.walk
	if carrying then
		target *= MOVE.carryMultiplier
	end
	if inventory.weight > inventory.maxWeight then
		target *= MOVE.overweightMultiplier
	end
	if locked and self._pullStrength <= 0 then
		target = 0
	end
	self._walkSpeed += (target - self._walkSpeed) * (1 - math.exp(-ACCEL_RATE * dt))
	humanoid.WalkSpeed = if target == 0 and self._walkSpeed < 0.3 then 0 else self._walkSpeed
	humanoid.JumpHeight = if locked or crouching or carrying or self._pullStrength > 0 then 0 else JUMP_HEIGHT

	-- agachar: desce o quadril de verdade e completa com a câmera (R6 só tem a câmera)
	if self.crouch < 0.01 then
		self._standHip = humanoid.HipHeight
	end
	local goal = if crouching then 1 else 0
	self.crouch += (goal - self.crouch) * (1 - math.exp(-CROUCH_RATE * dt))
	if math.abs(goal - self.crouch) < 0.002 then
		self.crouch = goal
	end
	local hip = self._standHip or humanoid.HipHeight
	local hipDrop = math.clamp(hip - CROUCH_HIP_MIN, 0, CROUCH_HIP_DROP) * self.crouch
	if self.crouch > 0 or humanoid.HipHeight ~= hip then
		humanoid.HipHeight = hip - hipDrop
	end
	humanoid.CameraOffset = Vector3.new(0, hipDrop - CROUCH_EYE_DROP * self.crouch, 0)

	self:_updateStance(now, if crouching then "crouch" elseif running and self.moving then "run" else "walk")
	if status ~= "absent" then
		self:_sendLook(now)
	end
end

return Movement
