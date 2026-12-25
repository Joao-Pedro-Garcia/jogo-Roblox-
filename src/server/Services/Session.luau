--!strict
--[[
	Session — máquina de estados da partida: base → descida → expedição → resultados → base.
	Um servidor = uma equipe de até 6 pessoas. A expedição é montada longe da base, no mesmo servidor.
]]
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local Facilities = require(Shared.Config.Facilities)
local Generator = require(Shared.Gen.Generator)
local Net = require(Shared.Net)
local Rng = require(Shared.Util.Rng)
local Signal = require(Shared.Util.Signal)
local Trove = require(Shared.Util.Trove)
local S = require(script.Parent.Parent.Services)
local Api = require(script.Parent.Parent.Api)

local Session: any = {
	phase = "base",
	exp = nil :: Api.Expedition?,
	PhaseChanged = Signal.new(),
	rate = 0.5,
	_busy = false,
}

local function each(method: string, ...: any)
	(S :: any)._each(method, ...)
end

function Session:_setPhase(phase: string, data: any?)
	self.phase = phase
	local state = ReplicatedStorage:FindFirstChild("State")
	if state then
		state:SetAttribute("Phase", phase)
	end
	self.PhaseChanged:Fire(phase)
	Net.fireAll("Phase", phase, data)
end

function Session:init()
	Net.on("RequestState", function(player: Player)
		self:sendState(player)
	end)
	Net.on("ReturnToBase", function(player: Player)
		local member = S.Crew:member(player)
		if self.phase == "expedition" and member and (member.status == "absent" or member.status == "extracted") then
			S.Base:spawn(player)
		end
	end)
end

function Session:sendState(player: Player)
	local exp = self.exp
	Net.fire(player, "State", {
		phase = self.phase,
		facility = if exp then exp.facility else S.Base.selected,
		startedAt = if exp then exp.startedAt else 0,
		inExpedition = exp ~= nil and S.Crew:member(player) ~= nil,
		profile = S.Profiles:snapshot(player),
		inventory = S.Inventory:snapshot(player),
		clipboard = if exp then S.Investigation:clipboard() else nil,
	})
	if exp then
		(S.Capture :: any):tell(player)
	end
end

function Session:playerAdded(player: Player)
	-- quem chega durante uma expedição espera na base (ou entra como reforço pelo Mapa, enquanto der)
	S.Base:spawn(player)
end

function Session:playerRemoving(_player: Player)
	task.defer(function()
		self:_checkOver()
	end)
end

function Session:canJoinLate(): boolean
	local exp = self.exp
	return self.phase == "expedition" and exp ~= nil and not exp.over and exp:elapsed() < Balance.Time.lateJoin
end

-- Começa uma expedição. Devolve false se já houver uma em curso ou se algo falhar (todos voltam à base).
function Session:launch(facility: string, players: { Player }, seed: number?): boolean
	if self._busy or self.phase ~= "base" or not Facilities[facility] or #players == 0 then
		return false
	end
	self._busy = true
	local began = os.clock()
	local expSeed = seed or math.random(1, 2 ^ 31 - 1)
	self:_setPhase("deploying", { facility = facility })
	Net.fireList(players, "Cutscene", "deploy", { facility = facility, duration = Balance.Time.deployMin })

	local ok, result = pcall(function()
		local owned = S.Investigation and (S.Investigation :: any).ownedDocs and (S.Investigation :: any):ownedDocs(players) or {}
		local finale = S.Secrets and (S.Secrets :: any).finaleReady and (S.Secrets :: any):finaleReady(facility, players) or false
		local layout = Generator.generate(expSeed, facility, { players = #players, ownedDocs = owned, finale = finale })
		local world = S.World:build(layout, Balance.EXPEDITION_ORIGIN)
		local exp: any
		exp = {
			id = HttpService:GenerateGUID(false),
			seed = expSeed,
			facility = facility,
			layout = layout,
			world = world,
			nav = Generator.navOf(layout),
			rng = Rng.new(expSeed):fork("runtime"),
			trove = Trove.new(),
			startedAt = 0,
			over = false,
			vacancyPeak = 0,
			finale = finale,
			elapsed = function(this: any): number
				return if this.startedAt == 0 then 0 else Workspace:GetServerTimeNow() - this.startedAt
			end,
		}
		return exp
	end)
	if not ok then
		S.Log:error("Session", "falha ao montar a expedição: " .. tostring(result))
		local leftover = Workspace:FindFirstChild("Expedicao")
		if leftover then
			leftover:Destroy()
		end
		Net.fireAll("Toast", "A descida foi cancelada. Tentem de novo.", "bad")
		self:_setPhase("base")
		self._busy = false
		return false
	end

	local exp = result :: Api.Expedition
	self.exp = exp
	local state = ReplicatedStorage:FindFirstChild("State")
	if state then
		state:SetAttribute("Facility", facility)
	end
	-- quem saiu durante a montagem não embarca
	local crew = {}
	for _, player in players do
		if player.Parent == Players then
			table.insert(crew, player)
		end
	end
	(S.Crew :: any):enlist(exp, crew)
	each("onExpedition", exp)

	local remaining = Balance.Time.deployMin - (os.clock() - began)
	if remaining > 0 then
		task.wait(remaining)
	end
	exp.startedAt = Workspace:GetServerTimeNow()
	if state then
		state:SetAttribute("StartedAt", exp.startedAt)
	end
	each("onBegin", exp)
	self:_setPhase("expedition", { facility = facility, briefing = exp.layout.case.briefing, number = exp.layout.case.number })
	self._busy = false
	self:_checkOver()
	return true
end

function Session:tick(exp: Api.Expedition, _dt: number)
	if exp:elapsed() >= Balance.Time.hardLimit then
		self:finish("timeout")
		return
	end
	self:_checkOver()
end

-- A expedição acaba quando não resta ninguém ativo nem capturado (com chance de resgate) lá dentro.
function Session:_checkOver()
	local exp = self.exp
	if not exp or exp.over or self.phase ~= "expedition" then
		return
	end
	local active, extracted, present = 0, 0, 0
	for _, member in S.Crew:all() do
		if member.status == "active" then
			active += 1
		elseif member.status == "extracted" then
			extracted += 1
		end
		if member.status ~= "left" then
			present += 1
		end
	end
	if present == 0 then
		self:finish("abandoned")
	elseif active == 0 then
		-- ninguém dentro, ou só capturados sem ninguém para resgatar
		self:finish(if extracted > 0 then "extracted" else "lost")
	end
end

function Session:finish(reason: string)
	local exp = self.exp
	if not exp or exp.over then
		return
	end
	exp.over = true
	exp.reason = reason
	task.spawn(function()
		each("onFinish", exp)
		local payload
		local ok, err = pcall(function()
			payload = S.Results:build(exp)
		end)
		if not ok then
			S.Log:error("Session", "falha nos resultados: " .. tostring(err))
		end
		self:_setPhase("results")
		if payload then
			for _, member in S.Crew:all() do
				if member.status ~= "left" then
					Net.fire(member.player, "Results", payload)
				end
			end
		end
		task.wait(2)
		for _, player in Players:GetPlayers() do
			S.Base:spawn(player)
		end
		each("onCleanup", exp)
		exp.trove:clean()
		exp.world:destroy()
		self.exp = nil
		task.wait(1)
		self:_setPhase("base")
	end)
end

return Session
