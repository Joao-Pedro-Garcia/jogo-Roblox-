--!strict
--[[
	Crew3D — os colegas vistos de fora: o que têm na mão, se a lanterna está acesa, o colete, o agachar e o crachá com o nome.
	Tudo lido dos atributos que o servidor publica (Hand, HandOn, Battery, Uniform, Patch, Stance, NameMask, Status).
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ItemModels = require(Shared.Models.ItemModels)
local Progress = require(Shared.Config.Progress)
local Trove = require(Shared.Util.Trove)
local Client = script.Parent.Parent
local C = require(Client.Registry)
local LampLight = require(Client.Body.LampLight)
local NameMask = require(Client.Body.NameMask)
local Quality = require(Client.Senses.Quality)
local Theme = require(Client.UI.Theme)

local localPlayer = Players.LocalPlayer
local TAG_RANGE = 34
local LAMP_RANGE = 130

type Mate = {
	player: Player,
	trove: any,
	body: any,
	character: Model?,
	item: Model?,
	itemId: string,
	grip: CFrame,
	lamp: any?,
	tag: BillboardGui?,
	label: TextLabel?,
	vest: { BasePart },
	crouch: number,
	raise: number,
}
local Crew3D: any = { _mates = {} :: { [Player]: Mate } }

local function text(who: Player, name: string): string
	local value = who:GetAttribute(name)
	return if type(value) == "string" then value else ""
end
local function number(who: Player, name: string): number
	local value = who:GetAttribute(name)
	return if type(value) == "number" then value else 0
end

local function piece(
	parent: Instance,
	name: string,
	size: Vector3,
	to: BasePart,
	offset: CFrame,
	material: Enum.Material,
	color: Color3
): BasePart
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Material = material
	part.Color = color
	part.CanCollide, part.CanQuery, part.CanTouch = false, false, false
	part.Massless = true
	part.CFrame = to.CFrame * offset
	local weld = Instance.new("Weld")
	weld.Part0, weld.Part1 = to, part
	weld.C0 = offset
	weld.Parent = part
	part.Parent = parent
	return part
end

-- colete da Curadoria: placas sobre o tronco de qualquer avatar, com faixa clara para achar o amigo no escuro
local function dress(mate: Mate)
	for _, part in mate.vest do
		part:Destroy()
	end
	table.clear(mate.vest)
	local character = mate.character
	local torso = character and (character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso"))
	if not character or not torso or not torso:IsA("BasePart") then
		return
	end
	local uniform = Progress.Cosmetics[text(mate.player, "Uniform")] or Progress.Cosmetics.uni_padrao
	local color = Color3.fromRGB(uniform.color[1], uniform.color[2], uniform.color[3])
	local size = torso.Size
	local function add(name: string, s: Vector3, offset: CFrame, material: Enum.Material, tone: Color3)
		table.insert(mate.vest, piece(character, name, s, torso, offset, material, tone))
	end
	local deep = size.Z / 2 + 0.05
	for _, side in { -1, 1 } do
		add(
			"Colete",
			Vector3.new(size.X * 0.44, size.Y * 0.9, 0.12),
			CFrame.new(side * size.X * 0.25, 0, -deep),
			Enum.Material.Fabric,
			color
		)
	end
	add("Colete", Vector3.new(size.X * 0.96, size.Y * 0.94, 0.12), CFrame.new(0, 0, deep), Enum.Material.Fabric, color)
	add(
		"Faixa",
		Vector3.new(size.X * 0.98, 0.18, 0.05),
		CFrame.new(0, 0.12, deep + 0.07),
		Enum.Material.SmoothPlastic,
		Color3.fromRGB(216, 208, 178)
	)
	add(
		"Bolso",
		Vector3.new(size.X * 0.3, 0.42, 0.1),
		CFrame.new(size.X * 0.25, -size.Y * 0.2, -deep - 0.08),
		Enum.Material.Fabric,
		color:Lerp(Color3.new(), 0.18)
	)
	add(
		"Cracha",
		Vector3.new(0.34, 0.46, 0.03),
		CFrame.new(-size.X * 0.25, 0.1, -deep - 0.08),
		Enum.Material.SmoothPlastic,
		Color3.fromRGB(226, 218, 194)
	)
	local patch = Progress.Cosmetics[text(mate.player, "Patch")]
	if patch and patch.id ~= "patch_nenhum" then
		add(
			"Emblema",
			Vector3.new(0.5, 0.5, 0.05),
			CFrame.new(0, 0.55, deep + 0.08),
			Enum.Material.Fabric,
			Color3.fromRGB(patch.color[1], patch.color[2], patch.color[3])
		)
	end
end

local function dropItem(mate: Mate)
	if mate.item then
		mate.item:Destroy()
		mate.item = nil
	end
	if mate.lamp then
		mate.lamp:destroy()
		mate.lamp = nil
	end
	mate.itemId = ""
end

local function holdItem(mate: Mate)
	local id = text(mate.player, "Hand")
	if id == mate.itemId and (mate.item or id == "") then
		return
	end
	dropItem(mate)
	local character = mate.character
	if id == "" or not character or not ItemModels.has(id) then
		return
	end
	mate.itemId = id
	local model = ItemModels.build(id, CFrame.new(0, -400, 0), { simplified = true })
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide, part.CanQuery, part.CanTouch = false, false, false
		end
	end
	local grip = model:GetAttribute("GripOffset")
	mate.grip = if typeof(grip) == "CFrame" then grip else CFrame.new()
	model.Parent = Workspace.CurrentCamera
	mate.item = model
	if model:GetAttribute("LightKind") then
		mate.lamp = LampLight.new(model, false)
	end
end

local function nameplate(mate: Mate)
	if mate.tag then
		mate.tag:Destroy()
		mate.tag = nil
	end
	local head = mate.character and mate.character:FindFirstChild("Head")
	if not head then
		return
	end
	local tag = Instance.new("BillboardGui")
	tag.Name = "Cracha"
	tag.ResetOnSpawn = false -- o crachá é do colega: não some quando EU renasço
	tag.Adornee = head :: BasePart
	tag.Size = UDim2.fromOffset(170, 26)
	tag.StudsOffsetWorldSpace = Vector3.new(0, 1.7, 0)
	tag.MaxDistance = TAG_RANGE
	tag.LightInfluence = 0.75 -- no breu, o nome também some
	tag.AlwaysOnTop = false
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Theme.Font.type
	label.TextSize = 18
	label.TextColor3 = Theme.Color.paperLight
	label.TextStrokeTransparency = 0.7
	label.Parent = tag
	tag.Parent = localPlayer:WaitForChild("PlayerGui")
	mate.tag, mate.label = tag, label
end

local function rename(mate: Mate)
	if mate.label then
		mate.label.Text = NameMask.apply(mate.player.DisplayName, number(mate.player, "NameMask"))
	end
end

function Crew3D:_character(mate: Mate, character: Model?)
	mate.body:clean()
	dropItem(mate)
	table.clear(mate.vest)
	mate.character = character
	if not character then
		return
	end
	mate.body:spawn(function()
		character:WaitForChild("HumanoidRootPart", 10)
		character:WaitForChild("Head", 10)
		if mate.character ~= character then
			return
		end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		end
		dress(mate)
		if mate.player ~= localPlayer then
			nameplate(mate)
			rename(mate)
			holdItem(mate)
		end
	end)
end

function Crew3D:_add(who: Player)
	if self._mates[who] then
		return
	end
	local trove = Trove.new()
	local mate: Mate = {
		player = who,
		trove = trove,
		body = trove:extend(),
		itemId = "",
		grip = CFrame.new(),
		vest = {},
		crouch = 0,
		raise = 0,
	}
	self._mates[who] = mate
	trove:connect(who.CharacterAdded, function(character: Model)
		self:_character(mate, character)
	end)
	trove:connect(who.CharacterRemoving, function()
		self:_character(mate, nil)
	end)
	if who ~= localPlayer then
		trove:connect(who:GetAttributeChangedSignal("Hand"), function()
			holdItem(mate)
		end)
		trove:connect(who:GetAttributeChangedSignal("NameMask"), function()
			rename(mate)
		end)
	end
	for _, name in { "Uniform", "Patch" } do
		trove:connect(who:GetAttributeChangedSignal(name), function()
			dress(mate)
		end)
	end
	if who.Character then
		self:_character(mate, who.Character)
	end
end

function Crew3D:_remove(who: Player)
	local mate = self._mates[who]
	if mate then
		self._mates[who] = nil
		self:_character(mate, nil)
		if mate.tag then
			mate.tag:Destroy()
		end
		mate.trove:clean()
	end
end

-- mão direita do colega: braço erguido quando há algo nela
local function handFrame(character: Model): CFrame?
	local hand = character:FindFirstChild("RightHand")
	if hand and hand:IsA("BasePart") then
		return hand.CFrame * CFrame.new(0, -0.15, -0.1) * CFrame.Angles(math.rad(-90), 0, 0)
	end
	local arm = character:FindFirstChild("Right Arm")
	return if arm and arm:IsA("BasePart") then arm.CFrame * CFrame.new(0, -1, 0) * CFrame.Angles(math.rad(-90), 0, 0) else nil
end

local function motor(character: Model, part: string, name: string): Motor6D?
	local limb = character:FindFirstChild(part)
	local joint = limb and limb:FindFirstChild(name)
	return if joint and joint:IsA("Motor6D") then joint else nil
end

-- soma nossas poses por cima do que o Animate padrão fez neste quadro
local function pose(mate: Mate, dt: number)
	local character = mate.character
	if not character then
		return
	end
	local crouching = text(mate.player, "Stance") == "crouch"
	mate.crouch += ((if crouching then 1 else 0) - mate.crouch) * (1 - math.exp(-9 * dt))
	mate.raise += ((if mate.item then 1 else 0) - mate.raise) * (1 - math.exp(-8 * dt))
	if mate.crouch > 0.02 then
		local k = mate.crouch
		local root = motor(character, "LowerTorso", "Root")
		if root then
			root.Transform = CFrame.new(0, -0.95 * k, 0) * root.Transform
		end
		for _, side in { "Left", "Right" } do
			local hip, knee = motor(character, side .. "UpperLeg", side .. "Hip"), motor(character, side .. "LowerLeg", side .. "Knee")
			if hip and knee then
				hip.Transform *= CFrame.Angles(math.rad(62 * k), 0, 0)
				knee.Transform *= CFrame.Angles(math.rad(-96 * k), 0, 0)
			end
		end
		local waist = motor(character, "UpperTorso", "Waist")
		if waist then
			waist.Transform *= CFrame.Angles(math.rad(-22 * k), 0, 0)
		end
	end
	if mate.raise > 0.02 then
		local shoulder = motor(character, "RightUpperArm", "RightShoulder") or motor(character, "Torso", "Right Shoulder")
		local elbow = motor(character, "RightLowerArm", "RightElbow")
		if shoulder then
			shoulder.Transform = shoulder.Transform:Lerp(CFrame.Angles(math.rad(48), 0, 0), mate.raise)
		end
		if elbow then
			elbow.Transform = elbow.Transform:Lerp(CFrame.Angles(math.rad(40), 0, 0), mate.raise)
		end
	end
end

function Crew3D:render(dt: number)
	local camera = Workspace.CurrentCamera
	for who, mate in self._mates :: { [Player]: Mate } do
		if who == localPlayer then
			continue
		end
		local character = mate.character
		local status = text(who, "Status")
		local shown = character ~= nil and status ~= "captured" and who:GetAttribute("Hidden") ~= true
		if mate.tag then
			mate.tag.Enabled = shown and not C.CameraFx:active()
		end
		local item = mate.item
		if item and character then
			local hand = handFrame(character)
			if hand and shown then
				item:PivotTo(hand * mate.grip)
			else
				item:PivotTo(CFrame.new(0, -400, 0))
			end
			if mate.lamp then
				local head = character:FindFirstChild("Head") :: BasePart?
				local on = who:GetAttribute("HandOn") == true and shown
				local near = head and (head.Position - camera.CFrame.Position).Magnitude < LAMP_RANGE
				if on and near and head and hand then
					local kind = item:GetAttribute("LightKind")
					mate.lamp:update(dt, {
						kind = if type(kind) == "string" then kind else "beam",
						eye = head.CFrame,
						lens = hand * CFrame.new(0, 0, -0.6),
						lensPart = nil,
						battery = number(who, "Battery"),
						lamp = text(who, "Lamp"),
						quality = Quality.level(),
					})
				else
					mate.lamp:update(dt, nil)
				end
			end
		end
	end
end

function Crew3D:start()
	Players.PlayerAdded:Connect(function(who: Player)
		self:_add(who)
	end)
	Players.PlayerRemoving:Connect(function(who: Player)
		self:_remove(who)
	end)
	for _, who in Players:GetPlayers() do
		self:_add(who)
	end
	-- depois do Animator do personagem e antes da física: é a janela em que Transform pode ser somado
	RunService.PreSimulation:Connect(function(dt: number)
		for who, mate in self._mates :: { [Player]: Mate } do
			if who ~= localPlayer then
				pose(mate, dt)
			end
		end
	end)
end

return Crew3D
