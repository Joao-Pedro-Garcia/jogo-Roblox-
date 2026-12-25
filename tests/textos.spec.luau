--!nocheck
-- Textos: todos carregam, têm tamanho de papel, estilo válido e cobrem as salas secretas.
local Load = require("../tools/sim/Load")
return function(t)
	local docs = Load.shared("Content/Documents")
	t.test("documentos completos e legíveis", function()
		local count, chapters = 0, {}
		for id, d in docs do
			count += 1
			chapters[d.chapter] = (chapters[d.chapter] or 0) + 1
			t.eq(id, d.id)
			local _, words = d.body:gsub("%S+", "")
			t.ok(words >= 35 and words <= 230, id .. ": " .. words .. " palavras")
			t.ok(({ form = 1, memo = 1, handwritten = 1, tape = 1, photo = 1, terminal = 1 })[d.style], id .. " estilo")
		end
		print("      " .. count .. " documentos")
		t.ok(count >= 40, "poucos: " .. count)
		for _, s in Load.shared("Config/Secrets") do t.ok(docs[s.doc], s.doc) end
	end)
	t.test("normas, bestiário e falas", function()
		t.eq(#Load.shared("Content/Rules"), 10)
		local lines = Load.shared("Content/Lines")
		for _, l in lines.FakeRadio do t.ok(not l:lower():find("câmbio"), l) end
		for id in Load.shared("Config/Creatures") do t.ok(Load.shared("Content/Bestiary")[id] and lines.Epitaph[id], id) end
	end)
end
