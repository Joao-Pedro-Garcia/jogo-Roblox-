--!strict
-- Administração: diretoria, reuniões e o relógio de ponto. Onde se assinou tudo, inclusive o que não devia.
local KitModule = require(script.Parent.Parent.Kit)
local Types = require(script.Parent.Parent.Parent.Types)
local Entrada = require(script.Parent.Entrada)
local Escritorio = require(script.Parent.Escritorio)

type Kit = KitModule.Kit
type Prop = Types.Prop
local Frame, Compose = Entrada.Frame, Escritorio.Compose

local TARGET = 0.22

local function clockTask(f: any, y: number)
	local k = f.k
	local clock = Compose.hang(f, "relogio_parede", { "back", "left", "right", "front" }, 0.5, y)
	k:spotOn(clock, "task", 0, -0.2, { tag = "clock", dy = 0.85 })
end

local function director(k: Kit)
	local f = Frame.new(k)
	local L, P, rng = f.L, f.P, k.rng
	local variant = rng:int(1, 3)
	clockTask(f, 7)
	f:near("tapete", L * 0.5, P * 0.5, 0, 2)
	local desk = f:near("mesa_diretoria", L * 0.5, P * (if variant == 2 then 0.45 else 0.66), 0, 3)
	Compose.sit(k, desk, "cadeira_giratoria", 0, true, 0.2)
	if variant == 1 then
		-- duas poltronas de visita; uma empurrada até a porta
		Compose.beside(k, desk, "poltrona", -1.7, -4, 180, { gap = 0.4 })
		f:near("poltrona", L * 0.75, 4, 160, 4)
	elseif variant == 2 then
		f:any("sofa_couro", { "left", "right" }, 0.5)
		f:near("mesa_centro", L * 0.25, P * 0.25, 90, 4)
	else
		-- a cadeira do visitante está do lado de quem manda
		Compose.beside(k, desk, "poltrona", 3.6, 2.6, 20, { gap = 0.3 })
	end
	Compose.drop(k, desk, "paper", -1.1, -0.8)
	Compose.drop(k, desk, "loot", 2.4, 0.8)
	Compose.set(k, desk, "telefone", -2.6, 0.3, 0, { data = { fora = rng:chance(0.4) } })
	Compose.hang(f, "retrato_parede", { "back" }, 0.5, 4.6, { text = "ONDINA TELES" })
	f:any("cofre", { "back", "right", "left" }, 0.98)
	f:any("bandeira_mastro", { "back", "left" }, 0.02)
	Compose.bigloot(f, L * 0.2, P * 0.4)
	Compose.fill(f, { "left", "right", "front" }, { "aparador", "estante_arquivo", "fichario_madeira" }, TARGET, function(prop)
		Compose.drop(k, prop, "loot")
	end)
	Compose.lights(f)
	Compose.finish(f)
end

local function meeting(k: Kit)
	local f = Frame.new(k)
	local L, P, rng = f.L, f.P, k.rng
	clockTask(f, 7)
	local turn = if L >= P then 0 else 90
	local t = f:near("mesa_reuniao", L * 0.5, P * 0.5, turn, 2) or f:near("mesa_reuniao_curta", L * 0.5, P * 0.5, turn, 3)
	-- lugares para todos, e uma cadeira a mais virada para a parede
	if t then
		local half = k:def(t.kind).w / 2 - 1.4
		for index = 0, 2 do
			Compose.sit(k, t, "cadeira", -half + index * half, false, rng:range(0, 0.5))
			Compose.sit(k, t, "cadeira", -half + index * half, true, rng:range(0, 0.5))
		end
	end
	Compose.drop(k, t, "paper")
	Compose.drop(k, t, "paper")
	Compose.drop(k, t, "loot")
	Compose.hang(f, "lousa", { "back", "left", "right" }, 0.5, 3.2, {
		text = rng:pick({
			"PRESENTES: 9   ATA: 10",
			"PAUTA\n1. O QUE FALTA\n2. QUEM FALTA\n3. ________",
			"17/08 — 11 MINUTOS.\nQUEM FECHA A PORTA?",
		}),
	})
	Compose.poster(f, { "front", "right", "left" }, 0.4)
	Compose.fill(f, { "left", "right", "front" }, { "aparador", "cadeira", "bandeira_mastro" }, 0.2, function(prop)
		if prop.kind == "aparador" then
			Compose.set(k, prop, "garrafa_cafe", -1.6, 0.2, 0)
		end
	end)
	Compose.fan(f)
	Compose.lights(f)
	Compose.finish(f)
end

local function timeClock(k: Kit)
	local f = Frame.new(k)
	local rng = k.rng
	-- 43 cartões enfileirados; o 44º está no chão
	Compose.hang(f, "relogio_ponto", { "back" }, 0.35, 3.4)
	Compose.hang(f, "porta_cartoes", { "back" }, 0.75, 3)
	Compose.cabinet(k, f:any("arquivo_aco", { "left", "right", "front" }, 0.95))
	local desk = f:any("balcao_consulta", { "left", "right" }, 0.4) or f:any("mesa_formica", { "left", "right", "front" }, 0.4)
	Compose.drop(k, desk, "paper")
	Compose.drop(k, desk, "loot")
	Compose.poster(f, { "right", "left", "front" }, 0.4)
	f:any("banco_madeira", { "right", "left", "front" }, 0.6)
	f:any("cabide_pe", { "front", "right", "left" }, 0.05)
	f:near("circ_papeis", f.L * 0.6, f.P * 0.6, rng:range(0, 40), 3)
	Compose.fill(f, { "left", "right", "front", "back" }, { "escaninho", "fichario_madeira", "banco_madeira" }, TARGET)
	Compose.lights(f)
	Compose.finish(f)
end

return { diretoria = director, reuniao = meeting, ponto = timeClock }
