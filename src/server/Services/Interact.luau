--!strict
--[[
	Interact — todo "E para fazer algo" passa por aqui. O prompt é do motor (Style Custom: a etiqueta é desenhada pelo cliente);
	quem decide se a ação vale é sempre o servidor: situação da pessoa, distância real, frequência e tempo segurado.

	Tempos: `hold` é o tempo padrão do prompt. Com `holdFor`, cada pessoa tem o próprio tempo (mãos firmes, bandagem, relógio atrasado):
	o servidor conta desde PromptButtonHoldBegan, publica o atributo HoldTime no Player e conclui sozinho quando esse tempo passa.
	Atributos do prompt para a interface: Sustain (mecanismo de segurar, sem barra de progresso) e Secondary.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local Net = require(Shared.Net)
local Api = require(script.Parent.Parent.Api)
local S = require(script.Parent.Parent.Services)

local SUSTAIN_SECONDS = 3600 -- "segurar enquanto quiser": o prompt nunca completa sozinho
local HOLD_SLACK = 0.35 -- folga de rede entre o relógio do cliente e o do servidor
local TOAST_GAP = 0.8 -- não repetir o mesmo aviso a cada toque

type Hold = {
	at: number,
	own: number,
	done: boolean,
	refused: boolean,
	triggered: boolean,
	holding: boolean,
	timer: thread?,
}

local Interact = {
	rate = 0.2,
	_handles = {} :: { [any]: boolean },
	_buckets = {} :: { [Player]: { tokens: number, at: number } },
	_toasts = {} :: { [Player]: { text: string, at: number } },
}

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return if character then character:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
end

local function positionOf(parent: Instance): Vector3?
	if parent:IsA("BasePart") then
		return parent.Position
	elseif parent:IsA("Attachment") then
		return parent.WorldPosition
	elseif parent:IsA("Model") then
		return if parent.PrimaryPart then parent.PrimaryPart.Position else parent:GetPivot().Position
	end
	return nil
end

-- O Model inteiro é o alvo sempre que possível: assim nenhuma peça dele mesmo bloqueia a linha de visão do prompt.
local function anchorOf(target: Instance): Instance
	if target:IsA("Model") and not target.PrimaryPart then
		return target:FindFirstChildWhichIsA("BasePart", true) or target
	end
	return target
end

function Interact:_allow(player: Player): boolean
	local now = os.clock()
	local limit = Balance.Interact.perSecond
	local bucket = self._buckets[player]
	if not bucket then
		bucket = { tokens = limit, at = now }
		self._buckets[player] = bucket
	end
	bucket.tokens = math.min(limit, bucket.tokens + (now - bucket.at) * limit)
	bucket.at = now
	if bucket.tokens < 1 then
		return false
	end
	bucket.tokens -= 1
	return true
end

function Interact:_refuse(player: Player, reason: string?)
	if not reason or reason == "" then
		return
	end
	local last = self._toasts[player]
	local now = os.clock()
	if last and last.text == reason and now - last.at < TOAST_GAP then
		return
	end
	self._toasts[player] = { text = reason, at = now }
	Net.fire(player, "Toast", reason, "bad")
end

-- A pessoa está em condição de usar as mãos neste lugar?
local function fit(player: Player, place: string): boolean
	if player.Parent ~= Players then
		return false
	end
	local exp = S.Session.exp
	local member = if exp then S.Crew:member(player) else nil
	if place == "base" then
		return member == nil or member.status == "absent" or member.status == "extracted" or S.Session.phase == "base"
	end
	return exp ~= nil and not exp.over and S.Session.phase == "expedition" and member ~= nil and member.status == "active"
end

function Interact:add(target: Instance, spec: Api.InteractSpec): Api.InteractHandle
	local distance = spec.distance or Balance.Interact.distance
	local place = spec.place or "expedition"
	local anchor = anchorOf(target)
	-- só segurar, sem tempo definido: pedal, manivela
	local sustain = spec.holding ~= nil and (spec.hold or 0) <= 0

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = if spec.secondary then "AcaoSecundaria" else "Acao"
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
	prompt.ActionText = spec.action
	prompt.ObjectText = spec.object or ""
	prompt.AutoLocalize = false
	prompt.KeyboardKeyCode = if spec.secondary then Enum.KeyCode.F else Enum.KeyCode.E
	prompt.GamepadKeyCode = if spec.secondary then Enum.KeyCode.ButtonB else Enum.KeyCode.ButtonX
	prompt.HoldDuration = if sustain then SUSTAIN_SECONDS else (spec.hold or 0)
	prompt.MaxActivationDistance = distance
	prompt.RequiresLineOfSight = spec.lineOfSight ~= false
	prompt.Enabled = spec.enabled ~= false
	prompt:SetAttribute("Sustain", sustain)
	prompt:SetAttribute("Secondary", spec.secondary == true)

	local holds: { [Player]: Hold } = {}
	local handle: any = { prompt = prompt, _alive = true }

	local function reach(player: Player, slack: number): boolean
		local root = rootOf(player)
		local position = positionOf(anchor)
		return root ~= nil and position ~= nil and (root.Position - position).Magnitude <= distance + slack
	end

	local function valid(player: Player): boolean
		return handle._alive and prompt.Enabled and fit(player, place) and reach(player, Balance.Interact.tolerance)
	end

	local function allowed(player: Player): boolean
		if spec.freeHands then
			if S.Inventory:snapshot(player).carry then
				self:_refuse(player, "Precisa das duas mãos. Largue o que está carregando.")
				return false
			end
			(S.Inventory :: any):_select(player, 0)
		end
		if spec.can then
			local ok, reason = spec.can(player)
			if not ok then
				self:_refuse(player, reason)
				return false
			end
		end
		return true
	end

	local function setHolding(player: Player, hold: Hold, on: boolean)
		if spec.holding and hold.holding ~= on then
			hold.holding = on
			local ok, err = pcall(spec.holding, player, on)
			if not ok then
				S.Log:error("Interact", `{spec.action} (segurar): {err}`)
			end
		end
	end

	local function stopTimer(hold: Hold)
		local timer = hold.timer
		hold.timer = nil
		if timer and timer ~= coroutine.running() then
			pcall(task.cancel, timer)
		end
	end

	local function release(player: Player)
		local hold = holds[player]
		if not hold then
			return
		end
		holds[player] = nil
		stopTimer(hold)
		if player.Parent == Players then
			player:SetAttribute("HoldTime", 0)
		end
		setHolding(player, hold, false)
	end

	local function run(player: Player)
		if spec.run then
			local ok, err = pcall(spec.run, player)
			if not ok then
				S.Log:error("Interact", `{spec.action}: {err}`)
			end
		end
	end

	local function conclude(player: Player, hold: Hold)
		if hold.done then
			return
		end
		hold.done = true
		stopTimer(hold)
		setHolding(player, hold, false)
		if valid(player) and allowed(player) then
			run(player)
		end
	end

	prompt.PromptButtonHoldBegan:Connect(function(player: Player)
		release(player)
		if not self:_allow(player) then
			return
		end
		local own = spec.hold or 0
		if spec.holdFor and not sustain then
			own = spec.holdFor(player) * self:_handSpeed(player)
		end
		local hold: Hold = { at = os.clock(), own = own, done = false, refused = false, triggered = false, holding = false }
		holds[player] = hold
		if not valid(player) or not allowed(player) then
			hold.refused = true
			return
		end
		setHolding(player, hold, true)
		if sustain then
			run(player)
			return
		end
		player:SetAttribute("HoldTime", own)
		hold.timer = task.delay(own, function()
			hold.timer = nil
			if holds[player] == hold then
				conclude(player, hold)
			end
		end)
	end)

	prompt.PromptButtonHoldEnded:Connect(function(player: Player)
		local hold = holds[player]
		if not hold then
			return
		end
		local held = os.clock() - hold.at
		if hold.refused or hold.done or sustain then
			release(player)
		elseif held >= hold.own - HOLD_SLACK then
			conclude(player, hold)
			release(player)
		elseif hold.triggered then
			return -- o prompt já completou; a pessoa continua segurando até TriggerEnded
		elseif held >= prompt.HoldDuration - HOLD_SLACK then
			-- tempo próprio maior que o do prompt: Triggered pode chegar logo depois deste evento
			task.delay(HOLD_SLACK, function()
				if holds[player] == hold and not hold.triggered then
					release(player)
				end
			end)
		else
			release(player)
		end
	end)

	prompt.Triggered:Connect(function(player: Player)
		if sustain then
			return
		end
		if prompt.HoldDuration <= 0 then
			if self:_allow(player) and valid(player) and allowed(player) then
				run(player)
			end
			return
		end
		local hold = holds[player]
		if not hold then
			-- completou sem nunca ter começado a segurar: cliente adulterado
			S.Guard:flag(player, "prompt sem segurar", 1)
			return
		end
		hold.triggered = true
		if not hold.refused and os.clock() - hold.at >= hold.own - HOLD_SLACK then
			conclude(player, hold)
		end
	end)

	prompt.TriggerEnded:Connect(function(player: Player)
		release(player)
	end)

	function handle.setEnabled(_self: any, enabled: boolean)
		if not handle._alive then
			return
		end
		prompt.Enabled = enabled
		if not enabled then
			handle:_releaseAll()
		end
	end
	function handle.setText(_self: any, action: string, object: string?)
		prompt.ActionText = action
		prompt.ObjectText = object or ""
	end
	function handle._releaseAll(_self: any)
		for player in table.clone(holds) do
			release(player)
		end
	end
	function handle._release(_self: any, player: Player)
		release(player)
	end
	-- solta quem se afastou, foi capturado ou perdeu a condição enquanto segurava
	function handle._review(_self: any)
		for player, hold in table.clone(holds) do
			if not hold.refused and not hold.done and not valid(player) then
				release(player)
			end
		end
	end
	function handle.destroy(_self: any)
		if not handle._alive then
			return
		end
		handle._alive = false
		self._handles[handle] = nil
		handle:_releaseAll()
		prompt:Destroy()
	end
	-- o objeto pode ser destruído por quem o criou, sem passar por destroy()
	prompt.Destroying:Connect(function()
		if handle._alive then
			handle._alive = false
			self._handles[handle] = nil
			handle:_releaseAll()
		end
	end)

	self._handles[handle] = true
	prompt.Parent = anchor
	return handle :: Api.InteractHandle
end

-- Pressa ou lentidão das mãos em ações longas com tempo próprio (resgates): bandagem acelera, relógio atrasado atrasa.
function Interact:_handSpeed(player: Player): number
	local equipment: any = S.Equipment
	return if equipment and equipment.handSpeed then equipment:handSpeed(player) else 1
end

function Interact:start()
	S.Crew.StatusChanged:Connect(function(member: Api.CrewMember, status: string)
		if status ~= "active" then
			self:_releasePlayer(member.player)
		end
	end)
end

function Interact:_releasePlayer(player: Player)
	for handle in table.clone(self._handles) do
		handle:_release(player)
	end
end

function Interact:playerRemoving(player: Player)
	self:_releasePlayer(player)
	self._buckets[player] = nil
	self._toasts[player] = nil
end

function Interact:tick(_exp: Api.Expedition, _dt: number)
	for handle in table.clone(self._handles) do
		handle:_review()
	end
end

function Interact:onFinish(_exp: Api.Expedition)
	for handle in table.clone(self._handles) do
		handle:_releaseAll()
	end
end

return Interact
