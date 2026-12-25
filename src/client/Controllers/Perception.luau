--!strict
--[[
	Perception — o que só ESTE jogador percebe. Nada aqui é verdade no servidor; por isso tudo é local, curto e
	reversível. O susto vem da dúvida: um passo a mais, alguém a mais, uma placa que dizia outra coisa.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Creatures = require(Shared.Config.Creatures)
local Net = require(Shared.Net)
local Trove = require(Shared.Util.Trove)
local C = require(script.Parent.Parent.Registry)
local Mix = require(script.Parent.Parent.Senses.Mix)
local Rooms = require(script.Parent.Parent.Senses.Rooms)
local Screen = require(script.Parent.Parent.Senses.Screen)
local Signage = require(script.Parent.Parent.Senses.Signage)

local ECHO_DELAY = 0.5 -- o passo de trás chega meio segundo depois do seu
local ECHO_DISTANCE = 6.5
local ECHO_EXTRA = 0.9 -- e continua um passo depois que você para
local EXTRA = { near = 11, dot = 0.985, stare = 0.22, fade = 0.16 }
local SHADOW = { seconds = 0.5, width = 9, distance = 15 }
local HAND_RANGE = 80 -- relógios que giram ao contrário
local HAND_LIMIT = 24
local HAND_SPEED = { PonteiroMinuto = 210, PonteiroHora = 24, Ponteiro = 90 } :: { [string]: number }
local DRAIN = { enter = 1.6, leave = 3 }
local VACANCY_FADE = 0.32 -- dessaturação com a Vacância em 100
local STARE = { rise = 4.5, fall = 2.2 } -- segundos para o Observado tomar conta da imagem, e para largar

local Perception = {} :: any

local player = Players.LocalPlayer
local state: Instance
local trove = Trove.new()
local rng = Random.new()
local rayParams = RaycastParams.new()

local echoUntil = 0
local lastEcho: { name: string, stance: string, at: number }? = nil
local lies = 0
local drainUntil, drain = 0, 0
local distortion = 0
local stare = 0
local ringing: any = nil
local vignette = 0
local extra: { model: Model, till: number, watched: number }? = nil
local hands: { { part: BasePart, original: CFrame, pivot: Vector3, speed: number } } = {}
local handsFrom, handsUntil = 0, 0
local wasInside = false

local function eye(): CFrame
	local camera = Workspace.CurrentCamera
	return if camera then camera.CFrame else CFrame.identity
end

local function flatLook(): Vector3
	local look = eye().LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	return if flat.Magnitude > 0.05 then flat.Unit else Vector3.new(0, 0, -1)
end

local function describe(text: string)
	if C.UI then
		C.UI:caption(nil, text, 2.5)
	end
end

local function localFolder(): Instance
	return Workspace:FindFirstChild("EfeitosLocais") or Workspace
end

local function blocked(from: Vector3, to: Vector3): boolean
	local ignore: { Instance } = {}
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignore, other.Character)
		end
	end
	for _, name in { "EfeitosLocais", "Criaturas" } do
		local folder = Workspace:FindFirstChild(name)
		if folder then
			table.insert(ignore, folder)
		end
	end
	rayParams.FilterDescendantsInstances = ignore
	return Workspace:Raycast(from, to - from, rayParams) ~= nil
end

-- ===== passos atrás =====

local function echoStep(name: string, stance: string, volume: number)
	local behind = eye().Position - flatLook() * ECHO_DISTANCE - Vector3.new(0, 4, 0)
	C.Audio:play(name, behind, { volume = volume * (Mix.StepVolume[stance] or 0.5), speed = 0.93, behind = true })
end

local function onStep(_foot: Vector3, name: string, stance: string)
	if os.clock() > echoUntil then
		return
	end
	local mark = { name = name, stance = stance, at = os.clock() }
	lastEcho = mark
	trove:delay(ECHO_DELAY, function()
		echoStep(name, stance, 0.7)
	end)
	trove:delay(ECHO_DELAY + ECHO_EXTRA, function()
		if lastEcho == mark then
			echoStep(name, "walk", 0.8) -- você parou. ele ainda deu mais um.
			lastEcho = nil
		end
	end)
end

-- ===== alguém a mais =====

-- Cópia de um colega, na pose neutra, de costas. Usa a aparência real: é isso que faz a pessoa contar de novo.
local function companion(): Model?
	local best: Player? = nil
	local farthest = -1
	local here = eye().Position
	for _, other in Players:GetPlayers() do
		local character = other.Character
		if other ~= player and character and other:GetAttribute("Status") == "active" then
			local distance = (character:GetPivot().Position - here).Magnitude
			if distance > farthest then
				best, farthest = other, distance
			end
		end
	end
	local source = (best or player).Character
	if not source then
		return nil
	end
	local archivable = source.Archivable
	source.Archivable = true -- personagem de jogador vem protegido contra cópia
	local copy = source:Clone()
	source.Archivable = archivable
	if not copy then
		return nil
	end
	copy.Name = "AlguemAMais"
	for _, item in copy:GetDescendants() do
		if
			item:IsA("LuaSourceContainer")
			or item:IsA("Sound")
			or item:IsA("BillboardGui")
			or item:IsA("Light")
			or item:IsA("ProximityPrompt")
		then
			item:Destroy()
		elseif item:IsA("Humanoid") then
			item.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			item.EvaluateStateMachine = false
		elseif item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide = false
			item.CanTouch = false
			item.CanQuery = false
			item.LocalTransparencyModifier = 0
			if item.Name ~= "HumanoidRootPart" and item.Transparency < 0.9 then
				item.Transparency = 0
				item.Color = item.Color:Lerp(Color3.fromRGB(18, 18, 20), 0.45)
			end
		end
	end
	return copy
end

local function dismissExtra(fade: boolean)
	local current = extra
	if not current then
		return
	end
	extra = nil
	local model = current.model
	if not fade then
		model:Destroy()
		return
	end
	trove:spawn(function()
		local parts: { { part: BasePart, from: number } } = {}
		for _, item in model:GetDescendants() do
			if item:IsA("BasePart") then
				table.insert(parts, { part = item, from = item.Transparency })
			end
		end
		local started = os.clock()
		while model.Parent do
			local k = (os.clock() - started) / EXTRA.fade
			if k >= 1 then
				break
			end
			for _, entry in parts do
				entry.part.Transparency = entry.from + (1 - entry.from) * k
			end
			task.wait()
		end
		model:Destroy()
	end)
end

local function someoneElse(data: any)
	local where = data.cframe
	if typeof(where) ~= "CFrame" then
		return
	end
	dismissExtra(false)
	local model = companion()
	if not model then
		return
	end
	local origin = where.Position
	local floor = Workspace:Raycast(origin + Vector3.new(0, 2, 0), Vector3.new(0, -14, 0), rayParams)
	local ground = if floor then floor.Position else origin
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart")
	local height = 3
	if humanoid and root and root:IsA("BasePart") then
		height = humanoid.HipHeight + root.Size.Y / 2
	end
	local away = ground - eye().Position
	local facing = Vector3.new(away.X, 0, away.Z)
	facing = if facing.Magnitude > 0.1 then facing.Unit else flatLook()
	local stand = ground + Vector3.new(0, height, 0)
	model:PivotTo(CFrame.lookAt(stand, stand + facing))
	model.Parent = localFolder()
	trove:add(model)
	local seconds = if type(data.seconds) == "number" then data.seconds else 12
	extra = { model = model, till = os.clock() + seconds, watched = 0 }
end

local function updateExtra(dt: number, now: number)
	local current = extra
	if not current then
		return
	end
	local view = eye()
	local offset = current.model:GetPivot().Position - view.Position
	local distance = offset.Magnitude
	local focused = distance > 0.1 and offset.Unit:Dot(view.LookVector) > EXTRA.dot
	if focused and not blocked(view.Position, current.model:GetPivot().Position) then
		current.watched += dt
	else
		current.watched = math.max(0, current.watched - dt * 0.5)
	end
	-- some quando encarado, quando alguém chega perto ou quando o tempo acaba sem ninguém olhando
	if current.watched > EXTRA.stare or distance < EXTRA.near then
		dismissExtra(true)
	elseif now > current.till and offset.Unit:Dot(view.LookVector) < 0.3 then
		dismissExtra(false)
	end
end

-- ===== relógios =====

local function restoreHands()
	for _, hand in hands do
		if hand.part.Parent then
			hand.part.CFrame = hand.original
		end
	end
	table.clear(hands)
end

local function backwards(data: any)
	restoreHands()
	local seconds = if type(data.seconds) == "number" then data.seconds else 10
	handsFrom, handsUntil = os.clock(), os.clock() + seconds
	local here = eye().Position
	local nearest: Vector3? = nil
	local root = Rooms.root()
	for _, item in if root then root:GetDescendants() else {} do
		local speed = HAND_SPEED[item.Name]
		if speed and item:IsA("BasePart") and #hands < HAND_LIMIT then
			local distance = (item.Position - here).Magnitude
			local pivot = item:GetAttribute("Pivot")
			if distance < HAND_RANGE and typeof(pivot) == "Vector3" then
				table.insert(hands, { part = item, original = item.CFrame, pivot = pivot, speed = speed })
				if not nearest or distance < (nearest - here).Magnitude then
					nearest = item.Position
				end
			end
		end
	end
	-- sem relógio por perto, o tique vem de lugar nenhum: baixo e atrás
	local where = nearest or here - flatLook() * 8
	C.Audio:play("relogio_tique_loop", where, { seconds = seconds, speed = 1.35, volume = if nearest then 1.2 else 0.6, behind = true })
end

local function updateHands(now: number)
	if #hands == 0 then
		return
	end
	if now >= handsUntil then
		restoreHands()
		return
	end
	-- arranca e freia: parece mecanismo, não animação
	local passed, left = now - handsFrom, handsUntil - now
	local ease = math.min(1, passed / 1.5) * math.min(1, left / 1.5)
	for _, hand in hands do
		if hand.part.Parent then
			local turn = math.rad(hand.speed * passed * ease)
			hand.part.CFrame = hand.original * CFrame.new(hand.pivot) * CFrame.Angles(0, 0, turn) * CFrame.new(-hand.pivot)
		end
	end
end

-- ===== vozes e presenças curtas =====

local function whisper()
	local name = player.DisplayName
	local side = if rng:NextInteger(0, 1) == 0 then -1 else 1
	local ear = eye() * CFrame.new(side * 1.6, 0, 1.2)
	C.Audio:duck("Mundo", 0.5, 1.6)
	C.Audio:play("respiracao_cansada", ear.Position, { volume = 0.55, speed = 1.35, behind = true, group = "Criaturas" })
	describe(Mix.whisper(name))
end

local function breath()
	local behind = eye().Position - flatLook() * 3
	C.Audio:play("respiracao_cansada", behind, { volume = 0.8, speed = 0.72, behind = true, group = "Criaturas" })
	describe("alguém respira atrás de você")
end

local function knock(data: any)
	local where = if typeof(data.position) == "Vector3" then data.position else eye().Position - flatLook() * 14
	for index = 0, 2 do
		trove:delay(index * 0.32, function()
			C.Audio:play("porta_bater", where, { volume = 0.3 - index * 0.04, speed = 1.7, maxDistance = 70 })
		end)
	end
	describe("batidas numa porta")
end

-- Um vulto cruza entre a luz e a parede. Peça opaca e fina: quem faz o trabalho é a sombra que ela projeta.
local function crossing(data: any)
	local look = flatLook()
	local center = if typeof(data.position) == "Vector3" then data.position else eye().Position + look * SHADOW.distance
	local right = look:Cross(Vector3.yAxis)
	local part = Instance.new("Part")
	part.Name = "Vulto"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = true
	part.Material = Enum.Material.SmoothPlastic
	part.Color = Color3.fromRGB(8, 8, 9)
	part.Transparency = 0.28
	part.Size = Vector3.new(1.7, 6.4, 0.5)
	part.CFrame = CFrame.lookAt(center - right * SHADOW.width / 2, center - right * SHADOW.width / 2 + look)
	part.Parent = localFolder()
	trove:add(part)
	C.Lights:suppress(center + Vector3.new(0, 6, 0), 14, SHADOW.seconds * 0.6)
	trove:spawn(function()
		local started = os.clock()
		while part.Parent do
			local k = (os.clock() - started) / SHADOW.seconds
			if k >= 1 then
				break
			end
			local at = center + right * SHADOW.width * (k - 0.5)
			part.CFrame = CFrame.lookAt(at, at + look)
			part.Transparency = 0.28 + 0.72 * math.abs(k * 2 - 1) ^ 3 -- entra e sai do nada
			task.wait()
		end
		part:Destroy()
	end)
end

local HANDLERS: { [string]: (any) -> () } = {
	passos = function(data)
		echoUntil = os.clock() + (if type(data.seconds) == "number" then data.seconds else 8)
	end,
	alguem_a_mais = someoneElse,
	placas = function(data)
		lies = if data.on and type(data.radius) == "number" then data.radius else 0
	end,
	sussurro = whisper,
	respiro = breath,
	porta = knock,
	relogio = backwards,
	sombra = crossing,
	vazio = function(data)
		drainUntil = os.clock() + (if type(data.seconds) == "number" then data.seconds else 8)
	end,
}

-- ===== estado contínuo =====

local function observedNow(): boolean
	if not (C.CreatureView and C.CreatureView.list) then
		return false
	end
	local view = eye()
	local params = Creatures.observado.params
	local cosine = math.cos(math.rad(params.viewAngle / 2))
	for _, creature in C.CreatureView:list() do
		if creature.kind == "observado" and creature.state ~= "hidden" and creature.state ~= "burned" then
			local chest = creature.position + Vector3.new(0, Creatures.observado.height * 0.6, 0)
			local offset = chest - view.Position
			if
				offset.Magnitude < params.viewRange
				and offset.Magnitude > 0.1
				and offset.Unit:Dot(view.LookVector) > cosine
				and not blocked(view.Position, chest)
			then
				return true
			end
		end
	end
	return false
end

local sinceLook = 0
local observing = false

local function updateStare(dt: number)
	sinceLook += dt
	if sinceLook > 0.12 then
		sinceLook = 0
		observing = observedNow()
	end
	stare = math.clamp(stare + (if observing then dt / STARE.rise else -dt / STARE.fall), 0, 1)
	if stare > 0.05 and not ringing then
		ringing = C.Audio:loop("zumbido_ouvido", nil, { volume = 0 })
	elseif stare <= 0.02 and ringing then
		ringing:stop(0.4)
		ringing = nil
	end
	if ringing then
		ringing:volume(stare ^ 1.5, 0.15)
		ringing:speed(0.9 + 0.35 * stare)
	end
end

local function paint(dt: number, now: number, inside: boolean)
	local vacancy = state:GetAttribute("Vacancy")
	local emptiness = if inside and type(vacancy) == "number" then math.clamp((vacancy - 35) / 65, 0, 1) else 0
	Screen.set("vacancia", if emptiness > 0 then { saturation = -VACANCY_FADE * emptiness, contrast = 0.05 * emptiness } else nil)

	local draining = inside and now < drainUntil
	drain = Mix.approach(drain, if draining then 1 else 0, dt, if draining then DRAIN.enter else DRAIN.leave)
	Screen.set("vazio", if drain > 0.01 then { saturation = -0.95 * drain, contrast = 0.08 * drain, vignette = 0.3 * drain } else nil)
	C.Audio:muffle("vazio", 0.45 * drain)

	local hush = if inside and C.Audio then (C :: any).Ambience:surdina() else 0
	vignette = Mix.approach(vignette, hush, dt, 0.5)
	Screen.set(
		"surdina",
		if vignette > 0.01 then { vignette = 0.62 * vignette, saturation = -0.2 * vignette, contrast = -0.04 * vignette } else nil
	)

	if stare > 0.01 then
		local calm = C.State.settings.reduceFlashes == true
		-- a imagem oscila como sinal ruim: devagar no começo, nervosa no fim
		local jitter = if calm then 0 else (Mix.hash(math.floor(now * 14), 3) - 0.5) * stare
		Screen.set("observado", {
			contrast = 0.22 * stare + jitter * 0.12,
			brightness = 0.05 * stare + jitter * 0.05,
			saturation = -0.5 * stare,
			tint = Color3.new(1, 1 - 0.05 * stare, 1 - (0.12 + jitter * 0.1) * stare),
			vignette = 0.45 * stare,
			lines = if calm then 0 else stare ^ 1.3,
		})
	else
		Screen.set("observado", nil)
	end

	if distortion > 0.01 then
		Screen.set("distorcao", {
			contrast = 0.3 * distortion,
			saturation = -0.4 * distortion,
			vignette = 0.6 * distortion,
			lines = if C.State.settings.reduceFlashes then 0 else distortion * 0.7,
		})
		distortion = math.max(0, distortion - dt * 0.7)
	else
		Screen.set("distorcao", nil)
	end
end

-- Soco curto na imagem (captura, clarão de criatura). Decai sozinho em pouco mais de um segundo.
function Perception:distort(amount: number)
	distortion = math.clamp(math.max(distortion, amount), 0, 1)
end

function Perception:_reset()
	trove:clean()
	trove = Trove.new()
	extra = nil
	restoreHands()
	Signage.restore()
	echoUntil, lies, drainUntil, distortion, stare = 0, 0, 0, 0, 0
	lastEcho = nil
	if ringing then
		ringing:stop(0.2)
		ringing = nil
	end
	for _, layer in { "vacancia", "vazio", "surdina", "observado", "distorcao" } do
		Screen.set(layer, nil)
	end
	if C.Audio then
		C.Audio:muffle("vazio", 0)
	end
	drain, vignette = 0, 0
end

function Perception:render(dt: number)
	local now = os.clock()
	local inside = C.State:inExpedition()
	if wasInside and not inside then
		self:_reset()
	end
	wasInside = inside
	if not inside then
		paint(dt, now, false)
		return
	end
	local mask = player:GetAttribute("NameMask")
	Signage.set(lies, if type(mask) == "number" then mask else 0, player.UserId)
	Signage.step(dt, eye())
	updateExtra(dt, now)
	updateHands(now)
	updateStare(dt)
	paint(dt, now, true)
end

function Perception:init()
	state = ReplicatedStorage:WaitForChild("State")
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	Net.listen("Perceive", function(kind: any, data: any)
		local handler = HANDLERS[tostring(kind)]
		if handler and C.State:inExpedition() then
			handler(if type(data) == "table" then data else {})
		end
	end)
end

function Perception:start()
	(C :: any).Ambience.Stepped:Connect(onStep)
end

return Perception
