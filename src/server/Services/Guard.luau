--!strict
--[[
	Guard — confere se o corpo de cada jogador se moveu como um corpo. O cliente manda na própria física, então aqui só se compara.

	CRÉDITO DE DISTÂNCIA: cada pessoa acumula studs conforme o tempo passa (na velocidade máxima permitida, com folga) e gasta ao
	andar. O teto do crédito cobre uma travada de rede de alguns segundos: um pico isolado passa; velocidade constante acima do
	permitido, ou um salto maior que o teto, não. Estourou: volta para a última posição válida.

	EXPULSÃO só com abuso claro e repetido: a suspeita acumulada precisa estourar o limite várias vezes, em momentos separados,
	e ela desaparece sozinha com o tempo.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local Net = require(Shared.Net)
local Api = require(script.Parent.Parent.Api)
local S = require(script.Parent.Parent.Services)

local SPEED = Balance.Move.run * 1.35 -- folga sobre a corrida: descida, empurrão, relógio impreciso
local BURST = 48 -- studs: cerca de 3 s de corrida entregues de uma vez depois de uma travada de rede
local FREE_CLIMB = 9 -- studs/s para cima sem custo (escada, pulo)
local VOID_DEPTH = 40 -- studs abaixo do piso mais fundo: atravessou o chão
local DEFAULT_GRACE = 1.5
local PULLBACK_CREDIT = 0.5 -- fração do crédito devolvida depois de voltar, para não prender em sequência
local PULLBACK_WEIGHT = 2
local PULLBACK_ECHO = 1 -- segundos: o cliente ainda manda a posição antiga até saber que voltou

local SUSPICION_LIMIT = 30
local SUSPICION_HALF_LIFE = 45 -- segundos para a suspeita cair pela metade
local STRIKES_TO_KICK = 4
local STRIKE_GAP = 12 -- segundos: vários estouros no mesmo instante contam como um
local STRIKE_MEMORY = 600
local WEIGHTS = {
	rate = 0.15, -- apertar rápido demais acontece com gente de verdade
	args = 3, -- o cliente do jogo nunca manda argumento fora do formato
}

type Track = {
	valid: CFrame?,
	last: Vector3?,
	credit: number,
	graceUntil: number,
	pulledAt: number,
}
type Record = { suspicion: number, at: number, strikes: { number }, what: { [string]: number } }

local WALL_DOUBT, MAX_DOUBT = 1.6, 3 -- duas travessias seguidas, ou três segundos fora da planta
local Guard: any = {
	rate = 0.5,
	_tracks = {} :: { [Player]: Track },
	_records = {} :: { [Player]: Record },
	_floor = 0, -- y do piso mais fundo da expedição atual
}

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return if character then character:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
end

function Guard:init()
	Net.Suspicious = function(player: Player, name: string, reason: string)
		-- mensagem sem garantia de entrega (olhar) chega em rajada quando a rede oscila: excesso não diz nada
		local inbound = Net.Inbound[name]
		if reason == "rate" and inbound and inbound.unreliable then
			return
		end
		self:flag(player, `{reason}:{name}`, (WEIGHTS :: { [string]: number })[reason] or 1)
	end
end

function Guard:_track(player: Player): Track
	local track = self._tracks[player]
	if not track then
		track = { credit = BURST, graceUntil = 0, pulledAt = -math.huge }
		self._tracks[player] = track
	end
	return track
end

-- Aceita qualquer deslocamento por alguns segundos. Quem move o jogador (Crew, Base) chama antes.
function Guard:allowTeleport(player: Player, seconds: number?)
	local track = self:_track(player)
	track.graceUntil = math.max(track.graceUntil, os.clock() + (seconds or DEFAULT_GRACE))
	track.valid = nil
	track.last = nil
	track.credit = BURST
end

-- ===== suspeita =====
function Guard:flag(player: Player, what: string, weight: number?)
	if player.Parent ~= Players then
		return
	end
	local now = os.clock()
	local record: Record = self._records[player]
	if not record then
		record = { suspicion = 0, at = now, strikes = {}, what = {} }
		self._records[player] = record
	end
	record.suspicion *= 0.5 ^ ((now - record.at) / SUSPICION_HALF_LIFE)
	record.at = now
	record.suspicion += weight or 1
	record.what[what] = (record.what[what] or 0) + 1
	if record.suspicion < SUSPICION_LIMIT then
		return
	end
	record.suspicion = SUSPICION_LIMIT / 2
	while record.strikes[1] and now - record.strikes[1] > STRIKE_MEMORY do
		table.remove(record.strikes, 1)
	end
	local latest = record.strikes[#record.strikes]
	if latest and now - latest < STRIKE_GAP then
		return
	end
	table.insert(record.strikes, now)
	local top, most = "", 0
	for reason, times in record.what do
		if times > most then
			top, most = reason, times
		end
	end
	S.Log:warn("Guard", `{player.Name} ({player.UserId}): suspeita {#record.strikes}/{STRIKES_TO_KICK}, principal {top} ({most}x)`)
	if #record.strikes >= STRIKES_TO_KICK then
		player:Kick("A sua conexão mandou pedidos que o jogo não reconhece. Entre de novo; se continuar, verifique o seu aparelho.")
	end
end

-- ===== movimento =====
function Guard:onExpedition(exp: Api.Expedition)
	local lowest = math.huge
	for _, room in exp.layout.rooms do
		lowest = math.min(lowest, room.floorY, room.floorY2 or room.floorY)
	end
	local base = if lowest == math.huge then 0 else lowest
	self._floor = exp.world:toWorld(Vector3.new(0, base, 0)).Y
end

function Guard:_pullBack(player: Player, track: Track, root: BasePart)
	local target = track.valid
	if not target then
		return
	end
	S.Crew:teleport(player, target)
	root.AssemblyLinearVelocity = Vector3.zero
	track.valid = target -- `allowTeleport` limpou: continua sendo o último lugar bom
	track.graceUntil = 0 -- e a tolerância não vale aqui, senão estourar o limite daria dois segundos livres
	track.pulledAt = os.clock()
	track.last = target.Position
	track.credit = BURST * PULLBACK_CREDIT
end

function Guard:_check(player: Player, dt: number)
	local track = self:_track(player)
	local root = rootOf(player)
	if not root then
		track.valid, track.last = nil, nil
		return
	end
	local position = root.Position
	if position ~= position then
		return -- NaN enviado pela física do cliente: a próxima leitura decide
	end
	track.doubt = track.doubt or 0
	if root.Anchored then
		track.doubt = 0
		-- escondido ou capturado: quem manda na posição é o servidor
		track.last, track.valid, track.credit = position, nil, BURST
		return
	end
	if position.Y < self._floor - VOID_DEPTH then
		if track.valid then
			self:_pullBack(player, track, root) -- atravessou o piso: é defeito nosso ou da rede, não suspeita
		end
		return
	end
	local last = track.last
	if not last or os.clock() < track.graceUntil then
		track.last, track.credit = position, BURST
		track.valid = root.CFrame
		return
	end
	track.credit = math.min(BURST, track.credit + SPEED * dt)
	local delta = position - last
	local climb = math.max(0, delta.Y - FREE_CLIMB * dt) -- cair não custa nada
	track.credit -= Vector3.new(delta.X, 0, delta.Z).Magnitude + climb
	if track.credit < 0 then
		local echo = os.clock() - track.pulledAt < PULLBACK_ECHO
		self:_pullBack(player, track, root)
		if not echo then
			self:flag(player, "movimento", PULLBACK_WEIGHT)
		end
		return
	end
	local crossed = self:_throughWall(last, position, track, dt)
	if crossed then
		self:_pullBack(player, track, root)
		self:flag(player, "parede", PULLBACK_WEIGHT)
		return
	end
	track.last = position
	if track.doubt == 0 then
		track.valid = root.CFrame -- sob dúvida o último lugar bom não avança: é para lá que se volta
	end
end

--[[ Atravessou parede? Três sinais, do certo ao provável:
	  * entrou numa sala com todas as portas trancadas: volta na hora;
	  * passou direto entre salas que não têm porta em comum, ou está fora da planta: vira dúvida, que cresce com o tempo e some sozinha.
	Uma esquina cortada num engasgo de rede gera uma dúvida e nada mais. ]]
function Guard:_throughWall(from: Vector3, to: Vector3, track: any, dt: number): boolean
	local exp = S.Session.exp
	track.doubt = track.doubt or 0
	if not exp then
		return false
	end
	local a, b = exp.world:toLocal(from), exp.world:toLocal(to)
	local before, after = exp.nav:roomAt(a.X, a.Z), exp.nav:roomAt(b.X, b.Z)
	if after == 0 then
		track.doubt += dt
	elseif after ~= before and before ~= 0 then
		local locked, joined = true, false
		for _, id in exp.nav:doorsOf(after) do
			local door = exp.layout.doors[id]
			locked = locked and S.Doors:isLocked(id)
			joined = joined or door.a == before or door.b == before
		end
		if locked and #exp.nav:doorsOf(after) > 0 then
			track.doubt = 0
			return true
		end
		track.doubt = if joined then 0 else track.doubt + WALL_DOUBT
	else
		track.doubt = math.max(0, track.doubt - dt * 0.4)
	end
	if track.doubt > MAX_DOUBT then
		track.doubt = 0
		return true
	end
	return false
end

function Guard:tick(_exp: Api.Expedition, dt: number)
	for _, member in S.Crew:all() do
		local player = member.player
		if member.status == "active" and player.Parent == Players and player:GetAttribute("Phase") == "expedition" then
			self:_check(player, dt)
		elseif self._tracks[player] then
			self._tracks[player].last = nil
			self._tracks[player].valid = nil
		end
	end
end

function Guard:playerRemoving(player: Player)
	self._tracks[player] = nil
	self._records[player] = nil
end

return Guard
