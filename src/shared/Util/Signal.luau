--!strict
-- Sinal leve em Luau puro (funciona igual no Roblox e nos testes).
export type Connection = { Disconnect: (self: Connection) -> (), Connected: boolean }
export type Signal<T...> = {
	Connect: (self: Signal<T...>, fn: (T...) -> ()) -> Connection,
	Once: (self: Signal<T...>, fn: (T...) -> ()) -> Connection,
	Fire: (self: Signal<T...>, T...) -> (),
	Wait: (self: Signal<T...>) -> T...,
	Destroy: (self: Signal<T...>) -> (),
}

local Signal = {} :: any
Signal.__index = Signal

function Signal.new(): any
	return setmetatable({ _list = {} }, Signal)
end

function Signal:Connect(fn)
	local connection: any = { Connected = true }
	local list = self._list
	local entry = { fn = fn, connection = connection }
	table.insert(list, entry)
	function connection.Disconnect(_self)
		if not connection.Connected then
			return
		end
		connection.Connected = false
		local index = table.find(list, entry)
		if index then
			table.remove(list, index)
		end
	end
	return connection
end

function Signal:Once(fn)
	local connection
	connection = self:Connect(function(...)
		connection:Disconnect()
		fn(...)
	end)
	return connection
end

function Signal:Fire(...)
	-- cópia: um ouvinte pode se desconectar durante o disparo
	for _, entry in table.clone(self._list) :: { any } do
		if entry.connection.Connected then
			task.spawn(entry.fn, ...)
		end
	end
end

function Signal:Wait()
	local thread = coroutine.running()
	self:Once(function(...)
		task.spawn(thread, ...)
	end)
	return coroutine.yield()
end

function Signal:Destroy()
	for _, entry in self._list do
		entry.connection.Connected = false
	end
	table.clear(self._list)
end

return Signal
