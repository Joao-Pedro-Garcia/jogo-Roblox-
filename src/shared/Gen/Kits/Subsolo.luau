--!strict
-- Subsolo: galerias, cisterna e depósito. Escavação antiga, escorada com pressa, onde a água sobe e desce sem chuva.
local KitModule = require(script.Parent.Parent.Kit)
local Types = require(script.Parent.Parent.Parent.Types)
local Entrada = require(script.Parent.Entrada)
local Escritorio = require(script.Parent.Escritorio)

type Kit = KitModule.Kit
type Prop = Types.Prop
local Frame, Compose = Entrada.Frame, Escritorio.Compose

local TARGET = 0.2

local function valve(f: any, rels: { string }, t: number)
	return Compose.standing(f, "registro_valvula", rels, t, "valve", 2.6)
end

local function props(f: any, step: number)
	-- escoras aos pares, encostadas: marcam o ritmo do túnel
	for u = step, f.L - 1, step do
		f:wallAt("escora_madeira", "back", u)
		f:wallAt("escora_madeira", "front", u)
	end
end

local function gallery(k: Kit)
	local f = Frame.new(k)
	local L, P, rng = f.L, f.P, k.rng
	local variant = rng:int(1, 3)
	valve(f, { "back", "left", "right" }, rng:pick({ 0.2, 0.8 }))
	if variant == 1 then
		-- trilho morto com o vagonete que ninguém terminou de descarregar
		local rail = f:near("trilho_vagonete", L * 0.5, P * 0.5, 90, 3)
		if rail then
			Compose.beside(k, rail, "vagonete", 0, 2, 0, { gap = 1.5 })
		end
	elseif variant == 2 then
		f:any("pilha_manilhas", { "back", "left" }, 0.6)
		f:any("manilha", { "front", "right" }, 0.2)
	else
		f:any("entulho", { "back", "right" }, 0.95)
		f:any("bomba_agua", { "left", "back" }, 0.3)
	end
	local crate = f:any("engradado", { "left", "right", "front" }, 0.1)
	Compose.drop(k, crate, "paper")
	Compose.drop(k, f:any("tambor_oleo", { "right", "front", "left" }, 0.9), "loot")
	props(f, 9)
	Compose.fill(f, { "back", "left", "right", "front" }, { "engradado", "tambor_oleo", "manilha" }, TARGET)
	f:near("poca_dagua", L * 0.4, P * 0.5, 20, 4)
	Compose.hang(f, "cabide_capacetes", { "front", "left", "right", "back" }, 0.5, 4.6, { text = tostring(rng:pick({ 11, 12, 13 })) })
	Compose.lights(f, { flicker = 0.35, y = k.H - 0.4 })
	Compose.finish(f)
end

local function cistern(k: Kit)
	local f = Frame.new(k)
	local L, P = f.L, f.P
	valve(f, { "left", "right", "back" }, 0.7)
	local pool = f:near("reservatorio", L * 0.5, P * 0.56, 0, 3, { gap = 3 })
		or f:near("reservatorio_menor", L * 0.5, P * 0.56, 0, 5, { gap = 3 })
	if not pool then
		f:any("tanque_agua", { "back", "left", "right" }, 0.5)
	end
	Compose.vantage(f, L * 0.5, P - 2.2)
	-- a régua marca o nível de cada ano; a última marca está acima da porta
	Compose.hang(f, "regua_nivel", { "back", "left", "right" }, 0.3, 1)
	f:any("bomba_agua", { "left", "right", "front" }, 0.1)
	local crate = f:any("engradado", { "front", "left", "right" }, 0.9)
	Compose.drop(k, crate, "paper")
	Compose.fill(f, { "front", "right", "left" }, { "tambor_oleo", "engradado", "manilha" }, TARGET)
	Compose.lights(f, { flicker = 0.3, fixture = "cage", y = k.H - 0.6, range = 26 })
	Compose.finish(f)
end

local function store(k: Kit)
	local f = Frame.new(k)
	local L, P, rng = f.L, f.P, k.rng
	-- uma peça separada de todas as outras, com espaço em volta: nem os carregadores encostavam
	local stand = f:near("pedestal_peca", L * 0.5, P * 0.72, 0, 4, { gap = 3.4 })
		or f:any("pedestal_peca", { "back", "left", "right" }, 0.5)
	k:spotOn(stand, "artifact", 0, 0)
	Compose.row(f, "palete_caixas", rng:pick({ "left", "right" }), 0.5, rng:int(1, 2))
	Compose.row(f, "estante_metal", "back", 0.3, rng:int(2, 3), function(prop)
		Compose.drop(k, prop, "loot")
	end)
	local crate = f:any("engradado", { "left", "right", "front" }, 0.7)
	Compose.drop(k, crate, "supply")
	Compose.bigloot(f, L * 0.25, P * 0.35)
	Compose.fill(f, { "left", "right", "front" }, { "engradado", "caixa_papelao", "tambor_oleo" }, TARGET)
	Compose.lights(f, { flicker = 0.25, y = k.H - 0.4 })
	Compose.finish(f)
end

return { galeria = gallery, cisterna = cistern, deposito = store }
