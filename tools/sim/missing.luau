--!nocheck
-- Lista os objetos sem construtor visual, com medida e onde aparecem.
local fs = require("@lune/fs")
local Load = require("./Load")
local defs = Load.shared("Gen/PropDefs")
local built = {}
for _, name in fs.readDir("src/server/World/Props") do
	local text = fs.readFile("src/server/World/Props/" .. name)
	for id in text:gmatch("function Props%.([%w_]+)") do built[id] = true end
	for id in text:gmatch("Props%[\"([%w_]+)\"%]") do built[id] = true end
end
local ids = {}
for id in defs do if not built[id] then table.insert(ids, id) end end
table.sort(ids)
for _, id in ids do
	local d = defs[id]
	local parts = {}
	for k, v in d do
		if type(v) == "table" then
			local o = {}
			for kk, x in v do table.insert(o, if type(kk) == "string" then kk .. "=" .. tostring(x) else if type(x) == "table" then "{..}" else tostring(x)) end
			v = "{" .. table.concat(o, ",") .. "}"
		end
		table.insert(parts, k .. "=" .. tostring(v))
	end
	table.sort(parts)
	print(id, table.concat(parts, " "))
end
print(#ids)
