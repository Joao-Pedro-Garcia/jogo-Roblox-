--!strict
--[[
	Salas que não constam na planta (GDD seção 6). Cada uma tem arquitetura, luz e uma história que só ela conta.
	A porta escondida é a única entrada: `door` é sempre a referência da composição.
]]
local KitModule = require(script.Parent.Parent.Kit)
local Entrada = require(script.Parent.Entrada)
local Escritorio = require(script.Parent.Escritorio)

type Kit = KitModule.Kit
local Frame, Compose = Entrada.Frame, Escritorio.Compose

local WARM, COLD, MOON = { 255, 196, 122 }, { 196, 214, 206 }, { 170, 190, 220 }

-- Quarenta e quatro camas não cabem: a numeração salta, e a última é sempre a 44.
local function bedroom44(k: Kit)
	local f = Frame.new(k)
	local L, P = f.L, f.P
	local pitch = 4.3
	local count = math.max(3, math.floor((L - 0.6) / pitch))
	local beds = {}
	for index = 1, count do
		local bed = f:wallAt("cama_arrumada", "back", (index - 0.5) * L / count)
		if bed then
			table.insert(beds, bed)
		end
	end
	if P > 21 then
		for index = 1, count do
			local bed = f:wallAt("cama_arrumada", "front", (index - 0.5) * L / count)
			if bed then
				table.insert(beds, bed)
			end
		end
	end
	local last = beds[#beds]
	for index, bed in beds do
		-- a etiqueta da 44 é escrita em tempo de jogo pelo serviço Secrets
		bed.text = if bed == last then "44" else string.format("%02d", 43 - (#beds - 1 - index))
	end
	if last then
		last.data = { sua = true }
		k:spotOn(last, "bed", 0, 0)
		k:spotOn(last, "paper", 0, 1.2)
		k:spotOn(last, "artifact", 0, -1)
		k:spotOn(beds[1], "paper", 0, 0)
	end
	for u = L / 4, L, L / 2 do
		f:light("bulb", u, P * 0.5, { color = COLD, circuit = "E", range = 24, brightness = 0.8 })
	end
end

local function dining(k: Kit)
	local f = Frame.new(k)
	local L, P = f.L, f.P
	f:near("tapete", L * 0.5, P * 0.52, 0, 2)
	local t = f:near("mesa_jantar", L * 0.5, P * 0.52, 0, 2.5, { gap = 2.4 })
		or f:near("mesa_jantar", L * 0.5, P * 0.52, 90, 4, { gap = 2.4 })
	-- seis pratos, cinco cadeiras
	Compose.set(k, t, "jogo_jantar", 0, 0, 0)
	Compose.sit(k, t, "cadeira_jantar", -2.4, false, 0.1)
	Compose.sit(k, t, "cadeira_jantar", 0, false, 0.1)
	Compose.sit(k, t, "cadeira_jantar", 2.4, false, 0.1)
	Compose.sit(k, t, "cadeira_jantar", -2.4, true, 0.1)
	Compose.sit(k, t, "cadeira_jantar", 2.4, true, 0.1)
	local tv = f:any("televisor_pe", { "back", "left", "right" }, 0.15)
	local cabinet = f:any("cristaleira", { "back", "right", "left" }, 0.85)
	k:spotOn(cabinet, "artifact", 0, -0.2)
	k:spotOn(cabinet, "paper", -1.5, -0.2)
	k:spotOn(tv, "paper", 0.8, 0.3)
	local lamp = f:any("abajur_pe", { "left", "right", "front" }, 0.95)
	Compose.hang(f, "janela_falsa", { "left", "right", "back" }, 0.5, 3.4)
	Compose.hang(f, "retrato_parede", { "right", "left", "back" }, 0.5, 4.4, { text = "FAMÍLIA" })
	f:light("lamp", L * 0.5, P * 0.52, { color = WARM, circuit = "E", range = 20, brightness = 1.3 })
	if lamp then
		k:light("bulb", lamp.x - (k :: any)._ox, lamp.z - (k :: any)._oz, { y = 5, color = WARM, circuit = "E", range = 14 })
	end
	if not cabinet then
		k:spotOn(tv, "artifact", -0.6, 0)
	end
end

local function depot1983(k: Kit)
	local f = Frame.new(k)
	local L, P = f.L, f.P
	-- mesma disposição da base dos jogadores, em miniatura cansada
	f:near("trilho_parede", L * 0.5, P - 4.6, 0, 3)
	local map = f:near("mesa_mapa_velha", L * 0.5, P * 0.5, 0, 3) or f:any("mesa_mapa_velha", { "back", "left" }, 0.5)
	local counter = f:any("balcao_velho", { "left", "right", "back" }, 0.5)
	f:any("armarios_equipe", { "right", "back", "left" }, 0.6)
	local board = Compose.hang(f, "quadro_equipe", { "back", "right", "left", "front" }, 0.5, 3.6)
	if board then
		board.data = { equipe = true }
	end
	Compose.hang(f, "relogio_ponto", { "front", "left", "right" }, 0.2, 3.4)
	k:spotOn(map, "paper", 1.8, -0.8)
	k:spotOn(map, "artifact", -1.6, 0.2)
	k:spotOn(counter, "paper", 1.2, -0.4)
	f:any("cabide_pe", { "front", "back", "left" }, 0.9)
	f:light("industrial", L * 0.3, P * 0.5, { color = WARM, circuit = "E", mode = "flicker", range = 26 })
	f:light("industrial", L * 0.75, P * 0.5, { mode = "dead" })
	f:light("bulb", L * 0.5, P - 2, { color = MOON, circuit = "E", range = 16, brightness = 0.6 })
end

local function scaleModel(k: Kit)
	local f = Frame.new(k)
	local L, P = f.L, f.P
	local base = f:near("maquete_base", L * 0.5, P * 0.5, 0, 2, { gap = 3 })
		or f:near("maquete_base", L * 0.5, P * 0.5, 90, 4, { gap = 2.4 })
	k:spotOn(base, "task", 0, 0, { tag = "maquete" })
	local bench = f:any("bancada_modelista", { "back", "left", "right", "front" }, 0.1)
	k:spotOn(bench, "paper", -1.6, -0.4)
	k:spotOn(bench, "artifact", 1.4, 0)
	k:spotOn(bench, "paper", 0.2, -0.5)
	Compose.hang(f, "planta_parede", { "left", "right", "back" }, 0.5, 3.4)
	f:any("cadeira", { "front", "right", "left" }, 0.9)
	f:light("lamp", L * 0.5, P * 0.5, { color = WARM, circuit = "E", range = 18, brightness = 1.6 })
end

-- Passarela da porta até o pedestal; o resto do chão não existe.
local function theVoid(k: Kit)
	local side, along = k:sideOfDoor()
	local alongX = side == "n" or side == "s"
	local W, D = k.W, k.D
	local length = if alongX then D else W -- direção em que se entra
	local across = if alongX then W else D
	local half = 3
	local lane = math.clamp(along, half + 0.2, across - half - 0.2)
	local tip = length - 5
	local flip = side == "s" or side == "e"
	local layout: any = k.layout
	-- vira coordenadas (atravessado, para dentro) em coordenadas da sala
	local function put(a0: number, a1: number, d0: number, d1: number)
		if a1 - a0 < 0.4 or d1 - d0 < 0.4 then
			return
		end
		local d = if flip then length - (d0 + d1) / 2 else (d0 + d1) / 2
		local a = (a0 + a1) / 2
		local x, z = if alongX then a else d, if alongX then d else a
		table.insert(layout.props, {
			id = #layout.props + 1,
			kind = "abismo",
			roomId = k.room.id,
			x = (k :: any)._ox + x,
			y = k.room.floorY,
			z = (k :: any)._oz + z,
			rot = 0,
			variant = 0,
			data = { w = if alongX then a1 - a0 else d1 - d0, d = if alongX then d1 - d0 else a1 - a0 },
		})
	end
	put(0, lane - half, 0, length)
	put(lane + half, across, 0, length)
	put(lane - half, lane + half, tip, length)
	local function point(depth: number): (number, number)
		local d = if flip then length - depth else depth
		return if alongX then lane else d, if alongX then d else lane
	end
	local px, pz = point(tip - 1.7)
	local stand = k:place("pedestal_vazio", px, pz, ({ n = 0, s = 180, w = 90, e = 270 } :: any)[side], { gap = 0, force = true })
	k:spotOn(stand, "artifact", 0, 0)
	k:spotOn(stand, "paper", 0.7, -0.6)
	k:light("lamp", px, pz, { y = 6.2, color = WARM, circuit = "E", range = 15, brightness = 1.4 })
end

return { quarto44 = bedroom44, jantar = dining, deposito1983 = depot1983, maquete = scaleModel, vao = theVoid }
