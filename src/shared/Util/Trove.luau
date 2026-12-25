--!strict
-- Coletor de limpeza: tudo que nasce numa expedição (instâncias, conexões, threads) morre com ela.
export type Trove = {
	add: (self: Trove, item: any, method: string?) -> any,
	connect: (self: Trove, signal: any, fn: (...any) -> ()) -> any,
	delay: (self: Trove, seconds: number, fn: () -> ()) -> (),
	spawn: (self: Trove, fn: (...any) -> (), ...any) -> thread,
	extend: (self: Trove) -> Trove,
	clean: (self: Trove) -> (),
	alive: (self: Trove) -> boolean,
}

local Trove = {} :: any
Trove.__index = Trove

function Trove.new(): Trove
	return (setmetatable({ _items = {}, _alive = true }, Trove) :: any) :: Trove
end

local function dispose(item: any, method: string?)
	local kind = typeof(item)
	if method then
		item[method](item)
	elseif kind == "function" then
		item()
	elseif kind == "thread" then
		if coroutine.status(item) ~= "dead" and item ~= coroutine.running() then
			pcall(task.cancel, item)
		end
	elseif kind == "RBXScriptConnection" then
		item:Disconnect()
	elseif kind == "Instance" then
		item:Destroy()
	elseif kind == "table" then
		if item.clean then
			item:clean()
		elseif item.Destroy then
			item:Destroy()
		elseif item.destroy then
			item:destroy()
		elseif item.Disconnect then
			item:Disconnect()
		end
	end
end

function Trove:add(item, method)
	if not self._alive then
		-- chegou depois da limpeza: descarta na hora, para não vazar
		dispose(item, method)
		return item
	end
	table.insert(self._items, { item = item, method = method })
	return item
end

function Trove:connect(signal, fn)
	return self:add(signal:Connect(fn))
end

function Trove:delay(seconds: number, fn: () -> ())
	self:add(task.delay(seconds, function()
		if self._alive then
			fn()
		end
	end) :: any)
end

function Trove:spawn(fn, ...)
	return self:add(task.spawn(fn, ...))
end

function Trove:extend()
	return self:add(Trove.new())
end

function Trove:alive()
	return self._alive
end

function Trove:clean()
	if not self._alive then
		return
	end
	self._alive = false
	local items = self._items
	self._items = {}
	for index = #items, 1, -1 do
		local entry = items[index]
		local ok, err = pcall(dispose :: any, entry.item, entry.method)
		if not ok then
			warn("[Trove] falha ao limpar: " .. tostring(err))
		end
	end
end

return Trove
