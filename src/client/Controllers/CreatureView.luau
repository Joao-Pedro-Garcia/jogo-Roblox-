--!strict
--[[
	CreatureView — põe corpo nas criaturas. O servidor só move uma peça invisível e publica State/StateAt/Target;
	aqui cada cliente monta o rig, interpola o caminho, lê o ambiente (forro, porta, vítima) e toca os sons do próprio corpo.
	Regra do Acompanhante: quem está com ele não vê ninguém, só a mão. Os outros veem.
]]
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Creatures = require(Shared.Config.Creatures)
local Client = script.Parent.Parent
local C = require(Client.Registry)
local Rig = require(Client.Creatures.Rig)
local Rooms = require(Client.Senses.Rooms)

local player = Players.LocalPlayer
local DRAW = 260 -- studs: além disso não anima
local FAR = 95 -- além disso, meia taxa
local SNAP = 16 -- salto maior que isso é teleporte, não passo
local FOLLOW = 11
local SENSE = 0.2 -- s entre leituras do ambiente

type View = {
	id: string,
	kind: string,
	root: BasePart,
	rig: any,
	shown: CFrame,
	velocity: Vector3,
	loops: { [string]: any },
	sensed: number,
	ceiling: number?,
	duck: number,
	ahead: number?,
	half: Vector3?,
	door: Vector3?,
	skipped: number,
	place: Attachment?,
	anchor: BasePart,
	puppet: ((dt: number) -> ({ [string]: any }?, number?, CFrame?))?,
}

local CreatureView: any = { _views = {} :: { [Instance]: View } }

local STEP_SOUND: { [string]: { name: string, volume: number, speed: number } } = {
	surdina = { name = "passo_madeira", volume = 0.1, speed = 0.55 },
	plantonista = { name = "passo_ladrilho", volume = 0.5, speed = 0.72 },
	arquivista = { name = "passo_granilite", volume = 0.14, speed = 1.5 },
	acompanhante = { name = "acompanhante_passo", volume = 0.7, speed = 1 },
}
local EVENT_SOUND = {
	keys = "plantonista_chaves",
	shutter = "observado_obturador",
	tap = "inquilino_estalo",
}

local function add(root: Instance)
	if not root:IsA("BasePart") or CreatureView._views[root] then
		return
	end
	local kind = root:GetAttribute("Kind")
	if type(kind) ~= "string" or not Creatures[kind] then
		return
	end
	local folder = Workspace:FindFirstChild("CriaturasVisiveis")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "CriaturasVisiveis"
		folder.Parent = Workspace
	end
	local seed = root:GetAttribute("Seed")
	local anchor = Instance.new("Part")
	anchor.Name = "Voz"
	anchor.Size = Vector3.one
	anchor.Transparency = 1
	anchor.Anchored = true
	anchor.CanCollide, anchor.CanQuery, anchor.CanTouch = false, false, false
	anchor.CFrame = root.CFrame
	anchor.Parent = folder
	CreatureView._views[root] = {
		id = root.Name,
		kind = kind,
		root = root,
		rig = Rig.new(kind, if type(seed) == "number" then seed else 1, folder :: Instance),
		shown = root.CFrame,
		velocity = Vector3.zero,
		loops = {},
		sensed = 0,
		duck = 0,
		skipped = 0,
		anchor = anchor,
	}
end

local function remove(root: Instance)
	local view: View? = CreatureView._views[root]
	if view then
		CreatureView._views[root] = nil
		for _, loop in view.loops do
			loop:stop(0.6)
		end
		view.rig:destroy()
		view.anchor:Destroy()
	end
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include

-- forro, porta e espaço à frente: poucas leituras por segundo, só para quem usa
local function sense(view: View)
	local map = Workspace:FindFirstChild("Expedicao")
	if not map then
		return
	end
	local at = view.shown.Position
	rayParams.FilterDescendantsInstances = { map }
	local roof = Workspace:Raycast(at + Vector3.new(0, 2, 0), Vector3.new(0, 40, 0), rayParams)
	view.ceiling = if roof then roof.Position.Y - at.Y else nil
	if view.kind == "plantonista" then
		local front = Workspace:Raycast(at + Vector3.new(0, 3.2, 0), view.shown.LookVector * 12, rayParams)
		view.ahead = if front then front.Distance else nil
	end
	local best, nearest = math.huge, nil :: Vector3?
	for _, door in CollectionService:GetTagged("Porta") do
		if door:IsA("Model") then
			local where = door:GetPivot().Position
			local distance = Vector3.new(where.X - at.X, 0, where.Z - at.Z).Magnitude
			if distance < best then
				best, nearest = distance, where
			end
		end
	end
	view.door = if nearest then nearest + Vector3.new(0, 3.2, 0) else nil
	view.duck = if Creatures[view.kind].height > 7 then math.clamp(1 - (best - 2.2) / 4, 0, 1) else 0
	if view.kind == "inquilino" then
		local id = view.root:GetAttribute("Data")
		local folder = if type(id) == "number" then Rooms.folder(id) else nil
		local size: any = folder and folder:GetAttribute("Size")
		view.half = if typeof(size) == "Vector3" then Vector3.new(size.X / 2, 0, size.Z / 2) else nil
	end
end

local function targetOf(view: View): Player?
	local id = view.root:GetAttribute("Target")
	return if type(id) == "number" and id ~= 0 then Players:GetPlayerByUserId(id) else nil
end

local function partOf(who: Player?, name: string): BasePart?
	local character = who and who.Character
	local part = character and character:FindFirstChild(name)
	return if part and part:IsA("BasePart") then part else nil
end

-- volume contínuo de cada assinatura sonora
local function voices(view: View, state: string, speed: number)
	local function loop(name: string, volume: number, pace: number?)
		local handle = view.loops[name]
		if volume <= 0.01 then
			if handle then
				handle:stop(0.5)
				view.loops[name] = nil
			end
			return
		end
		if not handle then
			handle = C.Audio:loop(name, view.anchor, { volume = 0.01 })
			view.loops[name] = handle
		end
		handle:volume(volume, 0.25)
		if pace then
			handle:speed(pace)
		end
	end
	if view.kind == "plantonista" then
		loop("plantonista_rodinha_loop", math.clamp(speed / 6, 0, 1), 0.75 + math.clamp(speed / 16, 0, 0.6))
	elseif view.kind == "observado" then
		loop(
			"observado_zumbido_loop",
			if state == "hidden" or state == "burned" then 0 elseif state == "closer" or state == "rush" then 1 else 0.55
		)
	elseif view.kind == "arquivista" then
		loop("arquivista_folheia_loop", if state == "sort" then 0.9 elseif state == "hidden" then 0.25 else 0)
	elseif view.kind == "acompanhante" then
		loop("acompanhante_cantiga_loop", if state == "lead" then 0.7 elseif state == "hold" then 0.35 else 0)
	end
end

function CreatureView:_update(view: View, dt: number, camera: CFrame, now: number)
	local root = view.root
	local goal = root.CFrame
	local distance = (goal.Position - camera.Position).Magnitude
	if distance > DRAW then
		view.shown = goal
		voices(view, "hidden", 0)
		return
	end
	view.skipped += dt
	if distance > FAR and view.skipped < 1 / 28 then
		return
	end
	dt = math.min(view.skipped, 0.1)
	view.skipped = 0

	local before = view.shown
	if (goal.Position - before.Position).Magnitude > SNAP then
		view.shown, view.velocity = goal, Vector3.zero
	else
		view.shown = before:Lerp(goal, 1 - math.exp(-FOLLOW * dt))
		local measured = (view.shown.Position - before.Position) / math.max(dt, 1e-3)
		view.velocity = view.velocity:Lerp(measured, 1 - math.exp(-9 * dt))
	end

	view.sensed -= dt
	if view.sensed <= 0 then
		view.sensed = SENSE
		sense(view)
	end

	local state = root:GetAttribute("State")
	local since = root:GetAttribute("StateAt")
	local who = targetOf(view)
	local head = partOf(who, "Head")
	local hold = partOf(who, "LeftHand") or partOf(who, "Left Arm")
	local input: any = {
		dt = dt,
		clock = os.clock(),
		root = view.shown,
		velocity = view.velocity,
		state = if type(state) == "string" then state else "idle",
		time = if type(since) == "number" then math.max(0, now - since) else 0,
		look = if head then head.Position else nil,
		hold = if hold then hold.Position else nil,
		ceiling = view.ceiling,
		duck = view.duck,
		ahead = view.ahead,
		half = view.half,
		door = view.door,
	}
	-- o Observado olha para quem o olha: aqui, você
	if view.kind == "observado" and not head then
		input.look = camera.Position
	end
	-- sem ninguém à vista, segue o som: quem estiver mais perto da câmera local serve de referência suave
	local visible = 1
	if view.kind == "acompanhante" then
		local mine = who == player or player:GetAttribute("HeldBy") == view.id
		if mine or (C.CaptureView.victimOf and C.CaptureView:victimOf(view.id)) then
			visible = 0
		end
	end
	local events = view.rig:step(input, visible)
	view.anchor.CFrame = view.shown * CFrame.new(0, Creatures[view.kind].height * 0.55, 0)
	for _, event in events do
		if event == "step" then
			local sound = STEP_SOUND[view.kind]
			if sound and visible > 0 then
				C.Audio:play(sound.name, view.shown.Position, { volume = sound.volume, speed = sound.speed })
			end
		elseif EVENT_SOUND[event] and distance < 70 then
			C.Audio:play(EVENT_SOUND[event], view.anchor, { volume = 0.4 })
		end
	end
	voices(view, input.state, view.velocity.Magnitude)
end

function CreatureView:list(): { any }
	local out = {}
	for root, view in self._views :: { [Instance]: View } do
		local state = root:GetAttribute("State")
		table.insert(out, {
			id = view.id,
			kind = view.kind,
			position = view.shown.Position,
			state = if type(state) == "string" then state else "idle",
			model = view.rig.model,
		})
	end
	return out
end

function CreatureView:rig(id: string): any?
	for _, view in self._views :: { [Instance]: View } do
		if view.id == id then
			return view.rig
		end
	end
	return nil
end

function CreatureView:frame(id: string): CFrame?
	for _, view in self._views :: { [Instance]: View } do
		if view.id == id then
			return view.shown
		end
	end
	return nil
end

function CreatureView:render(dt: number)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local now = Workspace:GetServerTimeNow()
	for root, view in table.clone(self._views) :: { [Instance]: View } do
		if root.Parent then
			self:_update(view, dt, camera.CFrame, now)
		else
			remove(root)
		end
	end
end

function CreatureView:start()
	C.State.Changed:Connect(function(key: string)
		if key == "phase" and C.State.phase == "deploying" then
			Rig.preload()
		end
	end)
	CollectionService:GetInstanceAddedSignal("Criatura"):Connect(add)
	CollectionService:GetInstanceRemovedSignal("Criatura"):Connect(remove)
	for _, root in CollectionService:GetTagged("Criatura") do
		add(root)
	end
end

return CreatureView
