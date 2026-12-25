--!strict
--[[
	Lights — dono visual das luminárias e do clima de luz.
	  * O servidor só publica o ESTADO (atributo Mode, circuitos, alarme); aqui se decide quais acendem de verdade.
	  * Orçamento: só as N mais relevantes têm Light ligada; as outras mantêm o difusor aceso e ninguém percebe.
	  * Clima (Ambient, Atmosphere, exposição) por instalação, setor e Vacância. A pupila se adapta: no escuro a
	    exposição sobe devagar, então apagar a luz assusta mas nunca impede de jogar.
]]
local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local Facilities = require(Shared.Config.Facilities)
local Items = require(Shared.Config.Items) :: any
local Net = require(Shared.Net)
local C = require(script.Parent.Parent.Registry)
local Flicker = require(script.Parent.Parent.Senses.Flicker)
local Climate = require(script.Parent.Parent.Senses.Climate)
local Mix = require(script.Parent.Parent.Senses.Mix)
local Quality = require(script.Parent.Parent.Senses.Quality)
local Rooms = require(script.Parent.Parent.Senses.Rooms)
local Screen = require(script.Parent.Parent.Senses.Screen)

type Lamp = {
	model: Model,
	seed: number,
	room: number,
	fixture: string,
	style: string,
	mode: string, -- modo já em vigor na lâmpada (o do servidor pode estar esperando o atraso)
	wanted: string,
	switchAt: number, -- quando a mudança pendente acontece
	litAt: number, -- quando acendeu pela última vez
	shakenAt: number, -- quando uma lâmpada boa começou a falhar
	diffuser: BasePart?,
	light: Light?,
	position: Vector3,
	brightness: number,
	color: Color3,
	diffuserColor: Color3,
	power: number, -- 0..1, liga/desliga suave
	share: number, -- 0..1, entrada e saída do orçamento
	chosen: boolean,
	shadow: boolean,
	shown: number, -- último nível aplicado ao difusor
	burnt: boolean,
}
type Shade = { position: Vector3, radius: number, till: number }

local LIVE = { on = true, flicker = true } :: { [string]: boolean }
local BUDGET_STEP = 0.2
local SHADE_FADE = 0.6
local CANDLE_RADIUS = 24 -- alcance da Vela que Escurece
local SOUND_GAP = 0.14 -- entre estalos de lâmpadas vizinhas quando um circuito cai
local HEAR_RANGE = 60
local CLICK_WAIT = 0.15
local CASCADE = 0.6 -- segundos em que mudanças de luz contam como queda (ou volta) de circuito
local SHAKEN = 4 -- quanto dura a falha violenta antes de virar o defeito próprio da lâmpada
local DARK_GLASS = Color3.fromRGB(92, 92, 86)
local ALARM_RED = Color3.fromRGB(255, 44, 26)
local BEACONS = { low = 1, medium = 2, high = 3 } :: { [string]: number }
local BEACON_SPEED = 200 -- graus por segundo

local Lights = {} :: any

local lamps: { [Instance]: Lamp } = {}
local ordered: { Lamp } = {}
local shades: { Shade } = {}
local beacons: { { part: Part, lights: { SpotLight }, lamp: Lamp? } } = {}
local atmosphere: Atmosphere? = nil
local state: Instance
local sinceBudget = 0
local lastStrike = 0
local serverClick = 0 -- último estalo de interruptor enviado pelo servidor
local cascadeUntil = 0
local alarm = 0
local adapt = 0
local climate: Climate.Look? = nil
local currentRoom: number? = nil

-- ===== luminárias =====

local function setMode(lamp: Lamp, mode: string)
	if lamp.wanted == mode then
		return
	end
	lamp.wanted = mode
	local now = os.clock()
	-- interruptor responde na hora; queda de circuito corre pelo prédio, sala por sala
	lamp.switchAt = if now < cascadeUntil then now + Mix.hash(lamp.room, 3) * 0.7 + Mix.hash(lamp.seed, 4) * 0.25 else now
end

local function refreshMode(lamp: Lamp)
	local mode = lamp.model:GetAttribute("Mode")
	setMode(lamp, if type(mode) == "string" then mode else "on")
end

-- As peças chegam e somem com o streaming; a lâmpada continua registrada e só reencontra o corpo.
local function resolve(lamp: Lamp): boolean
	local diffuser = lamp.diffuser
	if diffuser and diffuser.Parent and lamp.light and lamp.light.Parent then
		return true
	end
	local model = lamp.model
	local part = model:FindFirstChild("Difusor", true)
	local light = model:FindFirstChildWhichIsA("Light", true)
	if not part or not part:IsA("BasePart") or not light then
		lamp.diffuser = nil
		lamp.light = nil
		return false
	end
	lamp.diffuser = part
	lamp.position = part.Position
	lamp.light = light
	if light:GetAttribute("BaseBrightness") == nil then
		light:SetAttribute("BaseBrightness", light.Brightness)
	end
	lamp.brightness = light:GetAttribute("BaseBrightness") :: number
	lamp.color = light.Color
	lamp.diffuserColor = light.Color:Lerp(Color3.new(1, 1, 1), 0.35)
	lamp.shown = -1
	light.Enabled = false
	light.Shadows = false
	return true
end

local function register(model: Instance)
	if lamps[model] or not model:IsA("Model") then
		return
	end
	local id = model:GetAttribute("LightId")
	local seed = if type(id) == "number" then id else #ordered + 1
	local fixture = model:GetAttribute("Fixture")
	local room = model:GetAttribute("Room")
	local kind = if type(fixture) == "string" then fixture else "bulb"
	local mode = model:GetAttribute("Mode")
	local lamp: Lamp = {
		model = model,
		seed = seed,
		room = if type(room) == "number" then room else 0,
		fixture = kind,
		style = Flicker.style(kind, seed),
		mode = if type(mode) == "string" then mode else "on",
		wanted = "",
		switchAt = 0,
		litAt = -10,
		shakenAt = -math.huge,
		diffuser = nil,
		light = nil,
		position = model:GetPivot().Position,
		brightness = 1,
		color = Color3.new(1, 1, 1),
		diffuserColor = Color3.new(1, 1, 1),
		power = 0,
		share = 0,
		chosen = false,
		shadow = false,
		shown = -1,
		burnt = false,
	}
	lamp.wanted = lamp.mode
	lamps[model] = lamp
	table.insert(ordered, lamp)
	refreshMode(lamp)
	lamp.mode = lamp.wanted -- estado inicial entra pronto, sem atraso nem estalo
	lamp.power = if LIVE[lamp.mode] then 1 else 0
	lamp.burnt = lamp.mode == "dead"
	model:GetAttributeChangedSignal("Mode"):Connect(function()
		refreshMode(lamp)
	end)
end

local function unregister(model: Instance)
	local lamp = lamps[model]
	if lamp then
		lamps[model] = nil
		local index = table.find(ordered, lamp)
		if index then
			table.remove(ordered, index)
		end
	end
end

local function applySwitch(lamp: Lamp, now: number, ear: Vector3)
	local previous, mode = lamp.mode, lamp.wanted
	lamp.mode = mode
	local wasLive, isLive = LIVE[previous] == true, LIVE[mode] == true
	if isLive and not wasLive then
		lamp.litAt = now
		lamp.burnt = false
	end
	if wasLive and mode == "flicker" then
		lamp.shakenAt = now
	end
	if wasLive == isLive then
		return
	end
	local position = lamp.position
	if (position - ear).Magnitude > HEAR_RANGE or now - lastStrike < SOUND_GAP then
		return
	end
	lastStrike = now
	if mode == "dead" then
		lamp.burnt = true
		C.Audio:play("luz_estoura", position)
		C.Fx:emit("lightBurst", CFrame.new(position), { color = lamp.color })
		return
	end
	-- o interruptor já tem o clique do servidor: espera um instante para não tocar em dobro
	task.delay(CLICK_WAIT, function()
		if now - serverClick > CLICK_WAIT * 2 and serverClick < now then
			C.Audio:play(if isLive then "luz_liga" else "luz_apaga", position, { volume = 0.7 })
		end
	end)
end

-- Emergência tem bateria própria: o alarme a acende mesmo com o circuito caído.
local function live(lamp: Lamp): boolean
	return LIVE[lamp.mode] == true or (lamp.fixture == "emergency" and lamp.mode ~= "dead" and alarm > 0.1)
end

local function shadeAt(position: Vector3, now: number): number
	local open = 1
	for _, shade in shades do
		local distance = (position - shade.position).Magnitude
		if distance < shade.radius then
			-- miolo totalmente escuro, borda gradual; nos últimos instantes a luz volta aos poucos
			local depth = math.clamp((1 - distance / shade.radius) * 2, 0, 1)
			local fading = math.clamp((shade.till - now) / SHADE_FADE, 0, 1)
			open = math.min(open, 1 - depth * fading)
		end
	end
	return open
end

function Lights:suppress(position: Vector3, radius: number, seconds: number)
	-- chamadas repetidas da mesma criatura atualizam a sombra em vez de empilhar
	for _, shade in shades do
		if (shade.position - position).Magnitude < 4 and math.abs(shade.radius - radius) < 1 then
			shade.position = position
			shade.till = math.max(shade.till, os.clock() + seconds)
			return
		end
	end
	table.insert(shades, { position = position, radius = radius, till = os.clock() + seconds })
end

function Lights:roomLit(roomId: number): boolean
	for _, lamp in ordered do
		if
			lamp.room == roomId
			and lamp.fixture ~= "emergency"
			and lamp.power > 0.3
			and live(lamp)
			and shadeAt(lamp.position, os.clock()) > 0.3
		then
			return true
		end
	end
	return false
end

-- Luminária defeituosa mais próxima (a Ambience usa para o zumbido).
function Lights:_nearest(position: Vector3, mode: string, range: number): (Instance?, number)
	local best: Instance? = nil
	local distance = range
	for _, lamp in ordered do
		if lamp.mode == mode and lamp.diffuser and lamp.power > 0.3 then
			local d = (lamp.position - position).Magnitude
			if d < distance then
				best, distance = lamp.diffuser, d
			end
		end
	end
	return best, distance
end

local function shadeCandles(now: number)
	for _, player in Players:GetPlayers() do
		if player:GetAttribute("Hand") == "vela_escura" then
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				Lights:suppress(root.Position, CANDLE_RADIUS, SHADE_FADE + BUDGET_STEP * 2)
			end
		end
	end
	for index = #shades, 1, -1 do
		if now >= shades[index].till then
			table.remove(shades, index)
		end
	end
end

type Candidate = { lamp: Lamp, score: number, distance: number }

local function rebudget(eye: CFrame, now: number)
	local limits = (Balance.Lights :: any)[Quality.level()] or Balance.Lights.medium
	shadeCandles(now)
	local candidates: { Candidate } = {}
	for _, lamp in ordered do
		local offset = lamp.position - eye.Position
		local distance = offset.Magnitude
		lamp.chosen = false
		-- resolve() vem primeiro: a peça que acabou de chegar traz a Light ligada pelo servidor
		if resolve(lamp) and distance <= limits.distance and (live(lamp) or lamp.power > 0.02) then
			local facing = if distance > 1 then offset.Unit:Dot(eye.LookVector) else 1
			local cost = distance
			if lamp.room == currentRoom then
				cost *= 0.35
			end
			if facing < 0.1 and distance > 22 then
				cost *= 2.2 -- atrás de você, só importa o que ainda ilumina a sua frente
			end
			if lamp.share > 0.5 then
				cost *= 0.85 -- histerese: quem já está aceso resiste a sair
			end
			table.insert(candidates, { lamp = lamp, score = cost, distance = distance })
		elseif lamp.light and lamp.share <= 0.01 then
			lamp.light.Enabled = false
		end
	end
	table.sort(candidates, function(a, b)
		return a.score < b.score
	end)
	local shadows = 0
	for index, candidate in candidates do
		local lamp = candidate.lamp
		lamp.chosen = index <= limits.active
		local reach = if lamp.shadow then 46 else 38
		local shadow = lamp.chosen and shadows < limits.shadows and candidate.distance < reach
		if shadow then
			shadows += 1
		end
		if shadow ~= lamp.shadow then
			lamp.shadow = shadow
			if lamp.light then
				lamp.light.Shadows = shadow
			end
		end
	end
end

local function showDiffuser(lamp: Lamp, level: number)
	local diffuser = lamp.diffuser
	if not diffuser or math.abs(level - lamp.shown) < 0.03 then
		return
	end
	lamp.shown = level
	if level > 0.08 then
		diffuser.Material = Enum.Material.Neon
		diffuser.Color = DARK_GLASS:Lerp(lamp.diffuserColor, 0.25 + 0.75 * level)
	else
		diffuser.Material = Enum.Material.SmoothPlastic
		diffuser.Color = if lamp.burnt then DARK_GLASS:Lerp(Color3.new(0, 0, 0), 0.5) else DARK_GLASS
	end
end

local function updateLamps(dt: number, now: number, ear: Vector3)
	local calm = C.State.settings.reduceFlashes == true
	for _, lamp in ordered do
		if lamp.wanted ~= lamp.mode and now >= lamp.switchAt then
			applySwitch(lamp, now, ear)
		end
		local lit = live(lamp)
		lamp.power = Mix.approach(lamp.power, if lit then 1 else 0, dt, if lit then 0.05 else 0.09)
		lamp.share = Mix.approach(lamp.share, if lamp.chosen then 1 else 0, dt, 0.18)
		local light = lamp.light
		if light and (lamp.power > 0.01 or lamp.shown ~= 0) then
			local level = lamp.power
			if lamp.mode == "flicker" then
				local style = if now - lamp.shakenAt < SHAKEN then "burst" else lamp.style
				level *= Flicker.value(style, lamp.seed, now, calm)
			end
			if now - lamp.litAt < 1.2 then
				level *= Flicker.strike(lamp.fixture, now - lamp.litAt, calm)
			end
			if #shades > 0 then
				level *= shadeAt(lamp.position, now)
			end
			if lamp.fixture == "emergency" then
				-- em repouso é só uma brasa vermelha que ajuda a se orientar
				level *= 0.55 + 0.45 * alarm * Flicker.beacon(now, Mix.hash(lamp.seed, 9), calm)
			else
				level *= 1 - 0.5 * alarm
			end
			if level < 0.01 then
				level = 0
			end
			showDiffuser(lamp, level)
			local output = level * lamp.share
			light.Enabled = output > 0.01
			if light.Enabled then
				light.Brightness = lamp.brightness * output
			end
		end
	end
end

-- ===== alarme =====

local function updateBeacons(now: number, eye: Vector3)
	local calm = C.State.settings.reduceFlashes == true
	local wanted = if alarm > 0.05 then BEACONS[Quality.level()] or 2 else 0
	local near: { Lamp } = {}
	if wanted > 0 then
		for _, lamp in ordered do
			if lamp.fixture == "emergency" and lamp.diffuser then
				table.insert(near, lamp)
			end
		end
		table.sort(near, function(a, b)
			return (a.position - eye).Magnitude < (b.position - eye).Magnitude
		end)
	end
	for index, beacon in beacons do
		local lamp = if index <= wanted then near[index] else nil
		beacon.lamp = lamp
		for _, light in beacon.lights do
			light.Enabled = lamp ~= nil
			light.Brightness = (if calm then 0.9 else 2.6) * alarm
		end
		if lamp then
			local spin = if calm then 0 else math.rad(now * BEACON_SPEED + index * 70)
			beacon.part.CFrame = CFrame.new(lamp.position - Vector3.new(0, 0.6, 0)) * CFrame.Angles(0, spin, 0)
		end
	end
end

local function createBeacons()
	local folder = Workspace:FindFirstChild("EfeitosLocais") or Instance.new("Folder")
	folder.Name = "EfeitosLocais"
	for _ = 1, BEACONS.high do
		local part = Instance.new("Part")
		part.Name = "Giroflex"
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Transparency = 1
		part.Size = Vector3.new(0.4, 0.4, 0.4)
		local lights = {}
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
			local light = Instance.new("SpotLight")
			light.Face = face
			light.Angle = 62
			light.Range = 44
			light.Color = ALARM_RED
			light.Enabled = false
			light.Parent = part
			table.insert(lights, light)
		end
		part.Parent = folder
		table.insert(beacons, { part = part, lights = lights, lamp = nil })
	end
	folder.Parent = Workspace
end

-- ===== clima =====

local function carriesLight(): boolean
	local player = Players.LocalPlayer
	local item = Items[tostring(player:GetAttribute("Hand"))]
	return player:GetAttribute("HandOn") == true and item ~= nil and item.category == "iluminacao"
end

local function updateClimate(dt: number)
	local expedition = C.State:inExpedition()
	local facility = Facilities[C.State.facility] or Facilities[tostring(state:GetAttribute("Facility"))]
	local sector = if currentRoom then Rooms.sector(currentRoom) else nil
	local vacancy = state:GetAttribute("Vacancy")
	local dark = expedition and currentRoom ~= nil and not carriesLight() and not Lights:roomLit(currentRoom)
	-- a pupila abre em ~5 s e fecha em ~1 s
	adapt = Mix.approach(adapt, if dark then 1 else 0, dt, if dark then 2.2 else 0.45)
	alarm = Mix.approach(alarm, if expedition and state:GetAttribute("Alarm") == true then 1 else 0, dt, 0.8)
	local goal = if expedition and facility
		then Climate.expedition(
			facility.ambientColor,
			facility.fogColor,
			if sector then sector.lightColor else nil,
			(if type(vacancy) == "number" then vacancy else 0) / 100,
			adapt,
			alarm
		)
		else Climate.base()
	local look = Climate.blend(climate or goal, goal, dt)
	climate = look
	Lighting.Ambient = Color3.new(look.ambient[1], look.ambient[2], look.ambient[3])
	Lighting.OutdoorAmbient = Color3.new(look.ambient[1] * 0.7, look.ambient[2] * 0.7, look.ambient[3] * 0.7)
	Lighting.ExposureCompensation = look.exposure
	local air = atmosphere
	if air then
		air.Density = look.density
		air.Haze = look.haze
		air.Color = Color3.new(look.fog[1], look.fog[2], look.fog[3])
		air.Decay = Color3.new(look.fog[1] * 0.6, look.fog[2] * 0.6, look.fog[3] * 0.6)
	end
end

local function describeDevice(): (boolean, boolean, number)
	local camera = Workspace.CurrentCamera
	local size = if camera then camera.ViewportSize else Vector2.new(1280, 720)
	return UserInputService.TouchEnabled, UserInputService.KeyboardEnabled, math.min(size.X, size.Y)
end

local function applyQuality()
	Screen.quality(Quality.level());
	(C.Audio :: any):_reverbMode()
end

function Lights:render(dt: number)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local now = os.clock()
	if Quality.update(C.State.settings.quality, dt, describeDevice) then
		applyQuality()
	end
	sinceBudget += dt
	if sinceBudget >= BUDGET_STEP then
		sinceBudget = 0
		currentRoom = Rooms.current()
		rebudget(camera.CFrame, now)
	end
	updateLamps(dt, now, camera.CFrame.Position)
	updateClimate(dt)
	updateBeacons(now, camera.CFrame.Position)
	Screen.render(dt)
end

function Lights:init()
	state = ReplicatedStorage:WaitForChild("State")
	Screen.setup()
	atmosphere = Lighting:FindFirstChildOfClass("Atmosphere") or Instance.new("Atmosphere");
	(atmosphere :: Atmosphere).Glare = 0
	(atmosphere :: Atmosphere).Offset = 0
	(atmosphere :: Atmosphere).Parent = Lighting
	createBeacons()
end

function Lights:start()
	applyQuality()
	for _, model in CollectionService:GetTagged("Luminaria") do
		register(model)
	end
	CollectionService:GetInstanceAddedSignal("Luminaria"):Connect(register)
	CollectionService:GetInstanceRemovedSignal("Luminaria"):Connect(unregister)
	state:GetAttributeChangedSignal("Circuits"):Connect(function()
		cascadeUntil = os.clock() + CASCADE
		for _, lamp in ordered do
			if lamp.wanted ~= lamp.mode then
				-- a mudança da lâmpada pode chegar antes da do circuito
				lamp.switchAt = os.clock() + Mix.hash(lamp.room, 3) * 0.7
			end
		end
	end)
	Net.listen("Sound", function(name: any)
		if name == "luz_liga" or name == "luz_apaga" then
			serverClick = os.clock()
		end
	end)
	C.State.Changed:Connect(function(key: string)
		if key == "phase" then
			table.clear(shades)
		end
	end)
end

return Lights
