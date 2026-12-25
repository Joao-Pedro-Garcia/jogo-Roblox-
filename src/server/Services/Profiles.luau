--!strict
--[[
	Profiles — perfil persistente de cada jogador. O motor (trava, repetição, orçamento) está em Data/Store;
	aqui ficam a ligação com o Roblox, os avisos ao jogador e a única porta de escrita: `update`.

	  * `get` devolve o perfil congelado: mudar fora de `update` dá erro na hora, em vez de se perder em silêncio.
	  * `update` trabalha numa cópia e só troca se a função terminar bem: compra ou recompensa nunca fica pela metade.
	  * Além do contrato: `deliver(userId, fn)` entrega algo a quem pode já ter saído (pagamento da expedição).
]]
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Settings = require(Shared.Config.Settings)
local Signal = require(Shared.Util.Signal)
local Types = require(Shared.Types)
local MemoryStore = require(script.Parent.Parent.Data.MemoryStore)
local Shop = require(script.Parent.Parent.Data.Shop)
local Store = require(script.Parent.Parent.Data.Store)
local Template = require(script.Parent.Parent.Data.Template)
local S = require(script.Parent.Parent.Services)

type Profile = Types.Profile
type Delivery = (profile: Profile) -> any

local STORE_NAME = "Perfis_v1"
local PROBE_KEY = "sonda"
local STEP = 1 -- segundos entre conferências de salvamentos vencidos

local WARNINGS = {
	locked = "Seu registro ainda está aberto em outro servidor. Você pode jogar, mas NADA será salvo até ele ser liberado.",
	offline = "O arquivo do Instituto não respondeu. Você pode jogar, mas NADA será salvo até ele voltar.",
	future = "Este servidor está desatualizado para o seu registro. Você pode jogar, mas NADA será salvo aqui. Entre de novo.",
	backup = "Seu registro está danificado e a cópia de segurança falhou. NADA será salvo até conseguirmos guardá-la.",
	lost = "Seu registro foi aberto em outro servidor. NADA do que acontecer aqui será salvo.",
}

local Profiles: any = {
	Loaded = Signal.new(),
	_store = nil :: any,
	_ready = false,
	_known = {} :: { [number]: boolean }, -- já houve o primeiro Loaded desta visita
	_pending = {} :: { [number]: { Delivery } },
	_announce = {} :: { [Player]: boolean },
}

local function freeze(value: any): any
	if type(value) == "table" and not table.isfrozen(value) then
		for _, item in value do
			freeze(item)
		end
		table.freeze(value)
	end
	return value
end

local function toast(userId: number, text: string, style: string)
	local player = Players:GetPlayerByUserId(userId)
	if player then
		Net.fire(player, "Toast", text, style)
	end
end

-- ===== ligação com o DataStore =====
local function budget(): number
	return math.min(
		DataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.StandardRead),
		DataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.StandardWrite)
	)
end

function Profiles:_connect()
	local dataStore: any
	local getBudget = budget
	local ok, err = pcall(function()
		dataStore = DataStoreService:GetDataStore(STORE_NAME)
		if RunService:IsStudio() then
			dataStore:GetAsync(PROBE_KEY) -- no Studio, falha na hora se o acesso à API estiver desligado
		end
	end)
	if not ok and RunService:IsStudio() then
		S.Log:warn("Profiles", `Studio sem acesso aos DataStores: os perfis ficam só na memória desta sessão. ({err})`)
		dataStore = MemoryStore.new()
		getBudget = function()
			return math.huge
		end
	elseif not dataStore then
		S.Log:error("Profiles", `DataStore indisponível: {err}`)
		-- toda chamada falha e o motor cai no modo "sem salvar", avisando cada jogador
		local function unavailable()
			error("DataStore indisponível")
		end
		dataStore = { UpdateAsync = unavailable, SetAsync = unavailable }
	end
	self._store = Store.new({
		dataStore = dataStore,
		serverId = if game.JobId ~= "" then game.JobId else `estudio-{HttpService:GenerateGUID(false)}`,
		clock = os.clock,
		time = os.time,
		wait = function(seconds: number)
			task.wait(seconds)
		end,
		spawn = function(fn: () -> ())
			task.spawn(fn)
		end,
		budget = getBudget,
		log = function(level: string, message: string)
			if level == "error" then
				S.Log:error("Profiles", message)
			else
				S.Log:warn("Profiles", message)
			end
		end,
	})
	self._ready = true
end

function Profiles:init()
	Net.on("Setting", function(player: Player, key: string, value: any)
		local clean = Settings.normalize(key, value)
		local profile = self:get(player)
		if clean == nil or not profile or profile.settings[key] == clean then
			return
		end
		self:update(player, function(draft: Profile)
			draft.settings[key] = clean
		end)
	end)
end

function Profiles:start()
	task.spawn(function()
		self:_connect()
		while not self._store.closeAt do
			task.wait(STEP)
			self._store:step()
		end
	end)
	game:BindToClose(function()
		while not self._ready do
			task.wait()
		end
		self._store:closeAll()
	end)
end

-- ===== vida da sessão =====
function Profiles:playerAdded(player: Player)
	local userId = player.UserId
	task.spawn(function()
		while not self._ready do
			task.wait()
		end
		local session = self._store:open(userId, function()
			toast(userId, "Seu registro ainda está sendo guardado em outro servidor. Aguarde um instante…", "info")
		end, function(changed: any, what: string)
			self:_changed(changed, what)
		end)
		if session and player.Parent ~= Players then
			self._store:close(userId)
		end
	end)
end

function Profiles:_changed(session: any, what: string)
	local userId = session.userId
	local player = Players:GetPlayerByUserId(userId)
	freeze(session.data)
	if not player or session.leaving then
		return
	end
	if what == "unsaved" then
		toast(userId, WARNINGS[session.reason] or WARNINGS.offline, "bad")
	elseif self._known[userId] then
		toast(
			userId,
			if what == "reloaded"
				then "Seu registro foi recuperado como estava guardado. O progresso voltou a ser salvo."
				else "Seu registro foi recuperado. O progresso voltou a ser salvo.",
			"good"
		)
	end
	self._known[userId] = true
	self:_flush(session)
	self:_push(player)
	self.Loaded:Fire(player)
end

function Profiles:playerRemoving(player: Player)
	local userId = player.UserId
	self._announce[player] = nil
	-- adiado: os outros serviços ainda podem registrar algo neste mesmo instante da saída
	task.defer(function()
		if self._ready then
			self._store:close(userId)
		end
		if not Players:GetPlayerByUserId(userId) then
			self._known[userId] = nil
		end
	end)
end

-- ===== leitura e escrita =====
function Profiles:get(player: Player): Profile?
	local session = if self._ready then self._store:get(player.UserId) else nil
	return if session then session.data else nil
end

-- true = alterado (e gravado em breve, se a sessão puder gravar). `fn` pode devolver false para desistir. Não pode esperar.
function Profiles:update(player: Player, fn: (profile: Profile) -> any): boolean
	local session = if self._ready then self._store:get(player.UserId) else nil
	return session ~= nil and self:_apply(session, fn)
end

function Profiles:_apply(session: any, fn: (profile: Profile) -> any): boolean
	local draft = Template.copy(session.data)
	local result: any
	local thread = coroutine.create(function()
		result = fn(draft)
	end)
	local ok, err = coroutine.resume(thread)
	if ok and coroutine.status(thread) ~= "dead" then
		coroutine.close(thread)
		ok, err = false, "a função esperou; a alteração foi descartada"
	end
	if not ok then
		S.Log:error("Profiles", `alteração recusada: {err}`)
		return false
	end
	if result == false then
		return false
	end
	-- passa pela mesma peneira da abertura: um número inválido aqui impediria todas as gravações seguintes
	local clean, report = Template.open(draft, os.time())
	if #report.damaged > 0 then
		S.Log:error("Profiles", `alteração recusada: valor inválido em {table.concat(report.damaged, ", ")}`)
		return false
	end
	if not self._store:commit(session, freeze(clean)) then
		return false
	end
	local player = Players:GetPlayerByUserId(session.userId)
	if player then
		self:_push(player)
	end
	return true
end

-- Entrega algo a um perfil, esteja a pessoa aqui, fora do jogo ou ainda carregando. `fn` PRECISA ser idempotente:
-- pode rodar mais de uma vez (repetição do DataStore, registro recuperado).
function Profiles:deliver(userId: number, fn: Delivery)
	local list = self._pending[userId] or {}
	self._pending[userId] = list
	table.insert(list, fn)
	local session = if self._ready then self._store:get(userId) else nil
	if session and not session.leaving then
		self:_flush(session)
		return
	end
	if Players:GetPlayerByUserId(userId) then
		return -- ainda carregando: `_changed` entrega
	end
	task.spawn(function()
		if self._ready and self._store:edit(userId, fn) then
			self:_forget(userId, fn)
			return
		end
		-- voltou enquanto tentávamos: entrega agora; senão espera a próxima visita a este servidor
		local back = if self._ready then self._store:get(userId) else nil
		if back and not back.leaving then
			self:_flush(back)
		else
			S.Log:warn("Profiles", `entrega para {userId} aguardando o perfil`)
		end
	end)
end

function Profiles:_forget(userId: number, fn: Delivery)
	local list = self._pending[userId]
	local index = if list then table.find(list, fn) else nil
	if index then
		table.remove(list, index)
		if #list == 0 then
			self._pending[userId] = nil
		end
	end
end

function Profiles:_flush(session: any)
	for _, fn in table.clone(self._pending[session.userId] or {}) do
		-- sem salvar, a entrega continua na fila: se o registro for recarregado, ela é refeita
		if self:_apply(session, fn) and session.status == "active" then
			self:_forget(session.userId, fn)
		end
	end
end

function Profiles:saveNow(player: Player): boolean
	local session = if self._ready then self._store:get(player.UserId) else nil
	return session ~= nil and self._store:save(session)
end

function Profiles:upgrade(player: Player, id: string): number
	local profile = self:get(player)
	return if profile then Shop.level(profile, id) else 0
end

-- ===== cliente =====
-- Tudo que as telas usam. `saving` = false enquanto nada está sendo gravado; `problem` diz por quê.
function Profiles:snapshot(player: Player): { [string]: any }
	local session = if self._ready then self._store:get(player.UserId) else nil
	if not session then
		return { loading = true, saving = false }
	end
	local out = Template.copy(session.data) :: { [string]: any }
	out.processed = nil
	out.loading = false
	out.saving = session.status == "active"
	out.problem = session.reason
	return out
end

-- Várias alterações no mesmo instante viram um envio só.
function Profiles:_push(player: Player)
	if self._announce[player] then
		return
	end
	self._announce[player] = true
	task.defer(function()
		if self._announce[player] then
			self._announce[player] = nil
			Net.fire(player, "Profile", self:snapshot(player))
		end
	end)
end

return Profiles
