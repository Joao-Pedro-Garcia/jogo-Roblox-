--!strict
--[[
	Audio — tudo que se ouve passa por aqui.
	  * Mistura: Mestre → Ambiente, Criaturas, Passos, Equipamento, Interface, Musica. Só o som do MUNDO abafa e reverbera.
	  * Um pedido vira um `Cue` (uma ou mais camadas); cada camada ocupa uma voz de um conjunto fixo e reaproveitado.
	  * Vozes são disputadas por importância. Loop que perde a voz continua existindo e volta quando houver espaço.
	  * O emissor segue a origem por posição, não por parentesco: se a peça for destruída, o som termina onde estava.
	Opções extras: `group` troca o grupo, `fadeIn` entra aos poucos, `seconds` toca em loop por esse tempo,
	`behind` ignora oclusão (sons que só existem na cabeça do jogador).
]]
local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local Sounds = require(Shared.Config.Sounds)
local Net = require(Shared.Net)
local C = require(script.Parent.Parent.Registry)
local Mix = require(script.Parent.Parent.Senses.Mix)
local Quality = require(script.Parent.Parent.Senses.Quality)

type LayerDef = Sounds.Layer
type Definition = {
	group: string,
	volume: number,
	min: number,
	max: number,
	pitch: { number },
	flat: boolean,
	takes: { { LayerDef } },
	lastTake: number,
}
type Voice = { sound: Sound, eq: EqualizerSoundEffect, attachment: Attachment, layer: LayerDef?, extras: { Instance } }
type Cue = {
	name: string,
	definition: Definition,
	layers: { LayerDef },
	voices: { Voice },
	where: (Vector3 | Instance)?,
	position: Vector3?,
	volume: number,
	speed: number,
	range: number,
	loop: boolean,
	group: string,
	gain: number, -- volume pedido por quem chamou, na mesma escala de options.volume e handle:volume()
	goal: number,
	rate: number, -- ganho por segundo
	ending: boolean,
	occluded: number,
	occlusion: number,
	throughWalls: boolean,
	startedAt: number,
	expires: number?,
	done: boolean,
}
type Group = { sound: SoundGroup, eq: EqualizerSoundEffect?, reverb: ReverbSoundEffect?, level: number, send: number }

-- volume = equilíbrio da mistura; send = quanto do reverb do setor o grupo recebe
local GROUPS = {
	Ambiente = { volume = 0.62, priority = 1, world = true, send = 0 },
	Passos = { volume = 0.72, priority = 2, world = true, send = 1 },
	Equipamento = { volume = 0.85, priority = 4, world = true, send = 0.8 },
	Criaturas = { volume = 0.95, priority = 5, world = true, send = 0.9 },
	Musica = { volume = 0.5, priority = 6, world = false, send = 0 },
	Interface = { volume = 0.7, priority = 6, world = false, send = 0 },
} :: { [string]: { volume: number, priority: number, world: boolean, send: number } }

local VOICES = { low = 18, medium = 28, high = 40 } :: { [string]: number }
local OCCLUDERS = { low = 3, medium = 6, high = 9 } :: { [string]: number }
local OCCLUSION_STEP = 0.2 -- 5 Hz
local VIRTUAL_STEP = 0.25
local FLAT_BONUS = 30 -- som sem posição (cama, música, interface) quase nunca perde a voz
local MAX_TAKES = 8 -- variações nome_1 .. nome_8
local UNLOADED_LIMIT = 20 -- segundos até desistir de um som que nunca carregou

type Reverb = { decay: number, density: number, diffusion: number, wet: number, simple: Enum.ReverbType }
local REVERBS = {
	small = { decay = 0.9, density = 0.9, diffusion = 0.8, wet = -14, simple = Enum.ReverbType.Room },
	hall = { decay = 2.3, density = 0.85, diffusion = 0.9, wet = -10, simple = Enum.ReverbType.Hallway },
	metal = { decay = 2.9, density = 0.55, diffusion = 0.45, wet = -9.5, simple = Enum.ReverbType.StoneCorridor },
	cave = { decay = 4.4, density = 0.7, diffusion = 0.7, wet = -8, simple = Enum.ReverbType.Cave },
	dead = { decay = 0.3, density = 1, diffusion = 0.4, wet = -34, simple = Enum.ReverbType.PaddedCell },
} :: { [string]: Reverb }

local Audio = {} :: any

local master: SoundGroup
local groups: { [string]: Group } = {}
local flat: Folder
local emitter: Part
local definitions: { [string]: Definition | false } = {}
local freeVoices: { Voice } = {}
local voiceCount = 0
local cues: { Cue } = {}
local muffles: { [string]: number } = {}
local muffled = 0
local ducks: { [string]: { { amount: number, till: number } } } = {}
local reverb = table.clone(REVERBS.hall)
local reverbGoal = REVERBS.hall
local sinceOcclusion, sinceVirtual = 0, 0
local rayParams = RaycastParams.new()

-- ===== banco =====

local function definitionOf(name: string): Definition?
	local cached = definitions[name]
	if cached == false then
		return nil
	elseif cached then
		return cached :: Definition
	end
	local bank = Sounds.Bank
	local entry = bank[name]
	local takes: { { LayerDef } } = {}
	for index = 1, MAX_TAKES do
		local id = `{name}_{index}`
		if not bank[id] then
			break
		end
		table.insert(takes, Sounds.resolve(id))
	end
	if entry and #takes == 0 then
		local layers = Sounds.resolve(name)
		if #layers > 0 then
			table.insert(takes, layers)
		end
	end
	if not entry or #takes == 0 then
		definitions[name] = false
		warn(`[Audio] som sem definição: {name}`)
		return nil
	end
	local definition: Definition = {
		group = if GROUPS[entry.group] then entry.group else "Equipamento",
		volume = entry.volume,
		min = entry.min,
		max = entry.max,
		pitch = entry.pitch,
		flat = entry.group == "Musica" or string.sub(name, 1, 4) == "amb_", -- leitos e música não têm lugar
		takes = takes,
		lastTake = 0,
	}
	definitions[name] = definition
	return definition
end

-- Nunca a mesma amostra duas vezes seguidas: é a repetição exata que denuncia o som gravado.
local function pickTake(definition: Definition): { LayerDef }
	local count = #definition.takes
	if count == 1 then
		return definition.takes[1]
	end
	local index = math.random(1, count - 1)
	if index >= definition.lastTake and definition.lastTake > 0 then
		index += 1
	end
	definition.lastTake = index
	return definition.takes[index]
end

-- ===== vozes =====

local function newVoice(): Voice
	local attachment = Instance.new("Attachment")
	attachment.Name = "Emissor"
	local sound = Instance.new("Sound")
	sound.Name = "Voz"
	local eq = Instance.new("EqualizerSoundEffect")
	eq.Name = "Oclusao"
	eq.Enabled = false
	eq.Parent = sound
	attachment.Parent = emitter
	return { sound = sound, eq = eq, attachment = attachment, layer = nil, extras = {} }
end

local function releaseVoices(cue: Cue)
	for _, voice in cue.voices do
		voice.sound:Stop()
		for _, extra in voice.extras do
			extra:Destroy()
		end
		table.clear(voice.extras)
		voice.eq.Enabled = false
		voice.sound.Parent = nil
		table.insert(freeVoices, voice)
	end
	table.clear(cue.voices)
end

local function listener(): Vector3
	local camera = Workspace.CurrentCamera
	return if camera then camera.CFrame.Position else Vector3.zero
end

local function positionOf(where: any): Vector3?
	if typeof(where) == "Vector3" then
		return where
	elseif typeof(where) == "Instance" and where.Parent then
		if where:IsA("BasePart") then
			return where.Position
		elseif where:IsA("Attachment") then
			return where.WorldPosition
		elseif where:IsA("Model") then
			return where:GetPivot().Position
		end
	end
	return nil
end

local function scoreOf(cue: Cue, ear: Vector3): number
	local priority = GROUPS[cue.group].priority
	if not cue.position then
		return priority * 10 + FLAT_BONUS
	end
	local distance = (cue.position - ear).Magnitude
	return Mix.score(priority, cue.volume * math.max(cue.goal, cue.gain), distance, cue.definition.min, cue.range)
end

-- Garante vozes para `needed` camadas, tomando de quem importa menos. false = este som é o menos importante.
local function reserve(needed: number, score: number, ear: Vector3): boolean
	local limit = VOICES[Quality.level()] or VOICES.medium
	while true do
		local used = voiceCount - #freeVoices
		if used + needed <= limit then
			return true
		end
		local weakest: Cue? = nil
		local lowest = score
		for _, cue in cues do
			if #cue.voices > 0 then
				local value = scoreOf(cue, ear)
				if value < lowest then
					weakest, lowest = cue, value
				end
			end
		end
		if not weakest then
			return false
		end
		releaseVoices(weakest)
		if not weakest.loop then
			weakest.done = true
		end
	end
end

-- Um equalizador só por voz: timbre da camada somado à parede no caminho.
local function applyFilter(voice: Voice, occlusion: number)
	local tone = voice.layer and voice.layer.eq
	local eq = voice.eq
	eq.Enabled = tone ~= nil or occlusion > 0.02
	if eq.Enabled then
		eq.HighGain = math.clamp((if tone then tone.high else 0) - 26 * occlusion, -80, 10)
		eq.MidGain = math.clamp((if tone then tone.mid else 0) - 9 * occlusion, -80, 10)
		eq.LowGain = math.clamp(if tone then tone.low else 0, -80, 10)
	end
end

local function startVoice(cue: Cue, layer: LayerDef): Voice
	local voice = table.remove(freeVoices)
	if not voice then
		voice = newVoice()
		voiceCount += 1
	end
	local v = voice :: Voice
	local sound = v.sound
	v.layer = layer
	sound.SoundId = layer.asset
	sound.SoundGroup = groups[cue.group].sound
	sound.Looped = cue.loop
	sound.PlaybackSpeed = layer.speed * cue.speed
	sound.Volume = 0
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = cue.definition.min
	sound.RollOffMaxDistance = cue.range
	local from, to = layer.from, layer.to
	local region = from ~= nil and to ~= nil
	sound.PlaybackRegionsEnabled = region
	if from and to then
		local range = NumberRange.new(from, to)
		sound.PlaybackRegion = range
		sound.LoopRegion = range
	end
	-- cauda própria do som; no nível baixo a acústica do motor já basta
	if layer.reverb and Quality.level() ~= "low" then
		local tail = Instance.new("ReverbSoundEffect")
		tail.DecayTime = math.clamp(layer.reverb, 0.1, 20)
		tail.DryLevel = 0
		tail.WetLevel = -9
		tail.Parent = sound
		table.insert(v.extras, tail)
	end
	if layer.distortion then
		local grit = Instance.new("DistortionSoundEffect")
		grit.Level = math.clamp(layer.distortion, 0, 1)
		grit.Parent = sound
		table.insert(v.extras, grit)
	end
	applyFilter(v, 0)
	if cue.position then
		v.attachment.WorldPosition = cue.position
		sound.Parent = v.attachment
	else
		sound.Parent = flat
	end
	sound:Play()
	if cue.loop and not region and sound.TimeLength > 0 then
		-- dois zumbidos iguais em fase viram um só, mais alto e artificial
		sound.TimePosition = math.random() * sound.TimeLength
	end
	return v
end

local function applyVolume(cue: Cue)
	local open = 1 - 0.38 * cue.occlusion
	for _, voice in cue.voices do
		local layer = voice.layer
		voice.sound.Volume = cue.volume * cue.gain * open * (if layer then layer.volume else 1)
	end
end

local function embody(cue: Cue, ear: Vector3): boolean
	if cue.position and (cue.position - ear).Magnitude > cue.range then
		return false
	end
	if not reserve(#cue.layers, scoreOf(cue, ear), ear) then
		return false
	end
	for _, layer in cue.layers do
		table.insert(cue.voices, startVoice(cue, layer))
	end
	applyVolume(cue)
	return true
end

-- ===== alça devolvida a quem pediu =====

local Handle = {}
Handle.__index = Handle

function Handle:volume(value: number, seconds: number?)
	local cue = self._cue :: Cue?
	if cue and not cue.ending then
		cue.goal = math.max(value, 0)
		cue.rate = if seconds and seconds > 0 then math.abs(cue.goal - cue.gain) / seconds else math.huge
	end
end
function Handle:speed(value: number)
	local cue = self._cue :: Cue?
	if cue then
		cue.speed = math.clamp(value, 0.05, 8)
		for _, voice in cue.voices do
			voice.sound.PlaybackSpeed = cue.speed * (if voice.layer then voice.layer.speed else 1)
		end
	end
end
function Handle:move(where: Vector3 | Instance)
	local cue = self._cue :: Cue?
	if cue and cue.position then
		cue.where = where
		cue.position = positionOf(where) or cue.position
	end
end
function Handle:stop(seconds: number?)
	local cue = self._cue :: Cue?
	if cue and not cue.ending then
		cue.ending = true
		cue.goal = 0
		cue.rate = if seconds and seconds > 0 then math.max(cue.gain, 0.01) / seconds else math.huge
	end
end
function Handle:playing(): boolean
	local cue = self._cue :: Cue?
	return cue ~= nil and not cue.done and not cue.ending
end
Handle.Destroy = Handle.stop
Handle.destroy = Handle.stop

local function handleFor(cue: Cue?): any
	return setmetatable({ _cue = cue }, Handle)
end

local function begin(name: string, where: any, options: { [string]: any }?, loop: boolean): any
	local definition = definitionOf(name)
	if not definition then
		return handleFor(nil)
	end
	local o: any = options or {}
	local position = if definition.flat then nil else positionOf(where)
	if where ~= nil and not position and not definition.flat then
		return handleFor(nil) -- a origem já não existe: melhor nada do que um som dentro da cabeça
	end
	local spread = definition.pitch
	local pitch = spread[1] + (spread[2] - spread[1]) * math.random()
	local group: string = o.group or definition.group
	local level: number = math.max(o.volume or 1, 0)
	local cue: Cue = {
		name = name,
		definition = definition,
		layers = pickTake(definition),
		voices = {},
		where = where,
		position = position,
		volume = definition.volume * (if loop then 1 else 0.92 + math.random() * 0.16),
		speed = pitch * (o.speed or 1),
		range = o.maxDistance or definition.max,
		loop = loop,
		group = if GROUPS[group] then group else definition.group,
		gain = if o.fadeIn then 0 else level,
		goal = level,
		rate = if o.fadeIn then level / math.max(o.fadeIn, 0.01) else math.huge,
		ending = false,
		occluded = 0,
		occlusion = 0,
		throughWalls = o.behind == true,
		startedAt = os.clock(),
		expires = if o.seconds then os.clock() + o.seconds else nil,
		done = false,
	}
	local voiced = embody(cue, listener())
	if not voiced and not loop then
		return handleFor(nil) -- longe demais ou sem voz: um som curto perdido não volta
	end
	table.insert(cues, cue)
	return handleFor(cue)
end

function Audio:play(name: string, where: (Vector3 | Instance)?, options: { [string]: any }?): any
	return begin(name, where, options, options ~= nil and options.seconds ~= nil)
end

function Audio:loop(name: string, where: (Vector3 | Instance)?, options: { [string]: any }?): any
	return begin(name, where, options, true)
end

function Audio:muffle(reason: string, amount: number)
	muffles[reason] = if amount > 0.001 then math.clamp(amount, 0, 1) else nil :: any
end

-- group: um dos grupos, ou "Mundo" para todos os sons do lugar de uma vez
function Audio:duck(group: string, amount: number, seconds: number)
	local list = ducks[group] or {}
	ducks[group] = list
	table.insert(list, { amount = math.clamp(amount, 0, 1), till = os.clock() + seconds })
end

-- Acústica do setor (Sectors.reverb). A troca é gradual: ninguém "atravessa" o reverb na porta.
function Audio:space(kind: string)
	local goal = REVERBS[kind]
	if goal and goal ~= reverbGoal then
		reverbGoal = goal
		self:_reverbMode()
	end
end

-- No nível baixo o reverb por grupo sai e entra a predefinição do motor, bem mais barata.
function Audio:_reverbMode()
	local simple = Quality.level() == "low"
	SoundService.AmbientReverb = if simple then reverbGoal.simple else Enum.ReverbType.NoReverb
	for _, group in groups do
		if group.reverb then
			group.reverb.Enabled = not simple
		end
	end
end

-- Fim da expedição: nada que soava no mapa sobrevive, e nenhum abafamento fica preso.
function Audio:_leaveMap()
	local edge = Balance.EXPEDITION_ORIGIN.Position.Z / 2
	for _, cue in cues do
		if cue.position and cue.position.Z > edge then
			cue.ending = true
			cue.goal = 0
			cue.rate = 2
		end
	end
	table.clear(muffles)
	table.clear(ducks)
end

local function duckOf(name: string, world: boolean, now: number): number
	local strongest = 0
	for _, key in { name, if world then "Mundo" else name } do
		local list = ducks[key]
		if list then
			for index = #list, 1, -1 do
				if now >= list[index].till then
					table.remove(list, index)
				else
					strongest = math.max(strongest, list[index].amount)
				end
			end
		end
	end
	return strongest
end

local function updateGroups(dt: number, now: number)
	local settings = C.State and C.State.settings
	master.Volume = math.clamp((settings and settings.volume) or 1, 0, 1)
	muffled = Mix.approach(muffled, Mix.combine(muffles), dt, 0.35)
	for name, group in groups do
		local spec = GROUPS[name]
		local ducked = duckOf(name, spec.world, now)
		local target = spec.volume * (1 - ducked) * (if spec.world then 1 - 0.8 * muffled else 1 - 0.35 * muffled)
		-- abaixa depressa, volta devagar: o ouvido "recupera" do susto
		group.level = Mix.approach(group.level, target, dt, if target < group.level then 0.08 else 0.55)
		group.sound.Volume = group.level
		local eq = group.eq
		if eq then
			eq.Enabled = muffled > 0.02
			if eq.Enabled then
				eq.HighGain = -52 * muffled
				eq.MidGain = -24 * muffled
				eq.LowGain = 2 * muffled
			end
		end
	end
	if math.abs(reverb.decay - reverbGoal.decay) > 0.01 or math.abs(reverb.wet - reverbGoal.wet) > 0.05 then
		reverb.decay = Mix.approach(reverb.decay, reverbGoal.decay, dt, 0.6)
		reverb.density = Mix.approach(reverb.density, reverbGoal.density, dt, 0.6)
		reverb.diffusion = Mix.approach(reverb.diffusion, reverbGoal.diffusion, dt, 0.6)
		reverb.wet = Mix.approach(reverb.wet, reverbGoal.wet, dt, 0.6)
		for _, group in groups do
			if group.reverb then
				group.reverb.DecayTime = reverb.decay
				group.reverb.Density = reverb.density
				group.reverb.Diffusion = reverb.diffusion
				group.reverb.WetLevel = math.max(reverb.wet - (1 - group.send) * 20, -80)
			end
		end
	end
end

-- Paredes entre a origem e o ouvido, só para os sons que mais se ouvem.
local function updateOcclusion(ear: Vector3)
	local ranked: { { cue: Cue, score: number } } = {}
	for _, cue in cues do
		if cue.position and #cue.voices > 0 and not cue.throughWalls then
			table.insert(ranked, { cue = cue, score = scoreOf(cue, ear) })
		end
	end
	table.sort(ranked, function(a, b)
		return a.score > b.score
	end)
	local ignore: { Instance } = {}
	for _, name in { "Criaturas", "EfeitosLocais" } do
		local folder = Workspace:FindFirstChild(name)
		if folder then
			table.insert(ignore, folder)
		end
	end
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	rayParams.FilterDescendantsInstances = ignore
	for index = 1, math.min(#ranked, OCCLUDERS[Quality.level()] or 6) do
		local cue = ranked[index].cue
		local offset = (cue.position :: Vector3) - ear
		local distance = offset.Magnitude
		cue.occluded = 0
		if distance > 3 then
			local hit = Workspace:Raycast(ear, offset, rayParams)
			-- acertar o próprio objeto que faz o som não é parede
			if hit and (hit.Position - ear).Magnitude < distance - 2.5 then
				cue.occluded = 1
			end
		end
	end
end

local function finished(cue: Cue, now: number): boolean
	if cue.loop then
		return false
	end
	local age = now - cue.startedAt
	for _, voice in cue.voices do
		local sound = voice.sound
		local length = sound.TimeLength
		local layer = voice.layer
		if layer and layer.from and layer.to and length > 0 then
			length = math.min(length, layer.to) - layer.from
		end
		if sound.TimeLength <= 0 then
			if age < UNLOADED_LIMIT then
				return false
			end
		elseif age < 0.15 or (sound.IsPlaying and age < length / math.max(sound.PlaybackSpeed, 0.05) + 1) then
			return false
		end
	end
	return true
end

local function updateCues(dt: number, now: number)
	local ear = listener()
	sinceOcclusion += dt
	if sinceOcclusion >= OCCLUSION_STEP then
		sinceOcclusion = 0
		updateOcclusion(ear)
	end
	sinceVirtual += dt
	local revise = sinceVirtual >= VIRTUAL_STEP
	if revise then
		sinceVirtual = 0
	end
	for index = #cues, 1, -1 do
		local cue = cues[index]
		if cue.expires and now >= cue.expires and not cue.ending then
			cue.ending = true
			cue.goal = 0
			cue.rate = 3
		end
		if cue.gain ~= cue.goal then
			local step = cue.rate * dt
			cue.gain = if math.abs(cue.goal - cue.gain) <= step then cue.goal else cue.gain + math.sign(cue.goal - cue.gain) * step
		end
		if cue.where and typeof(cue.where) == "Instance" then
			local position = positionOf(cue.where)
			if position then
				cue.position = position
				for _, voice in cue.voices do
					voice.attachment.WorldPosition = position
				end
			elseif cue.loop and not (cue.where :: Instance):IsDescendantOf(game) then
				-- a máquina sumiu (transmissão de mapa ou destruição): o loop some com ela
				cue.ending = true
				cue.goal = 0
				cue.rate = 2
			end
		end
		if cue.done or (cue.ending and cue.gain <= 0) or finished(cue, now) then
			cue.done = true
			releaseVoices(cue)
			table.remove(cues, index)
		else
			if revise and cue.loop then
				local far = cue.position and (cue.position - ear).Magnitude > cue.range * 1.08
				if #cue.voices > 0 and far then
					releaseVoices(cue)
				elseif #cue.voices == 0 and not far and not cue.ending then
					embody(cue, ear)
				end
			end
			cue.occlusion = Mix.approach(cue.occlusion, cue.occluded, dt, 0.18)
			for _, voice in cue.voices do
				applyFilter(voice, cue.occlusion)
			end
			applyVolume(cue)
		end
	end
end

function Audio:render(dt: number)
	local now = os.clock()
	updateGroups(dt, now)
	updateCues(dt, now)
end

-- Quantos pedidos estão vivos e quantas vozes estão em uso (diagnóstico e testes).
function Audio:_stats(): (number, number)
	return #cues, voiceCount - #freeVoices
end

function Audio:init()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	master = Instance.new("SoundGroup")
	master.Name = "Mestre"
	for name, spec in GROUPS do
		local sound = Instance.new("SoundGroup")
		sound.Name = name
		sound.Volume = spec.volume
		local group: Group = { sound = sound, eq = nil, reverb = nil, level = spec.volume, send = spec.send }
		if spec.world then
			local eq = Instance.new("EqualizerSoundEffect")
			eq.Name = "Abafar"
			eq.Priority = 1
			eq.Enabled = false
			eq.Parent = sound
			group.eq = eq
		end
		if spec.send > 0 then
			local effect = Instance.new("ReverbSoundEffect")
			effect.Name = "Acustica"
			effect.DryLevel = 0
			effect.WetLevel = reverb.wet
			effect.DecayTime = reverb.decay
			effect.Density = reverb.density
			effect.Diffusion = reverb.diffusion
			effect.Priority = 0
			effect.Parent = sound
			group.reverb = effect
		end
		groups[name] = group
		sound.Parent = master
	end
	master.Parent = SoundService

	flat = Instance.new("Folder")
	flat.Name = "SemPosicao"
	flat.Parent = SoundService

	emitter = Instance.new("Part")
	emitter.Name = "Emissores"
	emitter.Anchored = true
	emitter.CanCollide = false
	emitter.CanQuery = false
	emitter.CanTouch = false
	emitter.Transparency = 1
	emitter.Size = Vector3.one
	emitter.Parent = Workspace

	Net.listen("Sound", function(name: any, position: any, options: any)
		if type(name) == "string" then
			self:play(name, position, if type(options) == "table" then options else nil)
		end
	end)
end

function Audio:start()
	self:_reverbMode()
	Net.listen("Phase", function(phase: any)
		if phase == "base" or phase == "results" then
			self:_leaveMap()
		end
	end)
	-- os sons de reação imediata não podem estrear atrasados
	task.spawn(function()
		local wanted: { string } = {}
		for _, set in { "steps", "doors", "gear", "body", "ui", "creatures" } do
			for _, name in Sounds.Names[set] do
				local definition = definitionOf(name)
				if definition then
					for _, layers in definition.takes do
						for _, layer in layers do
							if not table.find(wanted, layer.asset) then
								table.insert(wanted, layer.asset)
							end
						end
					end
				end
			end
		end
		pcall(function()
			(ContentProvider :: any):PreloadAsync(wanted)
		end)
	end)
end

return Audio
