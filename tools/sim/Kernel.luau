--!nocheck
--[[
	Kernel — núcleo do motor simulado: contextos, relógio virtual, threads, sinais (modo Deferred) e instâncias.

	CONTEXTOS: K.ctx é o contexto que está executando (servidor ou um cliente). Toda thread guarda o contexto em que nasceu.
	Uma instância é UM objeto só, compartilhado. O que muda por cliente fica fora dela:
	  ctx.ov[inst]     propriedades/atributos/Parent escritos por aquele cliente em instância do servidor
	  ctx.extra[inst]  filhos que só aquele cliente enxerga
	  ctx.gone[inst]   filhos do servidor que aquele cliente moveu ou destruiu
	Instância criada em cliente tem __owner = ctx e é invisível fora dele.
]]
local roblox = require("@lune/roblox")
local Api = require("./Api")

local EPS = 1e-6
local MAX_REENTRY = 80 -- mesmo limite do motor para eventos adiados que se realimentam
local NIL = table.freeze({}) -- "apagado nesta sobreposição"

local Kernel = {}

-- Tipos de tabela que typeof() precisa reconhecer: metatable -> nome
local TYPE_NAMES = setmetatable({}, { __mode = "k" })
Kernel.TYPE_NAMES = TYPE_NAMES

local realTypeof = typeof
local function simTypeof(value)
	local kind = type(value)
	if kind == "table" then
		local meta = getmetatable(value)
		return if meta then TYPE_NAMES[meta] or "table" else "table"
	elseif kind == "userdata" then
		return realTypeof(value)
	end
	return kind
end
Kernel.typeof = simTypeof

local function describe(value)
	local kind = simTypeof(value)
	if kind == "Instance" then
		return "Instance"
	end
	return kind
end

function Kernel.new(options)
	local K = {
		now = 0,
		ctx = nil,
		log = {},
		NIL = NIL,
		typeof = simTypeof,
		mainThread = coroutine.running(),
		clients = {}, -- contextos de cliente vivos
		tagged = {}, -- tag -> lista de instâncias no DataModel
		stats = { steps = 0, resumes = 0, events = 0, raycasts = 0, remotes = 0, remoteBytes = 0 },
		guiVersion = 0,
		ancestryListeners = 0,
	}

	-- ================= registro =================
	local echo = not options.quiet
	function K.record(level, text, ctx)
		local entry = { level = level, text = text, at = K.now, ctx = (ctx or K.ctx).name }
		table.insert(K.log, entry)
		if echo then
			print(string.format("[%.2f %s %s] %s", K.now, entry.ctx, level, text))
		end
	end

	-- ================= contextos =================
	function K.newContext(name, isServer)
		return {
			name = name,
			isServer = isServer,
			ov = if isServer then nil else {},
			extra = {},
			gone = {},
			moved = 0,
			modules = {},
			tagged = {}, -- marcações que só existem neste cliente
			player = nil,
		}
	end
	K.server = K.newContext("servidor", true)
	K.ctx = K.server

	-- ================= threads e relógio =================
	local threadCtx = setmetatable({}, { __mode = "k" })
	K.threadCtx = threadCtx
	local sleeping = {} -- thread -> ficha de espera
	local heap, heapSize, sequence = {}, 0, 0
	local deferred, deferredHead, deferredTail = {}, 1, 0
	local depth = 0

	local function less(a, b)
		return a.t < b.t or (a.t == b.t and a.s < b.s)
	end
	local function push(entry)
		sequence += 1
		entry.s = sequence
		heapSize += 1
		local index = heapSize
		heap[index] = entry
		while index > 1 do
			local parent = index // 2
			if not less(heap[index], heap[parent]) then
				break
			end
			heap[index], heap[parent] = heap[parent], heap[index]
			index = parent
		end
	end
	local function pop()
		local top = heap[1]
		heap[1] = heap[heapSize]
		heap[heapSize] = nil
		heapSize -= 1
		local index = 1
		while true do
			local left = index * 2
			if left > heapSize then
				break
			end
			local child = if left < heapSize and less(heap[left + 1], heap[left]) then left + 1 else left
			if not less(heap[child], heap[index]) then
				break
			end
			heap[index], heap[child] = heap[child], heap[index]
			index = child
		end
		return top
	end

	function K.fail(err, thread, ctx)
		local trace = if thread then debug.traceback(thread) else debug.traceback()
		K.record("error", tostring(err) .. "\n" .. trace, ctx)
	end

	-- Retoma uma thread no contexto dado. Erro vira registro; nunca derruba o simulador.
	local function resume(thread, ctx, ...)
		local previous = K.ctx
		K.ctx = ctx
		K.stats.resumes += 1
		local ok, err = coroutine.resume(thread, ...)
		K.ctx = previous
		if not ok then
			K.fail(err, thread, ctx)
		end
		return ok
	end
	K.resume = resume

	local function toThread(fnOrThread, ctx)
		if type(fnOrThread) == "thread" then
			if not threadCtx[fnOrThread] then
				threadCtx[fnOrThread] = ctx
			end
			return fnOrThread
		elseif type(fnOrThread) ~= "function" then
			error("invalid argument #1 (function or thread expected, got " .. describe(fnOrThread) .. ")", 3)
		end
		local thread = coroutine.create(fnOrThread)
		threadCtx[thread] = ctx
		return thread
	end

	-- Fila do modo Deferred: roda depois que a thread atual para.
	function K.enqueue(thread, ctx, connection, ...)
		deferredTail += 1
		deferred[deferredTail] = { thread = thread, ctx = ctx, connection = connection, depth = depth + 1, args = table.pack(...) }
	end

	local draining = false
	function K.drain()
		if draining then
			return
		end
		draining = true
		while deferredHead <= deferredTail do
			local item = deferred[deferredHead]
			deferred[deferredHead] = nil
			deferredHead += 1
			local connection = item.connection
			if item.depth > MAX_REENTRY then
				K.record("error", "Maximum event re-entrancy depth exceeded" .. (if connection then " (" .. connection.__signal.__name .. ")" else ""), item.ctx)
			elseif connection then
				-- Disconnect() explícito descarta o que estava na fila; Destroy() não.
				if not connection.__dropped then
					depth = item.depth
					local thread = connection.__thread
					if thread then
						sleeping[thread] = nil
						if coroutine.status(thread) == "suspended" then
							resume(thread, item.ctx, table.unpack(item.args, 1, item.args.n))
						end
					else
						thread = coroutine.create(connection.__fn)
						threadCtx[thread] = item.ctx
						resume(thread, item.ctx, table.unpack(item.args, 1, item.args.n))
					end
				end
			elseif coroutine.status(item.thread) == "suspended" and not item.cancelled then
				depth = item.depth
				resume(item.thread, item.ctx, table.unpack(item.args, 1, item.args.n))
			end
		end
		deferredHead, deferredTail = 1, 0
		depth = 0
		draining = false
	end

	-- Chama fn (função do simulador, não do jogo) no contexto dado depois de `seconds`.
	function K.after(seconds, fn, ctx)
		local entry = { t = K.now + math.max(seconds, 0), fn = fn, ctx = ctx or K.ctx }
		push(entry)
		return entry
	end

	function K.spawn(ctx, fnOrThread, ...)
		local thread = toThread(fnOrThread, ctx)
		resume(thread, threadCtx[thread], ...)
		return thread
	end

	local function assertYieldable(what)
		if coroutine.running() == K.mainThread then
			error(what .. " foi chamado direto do teste, que não pode esperar. Use sim:exec(função) ou sim:run(segundos).", 3)
		end
	end
	K.assertYieldable = assertYieldable

	-- Suspende a thread atual por `seconds` virtuais e devolve o tempo decorrido.
	function K.sleep(seconds)
		assertYieldable("task.wait")
		local thread = coroutine.running()
		local started = K.now
		local entry = { t = K.now + math.max(seconds or 0, EPS * 2), thread = thread, ctx = K.ctx }
		sleeping[thread] = entry
		push(entry)
		coroutine.yield()
		return K.now - started
	end

	-- Latência de método que espera (DataStore, HttpService...). Direto do teste, não espera.
	function K.latency(seconds)
		if coroutine.running() ~= K.mainThread and seconds > 0 then
			K.sleep(seconds)
		end
	end

	local task = {}
	K.task = task
	function task.spawn(fnOrThread, ...)
		local thread = toThread(fnOrThread, K.ctx)
		sleeping[thread] = nil
		resume(thread, threadCtx[thread], ...)
		return thread
	end
	function task.defer(fnOrThread, ...)
		local thread = toThread(fnOrThread, K.ctx)
		K.enqueue(thread, threadCtx[thread], nil, ...)
		return thread
	end
	function task.delay(seconds, fnOrThread, ...)
		if seconds ~= nil and type(seconds) ~= "number" then
			error("invalid argument #1 to 'delay' (number expected, got " .. describe(seconds) .. ")", 2)
		end
		local thread = toThread(fnOrThread, K.ctx)
		local entry = { t = K.now + math.max(seconds or 0, EPS * 2), thread = thread, ctx = threadCtx[thread], args = table.pack(...) }
		sleeping[thread] = entry
		push(entry)
		return thread
	end
	function task.wait(seconds)
		if seconds ~= nil and type(seconds) ~= "number" then
			error("invalid argument #1 to 'wait' (number expected, got " .. describe(seconds) .. ")", 2)
		end
		return K.sleep(seconds)
	end
	function task.cancel(thread)
		if type(thread) ~= "thread" then
			error("invalid argument #1 to 'cancel' (thread expected, got " .. describe(thread) .. ")", 2)
		end
		local status = coroutine.status(thread)
		if status == "running" or status == "normal" then
			error("cannot cancel thread", 2)
		end
		sleeping[thread] = nil
		if status == "suspended" then
			coroutine.close(thread)
		end
	end
	function task.synchronize() end
	function task.desynchronize() end

	-- Acorda quem venceu o prazo neste passo.
	function K.wake()
		local limit = K.now + EPS
		while heapSize > 0 and heap[1].t <= limit do
			local entry = pop()
			if entry.fn then
				if not entry.cancelled then
					local previous = K.ctx
					K.ctx = entry.ctx
					local ok, err = xpcall(entry.fn, function(e)
						return tostring(e) .. "\n" .. debug.traceback()
					end)
					K.ctx = previous
					if not ok then
						K.record("error", err, entry.ctx)
					end
					K.drain()
				end
			else
				local thread = entry.thread
				if sleeping[thread] == entry then
					sleeping[thread] = nil
					if coroutine.status(thread) == "suspended" then
						if entry.args then
							resume(thread, entry.ctx, table.unpack(entry.args, 1, entry.args.n))
						else
							resume(thread, entry.ctx)
						end
						K.drain()
					end
				end
			end
		end
	end

	-- ================= sinais =================
	local ConnectionMeta = {}
	ConnectionMeta.__index = ConnectionMeta
	TYPE_NAMES[ConnectionMeta] = "RBXScriptConnection"
	ConnectionMeta.__tostring = function()
		return "Connection"
	end
	local function detach(connection)
		connection.Connected = false
		local list = connection.__signal.__conns
		local index = table.find(list, connection)
		if index then
			table.remove(list, index)
		end
		if connection.__signal.__name == "AncestryChanged" then
			K.ancestryListeners -= 1
		end
	end
	function ConnectionMeta.Disconnect(self)
		self.__dropped = true
		if self.Connected then
			detach(self)
		end
	end
	ConnectionMeta.disconnect = ConnectionMeta.Disconnect

	local SignalMeta = {}
	TYPE_NAMES[SignalMeta] = "RBXScriptSignal"
	SignalMeta.__tostring = function(self)
		return "Signal " .. self.__name
	end
	local signalMethods = {}
	SignalMeta.__index = function(self, key)
		local method = signalMethods[key]
		if method then
			return method
		end
		error(tostring(key) .. " is not a valid member of RBXScriptSignal", 2)
	end
	SignalMeta.__newindex = function(_, key)
		error(tostring(key) .. " cannot be assigned to", 2)
	end

	function K.newSignal(name, inst)
		return setmetatable({ __name = name, __inst = inst, __conns = {}, __onConnect = false }, SignalMeta)
	end
	local function connect(self, fn, thread)
		local connection = setmetatable({ Connected = true, __signal = self, __fn = fn, __thread = thread, __ctx = K.ctx, __dropped = false }, ConnectionMeta)
		table.insert(self.__conns, connection)
		if self.__name == "AncestryChanged" then
			K.ancestryListeners += 1
		end
		if self.__onConnect then
			self.__onConnect(self, connection)
		end
		return connection
	end
	function signalMethods.Connect(self, fn)
		if type(fn) ~= "function" then
			error("Attempt to connect failed: Passed value is not a function", 2)
		end
		return connect(self, fn)
	end
	signalMethods.connect = signalMethods.Connect
	signalMethods.ConnectParallel = signalMethods.Connect
	function signalMethods.Once(self, fn)
		if type(fn) ~= "function" then
			error("Attempt to connect failed: Passed value is not a function", 2)
		end
		local connection = connect(self, fn)
		connection.__once = true
		return connection
	end
	function signalMethods.Wait(self)
		assertYieldable("RBXScriptSignal:Wait")
		local connection = connect(self, nil, coroutine.running())
		connection.__once = true
		return coroutine.yield()
	end
	signalMethods.wait = signalMethods.Wait

	-- Dispara para todos os contextos (only = nil) ou só para um. `skip(ctx)` permite pular quem tem sobreposição.
	function K.fire(signal, only, skip, ...)
		local list = signal.__conns
		if #list == 0 then
			return
		end
		K.stats.events += 1
		local once
		for _, connection in list do
			local ctx = connection.__ctx
			if (not only or ctx == only) and not (skip and skip(ctx)) then
				K.enqueue(nil, ctx, connection, ...)
				if connection.__once then
					once = once or {}
					table.insert(once, connection)
				end
			end
		end
		if once then
			for _, connection in once do
				detach(connection)
			end
		end
	end
	local fire = K.fire

	-- ================= instâncias =================
	local Instances = {}
	K.InstanceMeta = Instances
	TYPE_NAMES[Instances] = "Instance"

	local methods = {} -- [classe][nome] = função
	local getters = {} -- [classe][nome] = função(self)
	local setters = {} -- [classe][nome] = função(self, valor) (substitui a gravação comum)
	local afters = {} -- [classe][nome] = função(self, valor, anterior) depois de gravar
	local inits = {} -- [classe] = função(self)
	K.methods, K.getters, K.setters, K.afters, K.inits = methods, getters, setters, afters, inits

	local classes = {}
	local Enum = roblox.Enum

	local function lookup(book, info, key)
		for _, name in info.chain do
			local entry = book[name]
			if entry and entry[key] ~= nil then
				return entry[key]
			end
		end
		return nil
	end

	-- ----- conferência de tipos -----
	local NUMERIC = { int = true, int64 = true, float = true, double = true }
	local ANY = { Variant = true, Tuple = true, ProtectedString = true, BinaryString = true, User = true, ContentId = true }

	local function castError(value, typeName, level)
		error("Unable to cast " .. describe(value) .. " to " .. typeName, level + 1)
	end

	-- Devolve o valor convertido como o motor faria, ou nil + true se for inválido.
	local function coerce(value, cat, typeName)
		if cat == "P" then
			if typeName == "bool" then
				if type(value) == "boolean" then
					return value
				end
			elseif NUMERIC[typeName] then
				if type(value) == "number" then
					if typeName == "int" or typeName == "int64" then
						return if value % 1 == 0 then value else (value >= 0 and math.floor(value) or math.ceil(value))
					end
					return value
				elseif type(value) == "string" and tonumber(value) then
					return tonumber(value)
				end
			elseif typeName == "string" then
				if type(value) == "string" then
					return value
				elseif type(value) == "number" then
					return tostring(value)
				end
			else
				return value
			end
			return nil, true
		elseif cat == "E" then
			if type(value) == "userdata" and realTypeof(value) == "EnumItem" then
				if tostring(value.EnumType) == typeName or tostring(value):find("^Enum%." .. typeName .. "%.") then
					return value
				end
			elseif type(value) == "string" then
				local item = Enum[typeName]:FromName(value)
				if item then
					return item
				end
			elseif type(value) == "number" then
				local item = Enum[typeName]:FromValue(value)
				if item then
					return item
				end
			end
			return nil, true
		elseif cat == "C" then
			if simTypeof(value) == "Instance" and (value.__info.is[typeName] or typeName == "Object" or typeName == "Instance" and not value.__object) then
				return value
			end
			return nil, true
		elseif cat == "D" then
			if ANY[typeName] then
				return value
			end
			local kind = simTypeof(value)
			if kind == typeName or typeName == "Function" and kind == "function" then
				return value
			elseif typeName == "Instances" and kind == "table" then
				return value
			elseif typeName == "Content" and kind == "string" then
				return roblox.Content.fromUri(value)
			elseif typeName == "UniqueId" or typeName == "CoordinateFrame" or typeName == "SecurityCapabilities" then
				return value
			end
			return nil, true
		end
		return value
	end
	K.coerce = coerce

	-- Envolve um método com a conferência de argumentos declarada na API.
	local function guard(fn, descriptor)
		local params = descriptor.params
		local count = #params
		if count == 0 or params[count].type == "Tuple" and count == 1 then
			return fn
		end
		local required = 0
		for index, param in params do
			if not param.optional and param.cat ~= "G" and param.cat ~= "C" and not ANY[param.type] then
				required = index
			end
		end
		local variadic = params[count].type == "Tuple"
		return function(self, ...)
			local given = select("#", ...)
			if given < required then
				error("Argument " .. (given + 1) .. " missing or nil", 2)
			end
			local args = { ... }
			for index = 1, if variadic then count - 1 else count do
				local value, param = args[index], params[index]
				if value == nil then
					if index <= required and not param.optional then
						error("Argument " .. index .. " missing or nil", 2)
					end
				elseif param.cat ~= "G" then
					local converted, bad = coerce(value, param.cat, param.type)
					if bad then
						castError(value, param.type, 2)
					end
					args[index] = converted
				end
			end
			return fn(self, table.unpack(args, 1, math.max(given, count)))
		end
	end

	-- Métodos chamados aos milhares por segundo conferem os próprios argumentos.
	local UNGUARDED = {
		FindFirstChild = true,
		GetAttribute = true,
		SetAttribute = true,
		IsA = true,
		WaitForChild = true,
		GetService = true,
		FindFirstChildOfClass = true,
		FindFirstChildWhichIsA = true,
		IsDescendantOf = true,
		Raycast = true,
		PivotTo = true,
		GetTagged = true,
		HasTag = true,
		FireClient = true,
		FireAllClients = true,
		FireServer = true,
	}

	-- Classe já resolvida para este simulador: membros + ganchos.
	local function classOf(name)
		local class = classes[name]
		if class then
			return class
		end
		local info = Api.class(name)
		if not info then
			return nil
		end
		class = { info = info, name = name, members = {} }
		for key, source in info.members do
			local member = { kind = source.kind, name = key, class = source.class, cat = source.cat, type = source.type, source = source }
			if source.kind == "p" then
				member.locked = source.x or source.n
				member.readonly = source.r
				member.protected = source.w
				member.get = lookup(getters, info, key)
				member.set = lookup(setters, info, key)
				member.after = lookup(afters, info, key)
			elseif source.kind == "m" then
				member.locked = source.x
				local fn = lookup(methods, info, key)
				if fn then
					member.fn = if UNGUARDED[key] then fn else guard(fn, source)
				else
					member.fn = function()
						error("sim: método ainda não simulado: " .. source.class .. ":" .. key, 2)
					end
				end
			else
				member.locked = source.x
			end
			class.members[key] = member
		end
		classes[name] = class
		return class
	end
	K.classOf = classOf

	-- ----- parentesco por contexto -----
	local EMPTY = table.freeze({})

	local function isServerOnly(inst)
		local root = inst.__root
		return root and root.__serverOnly == true
	end

	-- A instância existe para este contexto?
	function K.visible(inst, ctx)
		local owner = inst.__owner
		if ctx.isServer then
			return not owner
		end
		if owner then
			return owner == ctx
		end
		return not isServerOnly(inst) and (not inst.__private or inst.__private == ctx)
	end

	local function parentOf(inst)
		local ctx = K.ctx
		if ctx.moved and ctx.moved > 0 then
			local over = ctx.ov[inst]
			if over then
				local parent = over.Parent
				if parent ~= nil then
					return if parent == NIL then nil else parent
				end
			end
		end
		return inst.__parent or nil
	end
	K.parentOf = parentOf

	-- Lista de filhos vista pelo contexto atual. NÃO modificar o resultado.
	local function kidsOf(inst)
		local ctx = K.ctx
		if ctx.isServer or inst.__owner then
			return inst.__kids
		end
		if inst.__serverOnly then
			return EMPTY
		end
		local extra, gone = ctx.extra[inst], ctx.gone[inst]
		local private = inst.__hasPrivate
		if not extra and not gone and not private then
			return inst.__kids
		end
		local list = {}
		for _, kid in inst.__kids do
			if not (gone and gone[kid]) and not (kid.__private and kid.__private ~= ctx) then
				table.insert(list, kid)
			end
		end
		if extra then
			table.move(extra, 1, #extra, #list + 1, list)
		end
		return list
	end
	K.kidsOf = kidsOf

	local function fullName(inst)
		local parts = {}
		local current = inst
		while current and current ~= K.game do
			table.insert(parts, 1, current.Name)
			current = parentOf(current)
		end
		return if #parts > 0 then table.concat(parts, ".") else inst.Name
	end
	K.fullName = fullName

	-- ----- leitura -----
	local function readRaw(inst, member)
		local key = member.name
		local ctx = K.ctx
		if ctx.ov then
			local over = ctx.ov[inst]
			if over then
				local value = over[key]
				if value ~= nil then
					return if value == NIL then nil else value
				end
			end
		end
		local value = inst.__props[key]
		if value ~= nil then
			return if value == NIL then nil else value
		end
		return Api.default(inst.__class, member)
	end

	function K.get(inst, key) -- leitura crua, sem getter
		return readRaw(inst, inst.__members[key])
	end

	local function signalOf(inst, name)
		local signals = inst.__signals
		local signal = signals[name]
		if not signal then
			signal = K.newSignal(name, inst)
			signals[name] = signal
			local hook = K.signalHooks[name]
			if hook then
				hook(inst, signal)
			end
		end
		return signal
	end
	K.signalHooks = {}
	K.signalOf = signalOf

	function K.emit(inst, name, only, ...)
		local signal = rawget(inst, "__signals")[name]
		if signal then
			fire(signal, only, nil, ...)
		end
	end

	local function invalidMember(inst, key, level)
		error(tostring(key) .. " is not a valid member of " .. inst.__class .. ' "' .. fullName(inst) .. '"', level + 1)
	end

	-- Campos internos: sempre presentes (`false` = vazio) para não cair em __index; este conjunto cobre os raros criados depois.
	local INTERNAL = {
		__parent = true,
		__root = true,
		__owner = true,
		__private = true,
		__joint = true,
		__geo = true,
		__state = true,
		__lockParent = true,
		__layout = true,
		__character = true,
		__group = true,
	}

	Instances.__index = function(self, key)
		local member = self.__members[key]
		if member then
			local kind = member.kind
			if member.locked then
				error("The current thread cannot access '" .. key .. "' (lacking capability)", 2)
			end
			if kind == "p" then
				local get = member.get
				if get then
					return get(self, member)
				end
				return readRaw(self, member)
			elseif kind == "m" then
				return member.fn
			elseif kind == "e" then
				return signalOf(self, key)
			end
			error(key .. " is a callback member of " .. self.__class .. "; you can only set the callback value, get is not available", 2)
		end
		if INTERNAL[key] then
			return nil
		end
		if type(key) == "string" and not self.__object then
			for _, kid in kidsOf(self) do
				if kid.__name == key then
					return kid
				end
			end
		end
		invalidMember(self, key, 2)
	end

	-- ----- escrita -----
	local function hasOverride(inst, key)
		return function(ctx)
			local over = ctx.ov and ctx.ov[inst]
			return over ~= nil and over[key] ~= nil
		end
	end

	function K.notify(inst, key, only)
		local signals = inst.__signals
		local specific, changed = signals["$" .. key], signals.Changed
		if not specific and not changed then
			return
		end
		local skip = if only == nil then hasOverride(inst, key) else nil
		if specific then
			fire(specific, only, skip)
		end
		if changed then
			if inst.__info.is.ValueBase then
				if key == "Value" then
					fire(changed, only, skip, readRaw(inst, inst.__members.Value))
				end
			else
				fire(changed, only, skip, key)
			end
		end
	end

	-- Grava no lugar certo para o contexto atual. Devolve false se nada mudou.
	local function store(inst, member, value)
		local key = member.name
		local ctx = K.ctx
		local old = readRaw(inst, member)
		if old == value then
			return false
		end
		if not ctx.isServer and inst.__owner ~= ctx then
			local over = ctx.ov[inst]
			if not over then
				over = {}
				ctx.ov[inst] = over
			end
			over[key] = if value == nil then NIL else value
			if member.after then
				member.after(inst, value, old, ctx)
			end
			K.notify(inst, key, ctx)
		else
			inst.__props[key] = if value == nil then NIL else value
			if member.after then
				member.after(inst, value, old, nil)
			end
			K.notify(inst, key, nil)
		end
		return true
	end
	K.store = store

	-- Escrita interna do simulador: ignora somente-leitura, mas dispara eventos.
	function K.set(inst, key, value)
		return store(inst, inst.__members[key], value)
	end

	local function setProperty(self, member, value, level)
		local key = member.name
		if member.locked then
			error("The current thread cannot access '" .. key .. "' (lacking capability)", level + 1)
		end
		if member.readonly then
			error("Unable to assign property " .. key .. ". Property is read only", level + 1)
		end
		if member.protected then
			error("The current thread cannot write '" .. key .. "' (lacking capability)", level + 1)
		end
		if value == nil then
			if member.cat ~= "C" and member.type ~= "PhysicalProperties" and member.type ~= "Variant" then
				error("Unable to assign property " .. key .. ". " .. member.type .. " expected, got nil", level + 1)
			end
		else
			local converted, bad = coerce(value, member.cat, member.type)
			if bad then
				if member.cat == "E" then
					error('Invalid value "' .. tostring(value) .. '" for enum ' .. member.type, level + 1)
				end
				error("Unable to assign property " .. key .. ". " .. member.type .. " expected, got " .. describe(value), level + 1)
			end
			value = converted
		end
		local set = member.set
		if set then
			set(self, value, member)
		else
			store(self, member, value)
		end
	end

	Instances.__newindex = function(self, key, value)
		local member = self.__members[key]
		if not member then
			if INTERNAL[key] then
				rawset(self, key, value)
				return
			end
			invalidMember(self, key, 2)
		end
		local kind = member.kind
		if kind == "p" then
			setProperty(self, member, value, 2)
		elseif kind == "c" then
			if value ~= nil and type(value) ~= "function" then
				error(key .. " is a callback member of " .. self.__class .. "; you can only set the callback value", 2)
			end
			self.__callbacks[key] = if value then { fn = value, ctx = K.ctx } else nil
			local hook = K.signalHooks[key]
			if hook then
				hook(self, value)
			end
		else
			error(key .. " cannot be assigned to", 2)
		end
	end
	Instances.__tostring = function(self)
		return self.Name
	end
	Instances.__lt = function()
		error("attempt to compare two Instance values", 2)
	end

	-- ----- criação -----
	local created = 0
	function K.create(className, owner)
		local class = classOf(className)
		created += 1
		local inst = setmetatable({
			__class = className,
			__info = class.info,
			__members = class.members,
			__props = {},
			__signals = {},
			__callbacks = {},
			__kids = {},
			__name = className,
			__attrs = {},
			__tags = {},
			__id = created,
			__parent = false,
			__root = false,
			__owner = owner or false,
			__private = false,
			__hasPrivate = false,
			__serverOnly = false,
			__locked = false,
			__object = not class.info.is.Instance,
			__joint = false,
			__group = false,
			__state = false,
			__lockParent = false,
			__character = false,
		}, Instances)
		for _, name in class.info.chain do
			local init = inits[name]
			if init then
				init(inst)
			end
		end
		return inst
	end

	K.Instance = {
		new = function(className, parent)
			if type(className) ~= "string" then
				error("Argument 1 missing or nil", 2)
			end
			local info = Api.class(className)
			if not info or info.notCreatable or info.service then
				error('Unable to create an Instance of type "' .. className .. '"', 2)
			end
			local ctx = K.ctx
			local inst = K.create(className, if ctx.isServer then nil else ctx)
			if parent ~= nil then
				inst.Parent = parent
			end
			return inst
		end,
		fromExisting = function(source)
			local copy = K.create(source.__class, if K.ctx.isServer then nil else K.ctx)
			K.copyInto(source, copy)
			return copy
		end,
	}

	-- ----- mudança de pai -----
	local function eachDescendant(inst, fn)
		fn(inst)
		for _, kid in kidsOf(inst) do
			eachDescendant(kid, fn)
		end
	end
	K.eachDescendant = eachDescendant

	local function tagEvent(book, inst, tag, only)
		local signal = book[tag]
		if signal then
			fire(signal, only, function(ctx)
				return not K.visible(inst, ctx)
			end, inst)
		end
	end
	K.tagAdded, K.tagRemoved = {}, {}

	function K.enlistTag(inst, tag)
		local set = K.tagged[tag]
		if not set then
			set = { list = {}, index = {} }
			K.tagged[tag] = set
		end
		if not set.index[inst] then
			set.index[inst] = true
			table.insert(set.list, inst)
			tagEvent(K.tagAdded, inst, tag, inst.__owner or nil)
		end
	end
	function K.delistTag(inst, tag)
		local set = K.tagged[tag]
		if set and set.index[inst] then
			set.index[inst] = nil
			local at = table.find(set.list, inst)
			if at then
				table.remove(set.list, at)
			end
			tagEvent(K.tagRemoved, inst, tag, inst.__owner or nil)
		end
	end

	-- Atualiza raiz (serviço) da subárvore, etiquetas e malha espacial.
	local function setRoot(inst, root)
		local old = inst.__root
		root = root or false
		if old == root then
			return
		end
		inst.__root = root
		if next(inst.__tags) then
			if root and not old then
				for tag in inst.__tags do
					K.enlistTag(inst, tag)
				end
			elseif old and not root then
				for tag in inst.__tags do
					K.delistTag(inst, tag)
				end
			end
		end
		local hook = K.rootHooks[inst.__class]
		if hook then
			hook(inst, root, old)
		end
		if inst.__info.is.BasePart then
			K.spatialRoot(inst, root)
		end
		for _, kid in inst.__kids do
			setRoot(kid, root)
		end
		if not inst.__owner then
			for _, ctx in K.clients do
				local extra = ctx.extra[inst]
				if extra then
					for _, kid in extra do
						setRoot(kid, root)
					end
				end
			end
		end
	end
	K.rootHooks = {}
	K.spatialRoot = function() end

	local function fireUp(from, name, inst, only)
		local current = from
		while current do
			local signal = current.__signals[name]
			if signal and #signal.__conns > 0 then
				eachDescendant(inst, function(each)
					fire(signal, only, nil, each)
				end)
			end
			current = parentOf(current)
		end
	end

	local function removeFrom(list, inst)
		-- quase sempre está no fim (acabou de entrar ou limpeza de trás para frente)
		if list[#list] == inst then
			list[#list] = nil
			return
		end
		local index = table.find(list, inst)
		if index then
			table.remove(list, index)
		end
	end

	local function isAncestor(inst, of)
		local current = of
		while current do
			if current == inst then
				return true
			end
			current = parentOf(current)
		end
		return false
	end

	local function setParent(inst, parent, level)
		if inst.__object then
			error("Parent is not a valid member of " .. inst.__class, level + 1)
		end
		local old = parentOf(inst)
		if old == parent and not inst.__locked then
			return
		end
		if inst.__locked or inst.__lockParent then
			error(
				"The Parent property of " .. inst.Name .. " is locked, current parent: " .. (if old then old.Name else "NULL") .. ", new parent " .. (if parent then parent.Name else "NULL"),
				level + 1
			)
		end
		if parent then
			if parent == inst then
				error("Attempt to set " .. fullName(inst) .. " as its own parent", level + 1)
			end
			if isAncestor(inst, parent) then
				error("Attempt to set parent of " .. fullName(inst) .. " to " .. fullName(parent) .. " would result in circular reference", level + 1)
			end
		end
		local ctx = K.ctx
		local owner = inst.__owner
		local only
		if old then
			fireUp(old, "DescendantRemoving", inst, if ctx.isServer then nil else ctx)
		end
		if not ctx.isServer and owner ~= ctx then
			-- cliente mexendo em instância do servidor: só ele vê
			only = ctx
			local base = inst.__parent or nil
			local over = ctx.ov[inst]
			if not over then
				over = {}
				ctx.ov[inst] = over
			end
			if over.Parent == nil then
				ctx.moved += 1
				if base then
					ctx.gone[base] = ctx.gone[base] or {}
					ctx.gone[base][inst] = true
				end
			elseif over.Parent ~= NIL then
				local previous = over.Parent
				removeFrom(if previous.__owner == ctx then previous.__kids else ctx.extra[previous], inst)
			end
			over.Parent = if parent == nil then NIL else parent
			if parent then
				if parent.__owner == ctx then
					table.insert(parent.__kids, inst)
				else
					ctx.extra[parent] = ctx.extra[parent] or {}
					table.insert(ctx.extra[parent], inst)
				end
			end
		else
			only = owner or nil
			if old then
				removeFrom(if owner and old.__owner ~= owner then ctx.extra[old] or EMPTY else old.__kids, inst)
			end
			inst.__parent = parent or false
			if parent then
				if owner and parent.__owner ~= owner then
					ctx.extra[parent] = ctx.extra[parent] or {}
					table.insert(ctx.extra[parent], inst)
				else
					if parent.__owner and not owner then
						error("sim: instância do servidor não pode ser filha de instância de cliente", level + 1)
					end
					table.insert(parent.__kids, inst)
				end
			end
			setRoot(inst, if parent == nil then false elseif parent == K.game then inst else parent.__root)
		end
		if inst.__info.is.GuiObject or inst.__info.is.UIBase or inst.__info.is.LayerCollector then
			K.guiVersion += 1
		end
		if old then
			K.emit(old, "ChildRemoved", only, inst)
		end
		if parent then
			K.emit(parent, "ChildAdded", only, inst)
			fireUp(parent, "DescendantAdded", inst, only)
		end
		if K.ancestryListeners > 0 then
			eachDescendant(inst, function(each)
				K.emit(each, "AncestryChanged", only, inst, parent)
			end)
		end
		local hook = K.parentHook
		if hook then
			hook(inst, parent, old)
		end
		K.notify(inst, "Parent", only)
	end
	K.setParent = setParent

	-- ----- destruição e cópia -----
	local function kill(inst, only)
		inst.__locked = true
		K.emit(inst, "Destroying", only)
		-- cópia: a lista é consumida durante a limpeza
		for _, kid in table.clone(inst.__kids) do
			if kid.__owner == inst.__owner then
				kill(kid, only)
			end
		end
		if not inst.__owner then
			for _, ctx in K.clients do
				local extra = ctx.extra[inst]
				if extra then
					for _, kid in extra do
						if kid.__owner == ctx then
							kill(kid, ctx)
						end
					end
					ctx.extra[inst] = nil
				end
				ctx.gone[inst] = nil
				ctx.ov[inst] = nil
			end
		end
		inst.__parent = false
		table.clear(inst.__kids)
		for _, signal in inst.__signals do
			for _, connection in signal.__conns do
				connection.Connected = false
				if signal.__name == "AncestryChanged" then
					K.ancestryListeners -= 1
				end
			end
			table.clear(signal.__conns)
		end
	end

	function K.destroy(inst)
		if inst.__locked then
			return
		end
		local ctx = K.ctx
		if not ctx.isServer and inst.__owner ~= ctx then
			K.emit(inst, "Destroying", ctx)
			setParent(inst, nil, 3)
			return
		end
		local hook = K.destroyHooks[inst.__class]
		if hook then
			hook(inst)
		end
		inst.__lockParent = false
		-- Destroying precisa ser visto antes de perder o pai
		setParent(inst, nil, 3)
		kill(inst, inst.__owner or nil)
	end
	K.destroyHooks = {}

	-- Copia propriedades, atributos e etiquetas (sem filhos).
	function K.copyInto(source, copy)
		for key, value in source.__props do
			copy.__props[key] = value
		end
		local ctx = K.ctx
		local over = ctx.ov and ctx.ov[source]
		for key, value in source.__attrs do
			copy.__attrs[key] = value
		end
		if over then
			for key, value in over do
				local first = key:sub(1, 1)
				if first == "@" then
					copy.__attrs[key:sub(2)] = if value == NIL then nil else value
				elseif key ~= "Parent" and first ~= "#" then
					copy.__props[key] = value
				end
			end
		end
		for tag in source.__tags do
			copy.__tags[tag] = true
		end
		copy.__name = source.Name
		if K.copyHook then
			K.copyHook(source, copy)
		end
	end

	local function cloneTree(source, map, owner)
		if not source.Archivable or source.__info.notCreatable and not source.__info.is.BasePart then
			return nil
		end
		local copy = K.create(source.__class, owner)
		map[source] = copy
		K.copyInto(source, copy)
		for _, kid in kidsOf(source) do
			local kidCopy = cloneTree(kid, map, owner)
			if kidCopy then
				kidCopy.__parent = copy
				table.insert(copy.__kids, kidCopy)
			end
		end
		return copy
	end

	function K.clone(inst)
		local map = {}
		local copy = cloneTree(inst, map, if K.ctx.isServer then nil else K.ctx)
		if not copy then
			return nil
		end
		for _, each in map do
			for key, value in each.__props do
				if type(value) == "table" and map[value] then
					each.__props[key] = map[value]
				end
			end
		end
		if K.cloneHook then
			K.cloneHook(map)
		end
		return copy
	end

	K.fullNameOf = fullName
	K.classExists = Api.exists
	return K
end

return Kernel
