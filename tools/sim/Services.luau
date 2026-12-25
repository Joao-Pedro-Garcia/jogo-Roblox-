--!nocheck
--[[ Services — remotes, laço de quadro, tweens, armazenamento, JSON, som e os serviços menores. ]]
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local Enum, Vector3, CFrame = roblox.Enum, roblox.Vector3, roblox.CFrame

return function(K, Values, options)
	local methods, getters, setters, afters, inits = K.methods, K.getters, K.setters, K.afters, K.inits
	local typeof = K.typeof

	-- ================= cópia de argumentos pela rede =================
	local VALUE_BYTES = 9 -- estimativa por valor simples, só para estatística
	local function copyArgs(label, target, count, args, crossing)
		local bytes = 0
		local seen = {}
		local function report(text)
			K.record("error", label .. ": " .. text)
		end
		local function copy(value, path)
			local kind = typeof(value)
			if kind == "table" then
				if seen[value] then
					error("tables cannot be cyclic", 5)
				end
				seen[value] = true
				local total, numeric = 0, 0
				for key in value do
					total += 1
					if type(key) == "number" then
						numeric += 1
					end
				end
				if getmetatable(value) then
					report("metatable de " .. path .. " se perde na rede")
				end
				local out = {}
				if numeric == 0 then
					for key, item in value do
						local name = key
						if type(key) ~= "string" then
							report("chave " .. typeof(key) .. " em " .. path .. " vira texto na rede")
							name = tostring(key)
						end
						bytes += #name
						out[name] = copy(item, path .. "." .. name)
					end
				else
					if numeric < total then
						report("tabela mista em " .. path .. ": só a parte numérica atravessa a rede")
					elseif #value ~= numeric then
						report("lista com buracos em " .. path .. ": o resto se perde na rede")
					end
					for index = 1, #value do
						out[index] = copy(value[index], path .. "[" .. index .. "]")
					end
				end
				seen[value] = nil
				return out
			elseif kind == "Instance" then
				bytes += VALUE_BYTES
				if crossing and (value.__object or value.__owner or not value.__root or not K.visible(value, target)) then
					return nil -- o destino não tem essa instância
				end
				return value
			elseif kind == "function" or kind == "thread" then
				if crossing then
					report(kind .. " em " .. path .. " vira nil na rede")
					return nil
				end
				return value
			elseif kind == "RBXScriptSignal" or kind == "RBXScriptConnection" or kind == "RaycastResult" or kind == "RaycastParams" or kind == "Random" then
				report(kind .. " em " .. path .. " não atravessa a rede")
				return nil
			elseif kind == "buffer" then
				bytes += buffer.len(value)
				local out = buffer.create(buffer.len(value))
				buffer.copy(out, 0, value)
				return out
			elseif kind == "string" then
				bytes += #value + 2
				return value
			end
			bytes += VALUE_BYTES
			return value
		end
		local out = { n = count }
		for index = 1, count do
			out[index] = copy(args[index], "argumento " .. index)
		end
		K.stats.remotes += 1
		K.stats.remoteBytes += bytes
		return out, bytes
	end
	K.copyArgs = copyArgs

	-- ================= RemoteEvent =================
	local QUEUE_LIMIT = 256 -- o motor guarda até 256 disparos sem ouvinte
	local UNRELIABLE_LIMIT = 1000 -- bytes: acima disso o motor descarta

	local function listeners(signal, ctx)
		for _, connection in signal.__conns do
			if connection.__ctx == ctx then
				return true
			end
		end
		return false
	end

	-- Entrega com latência; sem ouvinte, guarda até alguém conectar (RemoteEvent comum).
	local function deliver(remote, name, target, reliable, args)
		K.after(K.network.latency, function()
			local signal = K.signalOf(remote, name)
			if listeners(signal, target) then
				K.fire(signal, target, nil, table.unpack(args, 1, args.n))
			elseif reliable then
				remote.__state = remote.__state or {}
				local queue = remote.__state[target]
				if not queue then
					queue = {}
					remote.__state[target] = queue
				end
				if #queue >= QUEUE_LIMIT then
					K.record("warn", "Remote event invocation queue exhausted for " .. K.fullName(remote) .. "; did you forget to implement " .. name .. "?", target)
					return
				end
				table.insert(queue, args)
			end
		end, target)
	end
	local function flushOnConnect(side)
		return function(remote, signal)
			signal.__onConnect = function(_, connection)
				local ctx = connection.__ctx
				if side == "server" and not ctx.isServer then
					error("OnServerEvent can only be used on the server", 4)
				elseif side == "client" and ctx.isServer then
					error("OnClientEvent can only be used on the client", 4)
				end
				local queue = remote.__state and remote.__state[ctx]
				if queue then
					remote.__state[ctx] = nil
					for _, args in queue do
						K.fire(signal, ctx, nil, table.unpack(args, 1, args.n))
					end
				end
			end
		end
	end
	K.signalHooks.OnServerEvent = flushOnConnect("server")
	K.signalHooks.OnClientEvent = flushOnConnect("client")

	local function sendToClient(self, player, args, reliable, bytes)
		if not reliable and bytes > UNRELIABLE_LIMIT then
			K.record("error", "UnreliableRemoteEvent " .. self.Name .. " passou de 1000 bytes: o motor descarta")
			return
		elseif not reliable and K.random:NextNumber() < K.network.loss then
			return
		end
		local ctx = player.__state and player.__state.ctx
		if ctx then
			K.after(K.network.latency, function()
				ctx.receive(self.Name, args)
			end, ctx)
			if ctx.running then
				deliver(self, "OnClientEvent", ctx, reliable, args)
			end
		end
	end
	local function remoteMethods(reliable)
		return {
			FireServer = function(self, ...)
				local ctx = K.ctx
				if ctx.isServer then
					error("FireServer can only be called from the client", 2)
				end
				local args, bytes = copyArgs(K.fullName(self), K.server, select("#", ...), { ... }, true)
				if not reliable and (bytes > UNRELIABLE_LIMIT or K.random:NextNumber() < K.network.loss) then
					return
				end
				if not ctx.player.__parent then
					return -- já saiu do jogo
				end
				table.insert(args, 1, ctx.player)
				args.n += 1
				deliver(self, "OnServerEvent", K.server, reliable, args)
			end,
			FireClient = function(self, player, ...)
				if not K.ctx.isServer then
					error("FireClient can only be called from the server", 2)
				end
				if typeof(player) ~= "Instance" or player.__class ~= "Player" then
					error("FireClient: player argument must be a Player object", 2)
				end
				local ctx = player.__state and player.__state.ctx
				if not ctx then
					return
				end
				local args, bytes = copyArgs(K.fullName(self), ctx, select("#", ...), { ... }, true)
				sendToClient(self, player, args, reliable, bytes)
			end,
			FireAllClients = function(self, ...)
				if not K.ctx.isServer then
					error("FireAllClients can only be called from the server", 2)
				end
				for _, player in K.players.__kids do
					local ctx = player.__state and player.__state.ctx
					if ctx then
						local args, bytes = copyArgs(K.fullName(self), ctx, select("#", ...), { ... }, true)
						sendToClient(self, player, args, reliable, bytes)
					end
				end
			end,
		}
	end
	methods.RemoteEvent = remoteMethods(true)
	methods.UnreliableRemoteEvent = remoteMethods(false)

	-- Chama um callback (OnServerInvoke, OnInvoke...) numa thread do contexto dono e espera o retorno.
	local function invoke(callback, ctx, args, oneWay)
		local caller = coroutine.running()
		local callerCtx = K.ctx
		local finished, result
		local function run()
			K.spawn(ctx, function()
				result = table.pack(pcall(callback.fn, table.unpack(args, 1, args.n)))
				finished = true
				if caller then
					K.after(oneWay, function()
						K.spawn(callerCtx, caller)
					end, callerCtx)
				end
			end)
		end
		if oneWay > 0 then
			K.assertYieldable("Invoke")
			K.after(oneWay, run, ctx)
			coroutine.yield()
		else
			local mine = caller
			caller = nil
			run()
			if not finished then
				K.assertYieldable("Invoke")
				caller = mine
				coroutine.yield()
			end
		end
		if not result[1] then
			error(result[2], 0)
		end
		return result
	end
	methods.RemoteFunction = {
		InvokeServer = function(self, ...)
			local ctx = K.ctx
			if ctx.isServer then
				error("InvokeServer can only be called from the client", 2)
			end
			local args = copyArgs(K.fullName(self), K.server, select("#", ...), { ... }, true)
			table.insert(args, 1, ctx.player)
			args.n += 1
			while not self.__callbacks.OnServerInvoke do
				K.sleep(0) -- o motor também espera o callback existir
			end
			local result = invoke(self.__callbacks.OnServerInvoke, K.server, args, K.network.latency)
			local back = copyArgs(K.fullName(self), ctx, result.n - 1, { table.unpack(result, 2, result.n) }, true)
			return table.unpack(back, 1, back.n)
		end,
		InvokeClient = function(self, player, ...)
			local target = player.__state and player.__state.ctx
			local args = copyArgs(K.fullName(self), target, select("#", ...), { ... }, true)
			while not (self.__callbacks.OnClientInvoke and self.__callbacks.OnClientInvoke.ctx == target) do
				if not player.__parent then
					error("Player left while waiting for InvokeClient", 2)
				end
				K.sleep(0)
			end
			local result = invoke(self.__callbacks.OnClientInvoke, target, args, K.network.latency)
			return table.unpack(result, 2, result.n)
		end,
	}
	methods.BindableEvent = {
		Fire = function(self, ...)
			local args = copyArgs(K.fullName(self), K.ctx, select("#", ...), { ... }, false)
			K.emit(self, "Event", K.ctx, table.unpack(args, 1, args.n))
		end,
	}
	methods.BindableFunction = {
		Invoke = function(self, ...)
			while not self.__callbacks.OnInvoke do
				K.sleep(0)
			end
			local result = invoke(self.__callbacks.OnInvoke, K.ctx, table.pack(...), 0)
			return table.unpack(result, 2, result.n)
		end,
	}

	-- ================= RunService =================
	for _, name in { "RenderStepped", "PreRender" } do
		K.signalHooks[name] = function(_, signal)
			signal.__onConnect = function(_, connection)
				if connection.__ctx.isServer then
					error(name .. " event can only be used from local scripts", 4)
				end
			end
		end
	end
	methods.RunService = {
		IsServer = function()
			return K.ctx.isServer
		end,
		IsClient = function()
			return not K.ctx.isServer
		end,
		IsStudio = function()
			return options.studio ~= false
		end,
		IsRunning = function()
			return true
		end,
		IsRunMode = function()
			return false
		end,
		IsEdit = function()
			return false
		end,
		BindToRenderStep = function(_, name, priority, fn)
			local ctx = K.ctx
			if ctx.isServer then
				error("BindToRenderStep can only be called from the client", 3)
			end
			ctx.renderSteps = ctx.renderSteps or {}
			table.insert(ctx.renderSteps, { name = name, priority = priority, fn = fn, order = #ctx.renderSteps })
			table.sort(ctx.renderSteps, function(a, b)
				return a.priority < b.priority or (a.priority == b.priority and a.order < b.order)
			end)
		end,
		UnbindFromRenderStep = function(_, name)
			local list = K.ctx.renderSteps or {}
			for index = #list, 1, -1 do
				if list[index].name == name then
					table.remove(list, index)
					return
				end
			end
			K.record("warn", "RunService:UnbindFromRenderStep removed different functions with same reference name " .. name .. " 0 times.")
		end,
	}
	function K.renderStep(ctx, dt)
		local list = ctx.renderSteps
		if list and #list > 0 then
			for _, step in table.clone(list) do
				K.spawn(ctx, step.fn, dt)
				K.drain()
			end
		end
	end

	-- ================= TweenService =================
	local pi = math.pi
	local function bounce(t) -- saída
		if t < 1 / 2.75 then
			return 7.5625 * t * t
		elseif t < 2 / 2.75 then
			t -= 1.5 / 2.75
			return 7.5625 * t * t + 0.75
		elseif t < 2.5 / 2.75 then
			t -= 2.25 / 2.75
			return 7.5625 * t * t + 0.9375
		end
		t -= 2.625 / 2.75
		return 7.5625 * t * t + 0.984375
	end
	local OVERSHOOT, ELASTIC_PERIOD = 1.70158, 0.3
	local easeIn = {
		Linear = function(t)
			return t
		end,
		Sine = function(t)
			return 1 - math.cos(t * pi / 2)
		end,
		Quad = function(t)
			return t * t
		end,
		Cubic = function(t)
			return t ^ 3
		end,
		Quart = function(t)
			return t ^ 4
		end,
		Quint = function(t)
			return t ^ 5
		end,
		Exponential = function(t)
			return if t <= 0 then 0 else 2 ^ (10 * (t - 1))
		end,
		Circular = function(t)
			return 1 - math.sqrt(math.max(0, 1 - t * t))
		end,
		Back = function(t)
			return t * t * ((OVERSHOOT + 1) * t - OVERSHOOT)
		end,
		Bounce = function(t)
			return 1 - bounce(1 - t)
		end,
		Elastic = function(t)
			if t <= 0 or t >= 1 then
				return t
			end
			return -(2 ^ (10 * (t - 1)) * math.sin((t - 1 - ELASTIC_PERIOD / 4) * 2 * pi / ELASTIC_PERIOD))
		end,
	}
	local function ease(alpha, style, direction)
		alpha = math.clamp(alpha, 0, 1)
		local fn = easeIn[style.Name]
		if direction.Name == "In" then
			return fn(alpha)
		elseif direction.Name == "Out" then
			return 1 - fn(1 - alpha)
		elseif alpha < 0.5 then
			return fn(alpha * 2) / 2
		end
		return 1 - fn((1 - alpha) * 2) / 2
	end
	local function lerp(a, b, t)
		local kind = typeof(a)
		if kind == "number" then
			return a + (b - a) * t
		elseif kind == "UDim" then
			return roblox.UDim.new(a.Scale + (b.Scale - a.Scale) * t, math.round(a.Offset + (b.Offset - a.Offset) * t))
		elseif kind == "UDim2" or kind == "Vector2" then
			return a:Lerp(b, t)
		elseif kind == "CFrame" or kind == "Vector3" or kind == "Color3" then
			return a:Lerp(b, t)
		elseif kind == "Rect" then
			return roblox.Rect.new(a.Min:Lerp(b.Min, t), a.Max:Lerp(b.Max, t))
		end
		return if t >= 1 then b else a -- bool e Enum trocam no fim
	end
	local TWEENABLE = {
		number = true,
		boolean = true,
		CFrame = true,
		Rect = true,
		Color3 = true,
		UDim = true,
		UDim2 = true,
		Vector2 = true,
		Vector3 = true,
		EnumItem = true,
	}
	local active = {} -- tweens tocando, na ordem
	methods.TweenService = {
		Create = function(_, inst, info, goal)
			local out = K.create("Tween", K.ctx.player and K.ctx)
			for name, value in goal do
				local member = inst.__members[name]
				if not member or member.kind ~= "p" then
					error("TweenService:Create no property named '" .. tostring(name) .. "' for object '" .. inst.Name .. "'", 3)
				end
				local current = inst[name]
				if member.readonly or not TWEENABLE[typeof(value)] or typeof(value) ~= typeof(current) then
					error(
						"TweenService:Create property named '" .. name .. "' cannot be tweened due to type mismatch (property is a '" .. typeof(current) .. "', but given type is '" .. typeof(value) .. "')",
						3
					)
				end
			end
			out.__state = { inst = inst, info = info, goal = table.clone(goal), elapsed = 0, ctx = K.ctx, state = Enum.PlaybackState.Begin }
			return out
		end,
		GetValue = function(_, alpha, style, direction)
			return ease(alpha, style, direction)
		end,
		SmoothDamp = function(_, current, target, velocity, smooth, maxSpeed, dt)
			local omega = 2 / math.max(1e-4, smooth)
			dt = dt or 1 / 60
			local x = omega * dt
			local decay = 1 / (1 + x + 0.48 * x * x + 0.235 * x ^ 3)
			local change = current - target
			local temp = (velocity + change * omega) * dt
			return target + (change + temp) * decay, (velocity - temp * omega) * decay
		end,
	}
	getters.Tween = {
		Instance = function(self)
			return self.__state.inst
		end,
		TweenInfo = function(self)
			return self.__state.info
		end,
	}
	getters.TweenBase = {
		PlaybackState = function(self)
			return self.__state.state
		end,
	}
	local function finish(tween, state)
		tween.__state.state = state
		local index = table.find(active, tween)
		if index then
			table.remove(active, index)
		end
		K.emit(tween, "Completed", nil, state)
	end
	methods.TweenBase = {
		Play = function(self)
			local s = self.__state
			if s.state == Enum.PlaybackState.Playing then
				return
			end
			if s.state ~= Enum.PlaybackState.Paused then
				s.elapsed = 0
				s.start = {}
			end
			-- o tween mais novo toma a propriedade do mais antigo
			for _, other in table.clone(active) do
				local o = other.__state
				if o.inst == s.inst and o.ctx == s.ctx then
					o.lost = o.lost or {}
					local left = false
					for name in o.goal do
						if s.goal[name] ~= nil then
							o.lost[name] = true
						elseif not o.lost[name] then
							left = true
						end
					end
					if not left then
						finish(other, Enum.PlaybackState.Cancelled)
					end
				end
			end
			s.lost = nil
			s.state = Enum.PlaybackState.Playing
			table.insert(active, self)
		end,
		Pause = function(self)
			if self.__state.state == Enum.PlaybackState.Playing then
				self.__state.state = Enum.PlaybackState.Paused
				table.remove(active, table.find(active, self))
			end
		end,
		Cancel = function(self)
			local state = self.__state.state
			if state == Enum.PlaybackState.Playing or state == Enum.PlaybackState.Paused or state == Enum.PlaybackState.Delayed then
				finish(self, Enum.PlaybackState.Cancelled)
			end
			self.__state.elapsed = 0
		end,
	}
	function K.stepTweens(dt)
		if #active == 0 then
			return
		end
		for _, tween in table.clone(active) do
			local s = tween.__state
			if s.state == Enum.PlaybackState.Playing then
				local info = s.info
				s.elapsed += dt
				local at = s.elapsed - info.DelayTime
				if at >= 0 then
					local previous = K.ctx
					K.ctx = s.ctx
					local inst = s.inst
					if not next(s.start) then
						for name in s.goal do
							s.start[name] = inst[name]
						end
					end
					local cycle = math.max(info.Time, 1e-6) * (if info.Reverses then 2 else 1)
					local cycles = if info.RepeatCount < 0 then math.huge else info.RepeatCount + 1
					local done = at >= cycle * cycles
					local phase = if done then (if info.Reverses then 0 else 1) else (at % cycle) / math.max(info.Time, 1e-6)
					if phase > 1 then
						phase = 2 - phase
					end
					local alpha = ease(phase, info.EasingStyle, info.EasingDirection)
					for name, goal in s.goal do
						if not (s.lost and s.lost[name]) then
							local value = if done and not info.Reverses then goal else lerp(s.start[name], goal, alpha)
							local ok, err = pcall(function()
								inst[name] = value
							end)
							if not ok then
								K.record("error", "Tween " .. name .. ": " .. tostring(err))
							end
						end
					end
					K.ctx = previous
					if done and s.state == Enum.PlaybackState.Playing then
						finish(tween, Enum.PlaybackState.Completed)
					end
				end
			end
		end
	end

	-- ================= Debris =================
	methods.Debris = {
		AddItem = function(_, inst, lifetime)
			K.after(lifetime or 10, function()
				inst:Destroy()
			end)
		end,
	}
	methods.Debris.addItem = methods.Debris.AddItem

	-- ================= HttpService =================
	methods.HttpService = {
		GenerateGUID = function(_, braces)
			local text = ("xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx"):gsub("[xy]", function(mark)
				local value = if mark == "x" then K.random:NextInteger(0, 15) else K.random:NextInteger(8, 11)
				return string.format("%X", value)
			end)
			return if braces == false then text else "{" .. text .. "}"
		end,
		JSONEncode = function(_, value)
			return Values.jsonEncode(value, K)
		end,
		JSONDecode = function(_, text)
			return Values.jsonDecode(text)
		end,
		UrlEncode = function(_, text)
			return (text:gsub("[^%w%-_%.~]", function(char)
				return string.format("%%%02X", char:byte())
			end))
		end,
		RequestAsync = function()
			error("Http requests are not enabled. Enable via game settings", 3)
		end,
		GetAsync = function()
			error("Http requests are not enabled. Enable via game settings", 3)
		end,
		PostAsync = function()
			error("Http requests are not enabled. Enable via game settings", 3)
		end,
	}

	-- ================= DataStore =================
	local MAX_KEY, MAX_VALUE = 50, 4194304
	local function storable(value, path)
		local kind = typeof(value)
		if kind == "table" then
			local total, numeric = 0, 0
			for key in value do
				total += 1
				if type(key) == "number" then
					numeric += 1
				elseif type(key) ~= "string" then
					error("104: Cannot store " .. typeof(key) .. " key in data store (" .. path .. ")", 0)
				end
			end
			if numeric > 0 and (numeric < total or #value ~= numeric) then
				error("104: Cannot store mixed or sparse array in data store (" .. path .. ")", 0)
			end
			local out = {}
			for key, item in value do
				out[key] = storable(item, path .. "." .. tostring(key))
			end
			return out
		elseif kind == "string" then
			if not utf8.len(value) then
				error("104: Cannot store string in data store. Data stores can only accept valid UTF-8 characters. (" .. path .. ")", 0)
			end
			return value
		elseif kind == "number" then
			if value ~= value or math.abs(value) == math.huge then
				error("104: Cannot store NaN/inf in data store (" .. path .. ")", 0)
			end
			return value
		elseif kind == "boolean" then
			return value
		end
		error("104: Cannot store " .. kind .. " in data store. Data stores can only accept valid UTF-8 characters. (" .. path .. ")", 0)
	end
	local function clone(value)
		if type(value) ~= "table" then
			return value
		end
		local out = {}
		for key, item in value do
			out[key] = clone(item)
		end
		return out
	end

	local store = K.datastore
	local function bucket(kind)
		-- cota do motor: 60 + 10 por jogador, por minuto, por tipo de pedido; acumula até 3 minutos
		local rate = (60 + 10 * #K.players.__kids) / 60
		local entry = K.budgets[kind]
		if not entry then
			entry = { tokens = rate * 60, at = K.now }
			K.budgets[kind] = entry
		end
		entry.tokens = math.min(rate * 180, entry.tokens + (K.now - entry.at) * rate)
		entry.at = K.now
		return entry, rate
	end
	K.budgets = {}
	local function request(kind, name, key)
		if type(key) ~= "string" or key == "" then
			error("101: Key name can't be empty.", 4)
		elseif #key > MAX_KEY then
			error("102: Key name exceeds the 50 character limit.", 4)
		end
		if not K.ctx.isServer then
			error("DataStore can't be accessed from client", 4)
		end
		local entry, rate = bucket(kind)
		if entry.tokens < 1 then
			K.record("warn", "DataStore request was added to queue. If request queue fills, further requests will be dropped. Key = " .. key)
			K.latency((1 - entry.tokens) / rate)
			entry = bucket(kind)
		end
		entry.tokens -= 1
		store.calls += 1
		table.insert(store.history, { at = K.now, kind = kind, store = name, key = key })
		K.latency(store.latency)
		if store.failing > 0 then
			store.failing -= 1
			error("502: API Services rejected request with error. HTTP 502 (Bad Gateway)", 4)
		end
	end
	local function table_(self)
		local id = self.__state.id
		store.data[id] = store.data[id] or {}
		return store.data[id], id
	end
	local function keyInfo(record)
		local info = K.create("DataStoreKeyInfo")
		info.__state = record
		return info
	end
	getters.DataStoreKeyInfo = {
		Version = function(self)
			return tostring(self.__state.version)
		end,
		CreatedTime = function(self)
			return self.__state.created
		end,
		UpdatedTime = function(self)
			return self.__state.updated
		end,
	}
	methods.DataStoreKeyInfo = {
		GetUserIds = function(self)
			return clone(self.__state.userIds or {})
		end,
		GetMetadata = function(self)
			return clone(self.__state.metadata or {})
		end,
	}
	local function write(self, key, value, userIds)
		local data = table_(self)
		local clean = storable(value, key)
		if self.__class == "OrderedDataStore" and (type(clean) ~= "number" or clean % 1 ~= 0) then
			error("103: OrderedDataStore only accepts integers", 4)
		end
		if #Values.jsonEncode(clean, K) > MAX_VALUE then
			error("105: Serialized value exceeds 4194304 character limit.", 4)
		end
		local record = data[key] or { version = 0, created = K.wallTime() * 1000 }
		record.version += 1
		record.updated = K.wallTime() * 1000
		record.value = clean
		record.userIds = userIds
		data[key] = record
		return record
	end
	methods.GlobalDataStore = {
		GetAsync = function(self, key)
			request("Get", self.__state.id, key)
			local record = table_(self)[key]
			if not record or record.value == nil then
				return nil
			end
			return clone(record.value), keyInfo(record)
		end,
		SetAsync = function(self, key, value, userIds)
			request("Set", self.__state.id, key)
			if value == nil then
				error("103: nil is not allowed in data stores", 3)
			end
			return tostring(write(self, key, value, userIds).version)
		end,
		UpdateAsync = function(self, key, transform)
			request("Update", self.__state.id, key)
			local record = table_(self)[key]
			local thread = coroutine.create(transform)
			K.threadCtx[thread] = K.ctx
			local result = table.pack(coroutine.resume(thread, record and clone(record.value) or nil, record and keyInfo(record) or nil))
			if not result[1] then
				error(result[2], 0)
			elseif coroutine.status(thread) ~= "dead" then
				coroutine.close(thread)
				error("Callbacks cannot yield", 3)
			end
			if result[2] == nil then
				return nil -- devolver nil cancela a escrita
			end
			record = write(self, key, result[2], result[3])
			return clone(record.value), keyInfo(record)
		end,
		RemoveAsync = function(self, key)
			request("Set", self.__state.id, key)
			local data = table_(self)
			local record = data[key]
			data[key] = nil
			if record then
				return record.value, keyInfo(record)
			end
			return nil
		end,
		IncrementAsync = function(self, key, delta, userIds)
			request("Set", self.__state.id, key)
			local record = table_(self)[key]
			local current = record and record.value or 0
			if type(current) ~= "number" then
				error("106: Attempt to increment a non-integer value", 3)
			end
			return write(self, key, current + (delta or 1), userIds).value
		end,
	}
	methods.OrderedDataStore = {
		GetSortedAsync = function(self, ascending, pageSize, minValue, maxValue)
			request("GetSorted", self.__state.id, "pagina")
			local list = {}
			for key, record in table_(self) do
				if (minValue == nil or record.value >= minValue) and (maxValue == nil or record.value <= maxValue) then
					table.insert(list, { key = key, value = record.value })
				end
			end
			table.sort(list, function(a, b)
				if a.value == b.value then
					return a.key < b.key
				end
				return if ascending then a.value < b.value else a.value > b.value
			end)
			local pages = K.create("DataStorePages")
			pages.__state = { list = list, size = pageSize, page = 1 }
			return pages
		end,
	}
	getters.Pages = {
		IsFinished = function(self)
			local s = self.__state
			return s.page * s.size >= #s.list
		end,
	}
	methods.Pages = {
		GetCurrentPage = function(self)
			local s = self.__state
			return table.move(s.list, (s.page - 1) * s.size + 1, math.min(#s.list, s.page * s.size), 1, {})
		end,
		AdvanceToNextPageAsync = function(self)
			if self.IsFinished then
				error("No pages to advance to", 3)
			end
			K.latency(store.latency)
			self.__state.page += 1
		end,
	}
	local handles = {}
	local function openStore(class, name, scope)
		if type(name) ~= "string" or name == "" or #name > MAX_KEY then
			error("DataStore name can't be empty or longer than 50 characters", 4)
		end
		local id = class .. "/" .. name .. "/" .. (scope or "global")
		if not handles[id] then
			handles[id] = K.create(class)
			handles[id].__state = { id = id }
		end
		return handles[id]
	end
	methods.DataStoreService = {
		GetDataStore = function(_, name, scope)
			return openStore("DataStore", name, scope)
		end,
		GetGlobalDataStore = function()
			return openStore("DataStore", "global")
		end,
		GetOrderedDataStore = function(_, name, scope)
			return openStore("OrderedDataStore", name, scope)
		end,
		GetRequestBudgetForRequestType = function(_, kind)
			local short = { GetAsync = "Get", SetIncrementAsync = "Set", UpdateAsync = "Update", GetSortedAsync = "GetSorted" }
			return math.floor(bucket(short[kind.Name] or kind.Name).tokens)
		end,
	}

	-- ================= Sound =================
	local playing = {}
	K.playingSounds = playing
	local function soundPlay(self, from)
		if self.SoundId == "" and self.__state ~= "mudo" then
			self.__state = "mudo"
			K.record("warn", "Sound sem SoundId: " .. K.fullName(self))
		end
		self.__props.TimePosition = from
		playing[self] = K.ctx
		K.set(self, "Playing", true)
		K.emit(self, if from == 0 then "Played" else "Resumed", nil, self.SoundId)
	end
	local function soundStop(self, event)
		if playing[self] then
			playing[self] = nil
			K.set(self, "Playing", false)
			K.emit(self, event, nil, self.SoundId)
		end
	end
	methods.Sound = {
		Play = function(self)
			soundPlay(self, 0)
		end,
		Stop = function(self)
			soundStop(self, "Stopped")
			self.__props.TimePosition = 0
		end,
		Pause = function(self)
			soundStop(self, "Paused")
		end,
		Resume = function(self)
			soundPlay(self, self.__props.TimePosition or 0)
		end,
	}
	getters.Sound = {
		IsPlaying = function(self)
			return playing[self] ~= nil
		end,
		Playing = function(self)
			return playing[self] ~= nil
		end,
	}
	setters.Sound = {
		Playing = function(self, value)
			if value and not playing[self] then
				soundPlay(self, self.__props.TimePosition or 0)
			elseif not value then
				soundStop(self, "Paused")
			end
		end,
	}
	function K.stepSounds(dt)
		for sound in table.clone(playing) do
			if sound.__locked or not sound.__root then
				playing[sound] = nil
			else
				local props = sound.__props
				local at = (props.TimePosition or 0) + dt * (props.PlaybackSpeed or 1)
				local length = sound.TimeLength
				if at >= length then
					if sound.Looped then
						at %= length
						K.emit(sound, "DidLoop", nil, sound.SoundId, 1)
					else
						at = 0
						playing[sound] = nil
						K.set(sound, "Playing", false)
						K.emit(sound, "Ended", nil, sound.SoundId)
					end
				end
				props.TimePosition = at
			end
		end
	end
	local listener
	methods.SoundService = {
		PlayLocalSound = function(_, sound)
			if sound.__class ~= "Sound" then
				error("PlayLocalSound: esperado Sound", 3)
			end
		end,
		GetListener = function()
			return table.unpack(listener or { Enum.ListenerType.Camera })
		end,
		SetListener = function(_, ...)
			listener = { ... }
		end,
		GetMixerTime = function()
			return K.now
		end,
	}

	-- ================= Lighting =================
	getters.Lighting = {
		TimeOfDay = function(self)
			local clock = self.ClockTime
			return string.format("%02d:%02d:%02d", clock // 1, clock * 60 % 60 // 1, clock * 3600 % 60 // 1)
		end,
	}
	setters.Lighting = {
		TimeOfDay = function(self, value)
			local hour, minute, second = value:match("^(%d+):?(%d*):?(%d*)$")
			if not hour then
				error("Unable to cast string to TimeOfDay", 3)
			end
			self.ClockTime = (tonumber(hour) + (tonumber(minute) or 0) / 60 + (tonumber(second) or 0) / 3600) % 24
		end,
	}
	methods.Lighting = {
		GetMinutesAfterMidnight = function(self)
			return self.ClockTime * 60
		end,
		SetMinutesAfterMidnight = function(self, minutes)
			self.ClockTime = minutes / 60 % 24
		end,
		GetSunDirection = function(self)
			local angle = (self.ClockTime - 6) / 24 * 2 * pi
			return Vector3.new(math.cos(angle), math.sin(angle), 0)
		end,
		GetMoonDirection = function(self)
			return -self:GetSunDirection()
		end,
		GetMoonPhase = function()
			return 0.75
		end,
	}

	-- ================= conteúdo =================
	local missing = {}
	-- rbxasset:// só vale para o que está em docs/EMBUTIDOS.md; id numérico inventado também é apontado.
	local builtin = {}
	do -- lido já: dentro de uma escrita de propriedade a leitura de arquivo não poderia suspender
		local path = require("./Load").root .. "/docs/EMBUTIDOS.md"
		if fs.isFile(path) then
			for name in fs.readFile(path):gmatch("`([%w_%-]+%.%w+)`") do
				builtin[name] = true
			end
		end
	end
	function K.checkAsset(inst, key, uri)
		if type(uri) ~= "string" or uri == "" or missing[uri] then
			return
		end
		if uri:match("^rbxasset://fonts/") or uri:match("^rbxassetid://%d+$") or uri:match("^https?://") or uri:match("^rbxthumb://") then
			return
		end
		local file = uri:match("^rbxasset://.*/([^/]+)$")
		if file and (builtin[file] or next(builtin) == nil) then
			return
		end
		missing[uri] = true
		K.record("error", K.fullName(inst) .. "." .. key .. ": recurso desconhecido " .. uri)
	end
	for class, keys in
		{
			Sound = { "SoundId" },
			ImageLabel = { "Image" },
			ImageButton = { "Image" },
			ParticleEmitter = { "Texture" },
			Beam = { "Texture" },
			Trail = { "Texture" },
			Decal = { "Texture" },
			MeshPart = { "MeshId", "TextureID" },
			SpecialMesh = { "TextureId" },
			FileMesh = { "MeshId" },
		}
	do
		for _, key in keys do
			afters[class] = afters[class] or {}
			afters[class][key] = function(self, value)
				K.checkAsset(self, key, value)
			end
		end
	end
	methods.ContentProvider = {
		PreloadAsync = function(_, list, callback)
			K.latency(0.05)
			for _, item in list do
				local id = if type(item) == "string" then item else ""
				if callback then
					callback(id, Enum.AssetFetchStatus.Success)
				end
			end
		end,
		GetAssetFetchStatus = function()
			return Enum.AssetFetchStatus.Success
		end,
		Preload = function() end,
	}
	getters.ContentProvider = { RequestQueueSize = function()
		return 0
	end }

	-- ================= animação =================
	methods.Animator = {
		LoadAnimation = function(self, animation)
			if not self.__root then
				error("LoadAnimation requires the Animator object to be a descendant of the game object", 3)
			end
			local track = K.create("AnimationTrack", self.__owner)
			track.__state = { animation = animation, at = 0, playing = false, looped = false }
			return track
		end,
		GetPlayingAnimationTracks = function()
			return {}
		end,
		StepAnimations = function() end,
	}
	methods.Humanoid = methods.Humanoid or {}
	getters.AnimationTrack = {
		IsPlaying = function(self)
			return self.__state.playing
		end,
		Animation = function(self)
			return self.__state.animation
		end,
		Length = function()
			return 1
		end,
	}
	methods.AnimationTrack = {
		Play = function(self)
			self.__state.playing = true
		end,
		Stop = function(self)
			if self.__state.playing then
				self.__state.playing = false
				K.emit(self, "Stopped", nil)
				K.emit(self, "Ended", nil)
			end
		end,
		AdjustSpeed = function() end,
		AdjustWeight = function() end,
		GetMarkerReachedSignal = function(self, name)
			return K.signalOf(self, "marker:" .. name)
		end,
		GetTimeOfKeyframe = function()
			return 0
		end,
	}
	methods.ParticleEmitter = { Emit = function() end, Clear = function() end }
	methods.Trail = { Clear = function() end }

	-- ================= texto =================
	-- Largura média de um caractere em relação à altura, por família: suficiente para achar estouro de texto.
	local FONT_WIDTH = { SpecialElite = 0.56, RobotoMono = 0.6, Oswald = 0.42, Highway = 0.5, Kalam = 0.48, PermanentMarker = 0.58, Code = 0.55, RobotoCondensed = 0.42 }
	local LINE_HEIGHT = { Kalam = 1.6, Oswald = 1.48 }
	local function fontName(font)
		if typeof(font) == "EnumItem" then
			return font.Name
		end
		return font.Family:match("([^/]+)%.json$") or ""
	end
	function K.textSize(text, size, font, width)
		local name = fontName(font)
		local advance = (FONT_WIDTH[name] or 0.5) * size
		local height = (LINE_HEIGHT[name] or 1.17) * size
		local lines, widest = 0, 0
		for _, paragraph in text:split("\n") do
			local current = 0
			lines += 1
			for word in paragraph:gmatch("%S+%s*") do
				local bare = (utf8.len((word:gsub("%s+$", ""))) or #word) * advance
				if current > 0 and current + bare > width then
					widest = math.max(widest, current)
					lines += 1
					current = 0
				end
				current += (utf8.len(word) or #word) * advance
			end
			widest = math.max(widest, current)
		end
		return roblox.Vector2.new(math.min(math.ceil(widest), math.max(width, 0)), math.ceil(lines * height)), lines
	end
	methods.TextService = {
		GetTextSize = function(_, text, size, font, frame)
			return (K.textSize(text, size, font, if frame.X <= 0 then math.huge else frame.X))
		end,
		GetTextBoundsAsync = function(_, params)
			return (K.textSize(params.Text, params.Size, params.Font, if params.Width <= 0 then math.huge else params.Width))
		end,
		FilterStringAsync = function(_, text, userId)
			K.latency(0.05)
			local result = K.create("TextFilterResult")
			result.__state = { text = text, from = userId }
			return result
		end,
	}
	local function filtered(self)
		return self.__state.text
	end
	methods.TextFilterResult = {
		GetNonChatStringForBroadcastAsync = filtered,
		GetNonChatStringForUserAsync = filtered,
		GetChatForUserAsync = filtered,
	}

	-- ================= serviços menores =================
	methods.PolicyService = {
		GetPolicyInfoForPlayerAsync = function()
			K.latency(0.05)
			return { ArePaidRandomItemsRestricted = false, AllowedExternalLinkReferences = {}, IsPaidItemTradingAllowed = true, IsSubjectToChinaPolicies = false }
		end,
	}
	methods.MarketplaceService = {
		UserOwnsGamePassAsync = function()
			K.latency(0.05)
			return false
		end,
	}
	methods.BadgeService = {
		UserHasBadgeAsync = function()
			K.latency(0.05)
			return false
		end,
		AwardBadgeAsync = function()
			K.latency(0.05)
			return true
		end,
	}
	methods.HapticService = {
		IsVibrationSupported = function()
			return false
		end,
		IsMotorSupported = function()
			return false
		end,
		SetMotor = function() end,
		GetMotor = function()
			return 0
		end,
	}
	local topics = {}
	methods.MessagingService = {
		SubscribeAsync = function(_, topic, callback)
			topics[topic] = topics[topic] or K.newSignal("Topic " .. topic)
			return topics[topic]:Connect(callback)
		end,
		PublishAsync = function(_, topic, data)
			local signal = topics[topic]
			if signal then
				K.after(K.network.latency, function()
					K.fire(signal, nil, nil, { Data = data, Sent = K.wallTime() })
				end)
			end
		end,
	}
	methods.TextChatService = {
		DisplayBubble = function() end,
		CanUserChatAsync = function()
			return true
		end,
		CanUsersChatAsync = function()
			return true
		end,
	}
	methods.TextChannel = {
		DisplaySystemMessage = function(self, text)
			local message = K.create("TextChatMessage", K.ctx.player and K.ctx)
			message.__props.Text = text
			K.emit(self, "MessageReceived", K.ctx, message)
			return message
		end,
		SendAsync = function(self, text)
			K.latency(K.network.latency)
			local message = K.create("TextChatMessage")
			message.__props.Text = text
			K.emit(self, "MessageReceived", nil, message)
			return message
		end,
		AddUserAsync = function(self, userId)
			local source = K.create("TextSource")
			source.__props.UserId = userId
			K.setParent(source, self, 3)
			return source, true
		end,
	}
	methods.StarterGui = {
		SetCore = function(_, name)
			if K.ctx.isServer then
				error("SetCore must be called from a local script", 3)
			end
			K.ctx.coreSet = K.ctx.coreSet or {}
			K.ctx.coreSet[name] = true
		end,
		GetCore = function()
			return nil
		end,
		SetCoreGuiEnabled = function(_, kind, enabled)
			K.ctx.coreGui = K.ctx.coreGui or {}
			K.ctx.coreGui[kind.Name] = enabled
			if kind.Name == "All" then
				table.clear(K.ctx.coreGui)
				K.ctx.coreGui.All = enabled
			end
		end,
		GetCoreGuiEnabled = function(_, kind)
			local known = K.ctx.coreGui or {}
			if known[kind.Name] ~= nil then
				return known[kind.Name]
			end
			return known.All ~= false
		end,
	}
	getters.Workspace = {
		DistributedGameTime = function()
			return K.now
		end,
		CurrentCamera = function(self, member)
			-- cada cliente tem a própria câmera
			local ctx = K.ctx
			return if ctx.isServer then nil else (K.get(self, "CurrentCamera") or ctx.camera)
		end,
	}
	methods.Workspace = {
		GetServerTimeNow = function()
			return K.wallTime()
		end,
		GetRealPhysicsFPS = function()
			return 60
		end,
	}

	-- ================= DataModel =================
	methods.DataModel = {
		BindToClose = function(_, fn)
			if not K.ctx.isServer then
				error("BindToClose can only be called on the server", 3)
			end
			table.insert(K.closers, fn)
		end,
		IsLoaded = function()
			return true
		end,
	}
	K.closers = {}
	getters.DataModel = {
		PlaceId = function()
			return options.placeId or 0
		end,
		GameId = function()
			return 0
		end,
		JobId = function()
			return "sim-" .. tostring(options.seed or 1)
		end,
		Workspace = function()
			return K.workspace
		end,
		PrivateServerId = function()
			return ""
		end,
		CreatorId = function()
			return 0
		end,
	}
	local function getService(self, name)
		if type(name) ~= "string" then
			error("Argument 1 missing or nil", 2)
		end
		local known = K.services[name]
		if known then
			return known
		end
		local class = K.classOf(name)
		if not class or not class.info.service then
			error("'" .. name .. "' is not a valid Service name", 2)
		end
		return K.addService(name)
	end
	methods.ServiceProvider = {
		GetService = getService,
		getService = getService,
		FindService = function(_, name)
			return K.services[name]
		end,
	}

	local LAYERS = { Workspace = true, Players = true }
	function K.addService(name)
		local previous = K.ctx
		K.ctx = K.server
		local service = K.create(name)
		service.__serverOnly = name == "ServerStorage" or name == "ServerScriptService"
		K.services[name] = service
		if name == "Workspace" then
			K.workspace = service
		elseif name == "Players" then
			K.players = service
		end
		K.setParent(service, K.game, 3)
		service.__lockParent = true
		K.ctx = previous
		return service
	end
	K.serviceOrder = LAYERS
end
