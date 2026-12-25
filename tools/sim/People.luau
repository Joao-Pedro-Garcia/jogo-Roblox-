--!nocheck
-- Jogadores, personagem R15, Humanoid, ProximityPrompt, entrada, medidas de GUI e malha/imagem editável.
local roblox = require("@lune/roblox")
local Enum, Vector3, Vector2, CFrame = roblox.Enum, roblox.Vector3, roblox.Vector2, roblox.CFrame

return function(K, Values, options)
	local methods, getters = K.methods, K.getters

	-- ===== personagem R15 =====
	-- nome, tamanho, peça-mãe, junta, C0 (na mãe), C1 (na peça)
	local BODY = {
		{ "LowerTorso", { 2, 0.4, 1 }, "HumanoidRootPart", "Root", { 0, -1, 0 }, { 0, -0.2, 0 } },
		{ "UpperTorso", { 2, 1.6, 1 }, "LowerTorso", "Waist", { 0, 0.2, 0 }, { 0, -0.8, 0 } },
		{ "Head", { 1.2, 1.2, 1.2 }, "UpperTorso", "Neck", { 0, 0.8, 0 }, { 0, -0.6, 0 } },
	}
	for _, side in { { "Left", -1 }, { "Right", 1 } } do
		local name, s = side[1], side[2]
		table.insert(BODY, { name .. "UpperArm", { 1, 1.2, 1 }, "UpperTorso", name .. "Shoulder", { 1 * s, 0.56, 0 }, { -0.5 * s, 0.4, 0 } })
		table.insert(BODY, { name .. "LowerArm", { 1, 1, 1 }, name .. "UpperArm", name .. "Elbow", { 0, -0.33, 0 }, { 0, 0.26, 0 } })
		table.insert(BODY, { name .. "Hand", { 1, 0.3, 1 }, name .. "LowerArm", name .. "Wrist", { 0, -0.5, 0 }, { 0, 0.12, 0 } })
		table.insert(BODY, { name .. "UpperLeg", { 1, 1.2, 1 }, "LowerTorso", name .. "Hip", { 0.5 * s, -0.2, 0 }, { 0, 0.42, 0 } })
		table.insert(BODY, { name .. "LowerLeg", { 1, 1.2, 1 }, name .. "UpperLeg", name .. "Knee", { 0, -0.4, 0 }, { 0, 0.38, 0 } })
		table.insert(BODY, { name .. "Foot", { 1, 0.3, 1 }, name .. "LowerLeg", name .. "Ankle", { 0, -0.55, 0 }, { 0, 0.1, 0 } })
	end
	local function v3(t) return Vector3.new(t[1], t[2], t[3]) end

	local function buildCharacter(player)
		local model = K.create("Model")
		model.Name = player.Name
		local parts = {}
		local root = K.create("Part")
		root.Name = "HumanoidRootPart"
		root.Size = Vector3.new(2, 2, 1)
		root.Transparency = 1
		root.CFrame = CFrame.new(0, 10, 0)
		root.Parent = model
		parts.HumanoidRootPart = root
		model.PrimaryPart = root
		for _, b in BODY do
			local part = K.create("MeshPart")
			part.Name, part.Size, part.CanCollide = b[1], v3(b[2]), b[1] == "Head" or b[1] == "UpperTorso"
			part.CFrame = parts[b[3]].CFrame * CFrame.new(v3(b[5])) * CFrame.new(v3(b[6])):Inverse()
			part.Parent = model
			local joint = K.create("Motor6D")
			joint.Name = b[4]
			joint.C0, joint.C1 = CFrame.new(v3(b[5])), CFrame.new(v3(b[6]))
			joint.Part0, joint.Part1 = parts[b[3]], part
			joint.Parent = part
			parts[b[1]] = part
			for _, name in { b[4] .. "RigAttachment" } do
				local at = K.create("Attachment")
				at.Name, at.Position = name, v3(b[6])
				at.Parent = part
			end
		end
		for _, side in { "Left", "Right" } do
			local grip = K.create("Attachment")
			grip.Name, grip.Position = side .. "GripAttachment", Vector3.new(0, -0.15, 0)
			grip.Parent = parts[side .. "Hand"]
		end
		local humanoid = K.create("Humanoid")
		humanoid.HipHeight = 2
		humanoid.WalkSpeed = K.services.StarterPlayer and K.services.StarterPlayer.CharacterWalkSpeed or 16
		humanoid.RigType = Enum.HumanoidRigType.R15
		humanoid.Parent = model
		local animator = K.create("Animator")
		animator.Parent = humanoid
		local animate = K.create("LocalScript")
		animate.Name = "Animate"
		animate.Parent = model
		return model
	end

	local function load(player)
		local previous = K.ctx
		K.ctx = K.server
		local old = player.__character
		if old then
			K.emit(player, "CharacterRemoving", nil, old)
			player.__character = false
			K.destroy(old)
		end
		local model = buildCharacter(player)
		player.__character = model
		model.Parent = K.workspace
		K.notify(player, "Character", nil)
		K.emit(player, "CharacterAdded", nil, model)
		K.emit(player, "CharacterAppearanceLoaded", nil, model)
		K.ctx = previous
	end
	getters.Player = {
		Character = function(self) return self.__character or nil end,
		UserId = function(self) return self.__state.userId end,
		AccountAge = function() return 400 end,
	}
	K.setters.Player = {
		Character = function(self, value)
			local old = self.__character
			if value == nil and old then K.emit(self, "CharacterRemoving", nil, old) end
			self.__character = value or false
			K.notify(self, "Character", nil)
		end,
		UserId = function(self, value) self.__state.userId = value end,
	}
	methods.ReplicatedFirst = { RemoveDefaultLoadingScreen = function() end }
	methods.Player = {
		Move = function(self, direction) self.__state.move = direction end,
		LoadCharacter = load,
		LoadCharacterAsync = function(self)
			K.latency(0.1)
			if self.__parent then load(self) end
		end,
		GetNetworkPing = function() return K.network.latency end,
		Kick = function(self, message)
			K.record("print", "KICK " .. self.Name .. ": " .. tostring(message))
			self.__state.kicked = message or true
			K.after(0.05, function() K.removePlayer(self) end, K.server)
		end,
		HasAppearanceLoaded = function() return true end,
		GetJoinData = function() return {} end,
		GetMouse = function(self) return K.create("Mouse", self.__state.ctx) end,
		RequestStreamAroundAsync = function() K.latency(0.1) end,
		GetFriendsOnlineAsync = function() return {} end,
		GetRoleInGroupAsync = function() return "Guest" end,
		IsFriendsWithAsync = function() return false end,
	}
	getters.Players = {
		LocalPlayer = function() return K.ctx.player end,
	}
	methods.Players = {
		GetPlayers = function(self)
			local out = {}
			for _, kid in self.__kids do
				if kid.__class == "Player" then table.insert(out, kid) end
			end
			return out
		end,
		GetPlayerByUserId = function(self, id)
			for _, kid in self.__kids do
				if kid.__class == "Player" and kid.__state.userId == id then return kid end
			end
			return nil
		end,
		GetPlayerFromCharacter = function(self, model)
			for _, kid in self.__kids do
				if kid.__class == "Player" and kid.__character == model then return kid end
			end
			return nil
		end,
		GetUserThumbnailAsync = function(_, id)
			K.latency(0.2)
			return "rbxthumb://type=AvatarHeadShot&id=" .. id .. "&w=150&h=150", true
		end,
		GetNameFromUserIdAsync = function(_, id) return "Pessoa" .. id end,
	}

	-- ===== Humanoid =====
	local H = methods.Humanoid or {}
	methods.Humanoid = H
	H.GetState = function(self) return self.__state and self.__state.state or Enum.HumanoidStateType.Running end
	H.ChangeState = function(self, state) self.__state = { state = state } K.emit(self, "StateChanged", nil, Enum.HumanoidStateType.Running, state) end
	H.SetStateEnabled = function() end
	H.GetStateEnabled = function() return true end
	H.Move = function() end
	H.MoveTo = function() end
	H.UnequipTools = function() end
	H.GetAppliedDescription = function() return K.create("HumanoidDescription") end
	H.TakeDamage = function(self, amount) self.Health = math.max(0, self.Health - amount) end
	K.afters.Humanoid = K.afters.Humanoid or {}
	K.afters.Humanoid.Health = function(self, value)
		K.emit(self, "HealthChanged", nil, value)
		if value <= 0 and not self.__layout then
			self.__layout = "morto"
			K.emit(self, "Died", nil)
		end
	end

	-- ===== entrada =====
	getters.UserInputService = {
		TouchEnabled = function() return K.ctx.device == "touch" end,
		KeyboardEnabled = function() return K.ctx.device ~= "touch" end,
		MouseEnabled = function() return K.ctx.device ~= "touch" end,
		GamepadEnabled = function() return K.ctx.device == "gamepad" end,
	}
	methods.UserInputService = {
		IsKeyDown = function(_, key) return K.ctx.keys ~= nil and K.ctx.keys[key.Name] == true end,
		IsMouseButtonPressed = function() return false end,
		IsGamepadButtonDown = function() return false end,
		GetFocusedTextBox = function() return nil end,
		GetLastInputType = function()
			return if K.ctx.device == "touch" then Enum.UserInputType.Touch elseif K.ctx.device == "gamepad" then Enum.UserInputType.Gamepad1 else Enum.UserInputType.Keyboard
		end,
		GetMouseLocation = function() return Vector2.new(640, 360) end,
		GetMouseDelta = function() return Vector2.zero end,
		GetStringForKeyCode = function(_, key) return if #key.Name == 1 then key.Name else "" end,
		GetConnectedGamepads = function() return {} end,
		GetGamepadState = function() return {} end,
		GetKeysPressed = function() return {} end,
		GetImageForKeyCode = function() return "" end,
	}
	methods.ContextActionService = {
		BindAction = function(_, name, fn) K.ctx.actions = K.ctx.actions or {} K.ctx.actions[name] = fn end,
		BindActionAtPriority = function(_, name, fn) K.ctx.actions = K.ctx.actions or {} K.ctx.actions[name] = fn end,
		UnbindAction = function(_, name) if K.ctx.actions then K.ctx.actions[name] = nil end end,
	}
	methods.GuiService = {
		GetGuiInset = function() return Vector2.new(0, 58), Vector2.zero end,
		IsTenFootInterface = function() return false end,
		Select = function() end,
		AddSelectionParent = function() end,
		RemoveSelectionGroup = function() end,
	}
	methods.SocialService = {
		CanSendGameInviteAsync = function() return true end,
		PromptGameInvite = function() end,
	}
	methods.PlayerModule = {}

	-- ===== prompt =====
	methods.ProximityPrompt = {
		InputHoldBegin = function(self)
			local ctx = K.ctx
			if ctx.bot then ctx.bot:beginPrompt(self) end
		end,
		InputHoldEnd = function(self)
			local ctx = K.ctx
			if ctx.bot then ctx.bot:endPrompt(self) end
		end,
	}
	function K.promptPosition(prompt)
		local parent = prompt.__parent
		if not parent then return nil end
		if parent.__info.is.Attachment then return parent.WorldPosition end
		if parent.__info.is.Model then return (parent.PrimaryPart and parent.PrimaryPart.Position) or parent:GetPivot().Position end
		if parent.__info.is.BasePart then return parent.Position end
		return nil
	end

	-- ===== GUI: medidas aproximadas (o navegador é quem confere de verdade) =====
	local function layerOf(inst)
		local top = inst
		while top and not top.__info.is.LayerCollector do top = K.parentOf(top) end
		return top
	end
	local viewport = function() return K.ctx.viewport or Vector2.new(1280, 720) end
	local measure
	local function contentOf(parent)
		if parent.__info.is.GuiObject then
			local size, pos = measure(parent)
			for _, kid in K.kidsOf(parent) do
				if kid.__class == "UIPadding" then
					local l = kid.PaddingLeft.Scale * size.X + kid.PaddingLeft.Offset
					local r = kid.PaddingRight.Scale * size.X + kid.PaddingRight.Offset
					local t = kid.PaddingTop.Scale * size.Y + kid.PaddingTop.Offset
					local b = kid.PaddingBottom.Scale * size.Y + kid.PaddingBottom.Offset
					return Vector2.new(math.max(0, size.X - l - r), math.max(0, size.Y - t - b)), pos + Vector2.new(l, t)
				end
			end
			return size, pos
		end
		return viewport(), Vector2.zero
	end
	measure = function(inst)
		local cache = K.ctx.measured
		if cache and cache[inst] then return cache[inst][1], cache[inst][2] end
		local parent = K.parentOf(inst)
		if not parent then return Vector2.zero, Vector2.zero end
		local size, origin = contentOf(parent)
		local s = inst.Size
		local w, h = s.X.Scale * size.X + s.X.Offset, s.Y.Scale * size.Y + s.Y.Offset
		for _, kid in K.kidsOf(inst) do
			if kid.__class == "UIScale" then w, h = w * kid.Scale, h * kid.Scale end
		end
		local p, a = inst.Position, inst.AnchorPoint
		local at = origin + Vector2.new(p.X.Scale * size.X + p.X.Offset - a.X * w, p.Y.Scale * size.Y + p.Y.Offset - a.Y * h)
		local out = Vector2.new(w, h)
		if cache then cache[inst] = { out, at } end
		return out, at
	end
	getters.GuiBase2d = {
		AbsoluteSize = function(self)
			if self.__info.is.LayerCollector then return viewport() end
			return (measure(self))
		end,
		AbsolutePosition = function(self)
			if self.__info.is.LayerCollector then return Vector2.zero end
			local _, at = measure(self)
			return at
		end,
		AbsoluteRotation = function() return 0 end,
	}
	getters.UIListLayout = { AbsoluteContentSize = function(self)
		local parent = K.parentOf(self)
		local w, h = 0, 0
		for _, kid in if parent then K.kidsOf(parent) else {} do
			if kid.__info.is.GuiObject and kid.Visible then
				local s = measure(kid)
				w, h = math.max(w, s.X), h + s.Y + self.Padding.Offset
			end
		end
		return Vector2.new(w, h)
	end }
	getters.UIGridLayout = { AbsoluteContentSize = function() return Vector2.new(100, 100) end }
	getters.TextLabel = {
		TextBounds = function(self)
			local size = measure(self)
			return (K.textSize(self.Text, self.TextSize, self.FontFace, if self.TextWrapped then size.X else math.huge))
		end,
		TextFits = function() return true end,
		ContentText = function(self) return self.Text end,
	}
	getters.TextButton = getters.TextLabel
	getters.TextBox = getters.TextLabel
	getters.ScrollingFrame = {
		AbsoluteCanvasSize = function(self) return (measure(self)) end,
		AbsoluteWindowSize = function(self) return (measure(self)) end,
	}
	methods.GuiObject = methods.GuiObject or {
		TweenPosition = function() return true end,
		TweenSize = function() return true end,
	}
	methods.LayerCollector = methods.LayerCollector or { GetLayoutNodeTree = function() return {} end }
	methods.TextBox = { CaptureFocus = function() end, ReleaseFocus = function() end, IsFocused = function() return false end }
	methods.PlayerGui = { SetTopbarTransparency = function() end, GetGuiObjectsAtPosition = function() return {} end }
	methods.BasePlayerGui = { GetGuiObjectsAtPosition = function() return {} end }

	-- ===== malha e imagem editáveis =====
	local function object(class, state)
		local inst = K.create(class, not K.ctx.isServer and K.ctx or nil)
		inst.__state = state
		return inst
	end
	methods.AssetService = {
		CreateEditableMesh = function()
			if options.noEditable then return nil end
			return object("EditableMesh", { next = 0, vertices = 0, faces = 0, low = nil, high = nil })
		end,
		CreateEditableImage = function(_, o) return if options.noEditable then nil else object("EditableImage", { size = o and o.Size or Vector2.new(512, 512) }) end,
		CreateDataModelContentAsync = function(_, content)
			K.latency(0.02)
			return Enum.CreateContentResult.Success, content
		end,
		CreateMeshPartAsync = function(_, content)
			K.latency(0.02)
			local part = K.create("MeshPart", not K.ctx.isServer and K.ctx or nil)
			local mesh = content.Object and content.Object.__state
			if mesh and mesh.low then part.Size = mesh.high - mesh.low end
			return part
		end,
	}
	local function add(kind)
		return function(self, value)
			local s = self.__state
			s.next += 1
			if kind == "vertex" then
				s.vertices += 1
				s.low = if s.low then s.low:Min(value) else value
				s.high = if s.high then s.high:Max(value) else value
			elseif kind == "face" then s.faces += 1 end
			return s.next
		end
	end
	methods.EditableMesh = {
		AddVertex = add("vertex"), AddNormal = add("n"), AddColor = add("c"), AddUV = add("u"), AddTriangle = add("face"), AddFace = add("face"),
		SetFaceNormals = function() end, SetFaceColors = function() end, SetFaceUVs = function() end, SetVertexFaceNormal = function() end,
		SetVertexFaceColor = function() end, RemoveUnused = function() return {} end, Triangulate = function() end,
		BatchAdd = function(self, attribute, data)
			local out = {}
			local fn = if attribute.Name == "Vertex" then add("vertex") elseif attribute.Name == "Face" then add("face") else add("x")
			for index, value in data do out[index] = fn(self, value) end
			return out
		end,
		BatchSetFaceAttributes = function() end,
		BatchSetVertexFaceAttributes = function() end,
		GetFaces = function() return {} end,
		GetVertices = function() return {} end,
		Destroy = function() end,
		destroy = function() end,
	}
	getters.EditableImage = { Size = function(self) return self.__state.size end }
	methods.EditableImage = { DrawRectangle = function() end, DrawCircle = function() end, DrawLine = function() end, WritePixelsBuffer = function() end, DrawImage = function() end, Destroy = function() end }
end
