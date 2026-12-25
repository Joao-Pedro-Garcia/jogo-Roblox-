--!strict
-- Arquivo: estantes, leitura e microfilme. O domínio da Arquivista: tudo tem etiqueta, e uma etiqueta sempre está em branco.
local KitModule = require(script.Parent.Parent.Kit)
local Types = require(script.Parent.Parent.Parent.Types)
local Entrada = require(script.Parent.Entrada)
local Escritorio = require(script.Parent.Escritorio)

type Kit = KitModule.Kit
type Prop = Types.Prop
local Frame, Compose = Entrada.Frame, Escritorio.Compose

local TARGET = 0.24

local function stacks(k: Kit)
	local f = Frame.new(k)
	local L, P, rng = f.L, f.P, k.rng
	local variant = rng:int(1, 3)
	-- fichários primeiro: são o caminho dela
	local cabinets = Compose.row(f, "arquivo_aco", "back", rng:range(0.2, 1.5), 3, function(prop)
		Compose.cabinet(k, prop)
	end)
	local open = f:any("arquivo_aberto", { "left", "right", "back" }, 0.9)
	Compose.cabinet(k, open)
	if open then
		Compose.beside(k, open, "fichas_leque", 0, -3.3, rng:range(-20, 20), { gap = 0 })
	end
	while k:count("cabinet") < 4 do
		if not Compose.cabinet(k, f:any("arquivo_aco", { "left", "right", "front", "back" }, rng:next())) then
			break
		end
	end
	-- corredores de estantes: paralelas à entrada, perpendiculares ou em L
	if variant == 1 then
		for v = P * 0.35, P - 5, 5.2 do
			f:near("estante_arquivo", L * 0.36, v, 0, 1.5, { gap = 2.9 })
			f:near("estante_arquivo", L * 0.36 + 6.1, v, 0, 1.5, { gap = 0.05 })
		end
	elseif variant == 2 then
		for u = 5, L - 5, 5.4 do
			f:near("estante_arquivo", u, P * 0.45, 90, 1.5, { gap = 2.9 })
		end
	else
		f:near("mesa_leitura", L * 0.5, P * 0.45, 0, 3)
		Compose.fill(f, { "left", "right" }, { "estante_arquivo" }, 0.2)
	end
	local cart = f:near("carrinho_livros", L * 0.7, P * 0.3, rng:range(10, 40), 4)
	Compose.drop(k, cart, "paper")
	Compose.drop(k, cabinets[1], "paper")
	f:near("escada_biblioteca", L * 0.2, P * 0.3, 90, 4)
	Compose.fill(f, { "left", "right", "front" }, { "estante_arquivo", "fichario_madeira", "caixa_papelao" }, TARGET, function(prop)
		if prop.kind == "caixa_papelao" and rng:chance(0.4) then
			Compose.set(k, prop, "pilha_pastas", 0, 0, 12)
		end
	end)
	Compose.lights(f, { flicker = 0.25 })
	Compose.finish(f)
end

local function reading(k: Kit)
	local f = Frame.new(k)
	local L, P, rng = f.L, f.P, k.rng
	Compose.cabinet(k, f:any("fichario_madeira", { "back", "left", "right" }, 0.1))
	local clock = Compose.hang(f, "relogio_parede", { "back", "left", "right", "front" }, 0.5, 6.4)
	k:spotOn(clock, "task", 0, -0.2, { tag = "clock", dy = 0.85 })
	local tables = {}
	for index = 1, if P > 20 then 2 else 1 do
		local t = f:near("mesa_leitura", L * 0.5, P * (index - 0.4) / 2 + 2, if rng:chance(0.3) then 90 else 0, 4)
		if t then
			table.insert(tables, t)
		end
	end
	if #tables == 0 then
		table.insert(tables, f:any("mesa_formica", { "left", "right", "back" }, 0.5) :: any)
	end
	-- lugares marcados com livro aberto; numa cadeira, o casaco de quem foi e não voltou
	for index, t in tables do
		Compose.set(k, t, "luminaria_mesa", 0, 0, 0)
		Compose.drop(k, t, "paper")
		Compose.drop(k, t, "loot")
		Compose.sit(k, t, "cadeira", -1.8, false, 0.2)
		Compose.sit(k, t, "cadeira", 1.6, index == 1, 0.2)
		if rng:chance(0.6) then
			Compose.sit(k, t, "cadeira", 1.8, false, 1.1)
		end
	end
	f:any("balcao_consulta", { "right", "left", "front" }, 0.8)
	Compose.fill(f, { "back", "left", "right", "front" }, { "estante_arquivo", "aparador", "armario_rolos" }, TARGET)
	Compose.hang(f, "quadro_aviso", { "front", "right", "left" }, 0.5, 3.6, {
		text = rng:pick({
			"SILÊNCIO\nMAS NÃO\nDEMAIS",
			"DEVOLVER A FICHA\nNO MESMO LUGAR.\nSE HOUVER LUGAR.",
			"LEITORES HOJE: 6\nCADEIRAS: 7",
		}),
	})
	Compose.lights(f)
	Compose.finish(f)
end

local function microfilm(k: Kit)
	local f = Frame.new(k)
	local rng = k.rng
	for _ = 1, 2 do
		Compose.cabinet(k, f:any("arquivo_aco", { "back", "left", "right", "front" }, rng:pick({ 0.02, 0.5, 0.98 })))
	end
	local bench: Prop?
	if rng:chance(0.5) then
		bench = f:any("mesa_escritorio", { "back", "left", "right" }, 0.5)
	else
		bench = f:near("mesa_escritorio", f.L * 0.5, f.P * 0.5, 180, 3) or f:any("mesa_escritorio", { "left", "right" }, 0.5)
	end
	Compose.set(k, bench, "leitor_microfilme", -1.2, 0.1, 0)
	Compose.sit(k, bench, "cadeira_giratoria", -1.2, false, 0.4)
	Compose.drop(k, bench, "paper", 1.7, 0.1)
	f:any("filmadora_microfilme", { "right", "left", "back", "front" }, 0.9)
	Compose.fill(f, { "left", "right", "back", "front" }, { "armario_rolos", "estante_metal" }, TARGET, function(prop)
		Compose.drop(k, prop, "loot")
	end)
	Compose.lights(f, { dead = 0.6 })
	Compose.finish(f)
end

return { estantes = stacks, leitura = reading, microfilme = microfilm }
