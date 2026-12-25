--!strict
--[[
	Noise — tudo que faz barulho passa por aqui, e é o servidor que mede. Passos saem da velocidade REAL do corpo:
	um cliente mentindo a postura não fica mais silencioso.
	Volume 0..100; some por completo a `volume * reach` studs. Sons simultâneos somam em energia, por isso
	duas pessoas andando juntas já quebram o silêncio que uma sozinha não quebra.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local CreaturesConfig = require(Shared.Config.Creatures)
local Progress = require(Shared.Config.Progress)
local Sectors = require(Shared.Config.Sectors)
local Signal = require(Shared.Util.Signal)
local Api = require(script.Parent.Parent.Api)
local S = require(script.Parent.Parent.Services)

local MEMORY = 1.5 -- segundos que um ruído ainda conta para level()
local STEP_EVERY = 0.5 -- um aviso de passo aos cérebros a cada meio segundo
local CONTINUOUS_EVERY = 2 -- reaviso de emissor contínuo
local MOVING = 1.2 -- studs/s: abaixo disso é ajuste de pé, não passo
local SILENCE_ARTIFACT = 0.3 -- o Pote de Silêncio abafa 70%
local QUIET = CreaturesConfig.surdina.params.safeNoise -- abaixo disto, para quem preenche o silêncio, está quieto
local FLOOR = { metal = 1.3, agua = 1.3, ladrilho = 1.1, madeira = 1.1, granilite = 1, terra = 0.8, carpete = 0.6 } :: { [string]: number }

type Heard = { position: Vector3, loudness: number, kind: string, source: Player?, at: number, continuous: boolean? }
type Emitter = { get: () -> Vector3?, loudness: number, kind: string, source: Player?, nextAt: number }

local Noise: any = {
	Emitted = Signal.new(),
	rate = 0.25,
	_recent = {} :: { Heard },
	_emitters = {} :: { [number]: Emitter },
	_nextId = 0,
	_silence = {} :: { [Player]: number },
	_feet = {} :: { [Player]: { loudness: number, position: Vector3, nextAt: number } },
}

local function falloff(loudness: number, distance: number): number
	return math.max(0, loudness - distance / Balance.Noise.reach)
end

-- quem carrega o Pote de Silêncio soa mais baixo em tudo o que faz
local function carried(source: Player?): number
	if source and S.Inventory:hasEffect(source, "silence") then
		return SILENCE_ARTIFACT
	end
	return 1
end

function Noise:emit(position: Vector3, loudness: number, kind: string, source: Player?)
	local volume = math.clamp(loudness * carried(source), 0, 100)
	local heard: Heard = { position = position, loudness = volume, kind = kind, source = source, at = Workspace:GetServerTimeNow() }
	table.insert(self._recent, heard)
	self.Emitted:Fire(heard)
end

function Noise:continuous(getPosition: () -> Vector3?, loudness: number, kind: string, source: Player?): () -> ()
	self._nextId += 1
	local id = self._nextId
	self._emitters[id] = { get = getPosition, loudness = loudness, kind = kind, source = source, nextAt = 0 }
	return function()
		self._emitters[id] = nil
	end
end

function Noise:level(position: Vector3): number
	local energy = 0
	local now = Workspace:GetServerTimeNow()
	for _, heard in self._recent do
		if now - heard.at <= MEMORY then
			local volume = falloff(heard.loudness, (heard.position - position).Magnitude)
			energy += volume * volume
		end
	end
	for _, emitter in self._emitters do
		local at = emitter.get()
		if at then
			local volume = falloff(emitter.loudness * carried(emitter.source), (at - position).Magnitude)
			energy += volume * volume
		end
	end
	for _, feet in self._feet do
		local volume = falloff(feet.loudness, (feet.position - position).Magnitude)
		energy += volume * volume
	end
	return math.sqrt(energy)
end

function Noise:silence(player: Player): number
	return self._silence[player] or 0
end

function Noise:_floorOf(exp: Api.Expedition, roomId: number): number
	local room = exp.layout.rooms[roomId]
	local sector = room and Sectors[room.sector]
	return if sector then FLOOR[sector.floorSound] or 1 else 1
end

-- volume dos passos: interpola pela velocidade medida entre agachado, andando e correndo
function Noise:stepLoudness(exp: Api.Expedition, member: Api.CrewMember): number
	if member.speed < MOVING then
		return 0
	end
	local move, noise = Balance.Move, Balance.Noise
	local base
	if member.stance == "run" then
		base = noise.run
	elseif member.stance == "crouch" then
		base = noise.crouch
	else
		base = noise.walk
	end
	-- objeto grande nas mãos deixa a pessoa lenta: o passo pesa menos no volume, mas nunca some
	local expected = if member.stance == "run" then move.run elseif member.stance == "crouch" then move.crouch else move.walk
	base *= math.clamp(member.speed / expected, 0.6, 1)
	local upgrade = Progress.Upgrades.solado
	base *= 1 - upgrade.step * S.Profiles:upgrade(member.player, "solado")
	return base * self:_floorOf(exp, member.roomId) * carried(member.player)
end

function Noise:tick(exp: Api.Expedition, dt: number)
	local now = Workspace:GetServerTimeNow()
	for index = #self._recent, 1, -1 do
		if now - self._recent[index].at > MEMORY then
			table.remove(self._recent, index)
		end
	end
	for _, emitter in self._emitters do
		if now >= emitter.nextAt then
			emitter.nextAt = now + CONTINUOUS_EVERY
			local at = emitter.get()
			if at then
				local volume = emitter.loudness * carried(emitter.source)
				self.Emitted:Fire({
					position = at,
					loudness = volume,
					kind = emitter.kind,
					source = emitter.source,
					at = now,
					continuous = true,
				} :: Heard)
			end
		end
	end

	local seen: { [Player]: boolean } = {}
	for _, member in S.Crew:active() do
		local player = member.player
		seen[player] = true
		local loudness = if S.Crew:hidden(player) then 0 else self:stepLoudness(exp, member)
		local feet = self._feet[player]
		if not feet then
			feet = { loudness = 0, position = member.position, nextAt = 0 }
			self._feet[player] = feet
		end
		feet.loudness = loudness
		feet.position = member.position
		if loudness > 0 and now >= feet.nextAt then
			feet.nextAt = now + STEP_EVERY
			self.Emitted:Fire({ position = member.position, loudness = loudness, kind = "step", source = player, at = now } :: Heard)
		end
	end
	for player in self._feet do
		if not seen[player] then
			self._feet[player] = nil
			self._silence[player] = nil
		end
	end
	-- depois de atualizar todos os passos, mede o silêncio em volta de cada pessoa
	for player, feet in self._feet do
		if self:level(feet.position) < QUIET then
			self._silence[player] = (self._silence[player] or 0) + dt
		else
			self._silence[player] = 0
		end
	end
end

function Noise:_clear()
	table.clear(self._recent)
	table.clear(self._emitters)
	table.clear(self._silence)
	table.clear(self._feet)
end

function Noise:onExpedition(_exp: Api.Expedition)
	self:_clear()
end

function Noise:onCleanup(_exp: Api.Expedition)
	self:_clear()
end

return Noise
