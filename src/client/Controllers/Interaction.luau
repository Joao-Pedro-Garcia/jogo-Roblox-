--!strict
--[[
	Interaction — a etiqueta de "E para fazer algo". O ProximityPrompt é do motor (Style Custom); aqui só se desenha:
	fita de papel datilografada presa ao objeto, com a tecla num carimbo e um fio de tinta que corre enquanto se segura.
	No celular a etiqueta inteira é o botão.
]]
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Trove = require(Shared.Util.Trove)
local Client = script.Parent.Parent
local C = require(Client.Registry)
local Components = require(Client.UI.Components)
local Theme = require(Client.UI.Theme)

local player = Players.LocalPlayer
local create, Color = Components.create, Theme.Color

type Label = { gui: BillboardGui, trove: any, ink: Frame, prompt: ProximityPrompt, from: number?, seconds: number, paper: Frame }
-- `_near` = tudo que o motor diz estar ao alcance, mesmo sem etiqueta agora (mão vazia, cena em curso)
local Interaction: any = {
	_labels = {} :: { [ProximityPrompt]: Label },
	_near = {} :: { [ProximityPrompt]: Enum.ProximityPromptInputType },
	_scene = false,
}

local function adornee(prompt: ProximityPrompt): Instance?
	local parent = prompt.Parent
	if parent and parent:IsA("Model") then
		return parent.PrimaryPart or parent:FindFirstChildWhichIsA("BasePart", true)
	end
	return parent
end

function Interaction:_show(prompt: ProximityPrompt, inputType: Enum.ProximityPromptInputType)
	self:_hide(prompt)
	local target = adornee(prompt)
	if not target or C.CameraFx:active() or (player.Character and prompt:IsDescendantOf(player.Character)) then
		return
	end
	if prompt:GetAttribute("NeedsHand") and not C.State:hand() then
		return
	end
	local touch = inputType == Enum.ProximityPromptInputType.Touch
	local secondary = prompt:GetAttribute("Secondary") == true
	local trove = Trove.new()
	local width, height = if touch then 236 else 216, if touch then 62 else 50
	local gui = create("BillboardGui", {
		Name = "Etiqueta",
		Adornee = target,
		Size = UDim2.fromOffset(width, height),
		-- a secundária fica embaixo da principal, nunca por cima
		SizeOffset = Vector2.new(0, if secondary then -0.62 else 0.55),
		AlwaysOnTop = true,
		LightInfluence = 0,
		Active = true,
		ClipsDescendants = false,
		ResetOnSpawn = false,
	})
	local paper = create("TextButton", {
		Name = "Papel",
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Color.paper,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		Rotation = if secondary then 0.8 else -0.9,
		Selectable = false,
		Parent = gui,
	})
	create("UIStroke", { Color = Color.kraftDark, Thickness = 1, Transparency = 0.35, Parent = paper })
	local key = C.Input:label(if secondary then "InteractSecondary" else "Interact")
	local badge = create("Frame", {
		BackgroundColor3 = if secondary then Color.green else Color.stamp,
		BorderSizePixel = 0,
		Position = UDim2.new(0, 6, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		Size = UDim2.fromOffset(if touch then 14 else 36, height - 14),
		Parent = paper,
	})
	if not touch then
		create("TextLabel", {
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Font = Theme.Font.title,
			Text = key,
			TextSize = 22,
			TextColor3 = Color.paperLight,
			Parent = badge,
		})
	end
	local left = if touch then 30 else 50
	local action = prompt.ActionText
	if prompt.HoldDuration > 0 then
		action = if prompt:GetAttribute("Sustain") then action .. "  (manter)" else action
	end
	create("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(left, 6),
		Size = UDim2.new(1, -left - 6, 0, 20),
		Font = Theme.Font.title,
		Text = action,
		TextSize = 18,
		TextColor3 = Color.ink,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = paper,
	})
	create("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(left, 25),
		Size = UDim2.new(1, -left - 6, 0, 18),
		Font = Theme.Font.type,
		Text = prompt.ObjectText,
		TextSize = 15,
		TextColor3 = Color.inkSoft,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = paper,
	})
	local ink = create("Frame", {
		Name = "Tinta",
		BackgroundColor3 = Color.stamp,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(0, 0, 0, 4),
		Parent = paper,
	})
	local label: Label = { gui = gui, trove = trove, ink = ink, prompt = prompt, seconds = 1, paper = paper }
	self._labels[prompt] = label
	trove:add(gui)

	trove:connect(prompt.PromptButtonHoldBegan, function()
		label.from = os.clock()
	end)
	trove:connect(prompt.PromptButtonHoldEnded, function()
		label.from = nil
		ink.Size = UDim2.new(0, 0, 0, 4)
	end)
	trove:connect(prompt.Triggered, function()
		paper.BackgroundColor3 = Color.paperDark
		C.Viewmodel:play("use")
		task.delay(0.14, function()
			paper.BackgroundColor3 = Color.paper
		end)
	end)
	-- só o dedo aperta a etiqueta. Com mouse ela é papel: o clique continua sendo do que está na mão
	paper.Active, paper.Interactable = touch, touch
	gui.Active = touch
	if touch then
		local pressing = false
		trove:connect(paper.InputBegan, function(input: InputObject)
			if
				(input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1)
				and input.UserInputState ~= Enum.UserInputState.Change
			then
				pressing = true
				prompt:InputHoldBegin()
			end
		end)
		trove:connect(paper.InputEnded, function(input: InputObject)
			if pressing and (input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1) then
				pressing = false
				prompt:InputHoldEnd()
			end
		end)
		trove:add(function()
			if pressing then
				prompt:InputHoldEnd()
			end
		end)
	end
	for _, name in { "ActionText", "ObjectText" } do
		trove:connect(prompt:GetPropertyChangedSignal(name), function()
			if self._labels[prompt] == label then
				self:_show(prompt, inputType)
			end
		end)
	end
	gui.Parent = player:WaitForChild("PlayerGui")
end

function Interaction:_hide(prompt: ProximityPrompt)
	local label = self._labels[prompt]
	if label then
		self._labels[prompt] = nil
		label.trove:clean()
	end
end

-- mudou a mão ou acabou a cena: refaz as etiquetas do que ainda está ao alcance
function Interaction:_review()
	for prompt, inputType in self._near :: { [ProximityPrompt]: Enum.ProximityPromptInputType } do
		if not self._labels[prompt] or prompt:GetAttribute("NeedsHand") then
			self:_show(prompt, inputType)
		end
	end
end

function Interaction:render(_dt: number)
	local scene = C.CameraFx:active()
	if scene ~= self._scene then
		self._scene = scene
		if not scene then
			self:_review()
		end
	end
	local busy = C.CameraFx:active() or C.Input:captured()
	for prompt, label in self._labels :: { [ProximityPrompt]: Label } do
		label.gui.Enabled = not busy
		if label.from then
			local own = player:GetAttribute("HoldTime")
			local seconds = if type(own) == "number" and own > 0 then own else prompt.HoldDuration
			local since = os.clock() - label.from
			local amount = if prompt:GetAttribute("Sustain") then 0.5 + 0.5 * math.sin(since * 4) else since / math.max(seconds, 0.05)
			label.ink.Size = UDim2.new(math.clamp(amount, 0, 1), 0, 0, 4)
		end
	end
end

-- "Dar objeto" fica no corpo de cada pessoa. No próprio corpo ele só atrapalharia, tapando a etiqueta do que está na frente.
local function muteOwn(character: Model)
	local function mute(item: Instance)
		if item:IsA("ProximityPrompt") then
			item.Enabled = false
			item:GetPropertyChangedSignal("Enabled"):Connect(function()
				if item.Enabled then
					item.Enabled = false
				end
			end)
		end
	end
	character.DescendantAdded:Connect(mute)
	for _, item in character:GetDescendants() do
		mute(item)
	end
end

function Interaction:start()
	player.CharacterAdded:Connect(muteOwn)
	if player.Character then
		muteOwn(player.Character)
	end
	ProximityPromptService.PromptShown:Connect(function(prompt: ProximityPrompt, inputType: Enum.ProximityPromptInputType)
		if prompt.Style == Enum.ProximityPromptStyle.Custom then
			self._near[prompt] = inputType
			self:_show(prompt, inputType)
		end
	end)
	C.State.Changed:Connect(function(key: string)
		if key == "hand" or key == "inventory" then
			self:_review()
		end
	end)
	ProximityPromptService.PromptHidden:Connect(function(prompt: ProximityPrompt)
		self._near[prompt] = nil
		self:_hide(prompt)
	end)
end

return Interaction
