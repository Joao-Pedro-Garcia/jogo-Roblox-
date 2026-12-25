--!nocheck
-- A bancada do Studio (src/server/Bench): cada comando funciona, e no jogo publicado ela não existe.
local Sim = require("../tools/sim/Sim")
local ONLY = require("@lune/process").env.ONLY
return function(outer)
	local t = setmetatable({ test = function(name, fn) if not ONLY or name:find(ONLY, 1, true) then outer.test(name, fn) end end }, { __index = outer })
	local function boot(studio)
		local sim = Sim.new({ seed = 2, quiet = true, studio = studio })
		sim:startServer()
		local a, b = sim:addPlayer("Ana"), sim:addPlayer("Bento")
		sim:run(2)
		local door = sim.K.services.ServerStorage:FindFirstChild("Teste")
		local function call(...)
			local args, out = table.pack(...), nil
			sim:spawnServer(function() out = door:Invoke(table.unpack(args, 1, args.n)) end)
			sim:run(0.5)
			t.ok(type(out) ~= "string" or not out:find("FALHOU"), tostring(out))
			return out
		end
		return sim, door, call, a, b
	end
	t.test("fora do Studio não existe", function()
		local _, door = boot(false)
		t.ok(door == nil, "a porta de teste vazou para o jogo publicado")
	end)
	t.test("comandos gerais", function()
		local sim, door, call, a = boot(true)
		t.ok(door, "sem bancada no Studio")
		t.ok(call("ajuda"):find("capturar"))
		call("quieto", true)
		call("descer", "barro_preto", 7003)
		sim:run(9)
		t.ok(call("estado"):find("expedition"))
		t.ok(call("salas"):find("recepcao"))
		call("ir", "saida_doca")
		call("luz", true)
		t.ok(call("vacancia", 40) >= 40)
		call("item", "flash")
		t.ok(sim.server.S.Inventory:has(a.player, "flash"), "item não chegou")
		call("ocorrencia", "chamada")
		call("criatura", "surdina")
		call("criatura", "surdina")
		t.ok(call("estado"):find("surdina"))
		call("terminar")
		sim:run(2)
		for _, e in sim.log do if e.level == "error" then t.ok(false, e.text:sub(1, 300)) end end
	end)
	for _, ending in { "matar", "resgatar" } do
		t.test("capturas com " .. ending, function()
			local sim, _, call, a = boot(true)
			call("quieto", true)
			call("descer", "barro_preto", 5)
			sim:run(9)
			for _, kind in { "surdina", "plantonista", "observado", "arquivista", "acompanhante", "inquilino" } do
				if ending == "matar" and kind ~= "surdina" then break end
				t.ok(tostring(call("capturar", kind)):find("preso"), kind .. " não prendeu")
				local held = sim:runUntil(function() local s = sim.server.S.Capture:of(a.player) return s and s.phase == "hold" end, 14)
				t.ok(held, kind .. " não segurou: " .. tostring(call("estado")))
				call(ending)
				sim:run(12)
				t.ok(sim.server.S.Capture:of(a.player) == nil, kind .. " ainda preso")
			end
			for _, e in sim.log do if e.level == "error" then t.ok(false, e.text:sub(1, 300)) end end
		end)
	end
end
