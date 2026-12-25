--!strict
-- Manutenção: oficina, lavanderia, vestiário, copa e sanitários. A parte do prédio onde as pessoas eram pessoas.
local KitModule = require(script.Parent.Parent.Kit)
local Types = require(script.Parent.Parent.Parent.Types)
local Entrada = require(script.Parent.Entrada)
local Escritorio = require(script.Parent.Escritorio)

type Kit = KitModule.Kit
type Prop = Types.Prop
local Frame, Compose = Entrada.Frame, Escritorio.Compose

local TARGET = 0.23

local function workshop(k: Kit)
	local f = Frame.new(k)
	local L, P, rng = f.L, f.P, k.rng
	Compose.station(f, "disjuntor", { "left", "right" }, 0.3, 3, "breaker")
	local bench = f:any("bancada_morsa", { "back", "left", "right" }, 0.5)
	-- painel com o contorno de cada ferramenta; um contorno não é de ferramenta nenhuma
	if bench then
		Compose.hang(f, "painel_ferramentas", { "back", "left", "right" }, 0.5, 4.2)
	end
	Compose.set(k, bench, "caixa_ferramentas", 0.9, 0.4, 10)
	Compose.drop(k, bench, "supply")
	Compose.drop(k, bench, "loot")
	if rng:chance(0.5) then
		f:near("cavalete_tabuas", L * 0.5, P * 0.42, rng:pick({ 0, 90 }), 3)
	else
		f:near("mesa_formica", L * 0.5, P * 0.42, 0, 3)
	end
	f:any("furadeira_coluna", { "right", "left", "front" }, 0.9)
	local object = f:near("caixa_papelao", L * 0.7, P * 0.55, 15, 5) or f:any("caixa_papelao", { "front", "right", "left" }, 0.5)
	f:label(object, "Caixa de ferragens", 0, 0)
	Compose.bigloot(f, L * 0.3, P * 0.3)
	Compose.fill(f, { "left", "right", "front", "back" }, { "estante_metal", "tambor_oleo", "bobina_cabo" }, TARGET)
	Compose.hang(f, "tubulacao_parede", { "left", "right" }, 0.5, 9)
	Compose.lights(f)
	Compose.finish(f)
end

local function laundry(k: Kit)
	local f = Frame.new(k)
	local L, P, rng = f.L, f.P, k.rng
	Compose.standing(f, "registro_valvula", { "left", "right", "front" }, 0.9, "valve", 2.6)
	Compose.row(f, "maquina_lavar", "back", 0.3, rng:int(2, 3))
	-- armário da rouparia e carrinho fundo: dois lugares para sumir
	Compose.hide(k, f:any("armario_aco", { "left", "right", "front" }, 0.1))
	local cart = f:near("carrinho_roupa", L * 0.3, P * 0.4, rng:range(-20, 20), 4)
		or f:any("carrinho_roupa", { "front", "left", "right" }, 0.5)
	Compose.hide(k, cart)
	if k:count("hide") < 2 then
		Compose.hide(k, f:any("armario_aco", { "front", "right", "left", "back" }, 0.5))
	end
	local t = f:near("mesa_dobrar", L * 0.65, P * 0.45, 0, 4) or f:any("mesa_dobrar", { "left", "right", "front" }, 0.5)
	Compose.drop(k, t, "paper")
	Compose.drop(k, t, "loot")
	f:near("trouxa_lencois", L * 0.5, P * 0.25, 0, 5)
	Compose.fill(f, { "left", "right", "front" }, { "tanque_lavar", "estante_metal", "calandra" }, TARGET)
	f:near("poca_dagua", L * 0.4, P * 0.7, 0, 3)
	Compose.lights(f, { flicker = 0.25 })
	Compose.finish(f)
end

local function lockers(k: Kit)
	local f = Frame.new(k)
	local L, P, rng = f.L, f.P, k.rng
	local row = Compose.row(f, "armario_aco", "back", 0.2, math.floor((L - 1) / 2.3))
	-- esconderijos nas duas pontas da fileira
	for _, index in { 1, #row } do
		if row[index] and k:count("hide") < 2 then
			Compose.hide(k, row[index])
		end
	end
	while k:count("hide") < 2 do
		if not Compose.hide(k, f:any("armario_aco", { "left", "right", "front" }, rng:next())) then
			break
		end
	end
	local bench = f:near("banco_madeira", L * 0.5, P * 0.5, if rng:chance(0.7) then 0 else 90, 3)
	Compose.drop(k, bench, "loot")
	Compose.drop(k, bench, "paper")
	local side = f:any("estante_metal", { "left", "right", "front" }, 0.6)
	Compose.drop(k, side, "supply")
	Compose.drop(k, side, "loot")
	Compose.poster(f, { "left", "right", "front" }, 0.4)
	f:near("trouxa_lencois", L * 0.2, P * 0.3, 0, 4)
	Compose.fill(f, { "left", "right", "front" }, { "banco_madeira", "caixa_papelao", "armario_aco" }, TARGET)
	Compose.lights(f)
	Compose.finish(f)
end

local function pantry(k: Kit)
	local f = Frame.new(k)
	local L, P, rng = f.L, f.P, k.rng
	local sink = f:any("pia_copa", { "back", "left", "right" }, 0.3)
	Compose.set(k, sink, "filtro_barro", -1.9, 0.3, 0)
	f:any("fogao", { "back", "right", "left" }, 0.98)
	f:any("geladeira", { "left", "right", "front" }, 0.95)
	local t = f:near("mesa_formica", L * 0.5, P * 0.42, if rng:chance(0.5) then 0 else 90, 3)
		or f:any("mesa_formica", { "right", "left", "front" }, 0.4)
	-- seis xícaras, sete colheres; o café ainda está morno
	Compose.set(k, t, "jogo_xicaras", 0, -0.2, 0)
	Compose.set(k, t, "garrafa_cafe", -1.4, 0.8, 0)
	Compose.sit(k, t, "cadeira", 0, false, 0.2)
	Compose.sit(k, t, "cadeira", 0, true, 0.6)
	Compose.drop(k, t, "paper")
	Compose.drop(k, sink, "supply")
	Compose.poster(f, { "right", "left", "front", "back" }, 0.4)
	Compose.fill(f, { "left", "right", "front" }, { "estante_metal", "bebedouro", "caixa_papelao" }, TARGET, function(prop)
		if prop.kind == "estante_metal" then
			Compose.drop(k, prop, "loot")
		end
	end)
	Compose.lights(f, { flicker = 0.2 })
	Compose.finish(f)
end

local function toilet(k: Kit)
	local f = Frame.new(k)
	local rng = k.rng
	local stalls = Compose.row(f, "cabine_sanitaria", "back", rng:range(0.05, 0.8), if f.L > 15 then 3 else 2)
	local first = stalls[rng:int(1, math.max(1, #stalls))]
	if first then
		Compose.clearFront(k, first, 2.4)
		k:spotOn(first, "hide", 0, 0.4, { dy = 0 })
	else
		Compose.hide(k, f:any("armario_aco", { "left", "right", "front" }, 0.5))
	end
	local rel = rng:pick({ "left", "right" })
	local basins = Compose.row(f, "lavatorio", rel, 1, 2)
	if #basins == 0 then
		basins = { f:any("lavatorio", { "left", "right", "front", "back" }, 0.2) :: any }
	end
	Compose.drop(k, basins[1], "paper", 0.75, -0.3)
	-- espelho coberto com jornal: alguém não queria companhia
	Compose.hang(f, "espelho_parede", { rel, "front" }, 0.3, 4.2, { text = if rng:chance(0.5) then "coberto" else nil })
	Compose.hang(f, "mictorio", { if rel == "left" then "right" else "left" }, 0.4, 0.8)
	f:any("lixeira", { "front", "left", "right" }, 0.9)
	f:near("poca_dagua", f.L * 0.5, f.P * 0.4, 0, 3)
	Compose.fill(f, { "front", "left", "right" }, { "lavatorio" }, 0.19)
	Compose.lights(f, { flicker = 0.4 })
	Compose.finish(f)
end

return { oficina = workshop, lavanderia = laundry, vestiario = lockers, copa = pantry, banheiro = toilet }
