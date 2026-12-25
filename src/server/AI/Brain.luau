--!strict
--[[
	Brain — o que os seis cérebros têm em comum: estados com relógio próprio, sentidos honestos (som com distância, visão com
	parede, porta e luz), memória por pessoa e o acordo com o Diretor antes de caçar alguém.
	Cada criatura estende esta base com os próprios estados; nada aqui decide COMO ela age.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local CreaturesConfig = require(Shared.Config.Creatures)
local Types = require(Shared.Types)
local Api = require(script.Parent.Parent.Api)
local S = require(script.Parent.Parent.Services)
local Sfx = require(script.Parent.Parent.Sfx)
local Navigator = require(script.Parent.Navigator)

local SPAWN_TIME = 1.2
local LEAVE_TIME = 3
local CLOSE_SENSE = 4 -- a esta distância, estar de costas não basta
local CROUCH_SIGHT = 0.7
local DARK_SIGHT = 0.75 -- sala apagada e sem lanterna

local Brain = {} :: any
Brain.__index = Brain
Brain.start = "idle" -- estado depois de surgir
Brain.busy = {} :: { [string]: boolean } -- estados em que não pode ser recolhida
Brain.danger = {} :: { [string]: { number } } -- estado -> { peso, raio } para a música do cliente
Brain.navOptions = {} :: { [string]: any }

function Brain.extend(kind: string): any
	local class: any = setmetatable({}, Brain)
	class.__index = class
	class.kind = kind
	class.states = {}
	class.busy = {}
	class.danger = {}
	class.navOptions = {}
	return class
end

function Brain.create(class: any, creature: Api.Creature, exp: Api.Expedition): any
	local self: any = setmetatable({}, class)
	self.c = creature
	self.exp = exp
	self.def = CreaturesConfig[creature.kind]
	self.p = self.def.params
	self.rng = exp.rng:fork("cerebro_" .. creature.id)
	self.nav = Navigator.new(exp, creature, class.navOptions)
	self.t = 0
	self.age = 0
	self.memory = {} :: { [number]: any }
	self.quietUntil = {} :: { [number]: number } -- pessoas que ela deixa em paz até tal hora
	self:set("spawn")
	if self.setup then
		self:setup()
	end
	return self
end

function Brain.now(): number
	return Workspace:GetServerTimeNow()
end

-- ===== estado =====
function Brain:set(state: string)
	local creature = self.c
	if creature.state == state and self.t > 0 then
		return
	end
	creature.state = state
	creature.stateAt = Brain.now()
	creature.root:SetAttribute("State", state)
	creature.root:SetAttribute("StateAt", creature.stateAt)
	self.t = 0
end

function Brain:target(player: Player?)
	self.aim = player
	self.c.root:SetAttribute("Target", if player then player.UserId else 0)
end

function Brain:update(dt: number)
	self.t += dt
	self.age += dt
	if self.sense then
		self:sense(dt)
	end
	local state = self.c.state
	local own = self.states[state]
	if own then
		own(self, dt)
	elseif state == "spawn" then
		if self.t >= SPAWN_TIME then
			self:set(self.start)
		end
	elseif state == "leave" then
		if self.t >= LEAVE_TIME then
			S.Creatures:despawn(self.c.id)
		end
	elseif state == "stunned" then
		if Brain.now() >= (self.stunUntil or 0) then
			self:set(self.start)
		end
	elseif state == "capture" then
		-- rede de segurança: a captura acabou e ninguém tirou a criatura deste estado
		if not (S.Capture :: any):heldBy(self.c.id) and self.t > 1 then
			self:set(self.start)
		end
	end
end

function Brain:stun(seconds: number)
	self.stunUntil = Brain.now() + seconds
	self.nav:stop()
	self:set("stunned")
end

function Brain:leave()
	if self.c.state ~= "leave" then
		self.nav:stop()
		self:target(nil)
		self:set("leave")
	end
end

function Brain:engaged(): boolean
	return self.busy[self.c.state] == true or (S.Capture :: any):heldBy(self.c.id) ~= nil
end

-- avisos dos outros sistemas; cada cérebro só declara os que lhe interessam: Classe.on.flash = function(self, data)
function Brain:notify(name: string, data: { [string]: any })
	local handler = self.on and self.on[name]
	if handler then
		handler(self, data)
	end
end

function Brain:destroy() end

-- ===== memória =====
function Brain:about(player: Player): any
	local entry = self.memory[player.UserId]
	if not entry then
		entry = {}
		self.memory[player.UserId] = entry
	end
	return entry
end

function Brain:spare(player: Player, seconds: number)
	self.quietUntil[player.UserId] = Brain.now() + seconds
end

-- ===== sentidos =====
-- gente que pode ser caçada agora: de pé, não capturada, fora do respiro
function Brain:prey(): { Api.CrewMember }
	local list = {}
	local clock = Brain.now()
	for _, member in S.Crew:active() do
		local player = member.player
		if
			member.roomId > 0
			and player.Parent == Players
			and not S.Capture:of(player)
			and not (S.Capture :: any):immune(player)
			and (self.quietUntil[member.userId] or 0) <= clock
		then
			table.insert(list, member)
		end
	end
	return list
end

function Brain:reachable(player: Player): boolean
	local member = S.Crew:member(player)
	return member ~= nil and member.status == "active" and player.Parent == Players and S.Capture:of(player) == nil
end

function Brain.flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

function Brain:distance(member: Api.CrewMember): number
	return Brain.flat(member.position - self.c.position).Magnitude
end

function Brain:clear(from: Vector3, to: Vector3): boolean
	local a, b = self.exp.world:toLocal(from), self.exp.world:toLocal(to)
	return self.exp.nav:sees(a.X, a.Z, b.X, b.Z, S.Doors:closedForSight())
end

function Brain:sees(member: Api.CrewMember, range: number, halfAngle: number): boolean
	local player = member.player
	if S.Crew:hidden(player) then
		return false
	end
	local delta = Brain.flat(member.position - self.c.position)
	local distance = delta.Magnitude
	if distance > range then
		return false
	end
	local reach = range
	if member.stance == "crouch" then
		reach *= CROUCH_SIGHT
	end
	-- Vela que Escurece na mão: difícil de ver, inclusive para eles
	reach *= 1 - (S.Equipment :: any):concealment(player)
	if not S.Power:roomLit(member.roomId) and not S.Equipment:isOn(player, "lanterna") and not S.Equipment:isOn(player, "holofote") then
		reach *= DARK_SIGHT
	end
	if distance > reach then
		return false
	end
	if distance > CLOSE_SENSE and Brain.flat(self.c.facing):Dot(delta.Unit) < math.cos(math.rad(halfAngle)) then
		return false
	end
	return self:clear(self.c.position, member.position)
end

function Brain:loudness(noise: any): number
	return noise.loudness - (noise.position - self.c.position).Magnitude / Balance.Noise.reach
end

-- ===== acordo com o Diretor =====
-- Pede licença para começar uma perseguição: o ritmo impede duas em seguida na mesma pessoa.
function Brain:grant(player: Player): boolean
	return (S.Director :: any):grant(player, self.c.kind)
end

function Brain:escaped(player: Player)
	S.Crew:escaped(player, self.c.kind);
	(S.Director :: any):relief("escapou")
end

-- ===== captura =====
function Brain:capture(member: Api.CrewMember, spec: { [string]: any }): boolean
	spec.creature = self.c.kind
	spec.creatureId = self.c.id
	local began = S.Capture:begin(member.player, spec :: any)
	if began then
		self.nav:stop()
		self:target(member.player)
		self:set("capture");
		(S.Director :: any):peak(member.player, self.c.kind)
	end
	return began
end

function Brain:rescueTime(base: number): (Player) -> number
	return function(player: Player): number
		return (S.Capture :: any):rescueTime(player, base)
	end
end

-- ===== perigo para a música =====
function Brain:threat(member: Api.CrewMember): number
	local entry = self.danger[self.c.state]
	if not entry then
		return 0
	end
	local weight, radius = entry[1], entry[2]
	if self.aim == member.player then
		weight *= 1.25
	end
	return math.clamp(weight * (1 - self:distance(member) / radius), 0, 1)
end

-- ===== lugares =====
function Brain:roomCenter(roomId: number): Vector3
	local room = self.exp.layout.rooms[roomId]
	local rect = room.rect
	local x = (rect.x0 - 1 + rect.x1) / 2 * Balance.TILE
	local z = (rect.z0 - 1 + rect.z1) / 2 * Balance.TILE
	return self.exp.world:toWorld(Vector3.new(x, room.floorY, z))
end

function Brain:roomOf(position: Vector3): number
	local at = self.exp.world:toLocal(position)
	return self.exp.nav:roomAt(at.X, at.Z)
end

function Brain:ground(position: Vector3): Vector3
	local at = self.exp.world:toLocal(position)
	return self.exp.world:toWorld(Vector3.new(at.X, self.exp.nav:floorAt(at.X, at.Z), at.Z))
end

function Brain:walkableNear(position: Vector3, radius: number?): Vector3?
	local at = self.exp.world:toLocal(position)
	local x, z = self.exp.nav:nearestWalkable(at.X, at.Z, radius or 8)
	if not x or not z then
		return nil
	end
	return self.exp.world:toWorld(Vector3.new(x, self.exp.nav:floorAt(x, z), z))
end

-- caminhos de sala em sala (as portas trancadas para ela contam)
function Brain:pathRooms(roomId: number): { number }?
	return self.exp.nav:roomPath(self:roomOf(self.c.position), roomId, self.nav.blocked)
end

function Brain.spotsIn(exp: Api.Expedition, kind: string): { Types.Spot }
	local list = {}
	for _, spot in exp.layout.spots do
		if spot.kind == kind then
			table.insert(list, spot)
		end
	end
	return list
end

-- quantas pessoas veriam um corpo neste ponto (para surgir ou mudar de lugar sem plateia)
function Brain:unseen(position: Vector3): boolean
	return #S.Crew:anyoneSees(position, 70, 160) == 0
end

function Brain:nearestPrey(maxDistance: number): (Api.CrewMember?, number)
	local best: Api.CrewMember?, bestDistance = nil, maxDistance
	for _, member in self:prey() do
		local distance = self:distance(member)
		if distance < bestDistance then
			best, bestDistance = member, distance
		end
	end
	return best, bestDistance
end

function Brain:say(name: string, options: { [string]: any }?)
	Sfx.at(name, self.c.root, options)
end

function Brain:fx(kind: string, position: Vector3, data: { [string]: any }?)
	Sfx.fx(kind, CFrame.new(position), data)
end

return Brain
