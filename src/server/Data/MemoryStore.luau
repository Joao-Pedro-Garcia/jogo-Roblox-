--!strict
--[[
	MemoryStore — substituto do DataStore para o Studio sem acesso à API: mesmo formato de uso, some ao fechar.
	Copia na entrada e na saída, como o serviço real faz ao serializar.
]]
local Template = require(script.Parent.Template)

local MemoryStore = {}
MemoryStore.__index = MemoryStore

function MemoryStore.new(): any
	return setmetatable({ values = {} :: { [string]: any } }, MemoryStore)
end

function MemoryStore:UpdateAsync(key: string, transform: (old: any) -> ...any): any
	local value = transform(Template.copy(self.values[key]))
	if value ~= nil then
		self.values[key] = Template.copy(value)
	end
	return Template.copy(self.values[key])
end

function MemoryStore:SetAsync(key: string, value: any, _userIds: { number }?): any
	self.values[key] = Template.copy(value)
	return nil
end

return MemoryStore
