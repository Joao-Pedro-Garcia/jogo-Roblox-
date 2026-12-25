--!nocheck
-- Quais tipos de sala ficam vazios nos mapas de verdade. lune run tools/sim/sparse_rooms.luau instalacao quantidade
local a = require("@lune/process").args
local Load = require("./Load")
local G, Defs = Load.shared("Gen/Generator"), Load.shared("Gen/PropDefs")
local by = {}
for s = 1, tonumber(a[2]) do
	local l = G.generate(s * 977, a[1], { players = 4, ownedDocs = {}, finale = false })
	local used, n = {}, {}
	for _, p in l.props do
		local d = Defs[p.kind]
		n[p.roomId] = (n[p.roomId] or 0) + 1
		if d and d.solid then used[p.roomId] = (used[p.roomId] or 0) + d.w * d.d end
	end
	for id, r in l.rooms do
		if r.kind == "room" then
			local w, d = r.rect.x1 - r.rect.x0 + 1, r.rect.z1 - r.rect.z0 + 1
			local v = (used[id] or 0) / (w * d * 25)
			local b = by[r.typeId] or { n = 0, low = 0, sum = 0, props = 0, area = 0 }
			by[r.typeId] = b
			b.n += 1 b.sum += v b.props += n[id] or 0 b.area += w * d
			if v < 0.1 then b.low += 1 end
		end
	end
end
for id, b in by do if b.low > 0 then print(string.format("%-20s %3d/%3d ralas  densidade %.2f  %.0f objetos  %.0f ladrilhos", id, b.low, b.n, b.sum / b.n, b.props / b.n, b.area / b.n)) end end
