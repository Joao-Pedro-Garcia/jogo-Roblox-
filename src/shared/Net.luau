--!strict
--[[
	Net — toda a comunicação cliente <-> servidor passa por aqui.
	  * Cliente → servidor: cada mensagem tem validadores de argumento e limite de frequência (balde de fichas por jogador).
	    Argumento fora do formato = mensagem descartada e contada como suspeita.
	  * Servidor → cliente: nomes declarados, para erro de digitação virar erro na hora.
	Uso no servidor:  Net.on("Ready", function(player, ready) ... end) ; Net.fire(player, "Toast", texto) ; Net.fireAll(...)
	Uso no cliente:   Net.send("Ready", true) ; Net.listen("Toast", function(texto) ... end)
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

type Check = (value: any) -> boolean
export type Inbound = { args: { Check }, rate: number, burst: number, unreliable: boolean? }

-- ===== validadores =====
local t = {}
function t.boolean(value: any): boolean
	return type(value) == "boolean"
end
function t.string(max: number): Check
	return function(value)
		return type(value) == "string" and #value <= max and utf8.len(value) ~= nil
	end
end
function t.int(min: number, max: number): Check
	return function(value)
		return type(value) == "number" and value == value and value % 1 == 0 and value >= min and value <= max
	end
end
function t.vector(maxMagnitude: number): Check
	return function(value)
		return typeof(value) == "Vector3" and value == value and value.Magnitude <= maxMagnitude
	end
end
function t.unit(value: any): boolean
	return typeof(value) == "Vector3" and value == value and value.Magnitude > 0.9 and value.Magnitude < 1.1
end
function t.optional(check: Check): Check
	return function(value)
		return value == nil or check(value)
	end
end
function t.array(check: Check, max: number): Check
	return function(value)
		if type(value) ~= "table" then
			return false
		end
		local count = 0
		for key, item in value do
			count += 1
			if count > max or type(key) ~= "number" or key % 1 ~= 0 or key < 1 or key > max or not check(item) then
				return false
			end
		end
		return count == #value
	end
end
function t.oneOf(...: string): Check
	local allowed = {}
	for _, option in { ... } do
		allowed[option] = true
	end
	return function(value)
		return type(value) == "string" and allowed[value] == true
	end
end
function t.scalar(value: any): boolean
	local kind = type(value)
	if kind == "string" then
		return #value <= 64 and utf8.len(value) ~= nil
	end
	return kind == "boolean" or (kind == "number" and value == value and math.abs(value) < 1e6)
end

local Net = { t = t } :: any

-- ===== cliente → servidor =====
Net.Inbound = {
	RequestState = { args = {}, rate = 0.5, burst = 3 }, -- cliente pronto: pede o estado completo
	Ready = { args = { t.boolean }, rate = 2, burst = 4 },
	SelectFacility = { args = { t.string(32) }, rate = 2, burst = 4 },
	SetLoadout = { args = { t.array(t.string(32), 8) }, rate = 2, burst = 5 },
	-- ação de base: "sell" | "sellAll" | "keep" | "unlock" | "upgrade" | "expand" | "cosmetic" | "equip" | "title"; arg = id/uid
	BaseAction = { args = { t.string(16), t.string(64) }, rate = 4, burst = 8 },
	HandSelect = { args = { t.int(0, 8) }, rate = 8, burst = 12 }, -- 0 = mãos vazias
	UseItem = { args = { t.oneOf("primary", "secondary"), t.optional(t.unit) }, rate = 5, burst = 8 },
	DropItem = { args = { t.int(0, 8) }, rate = 4, burst = 6 }, -- 0 = largar o objeto grande
	Look = { args = { t.unit }, rate = 12, burst = 20, unreliable = true },
	Stance = { args = { t.oneOf("walk", "run", "crouch") }, rate = 8, burst = 12 },
	RadioSend = { args = { t.string(24), t.optional(t.int(-1000, 9007199254740991)) }, rate = 1.5, burst = 3 },
	Report = { args = { t.oneOf("who", "where", "what"), t.string(32) }, rate = 3, burst = 6 },
	TaskInput = { args = { t.string(24), t.string(24), t.optional(t.scalar) }, rate = 5, burst = 8 },
	SpectateTarget = { args = { t.int(-1000, 9007199254740991) }, rate = 2, burst = 5 },
	Struggle = { args = {}, rate = 9, burst = 12 }, -- debater-se quando não há ninguém para ajudar
	SpectatorSignal = { args = {}, rate = 0.5, burst = 2 },
	Setting = { args = { t.string(24), t.scalar }, rate = 4, burst = 12 },
	ReturnToBase = { args = {}, rate = 0.5, burst = 2 }, -- só para quem está Ausente ou na tela de resultados
} :: { [string]: Inbound }

-- ===== servidor → cliente =====
Net.Outbound = {
	State = true, -- (snapshot) fase, expedição em curso, perfil, inventário, prancheta
	Phase = true, -- (phase, data)
	Profile = true, -- (perfil resumido)
	BaseResult = true, -- (ok, action, message)
	Inventory = true, -- (Types.InventorySnapshot)
	Document = true, -- ({ id, title, body, style, category, new }) abre o leitor
	Clipboard = true, -- (prancheta: tarefas, saídas, evidências, relatório, normas)
	RadioMessage = true, -- ({ from, text, viaRadio, at, urgent })
	Capture = true, -- (Types.CaptureEvent)
	Perceive = true, -- (kind, data) percepção manipulada só para este jogador
	Sound = true, -- (name, position|BasePart|nil, options)
	Fx = true, -- (kind, data)
	Occurrence = true, -- ({ id, seconds, missed? }) a ocorrência do dia agiu
	Toast = true, -- (texto, estilo: "info"|"good"|"bad"|"story")
	TaskPanel = true, -- ({ taskId, stepId, ui, data }) abre painel de relógio/frequência/etc.
	Results = true, -- (Types.ResultPayload)
	Cutscene = true, -- (kind, data) descida, extração, final
	Spectate = true, -- ({ active: bool, targets: { UserId } })
	OpenScreen = true, -- (screen, data) a estação da base (ou o servidor) abre uma tela
}

local FOLDER = "Remotes"
local isServer = RunService:IsServer()
local remotes: { [string]: any } = {}

-- ===== servidor =====
local handlers: { [string]: (...any) -> () } = {}
local buckets: { [Player]: { [string]: { tokens: number, at: number } } } = setmetatable({}, { __mode = "k" }) :: any
Net.Suspicious = nil :: ((player: Player, name: string, reason: string) -> ())?

local function allow(player: Player, name: string, spec: Inbound): boolean
	local byPlayer = buckets[player]
	if not byPlayer then
		byPlayer = {}
		buckets[player] = byPlayer
	end
	local now = os.clock()
	local bucket = byPlayer[name]
	if not bucket then
		bucket = { tokens = spec.burst, at = now }
		byPlayer[name] = bucket
	end
	bucket.tokens = math.min(spec.burst, bucket.tokens + (now - bucket.at) * spec.rate)
	bucket.at = now
	if bucket.tokens < 1 then
		return false
	end
	bucket.tokens -= 1
	return true
end

local function flag(player: Player, name: string, reason: string)
	if Net.Suspicious then
		Net.Suspicious(player, name, reason)
	end
end

function Net.setup()
	assert(isServer, "Net.setup só no servidor")
	local folder = Instance.new("Folder")
	folder.Name = FOLDER
	for name, spec in Net.Inbound do
		local remote: any = Instance.new(if spec.unreliable then "UnreliableRemoteEvent" else "RemoteEvent")
		remote.Name = name
		remote.Parent = folder
		remotes[name] = remote
		remote.OnServerEvent:Connect(function(player: Player, ...: any)
			if not allow(player, name, spec) then
				flag(player, name, "rate")
				return
			end
			local count = select("#", ...)
			if count > #spec.args then
				flag(player, name, "args")
				return
			end
			for index, check in spec.args do
				if not check((select(index, ...))) then
					flag(player, name, "args")
					return
				end
			end
			local handler = handlers[name]
			if handler then
				handler(player, ...)
			end
		end)
	end
	for name in Net.Outbound do
		local remote = Instance.new("RemoteEvent")
		remote.Name = name
		remote.Parent = folder
		remotes[name] = remote
	end
	folder.Parent = ReplicatedStorage
	Players.PlayerRemoving:Connect(function(player)
		buckets[player] = nil
	end)
end

function Net.on(name: string, handler: (...any) -> ())
	assert(Net.Inbound[name], "Net.on: mensagem não declarada: " .. name)
	assert(not handlers[name], "Net.on: já existe tratador para " .. name)
	handlers[name] = handler
end

function Net.fire(player: Player, name: string, ...: any)
	assert(Net.Outbound[name], "Net.fire: mensagem não declarada: " .. name)
	if player.Parent == Players then
		remotes[name]:FireClient(player, ...)
	end
end

function Net.fireAll(name: string, ...: any)
	assert(Net.Outbound[name], "Net.fireAll: mensagem não declarada: " .. name)
	remotes[name]:FireAllClients(...)
end

function Net.fireList(players: { Player }, name: string, ...: any)
	for _, player in players do
		Net.fire(player, name, ...)
	end
end

-- ===== cliente =====
local function clientRemote(name: string): any
	local remote = remotes[name]
	if not remote then
		remote = ReplicatedStorage:WaitForChild(FOLDER):WaitForChild(name)
		remotes[name] = remote
	end
	return remote
end

function Net.send(name: string, ...: any)
	assert(Net.Inbound[name], "Net.send: mensagem não declarada: " .. name)
	clientRemote(name):FireServer(...)
end

function Net.listen(name: string, fn: (...any) -> ()): RBXScriptConnection
	assert(Net.Outbound[name], "Net.listen: mensagem não declarada: " .. name)
	return clientRemote(name).OnClientEvent:Connect(fn)
end

return Net
