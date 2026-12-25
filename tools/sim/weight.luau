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
local fine = {}
for _, p in sim.K.workspace.Expedicao:GetDescendants() do
	if p:IsA("BasePart") then
		local z, prop = p.Size, false
		local q = p.Parent
		while q and q ~= sim.K.workspace do if q:GetAttribute("Kind") then prop = true break end q = q.Parent end
		if prop and math.max(z.X, z.Y, z.Z) < 1.5 and z.X * z.Y * z.Z < 0.5 and #p:GetChildren() == 0 then fine[tostring(p.Position)] = true end
	end
end
local worst, sum, n = {}, {}, 0
for _, r in exp.layout.rooms do
	local c = exp.world:toWorld(Vector3.new((r.rect.x0 - 1 + r.rect.x1) * 2.5, r.floorY + 4, (r.rect.z0 - 1 + r.rect.z1) * 2.5))
	n += 1
	for _, radius in { 48, 64, 96, 128 } do
		local count = 0
		for _, p in at do if (p - c).Magnitude < radius then count += 1 end end
		if radius == 96 then for level, near in { baixa = 32, media = 56, alta = 110 } do
			local seen = 0
			for _, p in at do local d = (p - c).Magnitude if d < radius and not (fine[tostring(p)] and d > near) then seen += 1 end end
			sum[level] = (sum[level] or 0) + seen
		end end
		worst[radius] = math.max(worst[radius] or 0, count)
		sum[radius] = (sum[radius] or 0) + count
	end
end
print(a[1], #at, "peças;", shadows, "com sombra;", small, "minúsculas")
for _, radius in { 48, 64, 96, 128 } do print(string.format("   raio %d: média %d, pior %d", radius, sum[radius] / n, worst[radius])) end
print(string.format("   a menos de 96 studs, visíveis: tudo %d | alta %d | média %d | baixa %d", sum[96] / n, sum.alta / n, sum.media / n, sum.baixa / n))
