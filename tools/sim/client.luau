--!nocheck
-- Liga servidor + 1 cliente real + 2 robôs e roda. lune run tools/sim/client.luau [instalacao] [seed] [segundos] [touch|keyboard]
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Sim = require("./Sim")
local BotBrain = require("./BotBrain")
local a = process.args
local sim = Sim.new({ seed = 1, quiet = true })
sim:startServer()
local S = sim.server.S
local bots = {}
for _, n in { "Ana", "Bento", "Clara" } do table.insert(bots, sim:addPlayer(n)) end
sim:run(2)
local mark = 1
local function show(title)
	local seen, count = {}, 0
	print("== " .. title)
	for i = mark, #sim.log do
		local e = sim.log[i]
		if (e.level == "error" or e.level == "warn") and not e.text:find("construtor") and not seen[e.text] then
			seen[e.text] = true
			count += 1
			if count <= 14 then print(string.format("[%.1f %s] %s", e.at, e.level, e.text:sub(1, 420))) end
		end
	end
	if count > 14 then print("... mais " .. count - 14) end
	mark = #sim.log + 1
end
local vp = if a[4] == "touch" then roblox.Vector2.new(844, 390) else roblox.Vector2.new(1280, 720)
sim:startClient(bots[1], { device = a[4] or "keyboard", viewport = vp })
sim:run(3)
show("cliente na base")
sim:spawnServer(function() S.Session:launch(a[1] or "barro_preto", { bots[1].player, bots[2].player, bots[3].player }, tonumber(a[2]) or 8) end)
sim:runUntil(function() return S.Session.phase == "expedition" end, 60)
sim:run(3)
show("chegada")
local crew = BotBrain.crew(sim, bots, { skill = 0.4, seed = 3, minStay = 400 })
local t0, limit = sim.clock, tonumber(a[3]) or 40
while sim.clock - t0 < limit and not crew:finished() do sim:run(0.25) crew:update() end
show("jogando " .. math.floor(sim.clock - t0) .. " s")
