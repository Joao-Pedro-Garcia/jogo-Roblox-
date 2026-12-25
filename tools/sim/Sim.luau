--!nocheck
--[[
	Sim — porta de entrada do motor simulado (ver README.md). Monta o DataModel do projeto Rojo, roda servidor e clientes de verdade
	e oferece robôs que agem só pelo que um cliente alcança: andar, prompt e remote.
]]
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Load = require("./Load")
local Kernel = require("./Kernel")
local Values = require("./Values")
local Enum, Vector3, CFrame, Vector2 = roblox.Enum, roblox.Vector3, roblox.CFrame, roblox.Vector2

local STEP = 1 / 30
local STAND = 3 -- centro do HumanoidRootPart acima do piso

local Sim, Bot = {}, {}
Sim.__index, Bot.__index = Sim, Bot
local sources = {} -- arquivo -> texto (compartilhado entre simulações)

function Sim.new(options)
	options = options or {}
	local K = Kernel.new({ quiet = options.quiet ~= false })
	K.network = { latency = options.latency or 0.05, loss = options.loss or 0 }
	K.services = K.services or {}
	K.datastore = options.datastores or { data = {}, failing = 0, latency = 0.05, calls = 0, history = {} }
	function K.datastore:failNext(count) self.failing = count end
	local env = Values.environment(K, options)
	require("./Base")(K)
	require("./Spatial")(K, Values)
	require("./Services")(K, Values, options)
	require("./People")(K, Values, options)
	-- só depois dos métodos registrados: a classe é fechada na primeira criação
	K.game = K.create("DataModel")
	K.game.__root = K.game
	local self = setmetatable({ K = K, env = env, options = options, game = K.game, datastore = K.datastore, bots = {}, clock = 0, log = K.log, server = {}, serial = 0 }, Sim)
	for _, name in { "Workspace", "Players", "Lighting", "ReplicatedStorage", "ReplicatedFirst", "ServerScriptService", "ServerStorage", "StarterGui", "StarterPlayer", "SoundService", "RunService", "TextChatService" } do
		K.addService(name)
	end
	env.game, env.workspace = K.game, K.workspace
	env.Game, env.Workspace = nil, nil
	function K.removePlayer(player) self:_remove(player) end
	return self
end

-- ===== carregar o projeto =====
local function read(path)
	sources[path] = sources[path] or fs.readFile(path)
	return sources[path]
end

function Sim:_script(class, name, path, owner)
	local inst = self.K.create(class, owner)
	inst.__name = name
	inst.__state = { file = path }
	read(path) -- fs.readFile suspende a thread do Lune: lê já, na principal, e nunca dentro do jogo
	return inst
end

function Sim:_tree(parent, path, name, owner)
	local K = self.K
	local node
	if fs.isDir(path) then
		if fs.isFile(path .. "/init.luau") then
			node = self:_script("ModuleScript", name, path .. "/init.luau", owner)
		elseif fs.isFile(path .. "/init.client.luau") then
			node = self:_script("LocalScript", name, path .. "/init.client.luau", owner)
		else
			node = K.create("Folder", owner)
			node.__name = name
		end
		local list = fs.readDir(path)
		table.sort(list)
		for _, entry in list do
			if not entry:match("^init%.") and not entry:match("%.spec%.") then
				if fs.isDir(path .. "/" .. entry) then
					self:_tree(node, path .. "/" .. entry, entry, owner)
				elseif entry:match("%.server%.luau$") then
					K.setParent(self:_script("Script", entry:gsub("%.server%.luau$", ""), path .. "/" .. entry, owner), node, 1)
				elseif entry:match("%.client%.luau$") then
					K.setParent(self:_script("LocalScript", entry:gsub("%.client%.luau$", ""), path .. "/" .. entry, owner), node, 1)
				elseif entry:match("%.luau$") then
					K.setParent(self:_script("ModuleScript", entry:gsub("%.luau$", ""), path .. "/" .. entry, owner), node, 1)
				end
			end
		end
	end
	K.setParent(node, parent, 1)
	return node
end

local function convert(K, inst, key, value)
	local member = inst.__members[key]
	if not member then return nil end
	local current = K.get(inst, key)
	if type(value) == "table" and typeof(current) == "Color3" then return roblox.Color3.new(value[1], value[2], value[3]) end
	if typeof(current) == "EnumItem" then return (Enum[tostring(member.type)])[value] end
	return value
end

function Sim:loadProject()
	local K = self.K
	local project = serde.decode("json", read(Load.root .. "/default.project.json"))
	local function apply(inst, node)
		for key, value in node["$properties"] or {} do
			if inst.__members[key] and not inst.__members[key].locked then
				local ok, converted = pcall(convert, K, inst, key, value)
				if ok and converted ~= nil then inst.__props[key] = converted end
			end
		end
		for name, child in node do
			if name:sub(1, 1) ~= "$" then
				local kid
				if child["$path"] then
					if inst.__name == "StarterPlayerScripts" then
						self.clientPath = { name = name, path = Load.root .. "/" .. child["$path"] }
					elseif inst.__name == "ReplicatedFirst" then
						self.firstPath = { name = name, path = Load.root .. "/" .. child["$path"] }
					else
						kid = self:_tree(inst, Load.root .. "/" .. child["$path"], name)
					end
				else
					local class = child["$className"]
					if K.classOf(class).info.service then
						kid = K.services[class] or K.addService(class)
					else
						kid = K.create(class)
						kid.__name = name
						K.setParent(kid, inst, 1)
					end
				end
				if kid then apply(kid, child) end
			end
		end
	end
	apply(K.game, project.tree)
end

function Sim:_run(script, ctx)
	local K = self.K
	local file = script.__state.file
	local env = table.clone(self.env)
	env.script = script
	env.require = function(module) return self:_require(module, K.ctx) end
	return luau.load(read(file), { debugName = file:sub(#Load.root + 2), environment = env, injectGlobals = false, codegenEnabled = true })
end

function Sim:_require(module, ctx)
	local K = self.K
	if K.typeof(module) ~= "Instance" or module.__class ~= "ModuleScript" then
		error("Attempted to call require with invalid argument(s).", 2)
	end
	local entry = ctx.modules[module]
	if entry then
		if entry.loading then error("Requested module was required recursively: " .. K.fullName(module), 2) end
		if entry.failed then error("Requested module experienced an error while loading: " .. K.fullName(module), 2) end
		return entry.value
	end
	entry = { loading = true }
	ctx.modules[module] = entry
	local chunk = self:_run(module, ctx)
	local ok, result = xpcall(chunk, function(e) return tostring(e) .. "\n" .. debug.traceback() end)
	entry.loading = false
	if not ok then
		entry.failed = true
		K.record("error", result, ctx)
		error("Requested module experienced an error while loading: " .. K.fullName(module), 2)
	end
	entry.value = result
	return result
end

function Sim:startServer()
	local K = self.K
	self:loadProject()
	local server = K.services.ServerScriptService.Server
	K.spawn(K.server, self:_run(server.Main, K.server))
	K.drain()
	local ok = pcall(function()
		self.server.S = self:_require(server.Services, K.server)
		self.server.Net = self:_require(K.services.ReplicatedStorage.Shared.Net, K.server)
	end)
	if not ok then error("servidor não carregou: " .. (self:errors()[1] or { text = "?" }).text, 2) end
end

function Sim:spawnServer(fn) self.K.spawn(self.K.server, fn) self.K.drain() end
Sim.exec = Sim.spawnServer

function Sim:errors()
	local out = {}
	for _, entry in self.log do
		if entry.level == "error" or (entry.level == "warn" and entry.text:match("^ERRO")) then table.insert(out, entry) end
	end
	return out
end

-- ===== tempo =====
function Sim:step(dt)
	local K = self.K
	dt = dt or STEP
	K.now += dt
	self.clock = K.now
	K.stats.steps += 1
	local run = K.services.RunService
	K.wake()
	K.drain()
	for _, bot in self.bots do bot:_walk(dt) end
	for _, ctx in K.clients do
		if ctx.running then
			ctx.measured = {}
			ctx.bot:_prompts()
			ctx.bot:_camera()
			K.ctx = ctx
			K.emit(run, "PreRender", ctx, dt)
			K.emit(run, "RenderStepped", ctx, dt)
			K.ctx = K.server
			K.drain()
			K.renderStep(ctx, dt)
			ctx.measured = nil
		end
	end
	for _, name in { "PreAnimation", "Stepped", "PreSimulation", "PostSimulation", "Heartbeat" } do
		if name == "Stepped" then K.emit(run, name, nil, K.now, dt) else K.emit(run, name, nil, dt) end
	end
	K.drain()
	K.stepTweens(dt)
	K.stepSounds(dt)
	K.drain()
end
function Sim:run(seconds)
	local target = self.K.now + seconds - 1e-6
	while self.K.now < target do self:step() end
end
function Sim:runUntil(condition, limit)
	local target = self.K.now + (limit or 30)
	while self.K.now < target do
		if condition() then return true end
		self:step()
	end
	return condition()
end
function Sim:shutdown()
	local K = self.K
	for _, bot in table.clone(self.bots) do self:_remove(bot.player) end
	for _, fn in K.closers do K.spawn(K.server, fn) end
	self:run(30)
end

-- ===== jogadores =====
function Sim:addPlayer(name, userId, device)
	local K = self.K
	self.serial += 1
	userId = userId or 1000 + self.serial
	local player = K.create("Player")
	player.__name = name
	player.__state = { userId = userId }
	player.__props.DisplayName = name
	local ctx = K.newContext(name, false)
	ctx.player, ctx.device = player, device or "keyboard"
	K.prepareSpace(ctx)
	player.__state.ctx = ctx
	table.insert(K.clients, ctx)
	local bot = setmetatable({ sim = self, K = K, ctx = ctx, player = player, name = name, inbox = {}, holding = {}, shown = {} }, Bot)
	ctx.bot = bot
	ctx.receive = function(message, args)
		bot.inbox[message] = bot.inbox[message] or {}
		table.insert(bot.inbox[message], args)
		if #bot.inbox[message] > 400 then table.remove(bot.inbox[message], 1) end
	end
	for _, class in { "PlayerGui", "PlayerScripts", "Backpack" } do
		local folder = K.create(class)
		folder.__private = ctx
		K.setParent(folder, player, 1)
	end
	player.__hasPrivate = true
	table.insert(self.bots, bot)
	K.setParent(player, K.players, 1)
	K.emit(K.players, "PlayerAdded", nil, player)
	K.drain()
	return bot
end

function Sim:_remove(player)
	local K = self.K
	local ctx = player.__state.ctx
	local index = table.find(self.bots, ctx.bot)
	if not index then return end
	table.remove(self.bots, index)
	ctx.running = false
	K.emit(K.players, "PlayerRemoving", nil, player)
	K.drain()
	if player.__character then
		K.emit(player, "CharacterRemoving", nil, player.__character)
		K.destroy(player.__character)
	end
	table.remove(K.clients, table.find(K.clients, ctx))
	player.__lockParent = false
	K.setParent(player, nil, 1)
	K.drain()
end

function Sim:allPrompts()
	local out = {}
	for _, inst in K_descendants(self.K.workspace) do
		if inst.__class == "ProximityPrompt" then table.insert(out, inst) end
	end
	return out
end
function K_descendants(root)
	local out = {}
	local function walk(node)
		for _, kid in node.__kids do table.insert(out, kid) walk(kid) end
	end
	walk(root)
	return out
end

function Sim:startClient(bot, options)
	local K, ctx = self.K, bot.ctx
	options = options or {}
	ctx.device = options.device or ctx.device
	ctx.viewport = options.viewport or Vector2.new(1280, 720)
	local camera = K.create("Camera", ctx)
	camera.__props.ViewportSize = ctx.viewport
	camera.__props.CFrame = CFrame.new(0, 5, 0)
	ctx.camera = camera
	ctx.running = true
	local previous = K.ctx
	K.ctx = ctx
	K.setParent(camera, K.workspace, 1)
	local scripts = bot.player.PlayerScripts
	local main = self:_tree(scripts, self.clientPath.path, self.clientPath.name, ctx)
	local first = self.firstPath and self:_tree(K.services.ReplicatedFirst, self.firstPath.path, self.firstPath.name, ctx)
	K.ctx = previous
	bot.client = main
	if first and first.__class == "LocalScript" then K.spawn(ctx, self:_run(first, ctx)) K.drain() end
	K.spawn(ctx, self:_run(main:FindFirstChild("Main") or main.Main, ctx))
	K.drain()
	bot.C = self:asClient(bot, function() return self:_require(main.Registry, ctx) end)
	return bot.C
end
-- executa fn no contexto do cliente e devolve o resultado
function Sim:asClient(bot, fn)
	local result
	self.K.spawn(bot.ctx, function() result = fn() end)
	self.K.drain()
	return result
end

-- ===== robô =====
local function call(bot, fn, ...)
	bot.K.spawn(bot.ctx, fn, ...)
	bot.K.drain()
end
function Bot:remote(name) return self.K.services.ReplicatedStorage.Remotes[name] end
function Bot:send(name, ...)
	if self.player.__parent then call(self, function(...) self:remote(name):FireServer(...) end, ...) end
end
Bot.sendRaw = function(self, name, ...)
	local args = table.pack(...)
	if self.player.__parent then
		-- valor que o próprio motor recusa (NaN em chave etc.) não chega ao servidor: ignora
		call(self, function() pcall(function() self:remote(name):FireServer(table.unpack(args, 1, args.n)) end) end)
	end
end
function Bot:last(name)
	local list = self.inbox[name]
	return list and list[#list]
end
function Bot:root()
	local character = self.player.__character
	return character and character:FindFirstChild("HumanoidRootPart")
end
function Bot:position() local r = self:root() return r and r.Position end
function Bot:stop()
	self.route = nil
	local root = self:root()
	if root then root.AssemblyLinearVelocity = Vector3.zero end
end
function Bot:followPath(points, options)
	self.route = { points = points, index = 1, options = options or {} }
	if (options or {}).run ~= self.running then
		self.running = (options or {}).run
		self:send("Stance", if self.running then "run" else "walk")
	end
end
function Bot:walkTo(point, options) self:followPath({ point }, options) end
function Bot:look(direction) self:send("Look", direction.Unit) end
function Bot:_walk(dt)
	local root, route = self:root(), self.route
	if not root or not route or root.Anchored then return end
	local humanoid = self.player.__character:FindFirstChild("Humanoid")
	local speed = route.options.speed or (if route.options.run then 16.5 else 10)
	if humanoid and humanoid.WalkSpeed < 1 then speed = 0 end
	local left = speed * dt
	local at = root.Position
	while left > 0 and route.index <= #route.points do
		local goal = route.points[route.index] + Vector3.new(0, STAND, 0)
		local delta = goal - at
		if delta.Magnitude <= left then
			at, left = goal, left - delta.Magnitude
			route.index += 1
		else
			at += delta.Unit * left
			left = 0
		end
	end
	local moved = at - root.Position
	root.AssemblyLinearVelocity = moved / dt
	local flat = Vector3.new(moved.X, 0, moved.Z)
	root.CFrame = if flat.Magnitude > 1e-3 then CFrame.lookAlong(at, flat.Unit) else CFrame.new(at) * root.CFrame.Rotation
	-- quem anda olha para onde vai
	if flat.Magnitude > 1e-3 and self.K.now >= (self.lookAt or 0) then
		self.lookAt = self.K.now + 0.3
		self:look(flat.Unit)
	end
	if route.index > #route.points then self:stop() end
end
function Bot:reaches(prompt)
	local root = self:root()
	if not prompt.__root or prompt.__locked then return false, "prompt destruído" end
	if not root then return false, "sem corpo" end
	if not prompt.Enabled then return false, "desabilitado" end
	local where = self.K.promptPosition(prompt)
	if not where then return false, "sem lugar" end
	if (where - root.Position).Magnitude > prompt.MaxActivationDistance then return false, "longe" end
	if prompt.RequiresLineOfSight then
		local params = Values.RaycastParams.new()
		params.FilterDescendantsInstances = { self.player.__character, prompt.__parent }
		local hit = self.K.raycast(root.Position + Vector3.new(0, 1.5, 0), where - root.Position - Vector3.new(0, 1.5, 0), params)
		if hit and (hit.Position - where).Magnitude > 1 then return false, "tapado por " .. self.K.fullName(hit.Instance) end
	end
	return true
end
function Bot:prompts(radius)
	local out, at = {}, self:position()
	if not at then return out end
	local list = self.sim._promptCache
	if not list or self.K.now - self.sim._promptAt > 0.4 then
		list = self.sim:allPrompts()
		self.sim._promptCache, self.sim._promptAt = list, self.K.now
	end
	for _, prompt in list do
		local where = prompt.Enabled and self.K.promptPosition(prompt)
		if where and (where - at).Magnitude <= math.min(radius or 12, prompt.MaxActivationDistance) and self:reaches(prompt) then table.insert(out, prompt) end
	end
	return out
end
function Bot:_emit(prompt, name)
	local K = self.K
	K.after(K.network.latency, function()
		if prompt.__root and self.player.__parent then K.emit(prompt, name, K.server, self.player) end
	end, K.server)
	if self.ctx.running then K.emit(prompt, name, self.ctx, self.player) end
end
function Bot:trigger(prompt)
	local ok, reason = self:reaches(prompt)
	if not ok then return false, reason end
	if prompt.HoldDuration > 0 then return self:hold(prompt, prompt.HoldDuration + 0.05) end
	self:_emit(prompt, "Triggered")
	self:_emit(prompt, "TriggerEnded")
	return true
end
function Bot:forceTrigger(prompt)
	if prompt.HoldDuration > 0 then self:_emit(prompt, "PromptButtonHoldBegan") end
	self:_emit(prompt, "Triggered")
end
function Bot:beginPrompt(prompt)
	if self.holding[prompt] or not self:reaches(prompt) then return false end
	local token = {}
	self.holding[prompt] = token
	if prompt.HoldDuration <= 0 then
		self:_emit(prompt, "Triggered")
		token.done = true
		return true
	end
	self:_emit(prompt, "PromptButtonHoldBegan")
	self.K.after(prompt.HoldDuration, function()
		if self.holding[prompt] == token and self:reaches(prompt) then
			token.done = true
			self:_emit(prompt, "PromptButtonHoldEnded")
			self:_emit(prompt, "Triggered")
		end
	end, self.K.server)
	return true
end
function Bot:endPrompt(prompt)
	local token = self.holding[prompt]
	if not token then return end
	self.holding[prompt] = nil
	self:_emit(prompt, if token.done then "TriggerEnded" else "PromptButtonHoldEnded")
end
function Bot:hold(prompt, seconds)
	local ok, reason = self:reaches(prompt)
	if not ok then return false, reason end
	self:beginPrompt(prompt)
	self.K.after(seconds, function() self:endPrompt(prompt) end, self.K.server)
	return true
end
function Bot:leave() self.sim:_remove(self.player) end

-- cliente ligado: quais etiquetas aparecem, câmera na cabeça, teclas
function Bot:_prompts()
	local K = self.K
	if K.stats.steps % 4 ~= 0 then return end
	local service = K.services.ProximityPromptService
	if not service then return end
	local now, best = {}, {}
	for _, prompt in self:prompts(14) do
		local key = prompt.KeyboardKeyCode.Name
		local d = (K.promptPosition(prompt) - self:position()).Magnitude
		if not best[key] or d < best[key].d then best[key] = { d = d, prompt = prompt } end
	end
	for _, entry in best do now[entry.prompt] = true end
	for prompt in self.shown do
		if not now[prompt] then
			self.shown[prompt] = nil
			K.emit(service, "PromptHidden", self.ctx, prompt)
			if prompt.__signals then K.emit(prompt, "PromptHidden", self.ctx) end
		end
	end
	for prompt in now do
		if not self.shown[prompt] then
			self.shown[prompt] = true
			K.emit(service, "PromptShown", self.ctx, prompt, Enum.ProximityPromptInputType.Keyboard)
			K.emit(prompt, "PromptShown", self.ctx, Enum.ProximityPromptInputType.Keyboard)
		end
	end
end
function Bot:_camera()
	local camera, root = self.ctx.camera, self:root()
	local K = self.K
	local previous = K.ctx
	K.ctx = self.ctx
	local current = K.get(K.workspace, "CurrentCamera") or camera
	if root and current.CameraType ~= Enum.CameraType.Scriptable then
		current.CFrame = CFrame.new(root.Position + Vector3.new(0, 1.5, 0)) * root.CFrame.Rotation
	end
	K.ctx = previous
end
function Bot:key(code, down)
	local K, ctx = self.K, self.ctx
	ctx.keys = ctx.keys or {}
	ctx.keys[code.Name] = down or nil
	local input = K.create("InputObject", ctx)
	input.__props.KeyCode = code
	input.__props.UserInputType = Enum.UserInputType.Keyboard
	input.__props.UserInputState = if down then Enum.UserInputState.Begin else Enum.UserInputState.End
	local service = K.services.UserInputService
	if service then K.emit(service, if down then "InputBegan" else "InputEnded", ctx, input, false) end
	if down then
		for prompt in self.shown do if prompt.KeyboardKeyCode == code then self:beginPrompt(prompt) end end
	else
		for prompt in table.clone(self.holding) do if prompt.KeyboardKeyCode == code then self:endPrompt(prompt) end end
	end
	K.drain()
end
function Bot:press(code) self:key(code, true) self.sim:run(0.1) self:key(code, false) end
function Bot:tap(button)
	local K = self.K
	K.emit(button, "MouseButton1Click", self.ctx)
	K.emit(button, "Activated", self.ctx, nil, 1)
	K.drain()
end

-- ===== exportadores =====
local function round(n) return math.round(n * 1000) / 1000 end
local function rgb(c) return { round(c.R), round(c.G), round(c.B) } end
local function components(cf)
	local out = { cf:GetComponents() }
	for i, n in out do out[i] = round(n) end
	return out
end
function Sim:exportWorld(root, path, ctx)
	local K = self.K
	local previous = K.ctx
	K.ctx = ctx or K.ctx
	local parts, lights, texts = {}, {}, {}
	local function walk(inst)
		for _, kid in K.kidsOf(inst) do
			local is = kid.__info.is
			if is.BasePart then
				if kid.Transparency < 0.99 and kid.LocalTransparencyModifier < 0.99 then
					local mesh = kid:FindFirstChildOfClass("SpecialMesh")
					table.insert(parts, {
						c = kid.ClassName, s = if is.WedgePart then "Wedge" elseif is.Part then kid.Shape.Name else "Block",
						size = { round(kid.Size.X), round(kid.Size.Y), round(kid.Size.Z) }, cf = components(kid.CFrame), col = rgb(kid.Color),
						mat = kid.Material.Name, tr = round(kid.Transparency), refl = round(kid.Reflectance), mesh = mesh and mesh.MeshType.Name or nil,
						name = kid.Name, path = K.fullName(kid.__parent or kid), shadow = kid.CastShadow, ltm = if kid.LocalTransparencyModifier > 0 then round(kid.LocalTransparencyModifier) else nil,
					})
				end
			elseif is.Light then
				local at = kid.__parent
				local cf = at and (if at.__info.is.Attachment then at.WorldCFrame elseif at.__info.is.BasePart then at.CFrame else nil)
				if cf then
					table.insert(lights, { type = kid.ClassName, cf = components(cf), col = rgb(kid.Color), brightness = kid.Brightness, range = kid.Range,
						angle = if is.PointLight then 360 else kid.Angle, face = if is.PointLight then "Top" else kid.Face.Name, shadows = kid.Shadows, enabled = kid.Enabled,
						size = if at.__info.is.BasePart then { at.Size.X, at.Size.Y, at.Size.Z } else { 0, 0, 0 } })
				end
			elseif is.SurfaceGui then
				local at = kid.__parent
				if at and at.__info.is.BasePart then
					for _, label in kid:GetDescendants() do
						if label.__class == "TextLabel" and label.Text ~= "" then
							table.insert(texts, { cf = components(at.CFrame), size = { at.Size.X, at.Size.Y, at.Size.Z }, face = kid.Face.Name, text = label.Text, col = rgb(label.TextColor3),
								bg = if label.BackgroundTransparency < 1 then rgb(label.BackgroundColor3) else nil, font = label.Font.Name, scale = if label.TextScaled then nil else label.TextSize / kid.PixelsPerStud })
						end
					end
				end
			end
			walk(kid)
		end
	end
	walk(root)
	K.ctx = previous
	fs.writeFile(path, serde.encode("json", { parts = parts, lights = lights, texts = texts }))
	return #parts, #lights
end

local GUI_PROPS = {
	GuiObject = { "Size", "Position", "AnchorPoint", "Rotation", "ZIndex", "LayoutOrder", "Visible", "BackgroundColor3", "BackgroundTransparency", "BorderSizePixel", "BorderColor3", "ClipsDescendants", "AutomaticSize", "SizeConstraint" },
	ScreenGui = { "DisplayOrder", "Enabled", "IgnoreGuiInset", "ZIndexBehavior", "ScreenInsets" },
	CanvasGroup = { "GroupTransparency", "GroupColor3" },
	TextLabel = { "Text", "TextColor3", "TextSize", "TextTransparency", "TextScaled", "TextWrapped", "TextXAlignment", "TextYAlignment", "Font", "RichText", "LineHeight", "TextTruncate", "MaxVisibleGraphemes" },
	ImageLabel = { "Image", "ImageColor3", "ImageTransparency", "ScaleType", "TileSize" },
	ScrollingFrame = { "CanvasSize", "CanvasPosition", "AutomaticCanvasSize", "ScrollBarThickness", "ScrollBarImageColor3", "ScrollingDirection" },
	UICorner = { "CornerRadius" }, UIStroke = { "Color", "Thickness", "Transparency", "ApplyStrokeMode", "Enabled" }, UIGradient = { "Color", "Transparency", "Rotation", "Offset", "Enabled" },
	UIPadding = { "PaddingLeft", "PaddingRight", "PaddingTop", "PaddingBottom" },
	UIListLayout = { "FillDirection", "Padding", "HorizontalAlignment", "VerticalAlignment", "SortOrder", "Wraps", "HorizontalFlex", "VerticalFlex", "ItemLineAlignment" },
	UIGridLayout = { "CellSize", "CellPadding", "FillDirection", "HorizontalAlignment", "VerticalAlignment", "SortOrder", "FillDirectionMaxCells", "StartCorner" },
	UIAspectRatioConstraint = { "AspectRatio", "AspectType", "DominantAxis" }, UISizeConstraint = { "MaxSize", "MinSize" }, UITextSizeConstraint = { "MaxTextSize", "MinTextSize" },
	UIScale = { "Scale" }, UIFlexItem = { "FlexMode", "GrowRatio", "ShrinkRatio" },
}
for _, pair in { { "TextButton", "TextLabel" }, { "TextBox", "TextLabel" }, { "ImageButton", "ImageLabel" } } do GUI_PROPS[pair[1]] = GUI_PROPS[pair[2]] end
local function plain(value)
	local kind = typeof(value)
	if kind == "UDim2" then return { value.X.Scale, value.X.Offset, value.Y.Scale, value.Y.Offset }
	elseif kind == "UDim" then return { value.Scale, value.Offset }
	elseif kind == "Vector2" then return { if value.X == math.huge then 1e9 else value.X, if value.Y == math.huge then 1e9 else value.Y }
	elseif kind == "Color3" then return rgb(value)
	elseif kind == "EnumItem" then return value.Name
	elseif kind == "ColorSequence" then
		local out = {}
		for _, k in value.Keypoints do table.insert(out, { k.Time, rgb(k.Value) }) end
		return out
	elseif kind == "NumberSequence" then
		local out = {}
		for _, k in value.Keypoints do table.insert(out, { k.Time, k.Value }) end
		return out
	end
	return value
end
function Sim:exportGui(bot, path, root)
	local K = self.K
	local previous = K.ctx
	K.ctx = bot.ctx
	local function dump(inst)
		local props = {}
		for class, list in GUI_PROPS do
			if inst.__info.is[class] then
				for _, key in list do
					local ok, value = pcall(function() return inst[key] end)
					if ok and value ~= nil then props[key] = plain(value) end
				end
			end
		end
		local children = {}
		for _, kid in K.kidsOf(inst) do
			if kid.__info.is.GuiBase2d or kid.__info.is.UIBase or kid.__info.is.UIComponent then table.insert(children, dump(kid)) end
		end
		return { class = inst.ClassName, name = inst.Name, props = props, children = children }
	end
	local tree = dump(root or bot.player.PlayerGui)
	tree.class = "PlayerGui"
	K.ctx = previous
	fs.writeFile(path, serde.encode("json", tree))
	return tree
end

return Sim
