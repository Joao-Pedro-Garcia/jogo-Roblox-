--!nocheck
-- O motor simulado se comporta como o Roblox nos pontos em que o jogo se apoia?
local Sim = require("../tools/sim/Sim")
return function(t)
	t.test("instância valida membro, tipo e hierarquia", function()
		local sim = Sim.new({})
		sim:exec(function()
			local I = sim.env.Instance
			local part = I.new("Part")
			part.Name = "Peca"
			part.Parent = sim.env.workspace
			t.eq(sim.env.workspace.Peca, part)
			t.throws(function() part.NaoExiste = 1 end)
			t.throws(function() return part.Folha end)
			t.throws(function() part.Anchored = "sim" end)
			part:Destroy()
			t.eq(part.Parent, nil)
		end)
		t.eq(#sim:errors(), 0, sim:errors()[1] and sim:errors()[1].text)
	end)
	t.test("tempo virtual, sinais e personagem", function()
		local sim = Sim.new({})
		local ana = sim:addPlayer("Ana")
		local hits = 0
		sim:exec(function()
			ana.player.CharacterAdded:Connect(function() hits += 1 end)
			ana.player:LoadCharacterAsync()
			sim.env.task.wait(1)
			hits += 10
		end)
		sim:run(2)
		t.eq(hits, 11)
		local root = ana:root()
		t.near((root.Position.Y - ana.player.Character.Head.Position.Y), -1.5, 1.2)
		t.eq(#sim:errors(), 0, sim:errors()[1] and sim:errors()[1].text)
	end)
end
