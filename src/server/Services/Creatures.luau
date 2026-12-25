--!strict
--[[
	Creatures — registro das criaturas vivas: quando surgem, onde, quem as ouve e quanto perigo cada pessoa corre.
	Um só laço a 12 Hz para todas. Nada existe quando não é necessário: a criatura do caso primeiro, as outras conforme a Vacância.
]]
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CreaturesConfig = require(Shared.Config.Creatures)
local Facilities = require(Shared.Config.Facilities)
local Trove = require(Shared.Util.Trove)
local Api = require(script.Parent.Parent.Api)
local S = require(script.Parent.Parent.Services)
local Navigator = require(script.Parent.Parent.AI.Navigator)
local Brains = script.Parent.Parent.AI.Brains

local MODULES: { [string]: ModuleScript } = {
	surdina = Brains.Surdina,
	plantonista = Brains.Plantonista,
	observado = Brains.Observado,
	arquivista = Brains.Arquivista,
	acompanhante = Brains.Acompanhante,
	inquilino = Brains.Inquilino,
}
local MAX_ALIVE = 3
local CULPRIT_AT = 100 -- a criatura do caso aparece até aqui, mesmo com Vacância baixa
local CULPRIT_EARLY = 45 -- ou antes, se a faixa já subiu
local GRACE = 60 -- nada surge na chegada
local THINK_EVERY = 6
local THREAT_EVERY = 0.25
local SPAWN_MIN, SPAWN_TRIES = 60, 24
local SEEN_RANGE = 60
local AFTER_CAPTURE_GAP = 50 -- criatura extra espera a poeira baixar

local Creatures: any = {
	rate = 1 / 12,
	_list = {} :: { any },
	_serial = 0,
	_exp = nil :: Api.Expedition?,
	_think = 0,
	_threat = 0,
	_threats = {} :: { [Player]: number },
}

function Creatures:start()
	S.Noise.Emitted:Connect(function(noise: any)
		for _, entry in self._list do
			if entry.brain.hear then
				self:_guard(entry, "hear", noise)
			end
		end
	end)
end

function Creatures:_guard(entry: any, method: string, ...: any)
	local ok, err = pcall(entry.brain[method], entry.brain, ...)
	if not ok then
		S.Log:error("Criatura", `{entry.creature.kind}.{method}: {err}`)
	end
end

-- longe de todos, fora da vista e fora da recepção
function Creatures:_place(exp: Api.Expedition): Vector3?
	local best, bestDistance = nil :: Vector3?, 0
	for _ = 1, SPAWN_TRIES do
		local room = exp.layout.rooms[exp.rng:int(1, #exp.layout.rooms)]
		if room.kind ~= "secret" and room.id ~= exp.layout.entranceRoomId and room.sector ~= "saida" then
			local x, z = exp.nav:randomPoint(room.id, exp.rng)
			local at = exp.world:toWorld(Vector3.new(x, exp.nav:floorAt(x, z), z))
			local nearest = math.huge
			for _, member in S.Crew:active() do
				nearest = math.min(nearest, (member.position - at).Magnitude)
			end
			if nearest > bestDistance and #S.Crew:anyoneSees(at, 80, 160) == 0 then
				best, bestDistance = at, nearest
				if nearest >= SPAWN_MIN then
					break
				end
			end
		end
	end
	return best
end

function Creatures:spawn(kind: string, position: Vector3?): Api.Creature?
	local exp = self._exp
	local def = CreaturesConfig[kind]
	if not exp or exp.over or not def or self:find(kind) then
		return nil
	end
	local at = position or self:_place(exp)
	if not at then
		return nil
	end
	self._serial += 1
	local id = kind .. self._serial
	local root = Instance.new("Part")
	root.Name = id
	root.Size = Vector3.new(def.radius * 2, 1, def.radius * 2)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	root.CFrame = CFrame.new(at)
	root:SetAttribute("Kind", kind)
	root:SetAttribute("State", "spawn")
	root:SetAttribute("StateAt", Workspace:GetServerTimeNow())
	root:SetAttribute("Target", 0)
	root:SetAttribute("Seed", exp.rng:int(1, 99999))
	local creature: Api.Creature = {
		id = id,
		kind = kind,
		root = root,
		position = at,
		facing = Vector3.new(0, 0, -1),
		state = "spawn",
		stateAt = Workspace:GetServerTimeNow(),
		alive = true,
		trove = Trove.new(),
		data = {},
	}
	local class: any = (require :: any)(MODULES[kind])
	local brain = class.create(class, creature, exp)
	CollectionService:AddTag(root, "Criatura")
	root.Parent = Workspace:FindFirstChild("Criaturas")
	table.insert(self._list, { creature = creature, brain = brain, seen = {} })
	S.Log:info("Criatura", `{kind} surgiu aos {math.floor(exp:elapsed())} s`)
	return creature
end

function Creatures:_remove(index: number)
	local entry = table.remove(self._list, index)
	if not entry then
		return
	end
	entry.creature.alive = false
	(S.Capture :: any):releaseFrom(entry.creature.id)
	self:_guard(entry, "destroy")
	entry.creature.trove:clean()
	entry.creature.root:Destroy()
end

function Creatures:despawn(id: string)
	for index, entry in self._list do
		if entry.creature.id == id then
			self:_remove(index)
			return
		end
	end
end

function Creatures:list(): { Api.Creature }
	local out = {}
	for _, entry in self._list do
		table.insert(out, entry.creature)
	end
	return out
end

function Creatures:find(kind: string): Api.Creature?
	for _, entry in self._list do
		if entry.creature.kind == kind then
			return entry.creature
		end
	end
	return nil
end

function Creatures:near(position: Vector3, radius: number): { Api.Creature }
	local out = {}
	for _, entry in self._list do
		if (entry.creature.position - position).Magnitude <= radius then
			table.insert(out, entry.creature)
		end
	end
	return out
end

function Creatures:event(name: string, data: { [string]: any })
	for _, entry in self._list do
		self:_guard(entry, "notify", name, data)
	end
end

function Creatures:threat(player: Player): number
	return self._threats[player] or 0
end

-- Quantas cabem agora: cresce com a Vacância e com o tamanho da equipe. É a regra que o medidor na parede mostra.
function Creatures:_room(): number
	local band = S.Vacancy:band()
	local crew = #S.Crew:active()
	return math.min(MAX_ALIVE, 1 + (if band >= 1 then 1 else 0) + (if band >= 3 or (band >= 2 and crew >= 4) then 1 else 0))
end

function Creatures:_populate(exp: Api.Expedition)
	local elapsed = exp:elapsed()
	local band = S.Vacancy:band()
	if elapsed < math.min(GRACE, CULPRIT_EARLY) then
		return
	end
	local culprit = exp.layout.case.answer.what
	if not self._culprit then
		if elapsed >= CULPRIT_AT or (band >= 1 and elapsed >= CULPRIT_EARLY) then
			self._culprit = self:spawn(culprit) ~= nil
		end
		return
	end
	if #self._list >= self:_room() or elapsed < (self._gapUntil or 0) or elapsed < GRACE then
		return
	end
	local weights: { [string]: number } = {}
	for kind, weight in Facilities[exp.facility].creatures do
		local def = CreaturesConfig[kind]
		if band >= def.minBand and not self:find(kind) and (self._retired[kind] or 0) < elapsed then
			weights[kind] = weight
		end
	end
	if not self:find(culprit) and (self._retired[culprit] or 0) < elapsed then
		weights[culprit] = 12
	end
	local kind = exp.rng:weighted(weights)
	if kind and self:spawn(kind) then
		self._gapUntil = elapsed + AFTER_CAPTURE_GAP
	end
end

-- Vacância caiu: a mais ociosa vai embora (nunca a do caso)
function Creatures:_thin(exp: Api.Expedition)
	if #self._list <= self:_room() then
		return
	end
	for _, entry in self._list do
		if entry.creature.kind ~= exp.layout.case.answer.what and not entry.brain:engaged() and entry.creature.state ~= "leave" then
			self._retired[entry.creature.kind] = exp:elapsed() + 90
			entry.brain:leave()
			return
		end
	end
end

function Creatures:tick(exp: Api.Expedition, dt: number)
	Navigator.newCycle()
	for _, entry in table.clone(self._list) do
		if entry.creature.alive then
			self:_guard(entry, "update", dt)
		end
	end
	self._think -= dt
	if self._think <= 0 then
		self._think = THINK_EVERY
		self:_populate(exp)
		self:_thin(exp)
	end
	self._threat -= dt
	if self._threat <= 0 then
		self._threat = THREAT_EVERY
		for _, member in S.Crew:active() do
			local worst = 0
			for _, entry in self._list do
				worst = math.max(worst, entry.brain:threat(member))
				local near = (entry.creature.position - member.position).Magnitude < SEEN_RANGE
				if near and not entry.seen[member.player] and worst > 0.05 then
					entry.seen[member.player] = true
					(S.Crew :: any):saw(member.player, entry.creature.kind)
				end
			end
			self._threats[member.player] = worst
			local shown = math.round(worst * 20) / 20
			if member.player:GetAttribute("Threat") ~= shown then
				member.player:SetAttribute("Threat", shown)
			end
		end
	end
end

function Creatures:onExpedition(exp: Api.Expedition)
	self._exp = exp
	self._culprit, self._gapUntil, self._think, self._threat = false, 0, THINK_EVERY, 0
	self._retired = {}
	table.clear(self._threats)
end

function Creatures:playerRemoving(player: Player)
	self._threats[player] = nil
end

function Creatures:onFinish(_exp: Api.Expedition)
	for index = #self._list, 1, -1 do
		self:_remove(index)
	end
end

function Creatures:onCleanup(exp: Api.Expedition)
	self:onFinish(exp)
	self._exp = nil
end

return Creatures
