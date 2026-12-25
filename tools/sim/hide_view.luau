--!nocheck
-- Vista de dentro dos esconderijos. lune run tools/sim/hide_view.luau pasta
local fs = require("@lune/fs") local serde = require("@lune/serde") local process = require("@lune/process") local roblox = require("@lune/roblox")
local Sim = require("./Sim")
local sim = Sim.new({ seed = 2, quiet = true }) sim:startServer()
local S = sim.server.S
local bot = sim:addPlayer("Ana") sim:run(1)
sim:startClient(bot, { device = "keyboard", viewport = roblox.Vector2.new(1280, 720) }) sim:run(1)
sim:spawnServer(function() S.Session:launch("barro_preto", { bot.player }, 5) end)
sim:runUntil(function() return S.Session.phase == "expedition" end, 60) sim:run(1)
S.Creatures._populate = function() end
for _, c in { "A", "B", "C" } do S.Power:set(c, true) end
local exp, done = S.Session.exp, {}
for id, s in exp.layout.spots do
	local kind = s.kind == "hide" and s.propId and exp.layout.props[s.propId].kind
	if kind and not done[kind] then
		done[kind] = true
		sim:spawnServer(function() S.Crew:enterHide(bot.player, id) end) sim:run(2)
		local path = process.args[1] .. "/esconde_" .. kind .. ".json"
		sim:exportWorld(sim.K.workspace, path, bot.ctx)
		local d = serde.decode("json", fs.readFile(path))
		local cam = sim:asClient(bot, function() return bot.ctx.camera.CFrame end)
		local parts, lights, e = {}, {}, cam.Position
		for _, p in d.parts do if (roblox.Vector3.new(p.cf[1], p.cf[2], p.cf[3]) - e).Magnitude < 60 and not p.path:find("Workspace.Ana") and not p.path:find("Camera") then table.insert(parts, p) end end
		for _, l in d.lights do if l.enabled and l.brightness > 0.01 and (roblox.Vector3.new(l.cf[1], l.cf[2], l.cf[3]) - e).Magnitude < 60 then table.insert(lights, l) end end
		local v = {} for i, n in { cam:GetComponents() } do v[i] = n end
		fs.writeFile(path, serde.encode("json", { parts = parts, texts = {}, views = { { name = kind, eye = { e.X, e.Y, e.Z }, cam = v, lights = lights, ambient = { 0.2, 0.2, 0.19 }, exposure = 0.4 } } }))
		print(kind)
		sim:spawnServer(function() S.Crew:leaveHide(bot.player) end) sim:run(0.5)
	end
end
