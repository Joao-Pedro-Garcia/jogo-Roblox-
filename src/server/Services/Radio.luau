--!strict
--[[
	Radio — voz da equipe, da Curadoria e de quem finge ser da equipe.
	Toda mensagem sai por `_deliver`, com o MESMO formato: { from, text, viaRadio, at, urgent }. A única diferença de uma
	mensagem falsa é a que a Norma 8 ensina: ela não termina com “Câmbio.”.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local Lines = require(Shared.Config.Radio)
local Net = require(Shared.Net)
local Api = require(script.Parent.Parent.Api)
local S = require(script.Parent.Parent.Services)
local Sfx = require(script.Parent.Parent.Sfx)

local SURDINA_RANGE = 30 -- perto dela a fala morre na boca
local SWALLOWED = "…"
local CURATOR = "Curadoria"
local LOUDSPEAKER = "Alto-falante"
local LOUDSPEAKER_RANGE = 180

type Voice = { at: number, callAt: number }

local Radio = {
	_voices = {} :: { [Player]: Voice },
}

local function toast(player: Player, text: string)
	Net.fire(player, "Toast", text, "bad")
end

local function positionOf(member: Api.CrewMember): Vector3
	local character = member.player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
	return if root then root.Position else member.position
end

local function deafened(position: Vector3): boolean
	for _, creature in S.Creatures:near(position, SURDINA_RANGE) do
		if creature.kind == "surdina" and creature.alive then
			return true
		end
	end
	return false
end

local function signed(text: string): string
	return if string.sub(text, -#Lines.SignOff) == Lines.SignOff then text else text .. Lines.SignOff
end

function Radio:_deliver(listener: Player, from: string, text: string, viaRadio: boolean, urgent: boolean)
	Net.fire(listener, "RadioMessage", {
		from = from,
		text = text,
		viaRadio = viaRadio,
		at = Workspace:GetServerTimeNow(),
		urgent = urgent,
	})
	if viaRadio then
		Sfx.to(listener, "radio_ptt")
	end
end

function Radio:_hears(member: Api.CrewMember): boolean
	return member.status == "active" and S.Equipment:isOn(member.player, "radio")
end

function Radio:say(player: Player, lineId: string, target: Player?)
	local line = Lines.Lines[lineId]
	local member = S.Crew:member(player)
	local exp = S.Session.exp
	if not line or not member or not exp or exp.over or S.Session.phase ~= "expedition" or member.status ~= "active" then
		return
	end
	local muted = player:GetAttribute("MutedUntil")
	if type(muted) == "number" and muted > Workspace:GetServerTimeNow() then
		toast(player, "Você abre a boca e nada sai.")
		return
	end

	local text = line.text
	local called: Api.CrewMember? = nil
	if line.targeted then
		called = if target and target ~= player then S.Crew:member(target) else nil
		if not called or called.status == "left" or called.status == "extracted" then
			return
		end
		text = string.format(line.text, called.name, called.name)
	end

	local now = os.clock()
	local voice = self._voices[player]
	if not voice then
		voice = { at = -math.huge, callAt = -math.huge }
		self._voices[player] = voice
	end
	if now - voice.at < Balance.Radio.cooldown then
		return
	end
	if called then
		if now - voice.callAt < Balance.Radio.callNameCooldown then
			toast(player, "Espere um instante antes de chamar de novo.")
			return
		end
		voice.callAt = now
	end
	voice.at = now

	local here = positionOf(member)
	local viaRadio = S.Equipment:isOn(player, "radio")
	local swallowed = deafened(here)
	if viaRadio then
		S.Equipment:_radioSpend(player)
	end
	local heard = false
	for _, other in S.Crew:all() do
		if other.status ~= "left" then
			-- quem está Ausente acompanha a equipe e ouve tudo; quem está dentro depende do aparelho ou da distância
			local spectator = other.status == "absent" or other.status == "extracted"
			local position = positionOf(other)
			local byRadio = viaRadio and (other == member or spectator or self:_hears(other))
			local byVoice = other == member or spectator or (position - here).Magnitude <= Balance.Radio.voiceRange
			if byRadio or byVoice then
				local lost = swallowed or (not spectator and deafened(position))
				local spoken = if viaRadio then signed(text) else text
				self:_deliver(other.player, member.name, if lost then SWALLOWED else spoken, byRadio, false)
				if other == called and not lost then
					heard = true
				end
			end
		end
	end
	if swallowed then
		return -- sem som não há ruído, nem nome devolvido
	end
	S.Noise:emit(here, if viaRadio then Balance.Noise.radio else Balance.Noise.voice, if viaRadio then "radio" else "voice", player)
	if called then
		if heard then
			S.Crew:stat(player, "names", 1)
			S.Creatures:event("nameCalled", { target = called.player, by = player })
		else
			toast(player, `{called.name} não tem como ouvir você daqui.`)
		end
	end
end

-- Aviso só para quem está com o rádio ligado (sensor de passagem): sem rádio, ninguém fica sabendo.
function Radio:notice(text: string)
	for _, member in S.Crew:active() do
		if self:_hears(member) then
			self:_deliver(member.player, CURATOR, signed(text), true, false)
		end
	end
end

function Radio:curator(text: string, delay: number?)
	local function speak()
		local audience = S.Crew:all()
		local anyRadio = false
		for _, member in audience do
			if self:_hears(member) then
				anyRadio = true
			end
		end
		-- na descida o aparelho é o da cabine: todos ouvem
		local cabin = S.Session.phase == "deploying"
		if not anyRadio and not cabin and S.Session.phase == "expedition" then
			self:loudspeaker(text)
			return
		end
		for _, member in audience do
			if member.status ~= "left" and (cabin or member.status ~= "active" or self:_hears(member)) then
				self:_deliver(member.player, CURATOR, signed(text), true, false)
			end
		end
	end
	if not delay or delay <= 0 then
		speak()
		return
	end
	local exp = S.Session.exp
	if exp then
		exp.trove:delay(delay, function()
			if not exp.over then
				speak()
			end
		end)
	else
		task.delay(delay, speak)
	end
end

-- Só para `listener`. Sem “asPlayer”, usa a voz de um colega qualquer; sozinho, a própria.
function Radio:fake(listener: Player, asPlayer: Player?, text: string)
	local member = S.Crew:member(listener)
	if not member or not self:_hears(member) then
		return -- sem rádio ligado, uma voz de rádio se denunciaria
	end
	local voice: Api.CrewMember? = if asPlayer then S.Crew:member(asPlayer) else nil
	if not voice then
		local exp = S.Session.exp
		local others = {}
		for _, other in S.Crew:active() do
			if other ~= member then
				table.insert(others, other)
			end
		end
		voice = if exp and #others > 0 then exp.rng:pick(others) else member
	end
	local bare = text
	if string.sub(bare, -#Lines.SignOff) == Lines.SignOff then
		bare = string.sub(bare, 1, #bare - #Lines.SignOff)
	end
	local lost = deafened(positionOf(member))
	self:_deliver(listener, (voice :: Api.CrewMember).name, if lost then SWALLOWED else bare, true, false)
end

function Radio:loudspeaker(text: string, position: Vector3?)
	if position then
		Sfx.at("alto_falante", position, { range = LOUDSPEAKER_RANGE })
	end
	for _, member in S.Crew:all() do
		local near = position == nil or member.status ~= "active" or (positionOf(member) - position).Magnitude <= LOUDSPEAKER_RANGE
		if member.status ~= "left" and near then
			if not position then
				Sfx.to(member.player, "alto_falante")
			end
			self:_deliver(member.player, LOUDSPEAKER, text, false, true)
		end
	end
end

function Radio:init()
	Net.on("RadioSend", function(player: Player, lineId: string, targetId: number?)
		self:say(player, lineId, if targetId then Players:GetPlayerByUserId(targetId) else nil)
	end)
end

function Radio:playerRemoving(player: Player)
	self._voices[player] = nil
end

return Radio
