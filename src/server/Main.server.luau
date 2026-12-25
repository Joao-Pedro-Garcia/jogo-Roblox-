--!strict
-- Ponto de entrada do servidor: carrega serviços, dispara o ciclo de vida e o relógio único das expedições.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Services = require(script.Parent.Services)
local registry: any = Services

-- Estado replicado por atributos (barato e à prova de quem entra tarde)
local state = Instance.new("Folder")
state.Name = "State"
state:SetAttribute("Phase", "base")
state:SetAttribute("Facility", "")
state:SetAttribute("StartedAt", 0)
state:SetAttribute("Vacancy", 0)
state:SetAttribute("Band", 0)
state:SetAttribute("Alarm", false)
state:SetAttribute("Circuits", "")
state.Parent = ReplicatedStorage

-- A prévia só existe para o mapa aparecer no modo de edição do Studio; em jogo tudo é construído de verdade.
local preview = Workspace:FindFirstChild("PREVIA")
if preview then
	preview:Destroy()
end

local creatures = Instance.new("Folder")
creatures.Name = "Criaturas"
creatures.Parent = Workspace

Net.setup()

for _, name in Services.Order do
	local module = script.Parent.Services:FindFirstChild(name)
	if not module then
		error(`[Main] serviço ausente: {name}`)
	end
	registry[name] = require(module) :: any
end

local function each(method: string, ...: any)
	for _, name in Services.Order do
		local service = registry[name]
		local fn = service[method]
		if fn then
			local ok, err = pcall(fn, service, ...)
			if not ok then
				registry.Log:error(name, `{method}: {err}`)
			end
		end
	end
end
registry._each = each

for _, name in Services.Order do
	local service = registry[name]
	if service.init then
		service:init()
	end
end
for _, name in Services.Order do
	local service = registry[name]
	if service.start then
		service:start()
	end
end

-- bancada de testes: nunca existe fora do Studio
if RunService:IsStudio() then
	(require :: any)(script.Parent.Bench).start()
end

local known: { [Player]: boolean } = {}
local function added(player: Player)
	if known[player] then
		return
	end
	known[player] = true
	each("playerAdded", player)
end
Players.PlayerAdded:Connect(added)
Players.PlayerRemoving:Connect(function(player)
	if known[player] then
		known[player] = nil
		each("playerRemoving", player)
	end
end)
for _, player in Players:GetPlayers() do
	task.spawn(added, player)
end

-- Um só laço para todos os serviços: cada um roda no próprio intervalo, com fase deslocada para não somar picos.
local nextRun: { [string]: number } = {}
RunService.Heartbeat:Connect(function()
	local session: any = registry.Session
	local exp = session.exp
	if not exp or exp.over or session.phase ~= "expedition" then
		return
	end
	local now = os.clock()
	for index, name in Services.Order do
		local service = registry[name]
		if service.tick then
			local rate = service.rate or 0.25
			local due = nextRun[name]
			if not due then
				nextRun[name] = now + rate * (index % 8) / 8
			elseif now >= due then
				local last = service._lastTick or (now - rate)
				local dt = math.min(now - last, 1)
				service._lastTick = now
				nextRun[name] = now + rate
				local ok, err = pcall(service.tick, service, exp, dt)
				if not ok then
					registry.Log:error(name, `tick: {err}`)
				end
				if exp.over then
					return
				end
			end
		end
	end
end)
