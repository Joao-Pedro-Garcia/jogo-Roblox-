--!nocheck
-- Cada item do catálogo: tem modelo, vai à mão, reage ao uso (algo observável muda) e não gera erro no servidor nem no cliente.
local Sim = require("../tools/sim/Sim")
local roblox = require("@lune/roblox")
return function(t)
	local sim = Sim.new({ seed = 2, quiet = true })
	sim:startServer()
	local S = sim.server.S
	local a, b = sim:addPlayer("Ana"), sim:addPlayer("Bento")
	sim:run(1)
	sim:startClient(a, { device = "keyboard", viewport = roblox.Vector2.new(1280, 720) })
	sim:run(1)
	sim:spawnServer(function() S.Session:launch("barro_preto", { a.player, b.player }, 5) end)
	sim:runUntil(function() return S.Session.phase == "expedition" end, 60)
	sim:run(2)
	S.Creatures._populate = function() end
	S.Director._happen = function() end
	local RS = sim.K.services.ReplicatedStorage.Shared
	local Items = sim:_require(RS.Config.Items, sim.K.server)
	local Models = sim:_require(RS.Models.ItemModels, sim.K.server)
	local ids = {}
	for id in Items do table.insert(ids, id) end
	table.sort(ids)
	local function snap(item)
		local bag, on = S.Inventory:snapshot(a.player), a.player:GetAttribute("HandOn")
		local hand = S.Inventory:hand(a.player)
		local parts = 0
		for _ in sim.K.workspace.Expedicao:GetDescendants() do parts += 1 end
		return table.concat({ tostring(on), hand and hand.id or "-", hand and tostring(hand.uses) or "-", hand and string.format("%.4f", hand.charge or -1) or "-", tostring(#(a.inbox.Toast or {})), tostring(#(a.inbox.Sound or {})), tostring(#(a.inbox.Fx or {})), tostring(a.player:GetAttribute("UseAnim")), tostring(parts), tostring(bag.weight), tostring(#(a.inbox.OpenScreen or {})) }, "|")
	end
	local silent, reactions = {}, {}
	for _, id in ids do
		t.test("equipamento " .. id, function()
			t.ok(Models.has(id), "sem modelo")
			sim:spawnServer(function() S.Inventory:dropAll(a.player, a:position()) S.Inventory:give(a.player, S.Inventory:newStack(id)) end)
			sim:run(0.4)
			for i, s in S.Inventory:snapshot(a.player).slots do if s and s.id == id then a:send("HandSelect", i) end end
			sim:run(0.8)
			local hand = S.Inventory:hand(a.player)
			t.ok(hand and hand.id == id, "não foi para a mão")
			local before = snap(id)
			a:send("UseItem", "primary", roblox.Vector3.new(0, 0, -1))
			sim:run(2.5)
			local after = snap(id)
			a:send("UseItem", "secondary", roblox.Vector3.new(0, 0, -1))
			sim:run(1.5)
			t.ok(before ~= after or after ~= snap(id), "usar não produz nada observável")
			sim:asClient(a, function() a.C.UI:closeAll() end)
			sim:run(0.3)
			for _, e in sim.log do if e.level == "error" or e.level == "warn" and not e.text:find("Guard") then local m = e.text e.text = "" if m ~= "" then t.ok(false, m:sub(1, 300)) end end end
		end)
	end
end
