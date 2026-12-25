--!strict
--[[
	Base — o Depósito 9: monta o galpão uma vez, recebe quem chega, cuida das estações, da requisição, das compras e da
	prontidão da equipe. A base mostra as obras, a decoração e os troféus do ANFITRIÃO (quem está há mais tempo no servidor).

	As regras de dinheiro estão em Data/Shop (puras) e rodam inteiras dentro de Profiles:update.
	Estado replicado em ReplicatedStorage.State: Selected (instalação marcada no mapa) e Countdown (segundos para descer; 0 = parado).
	A distância até a estação é conferida ao abrir a tela (Interact); a ação em si só exige estar na base, porque o menu
	pode continuar aberto enquanto a pessoa anda e nada aqui depende do lugar.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local Exits = require(Shared.Config.Exits)
local Facilities = require(Shared.Config.Facilities)
local Net = require(Shared.Net)
local Progress = require(Shared.Config.Progress)
local Types = require(Shared.Types)
local Rewards = require(script.Parent.Parent.Data.Rewards)
local Shop = require(script.Parent.Parent.Data.Shop)
local STAND = 3.1 -- do piso ao centro do HumanoidRootPart
local BaseModel: any = require(script.Parent.Parent.World.BaseModel)
local Api = require(script.Parent.Parent.Api)
local S = require(script.Parent.Parent.Services)

local DEFAULT_FACILITY = "barro_preto" -- aberta para todos desde o começo
local COUNTDOWN = 8
local COUNTDOWN_SOME = 30 -- maioria pronta, mas não todos
local LATE_TEXT = { "DESCER", "Reforço da equipe" }

local STATIONS: { [string]: { string } } = {
	Map = { "CONSULTAR", "Mapa de Expedições" },
	Requisition = { "REQUISITAR", "Balcão de Equipamento" },
	Counter = { "NEGOCIAR", "Balcão da Curadoria" },
	Workshop = { "MELHORAR", "Oficina" },
	Collection = { "ABRIR", "Acervo" },
	Wardrobe = { "ABRIR", "Vestiário" },
	Monitor = { "OLHAR", "Monitor" },
	PunchClock = { "BATER O PONTO", "Relógio de Ponto" },
}

local Base: any = {
	selected = DEFAULT_FACILITY,
	_model = nil :: any,
	_spawnIndex = 0,
	_order = {} :: { Player }, -- por ordem de chegada
	_spawning = {} :: { [Player]: boolean },
	_ticket = 0, -- muda a cada contagem iniciada ou cancelada
	_counting = false,
	_shown = { expansions = {}, decor = "", trophies = "", names = "" } :: {
		expansions: { [string]: boolean },
		decor: string,
		trophies: string,
		names: string,
	},
	_mapHandle = nil :: Api.InteractHandle?,
}

local function shareState(key: string, value: any)
	local state = ReplicatedStorage:FindFirstChild("State")
	if state then
		state:SetAttribute(key, value)
	end
end

local function toast(player: Player, text: string, style: string)
	Net.fire(player, "Toast", text, style)
end

local function inBase(player: Player): boolean
	return player:GetAttribute("Phase") == "base"
end

local function playersInBase(): { Player }
	local list = {}
	for _, player in Players:GetPlayers() do
		-- quem acabou de entrar ainda não tem o atributo: conta como alguém que não bateu o ponto
		local phase = player:GetAttribute("Phase")
		if phase == nil or phase == "base" then
			table.insert(list, player)
		end
	end
	return list
end

local function livingRoot(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid or humanoid.Health <= 0 then
		return nil
	end
	return character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- ===== ciclo de vida =====
function Base:init()
	Net.on("Ready", function(player: Player, ready: boolean)
		self:setReady(player, ready)
	end)
	Net.on("SelectFacility", function(player: Player, id: string)
		local ok, message = self:select(player, id)
		Net.fire(player, "BaseResult", ok, "facility", message)
	end)
	Net.on("SetLoadout", function(player: Player, ids: { string })
		local ok, message = self:setLoadout(player, ids)
		Net.fire(player, "BaseResult", ok, "loadout", message)
	end)
	Net.on("BaseAction", function(player: Player, action: string, arg: string)
		local ok, message = self:act(player, action, arg)
		Net.fire(player, "BaseResult", ok, action, message)
	end)
end

function Base:start()
	shareState("Selected", self.selected)
	shareState("Countdown", 0)
	local model = BaseModel.build(Balance.BASE_ORIGIN)
	self._model = model
	if not model.model.Parent then
		model.model.Parent = Workspace
	end
	for station, label in STATIONS do
		local part = model.stations[station]
		if part then
			local handle = S.Interact:add(part, {
				action = label[1],
				object = label[2],
				place = "base",
				run = function(player: Player)
					self:_station(player, station)
				end,
			})
			if station == "Map" then
				self._mapHandle = handle
			end
		else
			S.Log:warn("Base", `estação ausente no galpão: {station}`)
		end
	end
	S.Profiles.Loaded:Connect(function(player: Player)
		self:_dress(player)
		self:_refresh()
		self:_revalidate()
	end)
	S.Session.PhaseChanged:Connect(function(phase: string)
		self:_onPhase(phase)
	end)
end

-- Session recebe o jogador (e chama `spawn`) antes de Base: vale o que acontecer primeiro.
function Base:_meet(player: Player)
	if table.find(self._order, player) then
		return
	end
	table.insert(self._order, player)
	local function watch(character: Model)
		local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
		if not humanoid then
			return
		end
		humanoid.Died:Connect(function()
			task.wait(Players.RespawnTime)
			-- durante a expedição quem decide o que acontece com um corpo perdido é Crew
			if player.Character == character and inBase(player) then
				self:spawn(player)
			end
		end)
	end
	player.CharacterAdded:Connect(watch)
	if player.Character then
		task.spawn(watch, player.Character)
	end
end

function Base:playerAdded(player: Player)
	self:_meet(player)
	self:_refresh()
	self:_evaluate()
end

function Base:playerRemoving(player: Player)
	local index = table.find(self._order, player)
	if index then
		table.remove(self._order, index)
	end
	self._spawning[player] = nil
	-- adiado: neste instante a pessoa ainda aparece em Players
	task.defer(function()
		self:_refresh()
		self:_revalidate()
		self:_evaluate()
	end)
end

function Base:_onPhase(phase: string)
	for _, player in Players:GetPlayers() do
		if player:GetAttribute("Ready") then
			player:SetAttribute("Ready", false)
		end
	end
	self:_evaluate()
	local handle = self._mapHandle
	if not handle then
		return
	end
	if phase ~= "expedition" then
		handle:setText(STATIONS.Map[1], STATIONS.Map[2])
		return
	end
	handle:setText(LATE_TEXT[1], LATE_TEXT[2])
	local exp = S.Session.exp
	task.delay(Balance.Time.lateJoin, function()
		if S.Session.exp == exp and self._mapHandle == handle then
			handle:setText(STATIONS.Map[1], STATIONS.Map[2])
		end
	end)
end

-- Sala de Rádio: quem a construiu dá à equipe a informação da saída antes de pôr o pé lá dentro.
function Base:onExpedition(exp: Api.Expedition)
	local informed = false
	local crew = {}
	for _, member in S.Crew:all() do
		local profile = S.Profiles:get(member.player)
		informed = informed or (profile ~= nil and profile.expansions.sala_radio == true)
		table.insert(crew, member.player)
	end
	if not informed then
		return
	end
	for _, exit in exp.layout.exits do
		local def = Exits[exit.id]
		if exit.official and def then
			Net.fireList(crew, "Toast", `Sala de Rádio: a saída oficial de pé é “{def.name}”. Câmbio.`, "story")
		end
	end
end

-- ===== chegada =====
function Base:_nextSpawn(): CFrame
	local spawns: { CFrame } = self._model.spawns
	self._spawnIndex = self._spawnIndex % #spawns + 1
	return spawns[self._spawnIndex]
end

function Base:spawn(player: Player)
	if player.Parent ~= Players or self._spawning[player] then
		return
	end
	self._spawning[player] = true
	self:_meet(player)
	player:SetAttribute("Ready", false)
	player:SetAttribute("Phase", "base")
	if not livingRoot(player) then
		local ok, err = pcall(function()
			player:LoadCharacterAsync()
		end)
		if not ok and player.Parent == Players then
			S.Log:warn("Base", `personagem de {player.Name} não carregou: {err}`)
		end
	end
	self._spawning[player] = nil
	if player.Parent ~= Players or not livingRoot(player) then
		return
	end
	-- o ponto fica no piso; o personagem é posto pelo centro do corpo
	local goal = self:_nextSpawn() + Vector3.new(0, STAND, 0)
	task.spawn(function()
		pcall(function()
			player:RequestStreamAroundAsync(goal.Position)
		end)
	end)
	-- solta (podia estar preso numa captura) e move avisando o Guard
	S.Crew:unfreeze(player, goal)
	self:_dress(player)
	self:_evaluate()
end

-- Colete, facho, emblema e título: atributos lidos pelos clientes para vestir o colega.
function Base:_dress(player: Player)
	local profile = S.Profiles:get(player)
	if not profile then
		return
	end
	player:SetAttribute("Uniform", profile.equipped.uniform)
	player:SetAttribute("Lamp", profile.equipped.lamp)
	player:SetAttribute("Patch", profile.equipped.patch)
	player:SetAttribute("Title", profile.equipped.title)
end

-- ===== anfitrião =====
function Base:host(): Player?
	for _, player in self._order do
		if player.Parent == Players then
			return player
		end
	end
	return nil
end

local function sortedKeys(set: { [string]: any }): { string }
	local list = {}
	for key, has in set do
		if has then
			table.insert(list, key)
		end
	end
	table.sort(list)
	return list
end

-- Só mexe no galpão naquilo que mudou desde a última vez.
function Base:_refresh()
	local model = self._model
	if not model then
		return
	end
	local shown = self._shown
	local host = self:host()
	local profile = if host then S.Profiles:get(host) else nil
	for _, id in Progress.ExpansionOrder do
		local on = profile ~= nil and profile.expansions[id] == true
		if (shown.expansions[id] or false) ~= on then
			shown.expansions[id] = on
			model.setExpansion(id, on)
		end
	end
	local decor = if profile and (Progress.Cosmetics :: any)[profile.equipped.decor] then profile.equipped.decor else "decor_padrao"
	if shown.decor ~= decor then
		shown.decor = decor
		model.setDecor(decor)
	end
	local trophies = if profile then sortedKeys(profile.trophies) else {}
	local signature = table.concat(trophies, ",")
	if shown.trophies ~= signature then
		shown.trophies = signature
		model.setTrophies(trophies)
	end
	local names = {}
	for _, player in self._order do
		if player.Parent == Players then
			table.insert(names, player.DisplayName)
		end
	end
	signature = table.concat(names, "\n")
	if shown.names ~= signature then
		shown.names = signature
		model.setNames(names)
	end
end

-- ===== estações =====
function Base:_station(player: Player, station: string)
	if station == "PunchClock" then
		self:setReady(player, player:GetAttribute("Ready") ~= true)
	elseif station == "Map" and S.Session.phase == "expedition" then
		self:_joinLate(player)
	elseif station == "Monitor" then
		Net.fire(player, "OpenScreen", station, self:_monitor())
	else
		Net.fire(player, "OpenScreen", station, { host = self:_hostName(), selected = self.selected })
	end
end

function Base:_hostName(): string?
	local host = self:host()
	return if host then host.DisplayName else nil
end

function Base:_joinLate(player: Player)
	if S.Crew:member(player) then
		toast(player, "Você já esteve lá hoje. Espere a equipe voltar.", "info")
	elseif not S.Session:canJoinLate() then
		toast(player, "O elevador já foi recolhido. Espere a equipe voltar.", "info")
	elseif not S.Profiles:get(player) then
		toast(player, "Seu registro ainda está sendo aberto. Tente em instantes.", "info")
	elseif not (S.Crew :: any):enlistLate(player) then
		toast(player, "A descida não respondeu. Tente de novo.", "bad")
	end
end

function Base:_monitor(): { [string]: any }
	local exp = S.Session.exp
	local crew = {}
	if exp then
		for _, member in S.Crew:all() do
			table.insert(crew, {
				name = if member.erased then Rewards.ERASED else member.name,
				status = member.status,
				presence = member.presence,
			})
		end
	end
	return {
		active = exp ~= nil,
		facility = if exp then exp.facility else self.selected,
		startedAt = if exp then exp.startedAt else 0,
		crew = crew,
	}
end

-- ===== mapa =====
local function openForSomeone(id: string, players: { Player }): boolean
	for _, player in players do
		local profile = S.Profiles:get(player)
		if profile and Shop.facilityOpen(profile, id) then
			return true
		end
	end
	return id == DEFAULT_FACILITY
end

function Base:_setSelected(id: string)
	self.selected = id
	shareState("Selected", id)
end

function Base:select(player: Player, id: string): (boolean, string)
	local facility = Facilities[id]
	if not facility then
		return false, "Esse lugar não está no mapa."
	elseif S.Session.phase ~= "base" or not inBase(player) then
		return false, "A equipe já desceu."
	elseif not openForSomeone(id, playersInBase()) then
		return false, `Exige alguém na equipe com {facility.unlock.xp} de tempo de casa e {facility.unlock.docs} documentos.`
	elseif self.selected == id then
		return true, `{facility.name} já está marcado.`
	end
	self:_setSelected(id)
	for _, other in playersInBase() do
		if other ~= player then
			toast(other, `{player.DisplayName} marcou no mapa: {facility.name}.`, "info")
		end
	end
	if self._counting then
		-- destino novo, contagem nova: ninguém desce para um lugar que não viu
		self:_cancel()
		self:_evaluate()
	end
	return true, `Destino: {facility.name}.`
end

-- Quem tinha a autorização saiu: volta para o lugar aberto a todos.
function Base:_revalidate()
	if S.Session.phase == "base" and not openForSomeone(self.selected, playersInBase()) then
		self:_setSelected(DEFAULT_FACILITY)
		for _, player in playersInBase() do
			toast(player, `Ninguém aqui tem autorização para o destino anterior. Marcado: {Facilities[DEFAULT_FACILITY].name}.`, "info")
		end
	end
end

-- ===== prontidão =====
function Base:setReady(player: Player, ready: boolean)
	if player:GetAttribute("Ready") == ready then
		return
	end
	if ready then
		if S.Session.phase ~= "base" or not inBase(player) then
			toast(player, "A equipe ainda está em serviço. O ponto abre quando voltarem.", "info")
			return
		elseif not S.Profiles:get(player) then
			toast(player, "Seu registro ainda está sendo aberto. Tente em instantes.", "info")
			return
		end
	end
	player:SetAttribute("Ready", ready)
	self:_evaluate()
end

function Base:_evaluate()
	-- todos prontos: contagem curta. Metade ou mais: contagem longa, e quem não bateu o ponto fica (pode descer depois).
	-- Assim uma pessoa ausente do teclado nunca prende a equipe inteira.
	local everyone = playersInBase()
	local ready = 0
	for _, player in everyone do
		ready += if player:GetAttribute("Ready") == true then 1 else 0
	end
	local open = S.Session.phase == "base" and ready > 0
	if open and ready == #everyone then
		if not self._counting or (self._left or 0) > COUNTDOWN then
			self:_count(COUNTDOWN)
		end
	elseif open and ready * 2 >= #everyone then
		if not self._counting then
			self:_count(COUNTDOWN_SOME)
			for _, player in everyone do
				toast(player, `Descida em {COUNTDOWN_SOME} s com quem bateu o ponto.`, "info")
			end
		end
	elseif self._counting then
		self:_cancel()
		if S.Session.phase == "base" then
			for _, player in everyone do
				toast(player, "Descida suspensa: falta gente bater o ponto.", "info")
			end
		end
	end
end

function Base:_cancel()
	self._ticket += 1
	self._counting = false
	shareState("Countdown", 0)
end

function Base:_count(seconds: number)
	self._ticket += 1
	self._counting = true
	local ticket = self._ticket
	task.spawn(function()
		for left = seconds, 1, -1 do
			self._left = left
			shareState("Countdown", left)
			task.wait(1)
			if self._ticket ~= ticket then
				return
			end
		end
		self:_cancel()
		self:_launch()
	end)
end

function Base:_launch()
	local crew = {}
	for _, player in playersInBase() do
		if player:GetAttribute("Ready") == true then
			table.insert(crew, player)
		end
	end
	self:_revalidate()
	if not S.Session:launch(self.selected, crew) then
		-- a Session já explicou o motivo; o ponto precisa ser batido de novo, senão a contagem recomeçaria sozinha
		for _, player in Players:GetPlayers() do
			player:SetAttribute("Ready", false)
		end
	end
end

-- ===== requisição =====
function Base:setLoadout(player: Player, ids: { string }): (boolean, string)
	if S.Session.phase == "deploying" or not inBase(player) then
		return false, "A requisição já foi recolhida."
	end
	local profile = S.Profiles:get(player)
	if not profile then
		return false, "Seu registro ainda está sendo aberto. Tente em instantes."
	end
	local others: { [string]: number } = {}
	local infirmary = profile.expansions.enfermaria == true
	for _, other in playersInBase() do
		local theirs = if other ~= player then S.Profiles:get(other) else nil
		if theirs then
			infirmary = infirmary or theirs.expansions.enfermaria == true
			for _, id in theirs.loadout do
				others[id] = (others[id] or 0) + 1
			end
		end
	end
	local ok, message = Shop.checkLoadout(profile, ids, others, infirmary)
	if not ok then
		return false, message
	end
	local saved = S.Profiles:update(player, function(draft: Types.Profile)
		draft.loadout = table.clone(ids)
	end)
	return saved, if saved then message else "A requisição não foi aceita. Tente de novo."
end

-- ===== balcão, oficina, vestiário =====
function Base:act(player: Player, action: string, arg: string): (boolean, string)
	if not Shop.has(action) then
		S.Guard:flag(player, "BaseAction:" .. action, 1)
		return false, "Pedido desconhecido."
	elseif not inBase(player) then
		return false, "Só no Depósito 9."
	elseif not S.Profiles:get(player) then
		return false, "Seu registro ainda está sendo aberto. Tente em instantes."
	end
	local ok, message = false, "O pedido não foi aceito. Tente de novo."
	local changed = S.Profiles:update(player, function(draft: Types.Profile): any
		ok, message = Shop.run(draft, action, arg, os.time())
		return ok
	end)
	if ok and not changed then
		return false, "O pedido não foi aceito. Tente de novo."
	end
	if changed then
		self:_dress(player)
		self:_refresh()
	end
	return ok, message
end

return Base
