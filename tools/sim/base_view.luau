--!nocheck
-- Exporta o Depósito 9 com pontos de vista. lune run tools/sim/base_view.luau saida.json
local fs = require("@lune/fs") local serde = require("@lune/serde") local process = require("@lune/process") local roblox = require("@lune/roblox")
local Sim = require("./Sim")
local V, C = roblox.Vector3, roblox.CFrame
local sim = Sim.new({ seed = 1, quiet = true })
sim:startServer()
local bot = sim:addPlayer("Ana")
sim:run(1)
sim:startClient(bot, { device = "keyboard", viewport = roblox.Vector2.new(1280, 720) })
sim:run(3)
sim:exportWorld(sim.K.workspace, process.args[1], bot.ctx)
local data = serde.decode("json", fs.readFile(process.args[1]))
local low, high = V.one * 1e9, V.one * -1e9
local parts = {}
for _, p in data.parts do if not p.path:find("Ana") and not p.path:find("Camera") then table.insert(parts, p) local c = V.new(p.cf[1], p.cf[2], p.cf[3]) low, high = low:Min(c), high:Max(c) end end
print("de", low, "a", high, #parts, "peças", "jogador em", bot:position())
local L = sim.K.services.Lighting
local amb = sim:asClient(bot, function() local c = L.Ambient return { c.R, c.G, c.B } end)
local m = (low + high) / 2
local on = {} for _, l in data.lights do if l.enabled and l.brightness > 0.01 then table.insert(on, l) end end
local views = {}
for _, v in { { "a", V.new(low.X + 4, 5.4, low.Z + 4) }, { "b", V.new(high.X - 4, 5.4, high.Z - 4) }, { "c", V.new(low.X + 4, 5.4, high.Z - 4) }, { "d", bot:position() + V.new(0, 2.2, 0) } } do
	table.insert(views, { name = "base_" .. v[1], eye = { v[2].X, v[2].Y, v[2].Z }, target = { m.X, 4, m.Z }, lights = on, ambient = amb, exposure = 0.35 })
end
fs.writeFile(process.args[1], serde.encode("json", { parts = parts, texts = data.texts, views = views }))
