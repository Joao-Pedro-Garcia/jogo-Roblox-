--!strict
--[[
	Capture — a linha do tempo de toda captura: grab → hold → rescue | death. As criaturas criam a CONDIÇÃO de resgate;
	os prazos, a Presença e o fim são sempre decididos aqui, para que nenhuma captura fique pendurada.

	Regra que impede a partida de travar: a equipe nunca fica sem ninguém de pé enquanto houver alguém com chance de resgate.
	O último a cair volta para a recepção, com uma Presença a menos ("um posto não pode ficar vago").
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local CreaturesConfig = require(Shared.Config.Creatures)
local Net = require(Shared.Net)
local Progress = require(Shared.Config.Progress)
local Struggle = require(Shared.Config.Struggle)
local Types = require(Shared.Types)
local Api = require(script.Parent.Parent.Api)
local S = require(script.Parent.Parent.Services)
local Sfx = require(script.Parent.Parent.Sfx)

local RESCUE_TIME = 2.2 -- cinemática de soltura
local RELEASE_TIME = 0.6 -- captura anulada: corte rápido
local IMMUNE_AFTER = 9 -- segundos de respiro depois de solto
local FLOOR_SEARCH = 10

type State = Api.CaptureState & { last: boolean?, definitive: boolean?, eventData: { [string]: any }?, announced: boolean? }

local Capture: any = {
	rate = 0.25,
	_states = {} :: { [Player]: any },
	_immune = {} :: { [Player]: number },
}

local function now(): number
	return Workspace:GetServerTimeNow()
end

function Capture:start()
	Net.on("Struggle", function(player: Player)
		self:struggle(player)
	end)
	S.Crew.StatusChanged:Connect(function(member: Api.CrewMember, status: string, _previous: string)
		if status == "left" then
			local state = self._states[member.player]
			if state then
				self:_close(state, "cancelled")
			end
		end
		if status == "left" or status == "absent" or status == "captured" then
			self:_ensureSomeone()
		end
	end)
end

-- Cada puxão conta; o limite de frequência da mensagem impede que um programa faça isso num instante.
function Capture:struggle(player: Player)
	local state = self._states[player]
	if not state or not state.solo or state.phase ~= "hold" then
		return
	end
	Struggle.pull(Struggle.Of[state.spec.creature], state.struggle, now() - state.soloSince)
	self:_struggled(state)
end

function Capture:_struggled(state: any)
	local need = Struggle.Of[state.spec.creature].need
	state.player:SetAttribute("Struggle", state.struggle.value / need)
	if state.struggle.value >= need then
		state.player:SetAttribute("Struggle", 0)
		self:rescue(state.player, {})
	end
end

function Capture:of(player: Player): Api.CaptureState?
	return self._states[player]
end

function Capture:immune(player: Player): boolean
	return (self._immune[player] or 0) > now()
end

-- resgates com as mãos: a melhoria "mãos firmes" é daqui; bandagem e Relógio Atrasado entram pelo Interact
function Capture:rescueTime(player: Player, base: number): number
	local upgrade = Progress.Upgrades.maos_firmes
	return base * (1 - upgrade.step * S.Profiles:upgrade(player, "maos_firmes"))
end

local function send(state: any, phase: string, duration: number, extra: { [string]: any }?)
	local event: Types.CaptureEvent = {
		phase = phase :: any,
		kind = state.spec.creature,
		creatureId = state.spec.creatureId,
		victim = state.member.userId,
		t0 = now(),
		duration = duration,
		cframe = state.cframe,
		data = state.eventData,
	}
	for key, value in (extra or {}) :: { [string]: any } do
		(event :: any)[key] = value
	end
	Net.fireAll("Capture", event)
end

-- quem chega no meio precisa saber quem já está preso
function Capture:tell(player: Player)
	for _, state in self._states do
		if state.phase == "hold" then
			local left = math.max(0, state.deadline - now())
			Net.fire(player, "Capture", {
				phase = "hold",
				kind = state.spec.creature,
				creatureId = state.spec.creatureId,
				victim = state.member.userId,
				t0 = now(),
				duration = left,
				left = left,
				cframe = state.cframe,
				data = state.eventData,
				solo = state.solo,
			})
		end
	end
end

local function othersActive(player: Player): number
	local count = 0
	for _, member in S.Crew:active() do
		if member.player ~= player then
			count += 1
		end
	end
	return count
end

function Capture:begin(player: Player, spec: Api.CaptureSpec): boolean
	local exp = S.Session.exp
	local member = S.Crew:member(player)
	local def = CreaturesConfig[spec.creature]
	if not exp or exp.over or not def or not member or member.status ~= "active" then
		return false
	end
	if self._states[player] or self:immune(player) then
		return false
	end
	local state: any = {
		player = player,
		member = member,
		spec = spec,
		phase = "grab",
		t0 = now(),
		deadline = now() + def.grab,
		cframe = spec.cframe,
		trove = exp.trove:extend(),
		data = {},
		helpers = {},
		eventData = spec.grabData,
		-- sem Presença ou sem resgates restantes, esta é a última
		definitive = member.presence <= 0 or member.rescuesLeft <= 0,
	}
	self._states[player] = state
	S.Crew:stat(player, "captures", 1)
	S.Crew:losePresence(player)
	-- Se era o último de pé, _ensureSomeone (ouvindo esta mudança) decide quem volta a contar como ativo.
	S.Crew:setStatus(player, "captured")
	if self._states[player] ~= state then
		return true
	end
	S.Crew:freeze(player, spec.cframe)
	send(state, "grab", def.grab)
	state.trove:delay(def.grab, function()
		self:_afterGrab(state)
	end)
	return true
end

function Capture:_afterGrab(state: any)
	if self._states[state.player] ~= state or state.phase ~= "grab" then
		return
	end
	if state.definitive then
		self:kill(state.player)
		return
	end
	if othersActive(state.player) == 0 then
		-- ninguém virá: resta se debater. Consegue, solta-se ali mesmo; não consegue, acorda na recepção
		state.phase = "hold"
		state.solo, state.struggle, state.soloSince = true, { value = 0 }, now()
		state.player:SetAttribute("Struggle", 0)
		state.deadline = now() + Struggle.Time
		send(state, "hold", Struggle.Time, { left = Struggle.Time, solo = true })
		return
	end
	if state.last then
		-- alguém voltou a ficar de pé durante a cinemática: segue como captura comum
		state.last = nil
		S.Crew:setStatus(state.player, "captured")
	end
	local base = state.spec.hold or CreaturesConfig[state.spec.creature].hold
	local seconds = base * Balance.HoldPenalty ^ math.max(0, state.member.stats.captures - 1)
	state.phase = "hold"
	state.deadline = now() + seconds
	local ok, err = pcall(state.spec.onHold, state)
	if self._states[state.player] ~= state then
		return -- a criatura já resolveu (ou cancelou) dentro do próprio onHold
	end
	if not ok then
		S.Log:error("Capture", `condição de resgate de {state.spec.creature} falhou: {err}`)
		self:cancel(state.player)
		return
	end
	if not state.announced then
		self:hold(state.player, state.cframe)
	end
end

function Capture:hold(player: Player, cframe: CFrame, data: { [string]: any }?)
	local state = self._states[player]
	if not state or state.phase ~= "hold" then
		return
	end
	state.cframe = cframe
	state.announced = true
	if data then
		state.eventData = data
	end
	S.Crew:freeze(player, cframe)
	local left = math.max(0, state.deadline - now())
	send(state, "hold", left, { left = left })
end

-- move o cativo sem reenviar o evento (a maca andando, o passeio de mãos dadas): o cliente já tem a rota
function Capture:carry(player: Player, cframe: CFrame)
	local state = self._states[player]
	if state and state.phase == "hold" then
		state.cframe = cframe
		S.Crew:freeze(player, cframe)
	end
end

function Capture:_standingPlace(state: any): CFrame
	local exp = S.Session.exp
	if not exp then
		return state.cframe
	end
	local at = exp.world:toLocal(state.cframe.Position)
	local x, z = exp.nav:nearestWalkable(at.X, at.Z, FLOOR_SEARCH)
	if not x or not z then
		return (S.Crew :: any):arrival(1)
	end
	return CFrame.new(exp.world:toWorld(Vector3.new(x, exp.nav:floorAt(x, z), z))) * state.cframe.Rotation
end

-- fecha a captura uma única vez: avisa a criatura e desmonta prompts e tempos
function Capture:_close(state: any, outcome: string)
	if self._states[state.player] ~= state then
		return
	end
	self._states[state.player] = nil
	state.phase = if outcome == "death" then "death" else "rescue"
	if state.spec.onEnd then
		local ok, err = pcall(state.spec.onEnd, state, outcome)
		if not ok then
			S.Log:error("Capture", `fim da captura de {state.spec.creature}: {err}`)
		end
	end
	state.trove:clean()
end

function Capture:_free(state: any, where: CFrame)
	local player = state.player
	self._immune[player] = now() + IMMUNE_AFTER
	S.Crew:unfreeze(player, where)
	if state.member.status == "active" then
		player:SetAttribute("Status", "active") -- era o último de pé: só o atributo tinha mudado
	else
		S.Crew:setStatus(player, "active")
	end
end

function Capture:rescue(player: Player, by: { Player })
	local state = self._states[player]
	if not state or state.phase ~= "hold" then
		return
	end
	local ids = {}
	for _, helper in by do
		if helper ~= player and S.Crew:member(helper) then
			table.insert(ids, helper.UserId)
			S.Crew:stat(helper, "rescues", 1)
		end
	end
	state.member.rescuesLeft -= 1
	local where = self:_standingPlace(state)
	send(state, "rescue", RESCUE_TIME, { by = ids })
	Sfx.at("resgate_ok", where.Position, { range = 90 })
	self:_close(state, "rescued")
	self:_free(state, where);
	(S.Director :: any):relief("resgate")
end

-- O último de pé não é internado, arquivado nem revelado: acorda na recepção com uma Presença a menos.
function Capture:_returnLast(state: any)
	local player = state.player
	state.phase = "hold"
	state.member.rescuesLeft -= 1
	send(state, "rescue", RESCUE_TIME, { by = {} })
	self:_close(state, "rescued")
	self:_free(state, (S.Crew :: any):arrival(1))
	Net.fire(player, "Toast", "Um posto não pode ficar vago. Você acorda na recepção.", "bad")
	S.Radio:curator("Alguém precisa assinar a saída. Devolveram você à recepção. Câmbio.", 1.5);
	(S.Director :: any):relief("ultimo")
end

function Capture:_ensureSomeone()
	local exp = S.Session.exp
	if not exp or exp.over or #S.Crew:active() > 0 then
		return
	end
	local best: any, bestScore = nil, -math.huge
	for _, state in self._states do
		if state.player.Parent == Players and state.phase ~= "death" then
			-- primeiro quem já espera resgate, depois quem ainda está na cinemática; quem não tem mais volta fica por último
			local score = state.member.presence + (if state.phase == "hold" then 10 else 0) - (if state.definitive then 100 else 0)
			if score > bestScore then
				best, bestScore = state, score
			end
		end
	end
	if not best then
		return
	end
	if best.phase == "hold" then
		self:_returnLast(best)
	else
		-- Ainda na cinemática: conta como ativo sem anunciar mudança, para a partida não acabar no meio dela.
		-- _afterGrab o devolve à recepção (ou conclui a ausência, se era a última captura).
		best.last = true
		best.member.status = "active"
	end
end

function Capture:kill(player: Player)
	local state = self._states[player]
	if not state or state.phase == "death" then
		return
	end
	state.phase = "death"
	local duration = CreaturesConfig[state.spec.creature].death
	send(state, "death", duration)
	if state.spec.onDeath then
		task.spawn(function()
			local ok, err = pcall(state.spec.onDeath, state)
			if not ok then
				S.Log:error("Capture", `morte de {state.spec.creature}: {err}`)
			end
		end)
	end
	state.trove:delay(duration, function()
		if self._states[player] ~= state then
			return
		end
		local exp = S.Session.exp
		if exp and not exp.over then
			S.Inventory:dropAll(player, self:_standingPlace(state).Position)
			Sfx.to(player, "ausente")
		end
		-- a situação muda antes de fechar: quem ouvir o fim já encontra a pessoa Ausente
		self._states[player] = nil
		S.Crew:unfreeze(player)
		S.Crew:setStatus(player, "absent")
		self._states[player] = state
		self:_close(state, "death")
	end)
end

function Capture:cancel(player: Player)
	local state = self._states[player]
	if not state then
		return
	end
	local where = self:_standingPlace(state)
	send(state, "rescue", RELEASE_TIME, { by = {} })
	self:_close(state, "cancelled")
	if player.Parent == Players then
		(S.Crew :: any):refundPresence(player)
		self:_free(state, where)
	end
end

-- a criatura deixou de existir: ninguém fica preso por quem não está mais lá
function Capture:releaseFrom(creatureId: string)
	for player, state in table.clone(self._states) :: { [Player]: any } do
		if state.spec.creatureId == creatureId and state.phase ~= "death" then
			self:cancel(player)
		end
	end
end

function Capture:heldBy(creatureId: string): any
	for _, state in self._states do
		if state.spec.creatureId == creatureId then
			return state
		end
	end
	return nil
end

function Capture:tick(_exp: Api.Expedition, _dt: number)
	local clock = now()
	for player, state in table.clone(self._states) :: { [Player]: any } do
		if state.solo and state.phase == "hold" then
			Struggle.rest(Struggle.Of[state.spec.creature], state.struggle, self.rate)
			self:_struggled(state)
		end
		if state.phase == "hold" and clock >= state.deadline then
			if state.solo then
				self:_returnLast(state)
			else
				self:kill(player)
			end
		end
	end
end

function Capture:playerRemoving(player: Player)
	self._immune[player] = nil
end

-- A expedição acabou com alguém preso: a situação da pessoa fica como está (os resultados precisam dela), o resto se desfaz.
function Capture:onFinish(_exp: Api.Expedition)
	for _, state in table.clone(self._states) :: { [Player]: any } do
		self:_close(state, "cancelled")
	end
	table.clear(self._states)
end

function Capture:onCleanup(_exp: Api.Expedition)
	table.clear(self._states)
	table.clear(self._immune)
end

return Capture
