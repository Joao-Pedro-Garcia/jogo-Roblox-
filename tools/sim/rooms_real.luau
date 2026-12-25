--!nocheck
-- Qualidade das salas nos mapas de verdade: pontos fora de alcance e salas vazias demais.
local a = require("@lune/process").args
local Load = require("./Load")
local G = Load.shared("Gen/Generator")
local Defs = Load.shared("Gen/PropDefs")
local rooms, sparse, spots, lost, essential = 0, 0, 0, 0, 0
for s = 1, 40 do
	local l = G.generate(s * 977, a[1], { players = 4, ownedDocs = {}, finale = false })
	local nav = G.navOf(l)
	local used, area = {}, {}
	for _, p in l.props do local d = Defs[p.kind] if d and d.solid then used[p.roomId] = (used[p.roomId] or 0) + d.w * d.d end end
	for id, r in l.rooms do
		if r.kind == "room" then
			rooms += 1
			area[id] = (r.rect.x1 - r.rect.x0 + 1) * (r.rect.z1 - r.rect.z0 + 1) * 25
			if (used[id] or 0) / area[id] < 0.1 then sparse += 1 end
		end
	end
	local needed = {}
	for _, p in l.placements do needed[p.spotId] = true end
	for _, t in l.tasks do for _, p in t.points do needed[p.spotId] = true end end
	for id, sp in l.spots do
		spots += 1
		local x = nav:nearestWalkable(sp.x, sp.z, 7)
		if not x then lost += 1 if needed[id] then essential += 1 end end
	end
end
print(string.format("%s: %d salas, %d vazias demais (%.1f%%); %d pontos, %d fora de alcance (%.2f%%), %d deles usados por objeto ou tarefa", a[1], rooms, sparse, sparse * 100 / rooms, spots, lost, lost * 100 / spots, essential))
