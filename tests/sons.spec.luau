local fs = require("@lune/fs")
local load = require("../tools/sim/Load")

local ALLOWED = {}
for _, file in
	{
		"action_falling.ogg",
		"action_footsteps_plastic.mp3",
		"action_get_up.mp3",
		"action_jump.mp3",
		"action_jump_land.mp3",
		"action_swim.mp3",
		"impact_explosion_03.mp3",
		"impact_water.mp3",
		"oof.ogg",
		"ouch.ogg",
		"volume_slider.ogg",
	}
do
	ALLOWED["rbxasset://sounds/" .. file] = true
end
local GROUPS = { Ambiente = true, Criaturas = true, Passos = true, Equipamento = true, Interface = true, Musica = true }

return function(t)
	local Sounds = load.shared("Config/Sounds")
	local SoundIds = load.shared("Config/SoundIds")

	-- todo nome de arquivo previsto pelo contrato
	local files, stepBases = {}, {}
	for category, names in Sounds.Names do
		for _, name in names do
			if category == "steps" then
				table.insert(stepBases, name)
				for variation = 1, 4 do
					table.insert(files, `{name}_{variation}`)
				end
			else
				table.insert(files, name)
			end
		end
	end
	table.sort(files)

	local function signature(layers)
		local parts = {}
		for _, l in layers do
			local eq = if l.eq then `{l.eq.low},{l.eq.mid},{l.eq.high}` else "-"
			table.insert(
				parts,
				table.concat({ l.asset, l.speed, l.from or "-", l.to or "-", eq, l.reverb or "-", l.distortion or "-" }, " ")
			)
		end
		return table.concat(parts, " | ")
	end

	t.test("todo nome tem definição completa no banco", function()
		for _, name in files do
			local def = Sounds.Bank[name]
			t.ok(def, "sem Bank: " .. name)
			t.ok(GROUPS[def.group], name .. ": grupo " .. tostring(def.group))
			t.ok(def.volume > 0 and def.volume <= 1, name .. ": volume")
			t.ok(def.min > 0 and def.max > def.min, name .. ": alcance")
			t.ok(def.pitch[1] > 0 and def.pitch[1] <= def.pitch[2], name .. ": pitch")
			t.ok(#def.layers >= 1, name .. ": sem camadas")
			t.ok(def.caption == nil or #def.caption > 0, name .. ": legenda vazia")
		end
		local known = {}
		for _, name in files do
			known[name] = true
		end
		for _, name in stepBases do
			known[name] = true
			t.ok(Sounds.Bank[name], "sem Bank para o passo base " .. name)
		end
		for name in Sounds.Bank do
			t.ok(known[name], "Bank com nome fora do contrato: " .. name)
		end
	end)

	t.test("todo nome tem arquivo OGG e entrada em SoundIds, sem sobras", function()
		local expected = {}
		for _, name in files do
			expected[name .. ".ogg"] = true
			local path = `{load.root}/assets/audio/{name}.ogg`
			t.ok(fs.isFile(path), "falta " .. path)
			t.eq(fs.readFile(path):sub(1, 4), "OggS", name .. " não é OGG")
			t.ok(type(SoundIds[name]) == "number", "SoundIds sem " .. name)
		end
		local total = 0
		for _, file in fs.readDir(load.root .. "/assets/audio") do
			t.ok(expected[file], "arquivo sem nome no contrato: " .. file)
			total += #fs.readFile(`{load.root}/assets/audio/{file}`)
		end
		t.ok(total <= 25 * 1024 * 1024, "áudio passa de 25 MB")
	end)

	t.test("resolve nunca devolve vazio e o plano B só usa embutidos permitidos", function()
		local names = table.clone(files)
		table.move(stepBases, 1, #stepBases, #names + 1, names)
		for _, name in names do
			local layers = Sounds.resolve(name)
			t.ok(#layers >= 1, "resolve vazio: " .. name)
			for _, l in layers do
				if (SoundIds[name] or 0) == 0 then
					t.ok(ALLOWED[l.asset], name .. ": asset não permitido " .. l.asset)
				end
				t.ok(l.speed > 0 and l.speed <= 20, name .. ": speed")
				t.ok(l.volume > 0 and l.volume <= 2, name .. ": volume da camada")
				t.eq(l.loop, Sounds.Bank[name].loop, name .. ": loop")
				if l.from or l.to then
					t.ok(l.from and l.to and l.from >= 0 and l.to > l.from, name .. ": região")
				end
				if l.eq then
					for _, gain in { l.eq.low, l.eq.mid, l.eq.high } do
						t.ok(gain >= -80 and gain <= 10, name .. ": ganho do equalizador")
					end
				end
				t.ok(l.reverb == nil or (l.reverb >= 0.1 and l.reverb <= 20), name .. ": reverb")
				t.ok(l.distortion == nil or (l.distortion >= 0 and l.distortion <= 1), name .. ": distorção")
			end
		end
		t.eq(#Sounds.resolve("nao_existe"), 0)
	end)

	t.test("o plano B é diferente para cada nome", function()
		local seen = {}
		for _, name in files do
			local key = signature(Sounds.Bank[name].layers)
			t.ok(not seen[key], `{name} soa igual a {seen[key]}`)
			seen[key] = name
		end
	end)

	t.test("loops são os contínuos; o resto toca uma vez", function()
		for _, name in Sounds.Names.loops do
			t.ok(Sounds.Bank[name].loop, name)
		end
		for _, name in Sounds.Names.ambience do
			t.ok(Sounds.Bank[name].loop, name)
		end
		for _, name in files do
			if name:sub(-5) == "_loop" then
				t.ok(Sounds.Bank[name].loop, name)
			end
		end
		for _, name in { "porta_abrir", "captura_golpe", "mus_final", "passo_metal_2", "ui_toque" } do
			t.ok(not Sounds.Bank[name].loop, name)
		end
	end)

	t.test("id enviado substitui o plano B", function()
		local previous = SoundIds.porta_bater
		SoundIds.porta_bater = 123456789
		local layers = Sounds.resolve("porta_bater")
		SoundIds.porta_bater = previous
		t.eq(#layers, 1)
		t.eq(layers[1].asset, "rbxassetid://123456789")
		t.eq(layers[1].speed, 1)
		t.eq(layers[1].volume, 1)
	end)

	t.test("passo sem número alterna as quatro variações e resolve devolve cópia", function()
		local seen, count = {}, 0
		for _ = 1, 4 do
			local key = signature(Sounds.resolve("passo_madeira"))
			if not seen[key] then
				seen[key] = true
				count += 1
			end
		end
		t.eq(count, 4)
		t.eq(signature(Sounds.resolve("passo_madeira", 3)), signature(Sounds.Bank.passo_madeira_3.layers))
		local layers = Sounds.resolve("porta_abrir")
		layers[1].volume = 99
		t.ok(Sounds.Bank.porta_abrir.layers[1].volume ~= 99, "resolve entregou o próprio banco")
	end)

	t.test("sons citados pelos itens existem", function()
		for id, item in load.shared("Config/Items") do
			if type(item) == "table" and item.sound then
				t.ok(Sounds.Bank[item.sound], `{id} usa som inexistente {item.sound}`)
			end
		end
	end)
end
