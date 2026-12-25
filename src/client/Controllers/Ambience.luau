--!strict
--[[
	Ambience — o que o lugar soa: cama do setor, detalhes que saem de um objeto visível, passos, coração e música.
	Regra: nenhum som sem causa, e silêncio também é som. Depois de um pico, o lugar prende a respiração (`hush`).
	A respiração cansada é do Movement (é ele quem sabe do fôlego); aqui fica o coração, que responde à ameaça.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Creatures = require(Shared.Config.Creatures)
local Net = require(Shared.Net)
local Signal = require(Shared.Util.Signal)
local C = require(script.Parent.Parent.Registry)
local Mix = require(script.Parent.Parent.Senses.Mix)
local Quality = require(script.Parent.Parent.Senses.Quality)
local Rooms = require(script.Parent.Parent.Senses.Rooms)

local CROSSFADE = 2.6
local SLOW_STEP = 0.2 -- segundos entre decisões que não precisam de precisão de quadro
local STEP_RANGE = 62
local HUSH = { peak = 0.62, calm = 0.28, seconds = 13, cooldown = 55 }
local HUSH_BED = 0.14
local TENSION = { enter = 0.52, leave = 0.24, enterAfter = 1.2, leaveAfter = 7 }
local HEART = { enter = 0.34, leave = 0.2, enterAfter = 0.3, leaveAfter = 3 }
local VAO_MUFFLE = 0.72 -- O Vão: nem o próprio passo volta
local LAMP_HUM_RANGE = 24
local STILL_BAND = 1 -- a partir desta faixa de Vacância os relógios param

-- objeto da sala (parte do Kind) -> som contínuo. `power` = cala quando falta luz na sala.
type Source = { pattern: string, sound: string, volume: number, power: boolean?, clock: boolean? }
local SOURCES: { Source } = {
	{ pattern = "relogio", sound = "relogio_tique_loop", volume = 1, clock = true },
	{ pattern = "^monitor_crt", sound = "tv_zumbido_loop", volume = 0.9, power = true },
	{ pattern = "^gela", sound = "ventilacao_loop", volume = 0.35, power = true },
	{ pattern = "^capela_exaustao", sound = "ventilacao_loop", volume = 0.7, power = true },
	{ pattern = "^ventilador", sound = "ventilacao_loop", volume = 0.5, power = true },
	{ pattern = "^transformador", sound = "lampada_zumbido", volume = 1.6, power = true },
	{ pattern = "^tubulacao", sound = "ventilacao_loop", volume = 0.6, power = true },
	{ pattern = "^circ_canos", sound = "gotejo_loop", volume = 0.6 },
	{ pattern = "po[cç]a", sound = "gotejo_loop", volume = 1 },
	{ pattern = "^pia_", sound = "gotejo_loop", volume = 0.6 },
	{ pattern = "^lavatorio", sound = "gotejo_loop", volume = 0.7 },
}
local MAX_SOURCES = { low = 2, medium = 3, high = 4 } :: { [string]: number }

-- estalos raros da estrutura: só fora da sala, só quando nada mais acontece
local SETTLE_GAP = { 75, 170 }
local SETTLE_SOUNDS = { "estrutura_range", "estrutura_range", "objeto_cai" }

local MATERIAL_STEPS = {
	[Enum.Material.Marble] = "granilite",
	[Enum.Material.Granite] = "granilite",
	[Enum.Material.CeramicTiles] = "ladrilho",
	[Enum.Material.Wood] = "madeira",
	[Enum.Material.WoodPlanks] = "madeira",
	[Enum.Material.Metal] = "metal",
	[Enum.Material.DiamondPlate] = "metal",
	[Enum.Material.CorrodedMetal] = "metal",
	[Enum.Material.Carpet] = "carpete",
	[Enum.Material.Fabric] = "carpete",
	[Enum.Material.Ground] = "terra",
	[Enum.Material.Mud] = "terra",
	[Enum.Material.Slate] = "terra",
	[Enum.Material.Rock] = "terra",
	[Enum.Material.Sand] = "terra",
	[Enum.Material.Water] = "agua",
} :: { [Enum.Material]: string }

type Walker = { position: Vector3, travelled: number, airborne: boolean }

local Ambience = {
	Stepped = Signal.new(), -- (posição do pé, nome do som, postura): passos do jogador local
} :: any

local player = Players.LocalPlayer
local state: Instance
local bed: { name: string, handle: any }? = nil
local bedLevel = 1
local sources: { { handle: any, spec: Source, volume: number } } = {}
local sourceRoom: number? = nil
local lampHum: any = nil
local lampAt: Instance? = nil
local walkers: { [Player]: Walker } = {}
local rayParams = RaycastParams.new()
local rayAge = math.huge

local heart: any = nil
local heartLatch = Mix.latch()
local tensionLatch = Mix.latch()
local music: { name: string, handle: any }? = nil
local peaked = false
local hushUntil, hushReady = 0, 0
local nextSettle = 0
local surdina = 0
local sinceSlow = 0
local ending: string? = nil -- música de encerramento em curso

-- ===== cama do setor =====

local function bedFor(room: number?): string?
	if not C.State:inExpedition() then
		return if C.State.phase == "deploying" then nil else "amb_base"
	end
	if not room then
		return "amb_corredor"
	end
	local typeId = Rooms.typeId(room)
	if typeId == "sec_vao" then
		return "amb_vao"
	elseif typeId == "sec_jantar" then
		return "amb_jantar"
	end
	return Rooms.sector(room).ambience
end

local function updateBed(room: number?)
	local wanted = bedFor(room)
	if (bed and bed.name) ~= wanted then
		if bed then
			bed.handle:stop(CROSSFADE)
		end
		bed = if wanted then { name = wanted, handle = C.Audio:loop(wanted, nil, { volume = bedLevel, fadeIn = CROSSFADE }) } else nil
	end
	local hushed = os.clock() < hushUntil
	-- a Surdina leva o ambiente antes de levar o resto: a ventilação some primeiro
	local level = (if hushed then HUSH_BED else 1) * (1 - math.min(1, surdina * 1.5))
	if bed and math.abs(level - bedLevel) > 0.02 then
		bed.handle:volume(level, if level < bedLevel then 0.7 else 5)
	end
	bedLevel = level
	local acoustics = if C.State:inExpedition() and room then Rooms.sector(room).reverb else "hall"
	if room and Rooms.typeId(room) == "sec_vao" then
		C.Audio:muffle("vao", VAO_MUFFLE)
		acoustics = "dead"
	else
		C.Audio:muffle("vao", 0)
	end
	(C.Audio :: any):space(acoustics)
end

-- ===== detalhes com causa =====

local function clearSources(seconds: number)
	for _, source in sources do
		source.handle:stop(seconds)
	end
	table.clear(sources)
	sourceRoom = nil
end

local function anchorOf(model: Model): Instance
	return model.PrimaryPart or model
end

local function updateSources(room: number?)
	if room ~= sourceRoom then
		clearSources(1.4)
		sourceRoom = room
		if room and C.State:inExpedition() then
			local limit = MAX_SOURCES[Quality.level()] or 3
			local used: { [string]: boolean } = {}
			for _, spec in SOURCES do
				if #sources >= limit then
					break
				end
				-- dois objetos com o mesmo som na sala viram um borrão: um basta
				local found = if used[spec.sound] then nil else Rooms.props(room, spec.pattern)[1]
				if found then
					used[spec.sound] = true
					local handle = C.Audio:loop(spec.sound, anchorOf(found), { volume = spec.volume, fadeIn = 1.2 })
					table.insert(sources, { handle = handle, spec = spec, volume = spec.volume })
				end
			end
			if #sources < limit and not used.gotejo_loop and Rooms.sector(room).id == "subsolo" then
				local drip = Ambience:_ceilingPoint(room)
				if drip then
					local spec: Source = { pattern = "", sound = "gotejo_loop", volume = 0.9 }
					table.insert(sources, {
						handle = C.Audio:loop(spec.sound, drip, { volume = spec.volume, fadeIn = 1.2 }),
						spec = spec,
						volume = spec.volume,
					})
					Ambience._dripAt = drip
				end
			end
		end
	end
	if room then
		local lit = C.Lights:roomLit(room)
		local band = state:GetAttribute("Band")
		local stopped = type(band) == "number" and band >= STILL_BAND
		local hushed = os.clock() < hushUntil
		for _, source in sources do
			local silent = (source.spec.power and not lit) or (source.spec.clock and stopped)
			local volume = if silent then 0 elseif hushed then source.spec.volume * 0.25 else source.spec.volume
			if volume ~= source.volume then
				-- o relógio para num tique; motor sem luz desce girando
				source.handle:volume(volume, if source.spec.clock then 0.05 else 1.6)
				source.volume = volume
			end
		end
	end
end

-- Ponto do teto acima de um canto qualquer da sala: dali cai a gota que se ouve.
function Ambience:_ceilingPoint(room: number): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return nil
	end
	local angle = Mix.hash(room, 21) * 2 * math.pi
	local reach = 5 + Mix.hash(room, 22) * 5
	local side = Vector3.new(math.cos(angle), 0, math.sin(angle))
	local wall = Workspace:Raycast(root.Position, side * (reach + 1), rayParams)
	local out = if wall then math.max((wall.Position - root.Position).Magnitude - 1.5, 0) else reach
	local ceiling = Workspace:Raycast(root.Position + side * out, Vector3.new(0, 24, 0), rayParams)
	return if ceiling then ceiling.Position - Vector3.new(0, 0.1, 0) else nil
end

local function updateLampHum(ear: Vector3)
	local part = (C.Lights :: any):_nearest(ear, "flicker", LAMP_HUM_RANGE)
	if part == lampAt then
		return
	end
	if lampHum then
		lampHum:stop(0.5)
		lampHum = nil
	end
	lampAt = part
	if part then
		lampHum = C.Audio:loop("lampada_zumbido", part, { fadeIn = 0.6 })
	end
end

local function updateSettle(now: number, threat: number, ear: Vector3)
	if now < nextSettle then
		return
	end
	local first = nextSettle == 0
	nextSettle = now + SETTLE_GAP[1] + math.random() * (SETTLE_GAP[2] - SETTLE_GAP[1])
	if first or threat > 0.3 or now < hushUntil or surdina > 0.2 then
		return
	end
	local angle = math.random() * 2 * math.pi
	local where = ear + Vector3.new(math.cos(angle) * 34, 5, math.sin(angle) * 34)
	C.Audio:play(SETTLE_SOUNDS[math.random(1, #SETTLE_SOUNDS)], where, { volume = 0.5 })
end

-- ===== passos =====

local function refreshRay(dt: number)
	rayAge += dt
	if rayAge < 1 then
		return
	end
	rayAge = 0
	local ignore: { Instance } = {}
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignore, other.Character)
		end
	end
	for _, name in { "Criaturas", "EfeitosLocais" } do
		local folder = Workspace:FindFirstChild(name)
		if folder then
			table.insert(ignore, folder)
		end
	end
	rayParams.FilterDescendantsInstances = ignore
end

-- O som do piso pisado. A tinta do setor decide quando o material é genérico (concreto do subsolo soa como terra).
local function surface(position: Vector3, room: number?): (string?, Vector3)
	local hit = Workspace:Raycast(position, Vector3.new(0, -6, 0), rayParams)
	if not hit then
		return nil, position
	end
	if room then
		local sector = Rooms.sector(room)
		if hit.Material.Name == sector.floor.material then
			return sector.floorSound, hit.Position
		end
	end
	return MATERIAL_STEPS[hit.Material] or "granilite", hit.Position
end

local function walk(who: Player, dt: number, ear: Vector3)
	local character = who.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") or root.Anchored then
		walkers[who] = nil
		return
	end
	local position = root.Position
	local walker = walkers[who]
	if not walker then
		walkers[who] = { position = position, travelled = 0, airborne = false }
		return
	end
	local delta = position - walker.position
	walker.position = position
	local mine = who == player
	if not mine and (position - ear).Magnitude > STEP_RANGE then
		return
	end
	local stance: any = if mine then C.Movement.stance else who:GetAttribute("Stance")
	if type(stance) ~= "string" or not Mix.Stride[stance] then
		stance = "walk"
	end
	local moved = Vector3.new(delta.X, 0, delta.Z).Magnitude
	local travelled, stepped = Mix.stride(walker.travelled, moved, stance, dt)
	walker.travelled = travelled
	local falling = delta.Y < -14 * dt
	if not stepped and not (walker.airborne and not falling) then
		walker.airborne = falling
		return
	end
	local roomId = who:GetAttribute("RoomId")
	local material, foot = surface(position, if type(roomId) == "number" and roomId > 0 then roomId else nil)
	if not material then
		walker.airborne = falling
		return
	end
	local landing = walker.airborne and not falling
	walker.airborne = falling
	local volume = if landing then 1.15 else Mix.StepVolume[stance]
	local name = "passo_" .. material
	C.Audio:play(name, foot, {
		volume = volume * (if mine then 0.75 else 1),
		speed = if landing then 0.86 elseif stance == "crouch" then 0.92 else 1,
		behind = mine, -- o próprio pé nunca está atrás de uma parede
	})
	if mine and stepped then
		Ambience.Stepped:Fire(foot, name, stance)
	end
end

-- ===== corpo e música =====

local function updateHeart(threat: number, dt: number)
	local beating = Mix.hysteresis(heartLatch, threat, dt, HEART) and C.State:inExpedition()
	if beating and not heart then
		heart = C.Audio:loop("coracao_loop", nil, { volume = 0 })
	elseif not beating and heart then
		heart:stop(2.5)
		heart = nil
	end
	if heart then
		heart:volume(0.25 + 0.75 * threat, 0.8)
		heart:speed(0.85 + 0.5 * threat)
	end
end

local function extracting(): boolean
	local clipboard = C.State.clipboard
	local exits = clipboard and clipboard.exits
	if type(exits) == "table" then
		for _, exit in exits do
			if exit.state == "calling" or exit.state == "open" or exit.state == "departing" then
				return true
			end
		end
	end
	return false
end

local function chooseMusic(threat: number, dt: number, now: number): (string?, number)
	if ending then
		return ending, 1
	end
	local phase = C.State.phase
	if phase == "deploying" then
		return "mus_descida", 1
	elseif not C.State:inExpedition() then
		return "mus_menu_loop", 0.7
	end
	-- Desocupação e alarme sustentam a tensão mesmo sem criatura à vista
	local band = state:GetAttribute("Band")
	local pressure = math.max(threat, if type(band) == "number" and band >= 3 then 0.4 else 0)
	local tense = Mix.hysteresis(tensionLatch, pressure, dt, TENSION)
	if now < hushUntil then
		return nil, 0
	elseif extracting() then
		return "mus_extracao_loop", 0.65 + 0.35 * threat
	elseif tense then
		return "mus_tensao_loop", 0.35 + 0.65 * threat
	end
	return nil, 0
end

local LOOPED_MUSIC = { mus_menu_loop = true, mus_tensao_loop = true, mus_extracao_loop = true } :: { [string]: boolean }

local function updateMusic(threat: number, dt: number, now: number)
	local wanted, level = chooseMusic(threat, dt, now)
	if (music and music.name) ~= wanted then
		if music then
			music.handle:stop(if now < hushUntil then 0.6 else 3)
		end
		music = nil
		if wanted then
			local options = { volume = level, fadeIn = if LOOPED_MUSIC[wanted] then 3 else 0.6 }
			music = {
				name = wanted,
				handle = if LOOPED_MUSIC[wanted] then C.Audio:loop(wanted, nil, options) else C.Audio:play(wanted, nil, options),
			}
		end
	elseif music and LOOPED_MUSIC[music.name] then
		music.handle:volume(level, 1.5)
	end
end

-- ===== silêncio =====

-- O lugar se cala por `seconds`. Serve ao pós-susto: a calma que não tranquiliza.
function Ambience:hush(seconds: number)
	hushUntil = math.max(hushUntil, os.clock() + seconds)
end

local function updateHush(threat: number, now: number)
	if threat > HUSH.peak then
		peaked = true
	elseif peaked and threat < HUSH.calm then
		peaked = false
		if now > hushReady then
			hushReady = now + HUSH.cooldown
			Ambience:hush(HUSH.seconds)
		end
	end
end

local function updateSurdina(ear: Vector3)
	local amount = 0
	if C.State:inExpedition() and C.CreatureView and C.CreatureView.list then
		local radius = Creatures.surdina.params.muffleRadius
		for _, creature in C.CreatureView:list() do
			if creature.kind == "surdina" and creature.state ~= "leave" then
				amount = math.max(amount, Mix.muffleAt((creature.position - ear).Magnitude, radius))
			end
		end
	end
	surdina = amount
	C.Audio:muffle("surdina", amount)
end

-- Quanto a Surdina abafa agora (0..1). Perception usa para a vinheta.
function Ambience:surdina(): number
	return surdina
end

function Ambience:render(dt: number)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local ear = camera.CFrame.Position
	refreshRay(dt)
	for _, other in Players:GetPlayers() do
		walk(other, dt, ear)
	end
	sinceSlow += dt
	if sinceSlow < SLOW_STEP then
		return
	end
	local elapsed = sinceSlow
	sinceSlow = 0
	local now = os.clock()
	local raw = player:GetAttribute("Threat")
	local threat = if type(raw) == "number" and C.State:inExpedition() then math.clamp(raw, 0, 1) else 0
	local room = if C.State:inExpedition() then Rooms.current() else nil
	updateSurdina(ear)
	updateHush(threat, now)
	updateBed(room)
	updateSources(room)
	updateLampHum(ear)
	updateHeart(threat, elapsed)
	updateMusic(threat, elapsed, now)
	if room then
		updateSettle(now, threat, ear)
	end
	local drip = self._dripAt
	if drip and room == sourceRoom and room ~= nil then
		if now >= (self._nextDrip or 0) then
			self._nextDrip = now + 1.3 + math.random() * 1.6
			C.Fx:emit("drip", CFrame.new(drip))
		end
	end
	if room ~= self._dripRoom then
		self._dripRoom = room
		if not room or Rooms.sector(room).id ~= "subsolo" then
			self._dripAt = nil
		end
	end
end

function Ambience:init()
	state = ReplicatedStorage:WaitForChild("State")
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	Net.listen("Results", function(payload: any)
		ending = if type(payload) == "table" and payload.finale then "mus_final" else "mus_resultado"
	end)
	Net.listen("Phase", function(phase: any)
		if phase == "deploying" then
			ending = nil
		elseif phase == "base" then
			hushUntil = 0
			peaked = false
			clearSources(1)
			-- a música do resultado termina a frase antes de o galpão voltar a soar
			task.delay(6, function()
				if C.State.phase == "base" then
					ending = nil
				end
			end)
		end
	end)
	Net.listen("Capture", function(event: any)
		if type(event) == "table" and event.phase == "death" then
			self:hush((if type(event.duration) == "number" then event.duration else 5) + HUSH.seconds)
		end
	end)
	Players.PlayerRemoving:Connect(function(who)
		walkers[who] = nil
	end)
end

-- Os passos padrão do Roblox usam um som de plástico: vão para um grupo mudo, sem tocar no script do motor.
local DEFAULT_SOUNDS = {
	Running = true,
	Jumping = true,
	Landing = true,
	FreeFalling = true,
	GettingUp = true,
	Climbing = true,
	Splash = true,
	Swimming = true,
	Died = true,
} :: { [string]: boolean }

function Ambience:start()
	local mute = Instance.new("SoundGroup")
	mute.Name = "PassosPadrao"
	mute.Volume = 0
	mute.Parent = game:GetService("SoundService")
	local function character(model: Model)
		local function check(item: Instance)
			if item:IsA("Sound") and DEFAULT_SOUNDS[item.Name] then
				item.SoundGroup = mute
			end
		end
		for _, item in model:GetDescendants() do
			check(item)
		end
		model.DescendantAdded:Connect(check)
	end
	local function join(who: Player)
		if who.Character then
			character(who.Character)
		end
		who.CharacterAdded:Connect(character)
	end
	for _, who in Players:GetPlayers() do
		join(who)
	end
	Players.PlayerAdded:Connect(join)
end

return Ambience
