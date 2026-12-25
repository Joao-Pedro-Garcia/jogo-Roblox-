--!nocheck
-- Tempo e tentativas de geração em muitas sementes: procura travadas. lune run tools/sim/gen_time.luau instalacao de ate
local a = require("@lune/process").args
local Load = require("./Load")
local G = Load.shared("Gen/Generator")
local worst, total, n, slow = 0, 0, 0, {}
for s = tonumber(a[2]), tonumber(a[3]) do
	local at = os.clock()
	G.generate(s, a[1], { players = s % 6 + 1, ownedDocs = {}, finale = false })
	local d = os.clock() - at
	worst, total, n = math.max(worst, d), total + d, n + 1
	if d > 1.5 then table.insert(slow, s .. string.format("=%.1fs", d)) end
end
print(string.format("%s %d sementes: média %.2f s, pior %.2f s, lentas: %s", a[1], n, total / n, worst, table.concat(slow, " ")))
