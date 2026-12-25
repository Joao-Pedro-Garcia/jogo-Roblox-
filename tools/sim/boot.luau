--!nocheck
-- Liga o servidor e começa uma expedição; mostra erros. Uso: lune run tools/sim/boot.luau [instalacao] [seed] [segundos]
local process = require("@lune/process")
local Sim = require("./Sim")
local sim = Sim.new({ seed = 1, quiet = true })
local at = os.clock()
sim:startServer()
print(string.format("servidor em %.1f s", os.clock() - at))
local S = sim.server.S
local bots = {}
for _, n in { "Ana", "Bento" } do table.insert(bots, sim:addPlayer(n)) end
sim:run(3)
local function show(from)
	local seen = {}
	for i = from, #sim.log do
		local e = sim.log[i]
		if (e.level == "error" or e.level == "warn") and not seen[e.text] then seen[e.text] = true print(string.format("[%.1f %s] %s", e.at, e.level, e.text:sub(1, 700))) end
	end
	return #sim.log + 1
end
local mark = show(1)
sim:spawnServer(function() S.Session:launch(process.args[1] or "barro_preto", { bots[1].player, bots[2].player }, tonumber(process.args[2]) or 8) end)
at = os.clock()
sim:runUntil(function() return S.Session.phase == "expedition" end, 60)
print("fase", S.Session.phase, string.format("%.1f s reais", os.clock() - at))
mark = show(mark)
local exp = S.Session.exp
if exp then
	local n = 0
	for _, d in exp.world.root:GetDescendants() do if d:IsA("BasePart") then n += 1 end end
	print("peças", n, "salas", #exp.layout.rooms, "prompts", #sim:allPrompts())
end
at = os.clock()
sim:run(tonumber(process.args[3]) or 20)
print(string.format("%.1f s reais", os.clock() - at), "fase", S.Session.phase)
show(mark)
