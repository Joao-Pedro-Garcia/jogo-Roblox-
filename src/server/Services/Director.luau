--!strict
--[[
	Director — o ritmo. Acumula tensão, deixa haver um pico e depois dá respiro. Decide quando uma criatura PODE começar a caçar
	(nunca duas em seguida a mesma pessoa), espalha acontecimentos ambientes com causa e ajuda, em voz alta, a equipe que vai mal.
	Nada aqui torna o jogo mais difícil por a equipe ir bem: quem sobe a dificuldade é a Vacância, que todos veem.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local Lines: any = require(Shared.Content.Lines)
local Net = require(Shared.Net)
local Api = require(script.Parent.Parent.Api)
local S = require(script.Parent.Parent.Services)
local Sfx = require(script.Parent.Parent.Sfx)
local Common = require(script.Parent.Parent.Expedition.Common)

local PERSON_REST = 55 -- a mesma pessoa não é caçada de novo antes disto
local CREW_REST = 14 -- respiro da equipe depois de um pico
local RELIEF = { resgate = 24, ultimo = 40, escapou = 10 } :: { [string]: number }
local EVENT_GAP = { 16, 34 }
local TENSION_UP, TENSION_DOWN = 0.012, 0.05
local MERCY_GAP = 240
local MERCY_SUPPLIES = { "bandagem", "pilhas", "sinalizador" }

local Director: any = { rate = 0.5, _tension = 0, _exp = nil :: Api.Expedition? }

function Director:tension(): number
	return self._tension
end

-- licença para começar uma perseguição
function Director:grant(player: Player, _kind: string): boolean
	local exp = self._exp
	if not exp then
		return false
	end
	local now = exp:elapsed()
	if now < self._restUntil or now < (self._person[player] or 0) then
		return false
	end
	self._person[player] = now + PERSON_REST
	return true
end

function Director:peak(_player: Player, _kind: string)
	local exp = self._exp
	if exp then
		self._tension = 1
		self._restUntil = exp:elapsed() + CREW_REST
		self._troubles += 1
	end
end

function Director:relief(kind: string)
	local exp = self._exp
	if exp then
		self._tension = math.max(0, self._tension - 0.4)
		self._restUntil = math.max(self._restUntil, exp:elapsed() + (RELIEF[kind] or 10))
	end
end

-- ===== acontecimentos =====
type Event = { band: number, weight: number, run: (exp: Api.Expedition, member: Api.CrewMember) -> boolean }

local function doorNearby(exp: Api.Expedition, member: Api.CrewMember): (number?, Vector3?)
	for _, id in exp.nav:doorsOf(math.max(1, member.roomId)) do
		local door = exp.layout.doors[id]
		if door.kind ~= "open" and door.kind ~= "hidden" then
			return id, exp.world:toWorld(Vector3.new(door.x, door.floorY + 4, door.z))
		end
	end
	return nil, nil
end

local Events: { [string]: Event } = {
	porta_longe = {
		band = 0,
		weight = 3,
		run = function(exp, member)
			local room = exp.layout.rooms[exp.rng:int(1, #exp.layout.rooms)]
			local x, z = exp.nav:randomPoint(room.id, exp.rng)
			local at = exp.world:toWorld(Vector3.new(x, exp.nav:floorAt(x, z) + 4, z))
			if (at - member.position).Magnitude < 40 then
				return false
			end
			Sfx.at("porta_longe", at, { range = 200 })
			return true
		end,
	},
	estrutura = {
		band = 0,
		weight = 3,
		run = function(_exp, member)
			Sfx.at("estrutura_range", member.position + Vector3.new(0, 9, 0))
			Sfx.fx("dust", CFrame.new(member.position + Vector3.new(0, 10, 0)))
			return true
		end,
	},
	luz = {
		band = 0,
		weight = 3,
		run = function(_exp, member)
			if not S.Power:roomLit(member.roomId) then
				return false
			end
			S.Power:flicker(member.roomId, 3)
			return true
		end,
	},
	objeto = {
		band = 0,
		weight = 2,
		run = function(exp, member)
			local x, z = exp.nav:randomPoint(math.max(1, member.roomId), exp.rng)
			Sfx.at("objeto_cai", exp.world:toWorld(Vector3.new(x, exp.nav:floorAt(x, z) + 1, z)), { range = 60 })
			return true
		end,
	},
	passos = {
		band = 1,
		weight = 3,
		run = function(_exp, member)
			if member.speed < 4 then
				return false
			end
			Net.fire(member.player, "Perceive", "passos", { seconds = 7 })
			return true
		end,
	},
	batida = {
		band = 1,
		weight = 2,
		run = function(exp, member)
			local id, at = doorNearby(exp, member)
			if not id or not at or S.Doors:isOpen(id) then
				return false
			end
			Net.fire(member.player, "Perceive", "porta", { position = at })
			return true
		end,
	},
	alto_falante = {
		band = 1,
		weight = 2,
		run = function(exp, member)
			S.Radio:loudspeaker((string.gsub(exp.rng:pick(Lines.Loudspeaker), "%%s", (string.gsub(member.name, "%%", "%%%%")))))
			return true
		end,
	},
	sussurro = {
		band = 1,
		weight = 2,
		run = function(_exp, member)
			if not S.Crew:alone(member.player, 25) then
				return false
			end
			Net.fire(member.player, "Perceive", "sussurro", {})
			return true
		end,
	},
	sombra = {
		band = 1,
		weight = 2,
		run = function(_exp, member)
			Net.fire(member.player, "Perceive", "sombra", { position = member.position + member.look * 14 })
			return true
		end,
	},
	alguem_a_mais = {
		band = 2,
		weight = 3,
		run = function(exp, member)
			local x, z = exp.nav:randomPoint(math.max(1, member.roomId), exp.rng)
			local at = exp.world:toWorld(Vector3.new(x, exp.nav:floorAt(x, z), z))
			local delta = at - member.position
			if delta.Magnitude < 14 or #S.Crew:active() < 2 then
				return false
			end
			Net.fire(
				member.player,
				"Perceive",
				"alguem_a_mais",
				{ cframe = CFrame.lookAt(at, Vector3.new(member.position.X, at.Y, member.position.Z)), seconds = 12 }
			)
			return true
		end,
	},
	radio_falso = {
		band = 2,
		weight = 4,
		run = function(exp, member)
			if #S.Crew:active() < 2 then
				return false
			end
			S.Radio:fake(member.player, nil, exp.rng:pick(Lines.FakeRadio))
			return true
		end,
	},
	apagao = {
		band = 2,
		weight = 2,
		run = function(_exp, member)
			S.Power:blackout({ member.roomId }, 6)
			return true
		end,
	},
}

function Director:_happen(exp: Api.Expedition)
	local crew = S.Crew:active()
	if #crew == 0 then
		return
	end
	local member = exp.rng:pick(crew)
	if member.roomId <= 0 or S.Creatures:threat(member.player) > 0.5 then
		return -- o que já assusta não precisa de ajuda
	end
	local band = S.Vacancy:band()
	local weights: { [string]: number } = {}
	for name, event in Events do
		if band >= event.band and self._recent[1] ~= name and self._recent[2] ~= name then
			weights[name] = event.weight
		end
	end
	for _ = 1, 3 do
		local name = exp.rng:weighted(weights)
		if not name then
			return
		end
		if Events[name].run(exp, member) then
			table.insert(self._recent, 1, name)
			self._recent[4] = nil
			return
		end
		weights[name] = nil
	end
end

-- Equipe em apuros recebe ajuda ANUNCIADA: suprimentos num ponto perto de quem está de pé.
function Director:_mercy(exp: Api.Expedition)
	local now = exp:elapsed()
	if now < self._mercyAt then
		return
	end
	local presence, count = 0, 0
	for _, member in S.Crew:all() do
		if member.status == "active" or member.status == "captured" then
			presence += member.presence
			count += 1
		end
	end
	local crew = S.Crew:active()
	if count == 0 or #crew == 0 or presence / count > 1.6 or self._troubles < 2 then
		return
	end
	self._mercyAt = now + MERCY_GAP
	self._troubles = 0
	local member = exp.rng:pick(crew)
	local room = exp.layout.rooms[math.max(1, member.roomId)]
	for index, id in MERCY_SUPPLIES do
		if index <= 1 + math.ceil(count / 3) then
			local x, z = exp.nav:randomPoint(room.id, exp.rng)
			S.Loot:dropAt(S.Inventory:newStack(id), exp.world:toWorld(Vector3.new(x, exp.nav:floorAt(x, z), z)), nil)
		end
	end
	S.Radio:curator(
		`Armário de emergência liberado: {if room.label ~= "" then room.label else "corredor"}, sala {room.number}. Usem com critério.`,
		1
	)
end

function Director:_clock(exp: Api.Expedition)
	local now = exp:elapsed()
	for _, mark in
		{
			{ Balance.Time.restless, "restless" },
			{ Balance.Time.sealing, "sealing" },
			{ Balance.Time.hardLimit - 45, "last" },
		} :: { any }
	do
		if now >= mark[1] and not self._told[mark[2]] then
			self._told[mark[2]] = true
			S.Radio:curator(Lines.Time[mark[2]])
			if mark[2] == "sealing" then
				S.Power:alarm(true)
				Sfx.all("sirene", { volume = 0.7 })
			end
		end
	end
end

function Director:tick(exp: Api.Expedition, dt: number)
	local worst = 0
	for _, member in S.Crew:active() do
		worst = math.max(worst, S.Creatures:threat(member.player))
	end
	local resting = exp:elapsed() < self._restUntil
	local target = if resting then 0.1 else math.clamp(0.15 + S.Vacancy.value / 160 + worst * 0.6, 0, 1)
	local rate = if target > self._tension then TENSION_UP else TENSION_DOWN
	self._tension += math.clamp(target - self._tension, -rate * dt, rate * dt * (1 + worst * 6))
	self:_clock(exp)
	self:_mercy(exp)
	if exp:elapsed() >= self._nextEvent then
		-- em respiro, silêncio de verdade
		self._nextEvent = exp:elapsed() + exp.rng:range(EVENT_GAP[1], EVENT_GAP[2]) * (if S.Vacancy:band() >= 2 then 0.7 else 1)
		if not resting then
			self:_happen(exp)
		end
	end
end

function Director:onExpedition(exp: Api.Expedition)
	self._exp = exp
	self._tension, self._restUntil, self._nextEvent, self._mercyAt, self._troubles = 0, 0, 25, 90, 0
	self._person, self._recent, self._told = {}, {}, {}
end

function Director:onBegin(exp: Api.Expedition)
	S.Radio:curator(exp.rng:pick(Lines.Arrival), 4)
	Common.toastCrew("Norma nº 1: não saia com as mãos vazias.", "story")
end

function Director:onCleanup(_exp: Api.Expedition)
	self._exp = nil
end

return Director
