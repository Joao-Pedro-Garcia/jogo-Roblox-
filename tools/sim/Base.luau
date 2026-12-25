--!nocheck
-- Métodos comuns a toda Instance: busca, atributos, etiquetas, cópia, destruição.
local roblox = require("@lune/roblox")

return function(K)
	local methods, getters, setters = K.methods, K.getters, K.setters
	local kidsOf, parentOf, typeof = K.kidsOf, K.parentOf, K.typeof
	local NIL = K.NIL

	-- ===== propriedades especiais =====
	getters.Instance = {
		Name = function(self)
			local ctx = K.ctx
			local over = ctx.ov and ctx.ov[self]
			if over and over.Name ~= nil then
				return over.Name
			end
			return self.__name
		end,
		Parent = parentOf,
	}
	setters.Instance = {
		Name = function(self, value)
			local ctx = K.ctx
			if self.Name == value then
				return
			end
			if not ctx.isServer and self.__owner ~= ctx then
				ctx.ov[self] = ctx.ov[self] or {}
				ctx.ov[self].Name = value
				K.notify(self, "Name", ctx)
			else
				self.__name = value
				K.notify(self, "Name", nil)
			end
		end,
		Parent = function(self, value)
			K.setParent(self, value, 4)
		end,
	}
	getters.Object = {
		ClassName = function(self)
			return self.__class
		end,
		className = function(self)
			return self.__class
		end,
	}

	local function expectString(value, index, level)
		if type(value) ~= "string" then
			if value == nil then
				error("Argument " .. index .. " missing or nil", level + 1)
			elseif type(value) ~= "number" then
				error("Unable to cast " .. typeof(value) .. " to string", level + 1)
			end
			return tostring(value)
		end
		return value
	end

	-- ===== Object =====
	methods.Object = {
		IsA = function(self, className)
			return self.__info.is[expectString(className, 1, 2)] == true
		end,
		GetPropertyChangedSignal = function(self, property)
			local member = self.__members[property]
			if not member or member.kind ~= "p" then
				error(property .. " is not a valid property name.", 3)
			end
			return K.signalOf(self, "$" .. property)
		end,
	}
	methods.Object.isA = methods.Object.IsA

	local function find(self, name, recursive)
		local kids = kidsOf(self)
		for _, kid in kids do
			if kid.__name == name then
				return kid
			end
		end
		if recursive then
			for _, kid in kids do
				local found = find(kid, name, true)
				if found then
					return found
				end
			end
		end
		return nil
	end
	local function findClass(self, className, recursive)
		for _, kid in kidsOf(self) do
			if kid.__info.is[className] then
				return kid
			end
			if recursive then
				local found = findClass(kid, className, true)
				if found then
					return found
				end
			end
		end
		return nil
	end
	local function collect(self, out)
		for _, kid in kidsOf(self) do
			table.insert(out, kid)
			if #kid.__kids > 0 or next(K.ctx.extra) then
				collect(kid, out)
			end
		end
		return out
	end

	local ATTRIBUTE_TYPES = {
		string = true,
		boolean = true,
		number = true,
		UDim = true,
		UDim2 = true,
		BrickColor = true,
		Color3 = true,
		Vector2 = true,
		Vector3 = true,
		CFrame = true,
		NumberSequence = true,
		ColorSequence = true,
		NumberRange = true,
		Rect = true,
		Font = true,
		EnumItem = true,
	}

	local function attribute(self, name)
		local ctx = K.ctx
		if ctx.ov then
			local over = ctx.ov[self]
			if over then
				local value = over["@" .. name]
				if value ~= nil then
					return if value == NIL then nil else value
				end
			end
		end
		return self.__attrs[name]
	end

	local function hasTag(self, tag)
		local ctx = K.ctx
		if ctx.ov then
			local over = ctx.ov[self]
			if over and over["#" .. tag] ~= nil then
				return over["#" .. tag] == true
			end
		end
		return self.__tags[tag] == true
	end

	local function setTag(self, tag, on)
		if hasTag(self, tag) == on then
			return
		end
		local ctx = K.ctx
		if not ctx.isServer and self.__owner ~= ctx then
			ctx.ov[self] = ctx.ov[self] or {}
			ctx.ov[self]["#" .. tag] = if on then true else NIL
			ctx.tagged[tag] = ctx.tagged[tag] or {}
			ctx.tagged[tag][self] = on or nil
			local signal = (if on then K.tagAdded else K.tagRemoved)[tag]
			if signal and self.__root then
				K.fire(signal, ctx, nil, self)
			end
			return
		end
		self.__tags[tag] = on or nil
		if self.__root then
			if on then
				K.enlistTag(self, tag)
			else
				K.delistTag(self, tag)
			end
		end
	end

	-- WaitForChild sem prazo avisa depois de 5 s, como o motor.
	local INFINITE_YIELD_WARNING = 5

	methods.Instance = {
		FindFirstChild = function(self, name, recursive)
			return find(self, expectString(name, 1, 2), recursive)
		end,
		FindFirstDescendant = function(self, name)
			return find(self, name, true)
		end,
		FindFirstChildOfClass = function(self, className)
			for _, kid in kidsOf(self) do
				if kid.__class == className then
					return kid
				end
			end
			return nil
		end,
		FindFirstChildWhichIsA = function(self, className, recursive)
			return findClass(self, expectString(className, 1, 2), recursive)
		end,
		FindFirstAncestor = function(self, name)
			local current = parentOf(self)
			while current do
				if current.__name == name then
					return current
				end
				current = parentOf(current)
			end
			return nil
		end,
		FindFirstAncestorOfClass = function(self, className)
			local current = parentOf(self)
			while current do
				if current.__class == className then
					return current
				end
				current = parentOf(current)
			end
			return nil
		end,
		FindFirstAncestorWhichIsA = function(self, className)
			local current = parentOf(self)
			while current do
				if current.__info.is[className] then
					return current
				end
				current = parentOf(current)
			end
			return nil
		end,
		GetChildren = function(self)
			return table.clone(kidsOf(self))
		end,
		GetDescendants = function(self)
			return collect(self, {})
		end,
		IsDescendantOf = function(self, ancestor)
			if ancestor == nil then
				return parentOf(self) == nil
			end
			if typeof(ancestor) ~= "Instance" then
				error("Unable to cast " .. typeof(ancestor) .. " to Instance", 2)
			end
			local current = parentOf(self)
			while current do
				if current == ancestor then
					return true
				end
				current = parentOf(current)
			end
			return false
		end,
		IsAncestorOf = function(self, descendant)
			return if descendant == nil then false else descendant:IsDescendantOf(self)
		end,
		GetFullName = function(self)
			return K.fullName(self)
		end,
		GetActor = function(self)
			return self:FindFirstAncestorOfClass("Actor")
		end,
		WaitForChild = function(self, name, timeout)
			name = expectString(name, 1, 2)
			local found = find(self, name)
			if found then
				return found
			end
			K.assertYieldable("WaitForChild")
			local started, warned = K.now, false
			while true do
				-- ChildAdded acordaria antes; por passo é suficiente e não depende de renomeação
				K.sleep(0)
				found = find(self, name)
				if found then
					return found
				end
				local elapsed = K.now - started
				if timeout and elapsed >= timeout then
					return nil
				elseif not timeout and not warned and elapsed >= INFINITE_YIELD_WARNING then
					warned = true
					K.record("warn", "Infinite yield possible on '" .. K.fullName(self) .. ':WaitForChild("' .. name .. "\")'")
				end
			end
		end,
		ClearAllChildren = function(self)
			for _, kid in table.clone(kidsOf(self)) do
				K.destroy(kid)
			end
		end,
		Clone = function(self)
			return K.clone(self)
		end,
		Destroy = function(self)
			K.destroy(self)
		end,
		GetAttribute = function(self, name)
			return attribute(self, expectString(name, 1, 2))
		end,
		GetAttributes = function(self)
			local out = table.clone(self.__attrs)
			local over = K.ctx.ov and K.ctx.ov[self]
			if over then
				for key, value in over do
					if key:sub(1, 1) == "@" then
						out[key:sub(2)] = if value == NIL then nil else value
					end
				end
			end
			return out
		end,
		SetAttribute = function(self, name, value)
			name = expectString(name, 1, 2)
			if name == "" or #name > 100 then
				error("Attribute name must be between 1 and 100 characters long", 2)
			elseif name:find("[^%w_%-%./]") then
				error("Attribute name contains invalid characters: " .. name, 2)
			elseif name:sub(1, 3) == "RBX" then
				error("Attribute name cannot start with 'RBX'", 2)
			end
			if value ~= nil and not ATTRIBUTE_TYPES[typeof(value)] then
				error(typeof(value) .. " is not a supported attribute type", 2)
			end
			if attribute(self, name) == value then
				return
			end
			local ctx = K.ctx
			local only
			if not ctx.isServer and self.__owner ~= ctx then
				only = ctx
				ctx.ov[self] = ctx.ov[self] or {}
				ctx.ov[self]["@" .. name] = if value == nil then NIL else value
			else
				self.__attrs[name] = value
			end
			local signals = self.__signals
			local specific, any = signals["@" .. name], signals.AttributeChanged
			if specific or any then
				local skip = if only
					then nil
					else function(target)
						local over = target.ov and target.ov[self]
						return over ~= nil and over["@" .. name] ~= nil
					end
				if specific then
					K.fire(specific, only, skip)
				end
				if any then
					K.fire(any, only, skip, name)
				end
			end
		end,
		GetAttributeChangedSignal = function(self, name)
			return K.signalOf(self, "@" .. name)
		end,
		AddTag = function(self, tag)
			setTag(self, tag, true)
		end,
		RemoveTag = function(self, tag)
			setTag(self, tag, false)
		end,
		HasTag = hasTag,
		GetTags = function(self)
			local out = {}
			for tag in self.__tags do
				if hasTag(self, tag) then
					table.insert(out, tag)
				end
			end
			local over = K.ctx.ov and K.ctx.ov[self]
			if over then
				for key, value in over do
					if key:sub(1, 1) == "#" and value == true then
						table.insert(out, key:sub(2))
					end
				end
			end
			return out
		end,
		IsPropertyModified = function(self, property)
			return self.__props[property] ~= nil
		end,
		ResetPropertyToDefault = function(self, property)
			local member = self.__members[property]
			if not member or member.kind ~= "p" then
				error(property .. " is not a valid property name.", 3)
			end
			self[property] = require("./Api").default(self.__class, member)
		end,
	}
	local aliases = {
		children = "GetChildren",
		getChildren = "GetChildren",
		clone = "Clone",
		destroy = "Destroy",
		findFirstChild = "FindFirstChild",
		isDescendantOf = "IsDescendantOf",
	}
	for alias, name in aliases do
		methods.Instance[alias] = methods.Instance[name]
	end

	-- ===== CollectionService =====
	local function signalFor(book, tag, name)
		local signal = book[tag]
		if not signal then
			signal = K.newSignal(name .. "(" .. tag .. ")")
			book[tag] = signal
		end
		return signal
	end
	methods.CollectionService = {
		AddTag = function(_, inst, tag)
			setTag(inst, tag, true)
		end,
		RemoveTag = function(_, inst, tag)
			setTag(inst, tag, false)
		end,
		HasTag = function(_, inst, tag)
			return hasTag(inst, tag)
		end,
		GetTags = function(_, inst)
			return inst:GetTags()
		end,
		GetTagged = function(_, tag)
			local ctx = K.ctx
			local set = K.tagged[tag]
			local out = {}
			if set then
				for _, inst in set.list do
					if K.visible(inst, ctx) then
						if ctx.isServer then
							table.insert(out, inst)
						elseif (ctx.moved == 0 or inst:IsDescendantOf(K.game)) and hasTag(inst, tag) then
							table.insert(out, inst)
						end
					end
				end
			end
			if ctx.tagged[tag] then
				for inst in ctx.tagged[tag] do
					if inst.__root then
						table.insert(out, inst)
					end
				end
			end
			return out
		end,
		GetAllTags = function()
			local out = {}
			for tag, set in K.tagged do
				if #set.list > 0 then
					table.insert(out, tag)
				end
			end
			return out
		end,
		GetInstanceAddedSignal = function(_, tag)
			return signalFor(K.tagAdded, tag, "InstanceAdded")
		end,
		GetInstanceRemovedSignal = function(_, tag)
			return signalFor(K.tagRemoved, tag, "InstanceRemoved")
		end,
	}

	-- ===== BrickColor e Color são a mesma coisa =====
	getters.BasePart = {
		BrickColor = function(self)
			local color = self.Color
			return roblox.BrickColor.new(color.R, color.G, color.B)
		end,
	}
	setters.BasePart = {
		BrickColor = function(self, value)
			self.Color = value.Color
		end,
	}
end
