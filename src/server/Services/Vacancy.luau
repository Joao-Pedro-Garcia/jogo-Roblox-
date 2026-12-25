--!strict
--[[
	Vacancy — o Índice de Vacância (0..100): a dificuldade como consequência visível do que a equipe faz.
	Nada aqui é escondido: toda faixa nova é anunciada pelo lugar (luz, relógio, placa, sirene) e tudo que sobe pode descer.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local Net = require(Shared.Net)
local Signal = require(Shared.Util.Signal)
local Api = require(script.Parent.Parent.Api)
local S = require(script.Parent.Parent.Services)
local Sfx = require(script.Parent.Parent.Sfx)

local CONFIG = Balance.Vacancy
local MAX = 100
local HYSTERESIS = 2 -- a faixa só cai 2 pontos abaixo do limite, para não piscar na fronteira
local SLOW_ARTIFACT = 0.7 -- Relógio Atrasado
local CIRCUITS = { "A", "B", "C" }
local LIES_RADIUS = 34 -- raio em que as placas mentem nas faixas altas
local FLICKER = { 1.6, 2.6, 4 } -- segundos de hesitação das luzes ao entrar em cada faixa

local LINES = {
	[1] = "O índice passou de vinte e cinco. Os relógios daí pararam. Alguém já notou vocês. Câmbio.",
	[2] = "Cinquenta. Não confiem nas placas, e só acreditem em rádio que termina em câmbio. Câmbio.",
	[3] = "Isto é uma Desocupação. Devolvam o que puderem ou saiam agora. Câmbio.",
}
local RELIEF = "O índice cedeu. O lugar está um pouco menos vazio. Câmbio."

local Vacancy: any = {
	BandChanged = Signal.new(),
	value = 0,
	rate = 0.5,
	_band = 0,
	_exp = nil :: Api.Expedition?,
	_lies = {} :: { [Player]: { [string]: number } },
	_sent = {} :: { [Player]: number },
}

local function stateFolder(): Instance?
	return ReplicatedStorage:FindFirstChild("State")
end

function Vacancy:start()
	S.Crew.StatusChanged:Connect(function(_member: Api.CrewMember, status: string, _previous: string)
		if status == "absent" then
			self:add(CONFIG.perAbsent, "ausente")
		end
	end)
end

function Vacancy:band(): number
	return self._band
end

function Vacancy:_scale(): number
	local size = math.clamp(#S.Crew:active(), 1, #CONFIG.crewScale)
	local scale = CONFIG.crewScale[size]
	for _, member in S.Crew:active() do
		if S.Inventory:hasEffect(member.player, "slowVacancy") then
			return scale * SLOW_ARTIFACT
		end
	end
	return scale
end

function Vacancy:_publish()
	local state = stateFolder()
	if state then
		state:SetAttribute("Vacancy", math.round(self.value * 10) / 10)
		state:SetAttribute("Band", self._band)
	end
end

function Vacancy:add(amount: number, _reason: string, _player: Player?)
	local exp = self._exp
	if not exp or exp.over or amount == 0 or amount ~= amount then
		return
	end
	-- só o que sobe escala com a equipe: devolver vale o mesmo para uma pessoa ou para seis
	local delta = if amount > 0 then amount * self:_scale() else amount
	self.value = math.clamp(self.value + delta, 0, MAX)
	exp.vacancyPeak = math.max(exp.vacancyPeak, self.value)
	self:_refreshBand(exp)
	self:_publish()
end

function Vacancy:_bandFor(value: number, current: number): number
	local band = 0
	for index, limit in CONFIG.bands do
		-- para sair de uma faixa alta é preciso descer um pouco além do limite
		local threshold = if index <= current then limit - HYSTERESIS else limit
		if value >= threshold then
			band = index
		end
	end
	return band
end

function Vacancy:_refreshBand(exp: Api.Expedition)
	local previous = self._band
	local band = self:_bandFor(self.value, previous)
	if band == previous then
		return
	end
	self._band = band
	self:_publish()
	self:_react(exp, band, previous)
	self.BandChanged:Fire(band, previous)
end

-- cada mudança de faixa é sentida no lugar, não só no medidor
function Vacancy:_react(exp: Api.Expedition, band: number, previous: number)
	local rooms: { [number]: boolean } = {}
	for _, member in S.Crew:active() do
		if member.roomId > 0 then
			rooms[member.roomId] = true
		end
	end
	if band > previous then
		Sfx.all("vacancia_sobe", { volume = 0.5 + band * 0.15 })
		for roomId in rooms do
			S.Power:flicker(roomId, FLICKER[band])
		end
		S.Radio:curator(LINES[band], 1.5)
		if band == 1 then
			Net.fireAll("Perceive", "relogio", { seconds = 10 })
		elseif band == 3 then
			Net.fireAll("Perceive", "vazio", { seconds = 8 })
		end
	else
		Net.fireAll("Perceive", "respiro", {})
		S.Radio:curator(RELIEF, 1)
	end
	if band == 3 then
		S.Power:alarm(true)
		Sfx.all("sirene", { volume = 0.7 })
	elseif previous == 3 and exp:elapsed() < Balance.Time.sealing then
		S.Power:alarm(false)
	end
	for _, member in S.Crew:active() do
		self:lie(member.player, "faixa", if band >= 2 then LIES_RADIUS else nil)
	end
end

-- Placas e linhas do chão mentem para `player` num raio; cada causa (faixa, Arquivista) entra e sai sem apagar a outra.
function Vacancy:lie(player: Player, source: string, radius: number?)
	local bySource = self._lies[player]
	if not bySource then
		bySource = {}
		self._lies[player] = bySource
	end
	bySource[source] = radius
	local widest = 0
	for _, value in bySource do
		widest = math.max(widest, value)
	end
	if (self._sent[player] or 0) ~= widest then
		self._sent[player] = widest
		Net.fire(player, "Perceive", "placas", { on = widest > 0, radius = widest })
	end
end

function Vacancy:perMinute(exp: Api.Expedition): number
	local rate = if exp:elapsed() >= Balance.Time.restless then CONFIG.perMinuteRestless else CONFIG.perMinute
	for _, circuit in CIRCUITS do
		if not S.Power:isOn(circuit) then
			rate += CONFIG.darkRoomPerMinute
		end
	end
	return rate
end

function Vacancy:tick(exp: Api.Expedition, dt: number)
	self:add(self:perMinute(exp) * dt / 60, "tempo")
	if self._band >= 2 then
		-- quem voltou de uma captura ou entrou depois também passa a ver as placas erradas
		for _, member in S.Crew:active() do
			self:lie(member.player, "faixa", LIES_RADIUS)
		end
	end
end

function Vacancy:playerRemoving(player: Player)
	self._lies[player] = nil
	self._sent[player] = nil
end

function Vacancy:onExpedition(exp: Api.Expedition)
	self._exp = exp
	self.value = CONFIG.start
	self._band = 0
	exp.vacancyPeak = CONFIG.start
	table.clear(self._lies)
	table.clear(self._sent)
	self:_publish()
end

function Vacancy:onCleanup(_exp: Api.Expedition)
	for player in self._sent do
		self:lie(player, "faixa", nil)
		self:lie(player, "arquivista", nil)
	end
	self._exp = nil
	self.value = 0
	self._band = 0
	self:_publish()
end

return Vacancy
