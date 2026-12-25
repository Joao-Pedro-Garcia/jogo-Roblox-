--!strict
--[[
	Viewmodel — as suas mãos. Dois braços articulados, o objeto de verdade na mão e a luz que sai dele.
	Nenhuma animação gravada: poses (Body/Poses) + molas (Body/Spring) + a cena da mão (Body/HoldScene), somadas por Body/Arms.
	Tudo é redesenhado a partir da câmera já com os efeitos, num BulkMoveTo só.
]]
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Creatures = require(Shared.Config.Creatures)
local ItemModels = require(Shared.Models.ItemModels)
local Progress = require(Shared.Config.Progress)
local Client = script.Parent.Parent
local C = require(Client.Registry)
local Arms = require(Client.Body.Arms)
local HandRig = require(Client.Body.HandRig)
local HoldScene = require(Client.Body.HoldScene)
local LampLight = require(Client.Body.LampLight)
local Poses = require(Client.Body.Poses)
local Spring = require(Client.Body.Spring)

local player = Players.LocalPlayer

type ItemPart = { part: BasePart, rel: CFrame, live: string?, pivot: Vector3, color: Color3, material: Enum.Material }
type Held = {
	id: string,
	uid: string,
	model: Model,
	parts: { ItemPart },
	lens: BasePart?,
	light: string?,
	arms: Arms.Item,
}

local SWAY_LIMIT = 0.09 -- studs que a mão fica para trás ao virar
local SWAY_GAIN = 0.022
local SWAY_TURN = 60 -- graus por stud de atraso
local BOB_AT = Vector3.new(0.018, 0.022, 0)
local BREATH_AT = 0.006
local WALL_REACH = 2.5 -- distância da parede em que os braços começam a recolher
local STOW_DONE = 0.82 -- fora da tela o bastante para trocar o objeto sem ninguém ver
local NEEDLE_REST, NEEDLE_SWEEP = 62, 124 -- graus: esquerda (cheio) → direita (falta tudo)
local NEEDLE_LEAN = 14 -- graus que ele puxa na direção de quem está perto
local ROD_SWING, ROD_HZ = 26, 1.05
local LOCAL_FIRST: { [string]: boolean } = { toggle = true, talk = true, show = true } -- resposta imediata, sem esperar o servidor
local REPEAT_GAP = 0.7 -- o pedido do servidor que confirma um movimento já tocado aqui não toca de novo
local HIDE_EXTRA = 0.5 -- depois de jogar/colocar, segundos até o objeto reaparecer se o servidor negou
local PULL_FULL = Creatures.acompanhante.params.pullMax
local SKIN_DEFAULT = Color3.fromRGB(196, 150, 120)
local PALE_LOOK: HandRig.Look = {
	skin = Color3.fromRGB(203, 202, 193),
	nail = Color3.fromRGB(126, 117, 102),
	sleeve = Color3.fromRGB(56, 50, 44),
	cuff = Color3.fromRGB(46, 41, 36),
}

local Viewmodel: any = {
	_hidden = {} :: { [string]: boolean },
	_visible = true,
	_held = nil :: Held?,
	_wanted = "", -- uid do objeto que deveria estar na mão
	_track = nil :: { name: string, track: Poses.Track, at: number }?,
	_lastPlayed = "",
	_lastPlayedAt = -math.huge,
	_itemHiddenUntil = 0,
	_hold = nil :: { at: number, grip: number, releasing: number?, touched: boolean }?,
	_grip = Spring.new(0, 0.7, 1),
	_stow = Spring.new(1, 2.4, 0.86),
	_at = Spring.new(Vector3.zero, 2.6, 0.8),
	_turn = Spring.new(Vector3.zero, 2.6, 0.8),
	_sway = Spring.new(Vector3.zero, 3.4, 0.62),
	_needle = Spring.new(0, 1.7, 0.34), -- ponteiro nervoso: passa do ponto e volta
	_lastLook = nil :: CFrame?,
	_breath = 0,
	_rod = 0,
	_parts = {} :: { BasePart },
	_cframes = {} :: { CFrame },
	_smoothed = CFrame.identity,
}

local function uniformColor(): Color3
	local cosmetic = Progress.Cosmetics[player:GetAttribute("Uniform") or "uni_padrao"] or Progress.Cosmetics.uni_padrao
	return Color3.fromRGB(cosmetic.color[1], cosmetic.color[2], cosmetic.color[3])
end

local function skinColor(): Color3
	local character = player.Character
	if character then
		local colors = character:FindFirstChildOfClass("BodyColors")
		if colors then
			return colors.RightArmColor3
		end
		local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
		if hand and hand:IsA("BasePart") then
			return hand.Color
		end
	end
	return SKIN_DEFAULT
end

function Viewmodel:setHidden(reason: string, hidden: boolean)
	self._hidden[reason] = if hidden then true else nil
end

function Viewmodel:play(animation: string)
	local held = self._held
	local name = Poses.resolve(animation, if held then held.id else nil)
	self._track = { name = name, track = Poses.Tracks[name], at = os.clock() }
	self._lastPlayed = name
	self._lastPlayedAt = os.clock()
end

-- Clique local: só os movimentos que não dependem da resposta do servidor
function Viewmodel:anticipate()
	local held = self._held
	if held and LOCAL_FIRST[Poses.resolve("use", held.id)] then
		self:play("use")
	end
end

function Viewmodel:holdHand(active: boolean, grip: number?)
	local hold = self._hold
	if active then
		if not hold or hold.releasing then
			self._hold = { at = os.clock(), grip = grip or 0, releasing = nil, touched = false }
		elseif grip then
			hold.grip = math.clamp(grip, 0, 1)
		end
	elseif hold and not hold.releasing then
		hold.releasing = os.clock()
	end
end

function Viewmodel:holding(): boolean
	return self._hold ~= nil and self._hold.releasing == nil
end

-- ===== objeto na mão =====
function Viewmodel:_drop()
	local held = self._held
	if held then
		held.model:Destroy()
		self._held = nil
	end
end

function Viewmodel:_mount(id: string, uid: string)
	self:_drop()
	if not ItemModels.has(id) then
		return
	end
	local model = ItemModels.build(id, CFrame.identity)
	CollectionService:RemoveTag(model, "Mecanismo") -- aqui quem move as peças é este módulo
	local size = ItemModels.size(id)
	local two = model:GetAttribute("TwoHands") == true
	local scale = Poses.scaleFor(size, two)
	if scale < 1 then
		model:ScaleTo(scale)
	end
	local grip = (model:GetAttribute("GripOffset") :: CFrame?) or CFrame.identity
	grip = grip.Rotation + grip.Position * scale
	local pivot = model:GetPivot()
	local parts: { ItemPart } = {}
	local lens: BasePart? = nil
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = false
			local name = part.Name
			local live = if name == "Ponteiro" or name == "Haste" or name == "Peso" or name == "Luz" then name else nil
			if name == "Lente" or name == "Chama" then
				lens = part
			end
			table.insert(parts, {
				part = part,
				rel = grip * pivot:ToObjectSpace(part.CFrame),
				live = live,
				pivot = ((part:GetAttribute("Pivot") :: Vector3?) or Vector3.zero) * scale,
				color = part.Color,
				material = part.Material,
			})
		elseif part:IsA("ProximityPrompt") or part:IsA("ClickDetector") then
			part:Destroy()
		end
	end
	local style = Poses.styleOf(id, size, two)
	self._held = {
		id = id,
		uid = uid,
		model = model,
		parts = parts,
		lens = lens,
		light = model:GetAttribute("LightKind"),
		arms = {
			style = style,
			radius = Poses.radiusOf(id, style, size) * scale,
			base = grip.Position,
			rest = Poses.RestFor[id] or Poses.Rest[style],
		},
	}
	model.Parent = self._root
	self._itemHiddenUntil = 0
end

function Viewmodel:_syncHand()
	local stack = C.State:hand()
	local uid = if stack then stack.uid else ""
	if uid ~= self._wanted then
		self._wanted = uid
		if self._held or uid ~= "" then
			self._stow.target = 1
		end
	end
end

-- Troca o objeto quando os braços estão fora da tela
function Viewmodel:_settleHand()
	local held = self._held
	local current = if held then held.uid else ""
	if current ~= self._wanted then
		if self._stow.position >= STOW_DONE or not held then
			local stack = C.State:hand()
			if stack and stack.uid == self._wanted then
				self:_mount(stack.id, stack.uid)
				if not self._held then
					self._wanted = "" -- objeto sem modelo: mãos vazias em vez de travar a troca
				end
			else
				self:_drop()
			end
			self._track = nil
			self._stow:snap(1)
			self._stow.target = 0
		end
	else
		self._stow.target = 0
	end
end

-- ===== ciclo =====
function Viewmodel:init()
	local root = Instance.new("Model")
	root.Name = "MaosPrimeiraPessoa"
	self._root = root
	local sleeve = uniformColor()
	local skin = skinColor()
	local look: HandRig.Look = {
		skin = skin,
		nail = skin:Lerp(Color3.fromRGB(240, 214, 200), 0.45),
		sleeve = sleeve,
		cuff = sleeve:Lerp(Color3.new(0, 0, 0), 0.28),
	}
	self._right = HandRig.new(HandRig.Human, look, false, root)
	self._left = HandRig.new(HandRig.Human, {
		skin = look.skin,
		nail = look.nail,
		sleeve = look.sleeve,
		cuff = look.cuff,
		watch = true,
	}, true, root)
	self._lamp = LampLight.new(root, true)
end

function Viewmodel:_recolor()
	local skin, sleeve = skinColor(), uniformColor()
	self._right:recolor(skin, sleeve)
	self._left:recolor(skin, sleeve)
end

function Viewmodel:start()
	self._root.Parent = Workspace.CurrentCamera
	Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		self._root.Parent = Workspace.CurrentCamera
	end)
	C.State.Changed:Connect(function(key: string)
		if key == "hand" or key == "inventory" then
			self:_syncHand()
		end
	end)
	self:_syncHand()
	player:GetAttributeChangedSignal("Uniform"):Connect(function()
		self:_recolor()
	end)
	local function onCharacter(character: Model)
		self:_recolor()
		-- a aparência chega depois do corpo
		task.delay(1.5, function()
			if player.Character == character then
				self:_recolor()
			end
		end)
	end
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		onCharacter(player.Character)
	end
	player:GetAttributeChangedSignal("UseAnimAt"):Connect(function()
		local animation = player:GetAttribute("UseAnim")
		if type(animation) ~= "string" or animation == "" then
			return
		end
		local name = Poses.resolve(animation, if self._held then self._held.id else nil)
		if name == self._lastPlayed and os.clock() - self._lastPlayedAt < REPEAT_GAP then
			return
		end
		self:play(animation)
	end)
	-- a cena da mão nasce do estado do servidor: vale mesmo se a criatura ainda não estiver visível aqui
	local function followHeld()
		local by = player:GetAttribute("HeldBy")
		self:holdHand(type(by) == "string" and by ~= "")
	end
	player:GetAttributeChangedSignal("HeldBy"):Connect(followHeld)
	player:GetAttributeChangedSignal("PullStrength"):Connect(function()
		if self:holding() then
			self:holdHand(true, (player:GetAttribute("PullStrength") or 0) / PULL_FULL)
		end
	end)
	followHeld()
end

function Viewmodel:_shouldShow(): boolean
	if next(self._hidden) or C.CameraFx:active() then
		return false
	end
	if player:GetAttribute("Hidden") == true or C.State:status() ~= "active" then
		return false
	end
	local character = player.Character
	return character ~= nil and character:FindFirstChild("Head") ~= nil
end

function Viewmodel:_setVisible(visible: boolean)
	if self._visible == visible then
		return
	end
	self._visible = visible
	-- fora do mundo em vez de transparente: SurfaceGui dos objetos não obedece a LocalTransparencyModifier
	self._root.Parent = if visible then Workspace.CurrentCamera else nil
	if visible then
		self._stow:snap(1)
		self._stow.target = 0
	end
end

-- Parede na frente: recolhe os braços. Devolve 0..1.
function Viewmodel:_wall(camera: Camera): number
	local params = self._rayParams
	if not params then
		params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		self._rayParams = params
	end
	local ignore: { Instance } = { camera }
	if player.Character then
		table.insert(ignore, player.Character)
	end
	params.FilterDescendantsInstances = ignore
	local hit = Workspace:Raycast(camera.CFrame.Position, camera.CFrame.LookVector * WALL_REACH, params)
	return if hit then math.clamp(1 - hit.Distance / WALL_REACH, 0, 1) else 0
end

function Viewmodel:_body(dt: number, camera: Camera, held: Held?): (Vector3, Vector3)
	local move: any = C.Movement
	local at, turn = Vector3.zero, Vector3.zero
	local function add(rest: Poses.Rest, weight: number)
		at += rest.at * weight
		turn += rest.turn * weight
	end
	local running = move.stance == "run" and move.moving
	if running and not self._track then
		add(Poses.Body.run, 1)
	end
	add(Poses.Body.crouch, move.crouch)
	if held then
		local on = Poses.Body["on_" .. held.id]
		if on and player:GetAttribute("HandOn") == true then
			add(on, 1)
		end
		add(Poses.Body.wall, self:_wall(camera))
	end
	self._at.target = at
	self._turn.target = turn
	return self._at:step(dt), self._turn:step(dt)
end

-- Ponteiro, haste do metrônomo e luz do rádio
function Viewmodel:_live(entry: ItemPart, dt: number, now: number): CFrame
	local rel = entry.rel
	local on = player:GetAttribute("HandOn") == true
	if entry.live == "Ponteiro" then
		local value = if on then tonumber(player:GetAttribute("NeedleValue")) or 0 else 0
		local lean = 0
		local direction = player:GetAttribute("NeedleDir")
		if on and typeof(direction) == "Vector3" and direction.Magnitude > 0.01 then
			lean = Workspace.CurrentCamera.CFrame.RightVector:Dot(direction.Unit) * NEEDLE_LEAN
		end
		self._needle.target = math.clamp(value, 0, 1) * NEEDLE_SWEEP + lean + (if on then math.noise(now * 5, 3) * (2 + value * 7) else 0)
		-- o mostrador está de frente para a pessoa: sentido horário para ela é negativo no eixo da peça
		local angle = math.rad(NEEDLE_REST - self._needle:step(dt))
		return rel * CFrame.new(entry.pivot) * CFrame.Angles(0, 0, -angle) * CFrame.new(-entry.pivot)
	elseif entry.live == "Haste" or entry.live == "Peso" then
		local angle = if on then math.sin(self._rod) * ROD_SWING else 0
		return rel * CFrame.new(entry.pivot) * CFrame.Angles(0, 0, math.rad(angle)) * CFrame.new(-entry.pivot)
	elseif entry.live == "Luz" then
		-- piloto do rádio: aceso ligado, forte transmitindo
		local talking = self._track ~= nil and self._track.name == "talk"
		entry.part.Material = if on or talking then Enum.Material.Neon else entry.material
		entry.part.Color = if talking then Color3.fromRGB(255, 92, 60) elseif on then Color3.fromRGB(176, 44, 30) else entry.color
	end
	return rel
end

function Viewmodel:_holdFrame(now: number, dt: number): HoldScene.Frame?
	local hold = self._hold
	if not hold then
		return nil
	end
	local since = now - hold.at
	local releasing = if hold.releasing then now - hold.releasing else nil
	if releasing and releasing > HoldScene.RELEASE then
		self._hold = nil
		self._grip:snap(0)
		if self._pale then
			self._pale:destroy()
			self._pale = nil
		end
		return nil
	end
	if not self._pale then
		self._pale = HandRig.new(HandRig.Pale, PALE_LOOK, false, self._root)
	end
	if not hold.touched and since >= HoldScene.TOUCH and not releasing then
		hold.touched = true
		C.CameraFx:shake(0.12, 0.5)
	end
	self._grip.target = hold.grip
	return HoldScene.at(since, self._grip:step(dt), releasing)
end

function Viewmodel:render(dt: number)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local show = self:_shouldShow()
	self:_setVisible(show)
	local now = os.clock()
	self:_settleHand()
	local held: Held? = self._held
	if not show then
		self._lamp:update(dt, nil)
		self._lastLook = nil
		self._stow:step(dt)
		return
	end

	-- inércia: as mãos chegam depois do olhar
	local look = camera.CFrame
	local last = self._lastLook or look
	self._lastLook = look
	if dt > 0 then
		local relative = last:ToObjectSpace(look)
		local pitch, yaw = relative:ToOrientation()
		self._sway.target = Vector3.new(
			math.clamp(yaw / dt * SWAY_GAIN, -SWAY_LIMIT, SWAY_LIMIT),
			math.clamp(-pitch / dt * SWAY_GAIN, -SWAY_LIMIT, SWAY_LIMIT),
			0
		)
	end
	local sway = self._sway:step(dt)
	local fx: any = C.CameraFx
	local move: any = C.Movement
	local scale = 0.35 + 0.65 * C.State.settings.headBob -- as mãos sempre vivem um pouco
	local gait = fx.gait * scale
	self._breath = (self._breath + dt * (0.23 + 0.4 * (1 - move.stamina))) % 1
	self._rod += dt * ROD_HZ * 2 * math.pi
	local breath = math.sin(self._breath * 2 * math.pi) * BREATH_AT * (1 + 2.5 * (1 - move.stamina))
	local bob = Vector3.new(math.cos(fx.phase + 0.5) * BOB_AT.X, math.sin(fx.phase * 2 + 0.6) * BOB_AT.Y, 0) * gait
	local at, turn = self:_body(dt, camera, held)

	local sample: Poses.Sample? = nil
	local playing = self._track
	if playing then
		local t = now - playing.at
		if playing.track.hideAt and t >= playing.track.hideAt and self._itemHiddenUntil < playing.at then
			self._itemHiddenUntil = playing.at + playing.track.seconds + HIDE_EXTRA
		end
		if t >= playing.track.seconds then
			self._track = nil
		else
			sample = Poses.sample(playing.track, t)
		end
	end
	local hold = self:_holdFrame(now, dt)
	local tremble = Vector3.zero
	if hold and hold.squeeze > 0 then
		tremble = Vector3.new(math.noise(now * 17, 1), math.noise(now * 19, 5), math.noise(now * 15, 9)) * 0.022 * hold.squeeze
	end

	local pose = Arms.compose({
		item = if held then held.arms else nil,
		at = at + sway + bob + Vector3.new(0, breath, 0),
		turn = turn + Vector3.new(sway.Y * SWAY_TURN, sway.X * SWAY_TURN, bob.X * 40),
		leftAt = Vector3.new(
			-sway.X + math.cos(fx.phase + 0.5) * BOB_AT.X * gait,
			sway.Y - math.sin(fx.phase * 2 + 0.2) * BOB_AT.Y * gait + breath,
			0
		),
		stow = self._stow:step(dt),
		sample = sample,
		hold = hold,
		tremble = tremble,
	})

	local parts, cframes = self._parts, self._cframes
	table.clear(parts)
	table.clear(cframes)
	self._right:solve(look, pose.right, parts, cframes)
	self._left:solve(look, pose.left, parts, cframes)
	if pose.pale and self._pale then
		self._pale:solve(look, pose.pale, parts, cframes)
	end
	local lensAt: CFrame? = nil
	local hideItem = now < self._itemHiddenUntil
	if held then
		local frame = look * pose.frame
		if hideItem ~= held.model:GetAttribute("Oculto") then
			held.model:SetAttribute("Oculto", hideItem)
			held.model.Parent = if hideItem then nil else self._root
		end
		for _, entry in held.parts do
			local cf = frame * (if entry.live then self:_live(entry, dt, now) else entry.rel)
			table.insert(parts, entry.part)
			table.insert(cframes, cf)
			if entry.part == held.lens then
				lensAt = cf
			end
		end
	end
	Workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)

	local lit = held ~= nil and held.light ~= nil and not hideItem and player:GetAttribute("HandOn") == true
	self._lamp:update(
		dt,
		if lit and held
			then {
				kind = held.light :: string,
				eye = look,
				lens = lensAt or look,
				lensPart = held.lens,
				battery = tonumber(player:GetAttribute("Battery")) or 1,
				lamp = player:GetAttribute("Lamp"),
				quality = C.State.settings.quality,
			}
			else nil
	)
end

return Viewmodel
