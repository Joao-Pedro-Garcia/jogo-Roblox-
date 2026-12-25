--!strict
-- Casa de máquinas: gerador, quadro elétrico e transmissão. Tudo desligado às pressas, menos o que alguém deixou ligado de propósito.
local KitModule = require(script.Parent.Parent.Kit)
local Types = require(script.Parent.Parent.Parent.Types)
local Entrada = require(script.Parent.Entrada)
local Escritorio = require(script.Parent.Escritorio)

type Kit = KitModule.Kit
type Prop = Types.Prop
local Frame, Compose = Entrada.Frame, Escritorio.Compose

local TARGET = 0.22

local function generator(k: Kit)
	local f = Frame.new(k)
	local L, P, rng = f.L, f.P, k.rng
	local variant = rng:int(1, 3)
	-- o que a tarefa usa vem antes: precisa de parede
	Compose.station(f, "quadro_fusiveis", { "left", "right" }, 0.35, 2.6, "fusebox")
	Compose.station(f, "disjuntor", { "right", "left" }, 0.7, 3, "breaker")
	if variant == 1 then
		f:near("gerador_diesel", L * 0.5, P * 0.5, 0, 4)
	elseif variant == 2 then
		f:any("gerador_diesel", { "back", "left", "right" }, 0.5)
	else
		f:near("gerador_diesel", L * 0.5, P * 0.55, 90, 5)
	end
	f:any("tanque_diesel", { "back", "right", "left" }, if variant == 1 then 0.02 else 0.98)
	-- café e jornal em cima de um tambor: alguém montou guarda ao gerador
	local drum = f:any("tambor_oleo", { "left", "right", "front" }, 0.95)
	Compose.set(k, drum, "garrafa_cafe", 0.4, 0.3, 0)
	Compose.drop(k, drum, "paper", -0.4, -0.3)
	Compose.sit(k, drum, "cadeira", 0, false, 0.5)
	Compose.fill(f, { "front", "left", "right", "back" }, { "bobina_cabo", "tambor_oleo", "transformador", "bancada_morsa" }, TARGET)
	Compose.hang(f, "tubulacao_parede", { "back", "left", "right" }, 0.3, 8.6)
	Compose.hang(f, "extintor", { "front", "left", "right" }, 0.5, 2.6)
	Compose.lights(f, { flicker = 0.3 })
	Compose.finish(f)
end

local function electrical(k: Kit)
	local f = Frame.new(k)
	local rng = k.rng
	Compose.station(f, "disjuntor", { "left", "right", "back" }, 0.5, 3, "breaker")
	local boards = Compose.row(f, "quadro_eletrico", "back", rng:range(0.3, 1.5), rng:int(2, 3))
	for index, board in boards do
		-- só um quadro ainda tem luz-piloto acesa
		board.data = { ligado = index == #boards }
	end
	local desk = f:any("mesa_formica", { "right", "left", "front" }, 0.9)
	Compose.sit(k, desk, "cadeira", 0, false, rng:range(0.3, 1.2))
	Compose.drop(k, desk, "paper", 1.1, 0.5)
	Compose.set(k, desk, "luminaria_mesa", -1.2, 0.6, 15)
	Compose.fill(f, { "left", "right", "front" }, { "transformador", "bobina_cabo", "caixa_papelao" }, TARGET)
	Compose.hang(f, "quadro_aviso", { "left", "right", "front" }, 0.4, 3.6, {
		text = rng:pick({
			"NÃO RELIGAR\nSEM CONTAR\nAS PESSOAS",
			"CIRCUITO B:\nNÃO HÁ SALA\nNO CIRCUITO B",
			"RONDA DAS 3H\nASSINAR AQUI\n________",
		}),
	})
	Compose.lights(f, { flicker = 0.45 })
	Compose.finish(f)
end

local function radio(k: Kit)
	local f = Frame.new(k)
	local L, P, rng = f.L, f.P, k.rng
	local variant = rng:int(1, 3)
	local console: Prop?
	if variant == 1 then
		console = Compose.standing(f, "console_transmissao", { "back" }, 0.5, "console", 3.2)
	elseif variant == 2 then
		console = Compose.standing(f, "console_transmissao", { "left", "right" }, 0.6, "console", 3.2)
	else
		-- console no meio, de frente para a porta: o operador via quem chegava
		console = f:near("console_transmissao", L * 0.5, P * 0.55, 0, 3)
		if console then
			Compose.clearFront(k, console, 3)
			k:spotOn(console, "task", 0, -1.4, { tag = "console", dy = 3.2 })
		else
			console = Compose.standing(f, "console_transmissao", { "back" }, 0.5, "console", 3.2)
		end
	end
	Compose.sit(k, console, "cadeira_giratoria", 1.6, false, 1.2)
	Compose.drop(k, console, "paper")
	Compose.row(f, "rack_transmissor", "back", 0.3, rng:int(2, 3))
	Compose.fill(f, { "left", "right", "front" }, { "estante_metal", "bobina_cabo", "aparador" }, TARGET, function(prop)
		if prop.kind == "aparador" then
			Compose.set(k, prop, "garrafa_cafe", 1.6, 0.2, 0)
		end
	end)
	Compose.hang(f, "relogio_parede", { "left", "right", "front" }, 0.5, 7.2)
	Compose.hang(f, "quadro_aviso", { "front", "right", "left" }, 0.3, 3.6, {
		text = rng:pick({
			"TODA MENSAGEM\nTERMINA COM\nCÂMBIO",
			"44 CHAMA\nTODA NOITE.\nNÃO RESPONDER.",
			"SE A VOZ FOR\nA SUA,\nDESLIGUE",
		}),
	})
	Compose.lights(f)
	Compose.finish(f)
end

return { gerador = generator, eletrica = electrical, radio = radio }
