--!nocheck
-- Peso do mapa para o aparelho: quantas peças e luzes existem perto de quem joga. lune run tools/sim/weight.luau instalacao semente
local a = require("@lune/process").args
local Vector3 = require("@lune/roblox").Vector3
local Sim = require("./Sim")
local sim = Sim.new({ seed = 1, quiet = true })
sim:startServer()
local S = sim.server.S
local bot = sim:addPlayer("Ana")
sim:run(1)
sim:spawnServer(function() S.Session:launch(a[1], { bot.player }, tonumber(a[2])) end)
sim:runUntil(function() return S.Session.phase == "expedition" end, 60)
local exp = S.Session.exp
local at, mats, shadows, small, names = {}, {}, 0, 0, {}
for _, p in sim.K.workspace.Expedicao:GetDescendants() do
	if p:IsA("BasePart") then
		table.insert(at, p.Position)
		mats[p.Material.Name] = (mats[p.Material.Name] or 0) + 1
		if p.CastShadow then shadows += 1 end
		local v = p.Size.X * p.Size.Y * p.Size.Z
		if v < 0.05 then small += 1 end
	end
end
-- o que o cliente desenha de cada sala (mesmas regras de Controllers/Detail)
local props, structure = {}, #at
for id, model in exp.world.props do
	local e = { room = exp.layout.props[id].roomId, at = model:GetPivot().Position, small = 0, rest = 0 }
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			structure -= 1
			local z = p.Size
			if math.max(z.X, z.Y, z.Z) < 1.5 and z.X * z.Y * z.Z < 0.5 and #p:GetChildren() == 0 then e.small += 1 elseif p.Transparency < 1 then e.rest += 1 end
		end
	end
	table.insert(props, e)
end
print(a[1], #at, "peças,", structure, "de estrutura;", shadows, "com sombra")
for _, q in { { "baixa", 32, 3 }, { "média", 56, 3 }, { "alta", 110, 4 } } do
	local sum, worst, n = 0, 0, 0
	for id, r in exp.layout.rooms do
		local c = exp.world:toWorld(Vector3.new((r.rect.x0 - 1 + r.rect.x1) * 2.5, r.floorY + 4, (r.rect.z0 - 1 + r.rect.z1) * 2.5))
		local hops, queue, head = { [id] = 0 }, { id }, 1
		while queue[head] do
			for _, d in exp.layout.rooms[queue[head]].doors do
				local door = exp.layout.doors[d]
				local other = if door.a == queue[head] then door.b else door.a
				if not hops[other] then hops[other] = hops[queue[head]] + 1 table.insert(queue, other) end
			end
			head += 1
		end
		local seen = 0
		for _, e in props do
			local d = (e.at - c).Magnitude
			if not ((hops[e.room] or 0) >= q[3] and d > 26) then seen += e.rest + (if d > q[2] then 0 else e.small) end
		end
		n += 1 sum += seen worst = math.max(worst, seen)
	end
	print(string.format("   qualidade %s: mobília desenhada, média %d, pior sala %d", q[1], sum / n, worst))
end
