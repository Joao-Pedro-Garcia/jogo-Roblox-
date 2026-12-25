--!strict
--[[
	Crew — quem está na expedição e em que situação: posição, sala, olhar, postura, Presença, esconderijo e plateia.
	Velocidade, postura e distância são medidas aqui, não aceitas do cliente. Só Crew move, prende ou solta um corpo.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local Net = require(Shared.Net)
local PropDefs: any = require(Shared.Gen.PropDefs)
local Signal = require(Shared.Util.Signal)
local Types = require(Shared.Types)
local Api = require(script.Parent.Parent.Api)
local S = require(script.Parent.Parent.Services)
local Sfx = require(script.Parent.Parent.Sfx)

local STAND = 3 -- altura do HumanoidRootPart acima do piso
local STAND_SLACK = 2.4 -- abaixo disto a referência é o chão, não o tronco
local TELEPORT_GRACE = 2 -- segundos que o Guard ignora depois de um deslocamento nosso
local SPAWN_SPREAD = 2.5 -- distância entre pessoas quando faltam pontos de chegada
local SPEED_SMOOTH = 0.55 -- peso da leitura nova na velocidade medida
local RUN_FACTOR = 1.22 -- acima de andar * isto, é corrida, diga o cliente o que disser
local CROUCH_FACTOR = 1.35 -- acima de agachar * isto, não está agachado
local MAX_STEP_SPEED = Balance.Move.run * 1.6 -- acima disto foi teleporte, não conta na distância percorrida

local EYE, CHEST = 5, 5.4 -- alturas a partir do piso: olhos da pessoa, peito de quem é observado
local HIDE_MIN = 0.9 -- segundos antes de o movimento contar como pedido para sair
local LYING_HEIGHT = 0.7 -- do piso ao centro do corpo deitado
local STREAM_TIMEOUT = 12
local HIDE_PUSH = 0.3 -- quanto tempo é preciso empurrar para sair
local HIDE_EXIT = 3.2 -- studs à frente do esconderijo
local HIDE_DISTANCE = 7

local SIGNAL_COOLDOWN = 45
local SIGNAL_FLICKER = 1.8
local EXTRACT_DELAY = 6 -- a cinemática de saída termina antes de virar plateia
local ABSENT_DELAY = 1.2
local COLLAPSE_DELAY = 2.5 -- queda ou corpo destruído fora de uma captura

local LYING = { "cama", "maca", "leito", "beliche" } -- móveis em que a pessoa se esconde embaixo

type Hiding = { spotId: number, since: number, push: number }
type Watch = { focus: Player?, nextSignal: number, targets: string }

local Crew: any = {
	StatusChanged = Signal.new(),
	rate = 0.25,
	_members = {} :: { Api.CrewMember },
	_byPlayer = {} :: { [Player]: Api.CrewMember },
	_exp = nil :: Api.Expedition?,
	_track = {} :: { [Player]: Vector3 },
	_hiding = {} :: { [Player]: Hiding },
	_occupied = {} :: { [number]: Player },
	_hideHandles = {} :: { [number]: Api.InteractHandle },
	_frozen = {} :: { [Player]: boolean },
	_watch = {} :: { [Player]: Watch },
}

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return if character then character:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function newStats(): Api.PersonalStats
	return {
		documents = 0,
		artifacts = 0,
		value = 0,
		rescues = 0,
		captures = 0,
		tasks = 0,
		secrets = 0,
		names = 0,
		distance = 0,
		resourcesUsed = 0,
		creaturesEscaped = {},
		creaturesSeen = {},
	}
end

-- ===== mensagens =====
local function aliveBody(player: Player): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return rootOf(player) ~= nil and humanoid ~= nil and humanoid.Health > 0
end

function Crew:init()
	Net.on("Look", function(player: Player, direction: Vector3)
		local member = self._byPlayer[player]
		if member and member.status == "active" then
			member.look = direction.Unit
		end
	end)
	Net.on("Stance", function(player: Player, stance: string)
		local member = self._byPlayer[player]
		if not member or member.status ~= "active" then
			return
		end
		(member :: any).claimed = stance
		-- escondido: pedir para andar ou correr é pedir para sair
		local hiding = self._hiding[player]
		if hiding and stance ~= "crouch" and Workspace:GetServerTimeNow() - hiding.since > HIDE_MIN then
			self:leaveHide(player)
		end
	end)
	Net.on("SpectateTarget", function(player: Player, userId: number)
		local watch = self._watch[player]
		local target = Players:GetPlayerByUserId(userId)
		local member = if target then self._byPlayer[target] else nil
		if watch and target and member and (member.status == "active" or member.status == "captured") then
			watch.focus = target
			self:_refocus(player)
		end
	end)
	Net.on("SpectatorSignal", function(player: Player)
		self:_signal(player)
	end)
end

-- ===== entrada na expedição =====
function Crew:_resetAttributes(player: Player)
	player:SetAttribute("Status", "active")
	player:SetAttribute("Presence", Balance.Presence)
	player:SetAttribute("Hidden", false)
	player:SetAttribute("HeldBy", "")
	player:SetAttribute("NameMask", 0)
	player:SetAttribute("MutedUntil", 0)
	player:SetAttribute("Threat", 0)
	player:SetAttribute("RoomId", 0)
	player:SetAttribute("Stance", "walk")
	player:SetAttribute("PullStrength", 0)
end

function Crew:_add(player: Player): Api.CrewMember
	self:_resetAttributes(player)
	local member: Api.CrewMember = {
		player = player,
		userId = player.UserId,
		name = player.DisplayName,
		status = "active",
		presence = Balance.Presence,
		rescuesLeft = Balance.RescuesPerPlayer,
		roomId = 0,
		position = Vector3.zero,
		look = Vector3.new(0, 0, -1),
		stance = "walk",
		speed = 0,
		erased = false,
		bandaged = false,
		joinedAt = Workspace:GetServerTimeNow(),
		outcome = nil,
		stats = newStats(),
	}
	table.insert(self._members, member)
	self._byPlayer[player] = member
	return member
end

function Crew:enlist(exp: Api.Expedition, players: { Player })
	self:_forget()
	self._exp = exp
	for _, player in players do
		self:_add(player)
	end
end

-- Reforço: entra no meio, na recepção. Quem saiu e voltou reencontra a própria ficha, com a Presença que tinha.
function Crew:enlistLate(player: Player): boolean
	local exp = self._exp
	if not exp or exp.over or not S.Session:canJoinLate() then
		return false
	end
	local current = self._byPlayer[player]
	if current then
		return false
	end
	local member: any
	for _, old in self._members do
		if old.userId == player.UserId and old.status == "left" then
			if (old :: any).gone then
				return false -- já era Ausente quando saiu: não há segunda via
			end
			member = old
			self:_resetAttributes(player)
			member.player = player
			member.status = "active"
			self._byPlayer[player] = member
			player:SetAttribute("Presence", member.presence)
			break
		end
	end
	member = member or self:_add(player)
	S.Inventory:equipLoadout(player)
	player:SetAttribute("Phase", "expedition")
	self:_arrive(member, #self._members)
	S.Investigation:sync(player)
	S.Radio:curator(`Reforço na recepção: {player.DisplayName}. Contem de novo. Câmbio.`, 1)
	return true
end

local function spotsOf(exp: Api.Expedition, kind: string): { Types.Spot }
	local list = {}
	for _, spot in exp.layout.spots do
		if spot.kind == kind then
			table.insert(list, spot)
		end
	end
	return list
end

function Crew:arrival(index: number): CFrame
	local exp = self._exp :: Api.Expedition
	local spots = spotsOf(exp, "spawn")
	if #spots == 0 then
		-- sem ponto marcado (não passa no validador, mas ninguém pode nascer no vazio): meio da sala de entrada
		local rect = exp.layout.rooms[exp.layout.entranceRoomId].rect
		local x = (rect.x0 - 1 + rect.x1) / 2 * Balance.TILE + ((index % 3) - 1) * SPAWN_SPREAD
		local z = (rect.z0 - 1 + rect.z1) / 2 * Balance.TILE + (math.floor(index / 3) % 2) * SPAWN_SPREAD
		return CFrame.new(exp.world:toWorld(Vector3.new(x, exp.nav:floorAt(x, z), z)))
	end
	return exp.world:spotCFrame(spots[(index - 1) % #spots + 1].id)
end

function Crew:_arrive(member: Api.CrewMember, index: number)
	local player = member.player
	local exp = self._exp
	task.spawn(function()
		if not aliveBody(player) then
			local ok, err = pcall(function()
				player:LoadCharacterAsync()
			end)
			if not ok then
				S.Log:warn("Crew", `personagem de {player.Name} não carregou: {err}`)
			end
		end
		if self._exp ~= exp or player.Parent ~= Players or member.status ~= "active" then
			return
		end
		self:teleport(player, self:arrival(index))
		self:unfreeze(player)
		self:_watchBody(member)
	end)
end

function Crew:onExpedition(exp: Api.Expedition)
	-- a recepção fica a 4000 studs da base: começa a chegar ao aparelho durante a descida, não depois dela
	for index, member in self._members do
		local goal = self:arrival(index).Position
		task.spawn(function()
			pcall(function()
				member.player:RequestStreamAroundAsync(goal, STREAM_TIMEOUT)
			end)
		end)
	end
	for _, spot in spotsOf(exp, "hide") do
		self:_buildHide(exp, spot)
	end
end

function Crew:onBegin(_exp: Api.Expedition)
	for index, member in self._members do
		if member.status == "active" then
			member.player:SetAttribute("Phase", "expedition")
			self:_arrive(member, index)
		end
	end
end

-- Corpo perdido fora de uma captura (reset, queda): custa uma Presença e a pessoa acorda na recepção.
function Crew:_watchBody(member: Api.CrewMember)
	local exp = self._exp
	local character = member.player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not exp or not humanoid then
		return
	end
	exp.trove:connect(humanoid.Died, function()
		if self._exp ~= exp or exp.over or member.player.Character ~= character then
			return
		end
		self:_collapse(exp, member)
	end)
end

function Crew:_collapse(exp: Api.Expedition, member: Api.CrewMember)
	local player = member.player
	if member.status ~= "active" and member.status ~= "captured" then
		return
	end
	self:_clearHide(player)
	local held = S.Capture:of(player)
	exp.trove:delay(COLLAPSE_DELAY, function()
		if player.Parent ~= Players or (member.status ~= "active" and member.status ~= "captured") then
			return
		end
		if held or S.Capture:of(player) then
			-- trocar de corpo não é jeito de escapar: volta para onde estava preso
			pcall(function()
				player:LoadCharacterAsync()
			end)
			local state = S.Capture:of(player)
			if state then
				self:freeze(player, state.cframe)
			elseif member.status == "active" then
				self:teleport(player, self:arrival(1))
			end
			self:_watchBody(member)
			return
		end
		if member.presence <= 0 then
			S.Inventory:dropAll(player, member.position)
			self:setStatus(player, "absent")
			return
		end
		self:losePresence(player)
		-- o que carregava fica onde caiu: desistir do corpo não é atalho para casa
		S.Inventory:dropAll(player, member.position)
		pcall(function()
			player:LoadCharacterAsync()
		end)
		if player.Parent == Players and member.status == "active" and not exp.over then
			self:teleport(player, self:arrival(1))
			self:_watchBody(member)
			Net.fire(player, "Toast", "Você acorda na recepção. A foto do seu crachá está mais clara.", "bad")
		end
	end)
end

-- ===== consultas =====
function Crew:member(player: Player): Api.CrewMember?
	return self._byPlayer[player]
end

function Crew:all(): { Api.CrewMember }
	return self._members
end

function Crew:active(): { Api.CrewMember }
	local list = {}
	for _, member in self._members do
		if member.status == "active" then
			table.insert(list, member)
		end
	end
	return list
end

function Crew:hidden(player: Player): number?
	local hiding = self._hiding[player]
	return if hiding then hiding.spotId else nil
end

function Crew:alone(player: Player, radius: number): boolean
	local me = self._byPlayer[player]
	if not me then
		return true
	end
	for _, other in self._members do
		if other ~= me and other.status == "active" and flat(other.position - me.position).Magnitude <= radius then
			return false
		end
	end
	return true
end

-- Quem está REALMENTE vendo este ponto: dentro do cone do olhar, no alcance e sem parede ou porta fechada no meio.
function Crew:anyoneSees(position: Vector3, angle: number, range: number): { Player }
	local exp = self._exp
	local out = {}
	if not exp then
		return out
	end
	local limit = math.cos(math.rad(angle))
	local target = exp.world:toLocal(position)
	local closed = S.Doors:closedForSight()
	for _, member in self._members do
		if member.status == "active" and member.roomId > 0 then
			local delta = flat(position - member.position)
			local distance = delta.Magnitude
			local look = member.look
			-- do olho da pessoa ao peito do alvo, em três dimensões: olhar para o chão é uma defesa de verdade
			local gaze = delta + Vector3.new(0, CHEST - EYE + position.Y - (member.position.Y - STAND), 0)
			if distance <= range and look.Magnitude > 0.05 then
				if distance < 1 or look.Unit:Dot(gaze.Unit) >= limit then
					local eye = exp.world:toLocal(member.position)
					if exp.nav:sees(eye.X, eye.Z, target.X, target.Z, closed) then
						table.insert(out, member.player)
					end
				end
			end
		end
	end
	return out
end

-- ===== situação e Presença =====
function Crew:setStatus(player: Player, status: string)
	local member = self._byPlayer[player]
	if not member or member.status == status then
		return
	end
	local previous = member.status
	member.status = status
	if status ~= "active" then
		self:_clearHide(player)
	end
	if player.Parent == Players then
		player:SetAttribute("Status", status)
		if status ~= "active" then
			player:SetAttribute("HeldBy", "")
			player:SetAttribute("PullStrength", 0)
			player:SetAttribute("Threat", 0)
		end
	end
	self.StatusChanged:Fire(member, status, previous)
	local exp = self._exp
	if exp and (status == "absent" or status == "extracted") then
		exp.trove:delay(if status == "absent" then ABSENT_DELAY else EXTRACT_DELAY, function()
			if member.status == status and player.Parent == Players and not exp.over then
				self:_spectate(player)
			end
		end)
	end
end

function Crew:losePresence(player: Player): number
	local member = self._byPlayer[player]
	if not member then
		return 0
	end
	member.presence = math.max(0, member.presence - 1)
	player:SetAttribute("Presence", member.presence)
	return member.presence
end

-- uma vez por pessoa por expedição
function Crew:restorePresence(player: Player): boolean
	local member = self._byPlayer[player]
	if not member or member.bandaged or member.presence >= Balance.Presence then
		return false
	end
	member.bandaged = true
	member.presence += 1
	player:SetAttribute("Presence", member.presence)
	return true
end

-- captura anulada (a criatura sumiu no meio): devolve o que ela tinha levado, sem gastar a recuperação da pessoa
function Crew:refundPresence(player: Player)
	local member = self._byPlayer[player]
	if member then
		member.presence = math.min(Balance.Presence, member.presence + 1)
		player:SetAttribute("Presence", member.presence)
	end
end

function Crew:stat(player: Player, key: string, delta: number)
	local member = self._byPlayer[player]
	local stats: any = member and member.stats
	if stats and type(stats[key]) == "number" then
		stats[key] += delta
	end
end

function Crew:escaped(player: Player, creatureKind: string)
	local member = self._byPlayer[player]
	if member then
		member.stats.creaturesEscaped[creatureKind] = true
	end
end

function Crew:saw(player: Player, creatureKind: string)
	local member = self._byPlayer[player]
	if member then
		member.stats.creaturesSeen[creatureKind] = true
	end
end

-- ===== mover, prender, soltar =====
-- A referência costuma ser um ponto do chão; o corpo precisa ficar de pé em cima dele.
function Crew:_standing(cframe: CFrame): CFrame
	local exp = self._exp
	if not exp then
		return cframe
	end
	local at = exp.world:toLocal(cframe.Position)
	if exp.nav:roomAt(at.X, at.Z) == 0 then
		return cframe
	end
	local height = at.Y - exp.nav:floorAt(at.X, at.Z)
	if height > -1 and height < STAND_SLACK then
		return cframe + Vector3.new(0, STAND - height, 0)
	end
	return cframe
end

function Crew:teleport(player: Player, cframe: CFrame)
	local character = player.Character
	local root = rootOf(player)
	if not character or not root then
		return
	end
	local goal = self:_standing(cframe)
	S.Guard:allowTeleport(player, TELEPORT_GRACE)
	character:PivotTo(goal)
	root.AssemblyLinearVelocity = Vector3.zero
	self._track[player] = goal.Position
	local member = self._byPlayer[player]
	if member then
		member.position = goal.Position
		member.speed = 0
		self:_locate(member)
	end
end

function Crew:freeze(player: Player, cframe: CFrame?)
	local root = rootOf(player)
	self._frozen[player] = true
	if root then
		root.Anchored = true
		if cframe then
			self:teleport(player, cframe)
		end
	end
end

function Crew:unfreeze(player: Player, cframe: CFrame?)
	self._frozen[player] = nil
	local root = rootOf(player)
	if root then
		if cframe then
			self:teleport(player, cframe)
		else
			S.Guard:allowTeleport(player, TELEPORT_GRACE)
		end
		root.Anchored = false
	end
end

function Crew:frozen(player: Player): boolean
	return self._frozen[player] == true
end

-- ===== esconderijos =====
local function hideName(kind: string): string
	for _, word in LYING do
		if string.find(kind, word, 1, true) then
			return "Embaixo do leito"
		end
	end
	return "Armário"
end

function Crew:_buildHide(exp: Api.Expedition, spot: Types.Spot)
	local target: Instance? = if spot.propId then exp.world.props[spot.propId] else nil
	local propKind = if spot.propId then exp.layout.props[spot.propId].kind else ""
	if not target then
		local part = Instance.new("Part")
		part.Name = "Esconderijo"
		part.Size = Vector3.new(1, 1, 1)
		part.Transparency = 1
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CFrame = exp.world:spotCFrame(spot.id) + Vector3.new(0, STAND, 0)
		part.Parent = exp.world.root
		exp.trove:add(part)
		target = part
	end
	local name = hideName(propKind)
	local handle = S.Interact:add(target :: Instance, {
		action = "ESCONDER-SE",
		object = name,
		hold = 0.35,
		distance = HIDE_DISTANCE,
		lineOfSight = false,
		can = function(player: Player): (boolean, string?)
			local occupant = self._occupied[spot.id]
			if occupant == player then
				return true
			elseif occupant then
				return false, "Já tem alguém aí dentro."
			elseif S.Capture:of(player) or self._frozen[player] then
				return false
			elseif (player:GetAttribute("HeldBy") or "") ~= "" then
				return false, "Alguém está segurando a sua mão."
			end
			return true
		end,
		run = function(player: Player)
			if self._occupied[spot.id] == player then
				self:leaveHide(player)
			elseif not self._hiding[player] then
				self:enterHide(player, spot.id)
			end
		end,
	})
	exp.trove:add(function()
		handle:destroy()
	end)
	self._hideHandles[spot.id] = handle
end

function Crew:enterHide(player: Player, spotId: number)
	local exp = self._exp
	local member = self._byPlayer[player]
	if not exp or not member or member.status ~= "active" or self._occupied[spotId] then
		return
	end
	self._occupied[spotId] = player
	self._hiding[player] = { spotId = spotId, since = Workspace:GetServerTimeNow(), push = 0 }
	local propId = exp.layout.spots[spotId].propId
	local place = exp.world:spotCFrame(spotId)
	local lying = hideName(if propId then exp.layout.props[propId].kind else "") ~= "Armário"
	self:freeze(player, place)
	local character = player.Character
	if lying and character then
		-- deitado embaixo do leito, ao comprido, rosto para o lado de fora
		local floor = place.Position.Y
			- (
				place.Position.Y
				- exp.world:toWorld(Vector3.new(0, exp.nav:floorAt(exp.layout.spots[spotId].x, exp.layout.spots[spotId].z), 0)).Y
			)
		character:PivotTo(
			CFrame.new(place.Position.X, floor + LYING_HEIGHT, place.Position.Z) * place.Rotation * CFrame.Angles(math.rad(90), 0, 0)
		)
	end
	player:SetAttribute("HideKind", if lying then "leito" else "armario")
	player:SetAttribute("HidePlace", place)
	local def = if propId then PropDefs[exp.layout.props[propId].kind] else nil
	player:SetAttribute("HideDepth", if def then def.d / 2 else 1)
	player:SetAttribute("Hidden", true)
	Sfx.at("gaveta", member.position, { volume = 0.35, range = 40 })
	local handle = self._hideHandles[spotId]
	if handle then
		handle:setText("SAIR", nil)
	end
	S.Creatures:event("hid", { player = player, spotId = spotId })
end

-- desfaz o esconderijo sem mover a pessoa (captura, saída do jogo)
function Crew:_clearHide(player: Player): number?
	local hiding = self._hiding[player]
	if not hiding then
		return nil
	end
	self._hiding[player] = nil
	self._occupied[hiding.spotId] = nil
	self._frozen[player] = nil
	if player.Parent == Players then
		player:SetAttribute("Hidden", false)
	end
	local exp = self._exp
	local handle = self._hideHandles[hiding.spotId]
	if handle and exp then
		local propId = exp.layout.spots[hiding.spotId].propId
		handle:setText("ESCONDER-SE", hideName(if propId then exp.layout.props[propId].kind else ""))
	end
	return hiding.spotId
end

function Crew:leaveHide(player: Player)
	local exp = self._exp
	local spotId = self:_clearHide(player)
	if not spotId or not exp then
		return
	end
	local spot = exp.world:spotCFrame(spotId)
	local front = spot * CFrame.new(0, 0, -HIDE_EXIT)
	local at = exp.world:toLocal(front.Position)
	local x, z = exp.nav:nearestWalkable(at.X, at.Z, HIDE_DISTANCE)
	local goal = if x and z then CFrame.new(exp.world:toWorld(Vector3.new(x, exp.nav:floorAt(x, z), z))) * spot.Rotation else front
	self:unfreeze(player, goal)
	Sfx.at("gaveta", goal.Position, { volume = 0.35, range = 40 })
end

function Crew:_updateHiding(player: Player, dt: number)
	local hiding = self._hiding[player]
	if not hiding or Workspace:GetServerTimeNow() - hiding.since < HIDE_MIN then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.MoveDirection.Magnitude > 0.2 then
		hiding.push += dt
		if hiding.push >= HIDE_PUSH then
			self:leaveHide(player)
		end
	else
		hiding.push = 0
	end
end

-- ===== plateia (Ausentes e quem já saiu) =====
function Crew:_spectate(player: Player)
	if self._watch[player] then
		return
	end
	self._watch[player] = { focus = nil, nextSignal = 0, targets = "" }
	player:SetAttribute("Phase", "spectating")
	local character = player.Character
	player.Character = nil
	if character then
		character:Destroy()
	end
	self:_refocus(player)
end

function Crew:_stopSpectating(player: Player)
	if not self._watch[player] then
		return
	end
	self._watch[player] = nil
	if player.Parent == Players then
		player.ReplicationFocus = nil
		Net.fire(player, "Spectate", { active = false, targets = {} })
	end
end

function Crew:_refocus(player: Player)
	local watch = self._watch[player]
	if not watch then
		return
	end
	local targets, ids = {}, {}
	for _, wanted in { "active", "captured" } do
		for _, member in self._members do
			if member.status == wanted and rootOf(member.player) then
				table.insert(targets, member.player)
				table.insert(ids, member.userId)
			end
		end
	end
	if not watch.focus or not table.find(targets, watch.focus) then
		watch.focus = targets[1]
	end
	local focus = watch.focus
	player.ReplicationFocus = if focus then rootOf(focus) else nil
	-- quem está sendo observado vem primeiro: é nele que o sinal acontece
	if focus then
		local index = table.find(ids, focus.UserId)
		if index and index > 1 then
			table.remove(ids, index)
			table.insert(ids, 1, focus.UserId)
		end
	end
	local signature = table.concat(ids, ",")
	if signature ~= watch.targets then
		watch.targets = signature
		Net.fire(player, "Spectate", { active = true, targets = ids, focus = if focus then focus.UserId else nil })
	end
end

-- O único gesto que resta a quem não está mais lá: uma lâmpada que hesita perto de um colega.
function Crew:_signal(player: Player)
	local watch = self._watch[player]
	local member = self._byPlayer[player]
	if not watch or not member or member.status ~= "absent" then
		return
	end
	local now = Workspace:GetServerTimeNow()
	if now < watch.nextSignal then
		Net.fire(player, "Toast", `A lâmpada ainda está quente. {math.ceil(watch.nextSignal - now)} s.`, "info")
		return
	end
	local focus = watch.focus and self._byPlayer[watch.focus]
	if not focus or focus.roomId == 0 then
		return
	end
	watch.nextSignal = now + SIGNAL_COOLDOWN
	S.Power:flicker(focus.roomId, SIGNAL_FLICKER)
	Sfx.at("luz_liga", focus.position, { volume = 0.5, range = 60 })
	Net.fire(player, "Toast", `A luz piscou perto de {focus.name}.`, "story")
end

-- ===== relógio =====
function Crew:_locate(member: Api.CrewMember)
	local exp = self._exp
	if not exp then
		return
	end
	local at = exp.world:toLocal(member.position)
	local roomId = exp.nav:roomAt(at.X, at.Z)
	-- em cima da soleira a malha pode responder 0: mantém a última sala conhecida
	if roomId ~= 0 and roomId ~= member.roomId then
		member.roomId = roomId
		member.player:SetAttribute("RoomId", roomId)
	end
end

function Crew:_measure(member: Api.CrewMember, dt: number)
	local root = rootOf(member.player)
	if not root then
		return
	end
	local position = root.Position
	local last = self._track[member.player] or position
	self._track[member.player] = position
	local moved = flat(position - last).Magnitude
	local speed = if dt > 0 then moved / dt else 0
	if speed > MAX_STEP_SPEED or self._frozen[member.player] then
		speed = 0
	else
		member.stats.distance += moved
	end
	member.speed += (speed - member.speed) * SPEED_SMOOTH
	member.position = position
	self:_locate(member)
	-- a postura vale o que o corpo faz, não o que o cliente declara
	local claimed = (member :: any).claimed or "walk"
	local move = Balance.Move
	local tooFastToCrouch = claimed == "crouch" and member.speed > move.crouch * CROUCH_FACTOR
	local tooSlowToRun = claimed == "run" and member.speed < move.walk
	local stance = claimed
	if member.speed > move.walk * RUN_FACTOR then
		stance = "run"
	elseif tooFastToCrouch or tooSlowToRun then
		stance = "walk"
	end
	if stance ~= member.stance then
		member.stance = stance
		member.player:SetAttribute("Stance", stance)
	end
end

function Crew:tick(_exp: Api.Expedition, dt: number)
	for _, member in self._members do
		if member.status == "active" or member.status == "captured" then
			self:_measure(member, dt)
			if member.status == "active" then
				self:_updateHiding(member.player, dt)
			end
		end
	end
	for player in table.clone(self._watch) :: { [Player]: Watch } do
		if player:GetAttribute("Phase") == "base" then
			self:_stopSpectating(player) -- voltou ao Depósito 9 por vontade própria
		else
			self:_refocus(player)
		end
	end
end

-- ===== saída =====
function Crew:playerRemoving(player: Player)
	local member = self._byPlayer[player]
	self._watch[player] = nil
	if member then
		local inside = member.status == "active" or member.status == "captured"
		if inside and self._exp and not self._exp.over then
			-- o que a pessoa carregava fica onde ela sumiu: a equipe não perde a missão por uma queda de conexão
			local ok, err = pcall(function()
				S.Inventory:dropAll(player, member.position)
			end)
			if not ok then
				S.Log:error("Crew", `largar itens de {player.Name}: {err}`)
			end
		end
		(member :: any).gone = member.status == "absent" or member.status == "captured"
		if member.status ~= "extracted" then
			self:setStatus(player, "left")
		end
	end
	self:_clearHide(player)
	self._byPlayer[player] = nil
	self._track[player] = nil
	self._frozen[player] = nil
end

function Crew:_forget()
	for player in table.clone(self._watch) do
		self:_stopSpectating(player)
	end
	for _, member in self._members do
		local player = member.player
		if player.Parent == Players then
			self:_resetAttributes(player)
			if self._frozen[player] then
				self:unfreeze(player)
			end
		end
	end
	table.clear(self._byPlayer)
	table.clear(self._track)
	table.clear(self._hiding)
	table.clear(self._occupied)
	table.clear(self._hideHandles)
	table.clear(self._frozen)
	self._members = {}
	self._exp = nil
end

function Crew:onFinish(_exp: Api.Expedition)
	for _, member in self._members do
		self:_clearHide(member.player)
	end
	for player in table.clone(self._watch) do
		self:_stopSpectating(player)
	end
	for player in table.clone(self._frozen) do
		self:unfreeze(player)
	end
end

function Crew:onCleanup(_exp: Api.Expedition)
	self:_forget()
end

return Crew
