--!strict
--[[
	Doors — estado autoritativo das portas. O servidor muda atributos e a colisão da folha; o cliente anima.
	`Dir`: 1 = a folha abre para o lado +Z do mapa (parede em "x") ou +X (parede em "z"); -1 = para o outro lado.
	Abre sempre para longe de quem empurra. Nunca fecha com alguém no vão.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local Items = require(Shared.Config.Items)
local Secrets = require(Shared.Config.Secrets)
local Signal = require(Shared.Util.Signal)
local Types = require(Shared.Types)
local Common = require(script.Parent.Parent.Expedition.Common)
local Sfx = require(script.Parent.Parent.Sfx)
local S = require(script.Parent.Parent.Services)
local Api = require(script.Parent.Parent.Api)

type DoorState = {
	id: number,
	def: Types.Door,
	model: Model?,
	leaves: { BasePart },
	center: Vector3, -- mundo, meia altura
	open: boolean,
	lock: string,
	wedged: boolean,
	busy: number, -- instante do último acionamento
	handle: Api.InteractHandle?,
	number: number,
}

local TOGGLE_COOLDOWN = 0.35
local AJAR_CHANCE = 0.16 -- portas que já amanhecem abertas: dão profundidade ao corredor
local GAP_DEPTH = 1.9 -- meia profundidade do vão considerada "ocupada"
local GAP_MARGIN = 0.8
local PRY_TIME = { gazua = 6, pe_de_cabra = 2.6, alicate = 1.2, chave = 0.6 }
local EXAMINE_TIME = 2
local EXAMINE_DISTANCE = 6
local EXAMINE_DOT = 0.45 -- precisa estar olhando para o disfarce
local FORCE_BEAT = 1.1
local WEDGE_FACTOR = 1.8 -- quanto o calço atrasa quem força a porta
local CROUCH_NOISE = 0.45

local OPENED_BY: { [string]: { string } } = {
	key = { "gazua", "pe_de_cabra" },
	crowbar = { "pe_de_cabra" },
	code = { "pe_de_cabra" },
	chain = { "alicate" },
	power = {},
}
local LOCK_REASON: { [string]: string } = {
	key = "Trancada à chave. Gazua ou pé de cabra também resolvem.",
	crowbar = "Emperrada. Só com um pé de cabra.",
	chain = "Acorrentada. Precisa de um corta-vergalhão.",
	power = "Trava elétrica sem energia. É preciso religar o circuito.",
	code = "Fechadura de segredo. A combinação deve estar anotada em algum papel.",
}
local DISGUISE: { [string]: string } = {
	estante = "ESTANTE",
	armario = "ARMÁRIO",
	painel = "PAINEL",
	azulejo = "AZULEJO",
	quadro = "QUADRO",
}

local Doors: any = {
	Changed = Signal.new(),
	rate = 0.5,
	_doors = {} :: { [number]: DoorState },
	_truth = {} :: { [number]: boolean },
	_shown = {} :: { [number]: boolean },
	_anyLockUsed = {} :: { [number]: boolean },
	_exp = nil :: Api.Expedition?,
}

local function sync(state: DoorState)
	local model = state.model
	if model then
		model:SetAttribute("Open", state.open)
		model:SetAttribute("Locked", state.lock)
		model:SetAttribute("Wedge", state.wedged)
	end
	for _, leaf in state.leaves do
		leaf.CanCollide = not state.open
		leaf.CanQuery = not state.open
	end
	local handle = state.handle
	if handle and state.def.kind ~= "hidden" then
		local object = if state.number > 0 then "Porta " .. state.number else "Porta"
		if state.wedged then
			handle:setText("TIRAR CALÇO", object)
		elseif state.lock ~= "" then
			handle:setText("DESTRANCAR", object)
		else
			handle:setText(if state.open then "FECHAR" else "ABRIR", object)
		end
	end
	Doors.Changed:Fire(state.id)
end

-- lado (+1/-1) da parede em que um ponto está
local function sideOf(state: DoorState, position: Vector3): number
	local exp = Doors._exp :: Api.Expedition
	local p = exp.world:toLocal(position)
	local across = if state.def.axis == "x" then p.Z - state.def.z else p.X - state.def.x
	return if across >= 0 then 1 else -1
end

function Doors:_inGap(state: DoorState): Player?
	local exp = self._exp
	if not exp then
		return nil
	end
	local def = state.def
	return Common.playersInside(function(position)
		local p = exp.world:toLocal(position)
		local along = if def.axis == "x" then p.X - def.x else p.Z - def.z
		local across = if def.axis == "x" then p.Z - def.z else p.X - def.x
		local height = p.Y - def.floorY
		return math.abs(along) < def.width / 2 + GAP_MARGIN and math.abs(across) < GAP_DEPTH and height > -2 and height < def.height + 3
	end)
end

local function noiseScale(by: Player?): number
	local member = by and S.Crew:member(by)
	return if member and member.stance == "crouch" then CROUCH_NOISE else 1
end

function Doors:isOpen(id: number): boolean
	local state = self._doors[id]
	return state == nil or state.open
end

function Doors:isLocked(id: number): boolean
	local state = self._doors[id]
	-- passagem ainda não descoberta conta como intransponível para rotas
	return state ~= nil and not state.open and (state.lock ~= "" or state.def.kind == "hidden")
end

function Doors:wedged(id: number): boolean
	local state = self._doors[id]
	return state ~= nil and state.wedged
end

function Doors:open(id: number, by: Player?): boolean
	local state = self._doors[id]
	if not state then
		return false
	end
	if state.open then
		return true
	end
	if state.lock ~= "" or state.wedged then
		return false
	end
	local at = by and Common.position(by)
	if state.model and at then
		state.model:SetAttribute("Dir", -sideOf(state, at))
	end
	state.open = true
	state.busy = os.clock()
	sync(state)
	local kind = state.def.kind
	local scale = noiseScale(by)
	local sound = if kind == "gate" then "portao_ferro" elseif kind == "sliding" then "porta_correr" else "porta_abrir"
	Sfx.at(sound, state.center, { volume = scale })
	S.Noise:emit(state.center, Balance.Noise.doorOpen * scale, "door", by)
	S.Creatures:event("doorOpened", { doorId = id, by = by })
	return true
end

function Doors:close(id: number, by: Player?, slam: boolean?): boolean
	local state = self._doors[id]
	if not state or state.def.kind == "open" then
		return false
	end
	if not state.open then
		return true
	end
	if state.wedged or self:_inGap(state) then
		return false
	end
	state.open = false
	state.busy = os.clock()
	if state.model then
		state.model:SetAttribute("Slam", slam == true)
	end
	sync(state)
	local kind = state.def.kind
	local sound = if slam
		then "porta_bater"
		elseif kind == "gate" then "portao_ferro"
		elseif kind == "sliding" then "porta_correr"
		else "porta_fechar"
	local scale = noiseScale(by)
	Sfx.at(sound, state.center, { volume = if slam then 1.2 else scale })
	S.Noise:emit(state.center, if slam then Balance.Noise.doorSlam else Balance.Noise.doorOpen * scale, if slam then "slam" else "door", by)
	return true
end

function Doors:lock(id: number, kind: string)
	local state = self._doors[id]
	if not state or state.def.kind == "open" or not OPENED_BY[kind] then
		return
	end
	if state.open and not self:close(id) then
		return -- alguém no vão: trancar esmagaria a pessoa
	end
	state.lock = kind
	sync(state)
end

function Doors:unlock(id: number)
	local state = self._doors[id]
	if state and state.lock ~= "" then
		state.lock = ""
		sync(state)
	end
end

local function refreshSign(id: number)
	local state: DoorState? = Doors._doors[id]
	local model = state and state.model
	if state and model then
		local occupied = Doors._shown[state.def.a] == true or Doors._shown[state.def.b] == true
		model:SetAttribute("Occupied", occupied)
		Common.setLabel(model, "Estado", if occupied then "OCUPADO" else "LIVRE")
	end
end

-- truth == false: a placa mente (Arquivista). Dizer a verdade desfaz a mentira.
function Doors:setOccupied(roomId: number, occupied: boolean, truth: boolean?)
	local exp = self._exp
	local room = exp and exp.layout.rooms[roomId]
	if not room then
		return
	end
	if truth ~= false then
		self._truth[roomId] = occupied
	end
	self._shown[roomId] = occupied
	for _, id in room.doors do
		refreshSign(id)
	end
end

-- Estado verdadeiro (a placa pode estar mentindo).
function Doors:occupied(roomId: number): boolean
	return self._truth[roomId] == true
end

function Doors:blockedFor(creatureKind: string): (number) -> boolean
	local forces = creatureKind == "plantonista"
	return function(id: number): boolean
		local state = self._doors[id]
		if not state or state.open then
			return false
		end
		if state.def.kind == "hidden" or state.lock == "chain" or state.lock == "power" then
			return true
		end
		if state.lock ~= "" or state.wedged then
			return not forces
		end
		return false
	end
end

function Doors:closedForSight(): (number) -> boolean
	return function(id: number): boolean
		local state = self._doors[id]
		return state ~= nil and not state.open
	end
end

-- Uma criatura força a porta: pancadas cada vez mais fortes, para dar tempo de sair dali.
function Doors:force(id: number, seconds: number): boolean
	local state = self._doors[id]
	local exp = self._exp
	if not state or not exp then
		return false
	end
	if state.open then
		return true
	end
	if state.def.kind == "hidden" or state.lock == "chain" or state.lock == "power" then
		return false
	end
	if state.lock == "" and not state.wedged then
		return self:open(id)
	end
	local started = os.clock()
	while true do
		local total = seconds * (if state.wedged then WEDGE_FACTOR else 1)
		local progress = (os.clock() - started) / total
		if progress >= 1 then
			break
		end
		Sfx.at("porta_bater", state.center, { volume = 0.35 + progress * 0.9, speed = 1.1 - progress * 0.25 })
		Sfx.fx("dust", CFrame.new(state.center + Vector3.new(0, 3, 0)), nil, 80)
		task.wait(math.min(FORCE_BEAT, total * (1 - progress)))
		if exp.over or self._exp ~= exp then
			return false
		end
		if state.open then
			return true
		end
	end
	state.lock = ""
	state.wedged = false
	Sfx.at("porta_arrombar", state.center)
	S.Noise:emit(state.center, Balance.Noise.crowbar, "force", nil)
	return self:open(id)
end

function Doors:near(position: Vector3, radius: number): number?
	local best, bestDistance = nil :: number?, radius
	for id, state in self._doors do
		if state.def.kind ~= "open" then
			local distance = (state.center - position).Magnitude
			if distance <= bestDistance then
				best, bestDistance = id, distance
			end
		end
	end
	return best
end

-- ===== destrancar =====
-- Todas as salas alcançáveis a partir da entrada, sem passar por portas trancadas nem por `without`.
function Doors:_reach(without: number?): number
	local exp = self._exp :: Api.Expedition
	local layout = exp.layout
	local seen = { [layout.entranceRoomId] = true }
	local queue, count = { layout.entranceRoomId }, 1
	while #queue > 0 do
		local roomId = table.remove(queue) :: number
		for _, id in layout.rooms[roomId].doors do
			local def = layout.doors[id]
			local other = if def.a == roomId then def.b else def.a
			if id ~= without and not seen[other] and not self:isLocked(id) then
				seen[other] = true
				count += 1
				table.insert(queue, other)
			end
		end
	end
	return count
end

-- A Chave de Porta Nenhuma cobra: outra porta se tranca, mas nunca uma que isole alguém.
function Doors:_payAnyLock(except: number)
	local exp = self._exp :: Api.Expedition
	local candidates = {}
	for id, state in self._doors do
		local kind = state.def.kind
		if id ~= except and state.lock == "" and not state.wedged and (kind == "swing" or kind == "double") and not self:_inGap(state) then
			table.insert(candidates, id)
		end
	end
	table.sort(candidates)
	exp.rng:shuffle(candidates)
	local reachable = self:_reach()
	for _, id in candidates do
		if self:_reach(id) == reachable then
			self:lock(id, "key")
			Sfx.at("porta_trancada", self._doors[id].center, { range = 400, volume = 0.6 })
			return
		end
	end
end

local function released(state: DoorState, player: Player, sound: string, noise: number)
	state.lock = ""
	Sfx.at(sound, state.center)
	if noise > 0 then
		S.Noise:emit(state.center, noise, sound, player)
	end
	sync(state)
	Doors:open(state.id, player)
end

-- Ferramenta na porta (pelo prompt ou pelo botão de usar). Devolve true quando um uso foi gasto de verdade.
function Doors:_useTool(state: DoorState, player: Player, stack: Types.ItemStack): boolean
	local exp = self._exp
	if not exp or exp.over or state.lock == "" then
		return false
	end
	if not table.find(OPENED_BY[state.lock] or {}, stack.id) then
		Common.toast(player, LOCK_REASON[state.lock] or "Trancada.", "bad")
		return false
	end
	local lock = state.lock
	Sfx.at(Items[stack.id].sound or "porta_trancada", state.center)
	local done = Common.work(exp, player, (PRY_TIME :: any)[stack.id], stack.uid, function()
		return state.lock == lock
	end)
	if not done then
		return false
	end
	if stack.id == "gazua" then
		released(state, player, "porta_destrancar", 0)
	elseif stack.id == "alicate" then
		released(state, player, "corrente", Balance.Noise.cut)
	else
		released(state, player, "porta_arrombar", Balance.Noise.crowbar)
	end
	return true
end

function Doors:_wedge(state: DoorState, player: Player): boolean
	if state.wedged or state.def.kind == "gate" then
		return false
	end
	state.wedged = true
	Sfx.at("calco", state.center)
	sync(state)
	Common.toast(player, if state.open then "Porta calçada aberta." else "Porta calçada fechada.", "good")
	return true
end

local function recoverWedge(player: Player)
	local full = Items.calco.uses or 1
	for _, stack in S.Inventory:items(player) do
		if stack.id == "calco" and (stack.uses or 0) < full then
			stack.uses = (stack.uses or 0) + 1
			S.Inventory:sync(player)
			return
		end
	end
	local stack = S.Inventory:newStack("calco")
	stack.uses = 1
	local ok = S.Inventory:give(player, stack)
	local at = Common.position(player)
	if not ok and at then
		S.Loot:dropAt(stack, at, player)
	end
end

function Doors:_tryUnlock(state: DoorState, player: Player)
	local exp = self._exp :: Api.Expedition
	local hand = S.Inventory:hand(player)
	if state.lock == "key" and (S.Loot :: any):keyFits(player, state.id) then
		-- a chave certa pode vir do bolso; é consumida ao girar
		if Common.work(exp, player, PRY_TIME.chave) and (S.Loot :: any):useKey(player, state.id) then
			self:open(state.id, player)
		end
		return
	elseif state.lock == "code" and state.def.code and (S.Investigation :: any):knowsText(state.def.code) then
		Common.toast(player, `Combinação {state.def.code}, como estava no papel.`, "good")
		released(state, player, "porta_destrancar", 0)
		return
	end
	if hand and hand.id == "chave_nenhuma" then
		if self._anyLockUsed[player.UserId] then
			Common.toast(player, "A chave não gira duas vezes na mesma mão.", "bad")
			return
		end
		self._anyLockUsed[player.UserId] = true
		released(state, player, "porta_destrancar", 0)
		self:_payAnyLock(state.id)
		Common.toast(player, "Abriu. Em algum lugar, outra fechadura se fechou.", "story")
		return
	end
	if hand and table.find(OPENED_BY[state.lock], hand.id) then
		if self:_useTool(state, player, hand) then
			S.Inventory:useCharge(player, hand.uid, 1)
		end
		return
	end
	Sfx.at("porta_trancada", state.center)
	S.Noise:emit(state.center, Balance.Noise.walk, "door", player)
	Common.toast(player, LOCK_REASON[state.lock] or "Trancada.", "bad")
end

function Doors:_interact(state: DoorState, player: Player)
	if os.clock() - state.busy < TOGGLE_COOLDOWN then
		return
	end
	if state.wedged then
		state.wedged = false
		sync(state)
		Sfx.at("calco", state.center)
		recoverWedge(player)
	elseif state.lock ~= "" then
		self:_tryUnlock(state, player)
	elseif state.open then
		local member = S.Crew:member(player)
		if not self:close(state.id, player, member ~= nil and member.stance == "run") then
			Common.toast(player, "Tem alguém no vão da porta.", "info")
		end
	else
		self:open(state.id, player)
	end
end

function Doors:_addHidden(exp: Api.Expedition, state: DoorState, target: Instance)
	local secret = exp.layout.secret
	local entrance = if secret and Secrets[secret.id] then Secrets[secret.id].entrance else "painel"
	state.handle = S.Interact:add(target, {
		action = "EXAMINAR",
		object = DISGUISE[entrance],
		hold = EXAMINE_TIME,
		distance = EXAMINE_DISTANCE,
		can = function(player)
			local member = S.Crew:member(player)
			local at = Common.position(player)
			if not member or not at then
				return false
			end
			local to = state.center - at
			return to.Magnitude < 1 or member.look:Dot(to.Unit) > EXAMINE_DOT, "É preciso olhar com atenção."
		end,
		run = function(player)
			if state.open then
				return
			end
			state.open = true
			if state.model then
				state.model:SetAttribute("Dir", -sideOf(state, Common.position(player) or state.center))
			end
			sync(state)
			Sfx.at("passagem_secreta", state.center)
			Sfx.fx("dust", CFrame.new(state.center), nil, 60)
			S.Noise:emit(state.center, Balance.Noise.doorOpen, "door", player)
			S.Creatures:event("doorOpened", { doorId = state.id, by = player })
			if state.handle then
				state.handle:destroy()
				state.handle = nil
			end
		end,
	})
end

function Doors:onExpedition(exp: Api.Expedition)
	self._exp = exp
	self._doors = {}
	self._truth, self._shown, self._anyLockUsed = {}, {}, {}
	local rng = exp.rng:fork("doors")
	for id, def in exp.layout.doors do
		if def.kind == "open" then
			continue -- vão sem folha: sempre livre
		end
		local model = exp.world.doors[id]
		local leaves = {}
		if model then
			for _, name in { "Folha", "Folha2" } do
				local leaf = model:FindFirstChild(name, true)
				if leaf and leaf:IsA("BasePart") then
					table.insert(leaves, leaf)
				end
			end
		else
			S.Log:warn("Doors", `porta {id} do layout não existe no mundo`)
		end
		local a, b = exp.layout.rooms[def.a], exp.layout.rooms[def.b]
		local named = if a.kind == "room" and (b.kind ~= "room" or a.depth > b.depth) then a else b
		local state: DoorState = {
			id = id,
			def = def,
			model = model,
			leaves = leaves,
			center = exp.world:toWorld(Vector3.new(def.x, def.floorY + math.min(def.height / 2, 4), def.z)),
			open = def.lock == nil and def.kind == "swing" and rng:chance(AJAR_CHANCE),
			lock = def.lock or "",
			wedged = false,
			busy = 0,
			number = named.number or 0,
		}
		self._doors[id] = state
		if model then
			model:SetAttribute("Dir", if rng:chance(0.5) then 1 else -1)
			model:SetAttribute("Occupied", false)
			if def.kind == "hidden" then
				self:_addHidden(exp, state, model)
			else
				state.handle = S.Interact:add(model, {
					action = "ABRIR",
					object = "Porta",
					distance = Balance.Interact.distance + def.width / 4,
					lineOfSight = false,
					run = function(player)
						self:_interact(state, player)
					end,
				})
				local function pry(player: Player, stack: Types.ItemStack): boolean
					return self:_useTool(state, player, stack)
				end
				Common.registerTarget(model, {
					gazua = pry,
					pe_de_cabra = pry,
					alicate = pry,
					calco = function(player: Player)
						return self:_wedge(state, player)
					end,
				})
			end
		end
		sync(state)
	end
end

function Doors:tick(exp: Api.Expedition, _dt: number)
	-- trava elétrica cede sozinha quando o circuito da sala mais funda volta
	for _, state in self._doors do
		if state.lock == "power" then
			local a, b = exp.layout.rooms[state.def.a], exp.layout.rooms[state.def.b]
			local room = if a.depth > b.depth then a else b
			if S.Power:isOn(room.circuit) then
				state.lock = ""
				sync(state)
				Sfx.at("porta_destrancar", state.center)
			end
		end
	end
end

function Doors:onCleanup(_exp: Api.Expedition)
	self._doors = {}
	self._exp = nil
end

return Doors
