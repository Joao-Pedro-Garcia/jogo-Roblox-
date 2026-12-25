--!strict
--[[
	Corredores, túneis e escadas. O corredor conta a Desocupação de 1983: cada trecho é uma cena curta (alguém esperava,
	alguém largou a maca, alguém juntou as cadeiras) e nenhuma cena se repete antes de todas terem saído do baralho.
	Regra que não se quebra: sobra sempre uma faixa livre de LANE studs entre um lado e o outro.
]]
local Kit = require(script.Parent.Parent.Kit)
local PropDefs: any = require(script.Parent.Parent.PropDefs)

type K = Kit.Kit

local LANE = 4.8 -- faixa livre mínima
local LANE_MARGIN = 1.4 -- folga ao longo do corredor ao comparar um lado com o outro
local BAY = 13 -- comprimento de cada cena
local LIGHT_STEP = 15
local LONG = 28 -- a partir daqui o fim do corredor é ponto de aparição
local POSTER_STEP = 34
local POSTER_HEIGHT = 5
local HANG_LOW, HANG_MID = 2.6, 3.7
local EMERGENCY_HEIGHT = 9.4
local EMERGENCY_COLOR = { 255, 58, 40 }

local NOTICES = {
	"SILÊNCIO\nHÁ QUEM ESTEJA OUVINDO",
	"PLANTÃO\nMANTENHA O CRACHÁ VISÍVEL",
	"NÃO DEIXE MACAS NO CORREDOR",
	"AO SAIR DA SALA,\nCONFIRA O QUE FALTA",
	"CONTE AS PESSOAS.\nCONTE DE NOVO.",
	"SETEMBRO DE 1983\nEXERCÍCIO DE ABANDONO",
	"APAGUE A LUZ.\nNÃO DEIXE A SALA VAZIA.",
	"RAMAL 44\nNÃO ATENDER",
	"LAVE AS MÃOS.\nOCUPE AS MÃOS.",
	"PROIBIDO CIRCULAR\nDESACOMPANHADO",
}

export type Hall = {
	k: K,
	along: string, -- "x" | "z": eixo comprido
	length: number,
	width: number,
	sides: { string }, -- as duas paredes compridas
	ends: { string }, -- começo e fim
	used: { { side: string, from: number, to: number, depth: number } },
}

local function hallOf(k: K): Hall
	local alongX = k.W >= k.D
	return {
		k = k,
		along = if alongX then "x" else "z",
		length = if alongX then k.W else k.D,
		width = if alongX then k.D else k.W,
		sides = if alongX then { "n", "s" } else { "w", "e" },
		ends = if alongX then { "w", "e" } else { "n", "s" },
		used = {},
	}
end

local function point(hall: Hall, along: number, across: number): (number, number)
	if hall.along == "x" then
		return along, across
	end
	return across, along
end

local function other(hall: Hall, side: string): string
	return if side == hall.sides[1] then hall.sides[2] else hall.sides[1]
end

-- Encosta um móvel na parede comprida se a faixa livre sobreviver. Tenta deslizar um pouco antes de desistir.
local function lean(hall: Hall, kind: string, side: string, along: number, options: Kit.PlaceOptions?): any
	local def = PropDefs[kind]
	for _, shift in { 0, 1.6, -1.6, 3.2, -3.2 } do
		local at = along + shift
		local from, to = at - def.w / 2, at + def.w / 2
		local clear = def.d + LANE <= hall.width
		for _, u in hall.used do
			if from < u.to + LANE_MARGIN and to > u.from - LANE_MARGIN then
				if u.side ~= side and u.depth + def.d + LANE > hall.width then
					clear = false
				end
			end
		end
		if clear then
			local o: any = if options then table.clone(options) else {}
			o.studs, o.exact = true, true
			local prop = hall.k:wall(kind, side, at, o)
			if prop then
				table.insert(hall.used, { side = side, from = from, to = to, depth = def.d })
				return prop
			end
		end
	end
	return nil
end

local function hang(hall: Hall, kind: string, side: string, along: number, y: number, options: Kit.PlaceOptions?): any
	local o: any = if options then table.clone(options) else {}
	o.studs = true
	return hall.k:hang(kind, side, along, y, o)
end

local function litter(hall: Hall, kind: string, along: number)
	local def = PropDefs[kind]
	local rot = if hall.along == "x" then 0 else 90
	local slack = math.max(0, hall.width / 2 - def.d / 2 - 0.4)
	local x, z = point(hall, along, hall.width / 2 + hall.k.rng:range(-slack, slack))
	hall.k:place(kind, x, z, rot)
end

local Scenes: { [string]: (hall: Hall, side: string, at: number) -> () } = {}

-- Largaram a maca no meio da corrida: rastro de rodas, papéis e o carrinho virado para a porta errada.
function Scenes.maca(hall, side, at)
	local maca = lean(hall, "circ_maca", side, at)
	if maca then
		litter(hall, "circ_marcas", at + 5)
		if hall.k.rng:chance(0.5) then
			hall.k:spotOn(maca, "paper", 1.6, 0, nil)
		end
	end
	if lean(hall, "circ_carrinho", side, at + 5.6) then
		litter(hall, "circ_papeis", at + 3)
	end
end

function Scenes.espera(hall, side, at)
	local banco = lean(hall, "circ_banco", side, at)
	if banco and hall.k.rng:chance(0.45) then
		hall.k:spotOn(banco, "paper", hall.k.rng:range(-1.8, 1.8), -0.1, nil)
	end
	lean(hall, "circ_lixeira", side, at + 4.2)
	hang(hall, "circ_avisos", side, at, HANG_MID)
end

function Scenes.telefone(hall, side, at)
	hang(hall, "circ_telefone", side, at, HANG_MID)
	lean(hall, "circ_cadeira", side, at + 2)
	lean(hall, "circ_vaso", side, at - 3.4)
	hang(hall, "circ_cartaz", side, at + 3.6, HANG_MID, { text = hall.k.rng:pick(NOTICES) })
end

function Scenes.incendio(hall, side, at)
	hang(hall, "circ_hidrante", side, at, HANG_LOW)
	hang(hall, "circ_extintor", side, at + 2.6, HANG_LOW)
	hang(hall, "circ_cartaz", other(hall, side), at, HANG_MID, { text = hall.k.rng:pick(NOTICES) })
end

function Scenes.cadeiras(hall, side, at)
	lean(hall, "circ_cadeiras", side, at - 1.1)
	lean(hall, "circ_cadeiras", side, at + 1.1)
	lean(hall, "circ_cadeira", side, at + 3.6)
end

function Scenes.infiltracao(hall, side, at)
	litter(hall, "circ_poca", at)
	lean(hall, "circ_balde", side, at + 0.6)
	hang(hall, "circ_canos", side, at - 3.6, 0.1)
end

function Scenes.mudanca(hall, side, at)
	local caixas = lean(hall, "circ_caixas", side, at)
	if caixas and hall.k.rng:chance(0.4) then
		hall.k:spotOn(caixas, "supply", 0.8, -0.1, nil)
	end
	litter(hall, "circ_papeis", at + 2.5)
	lean(hall, "circ_cadeira_rodas", side, at + 4)
end

function Scenes.bebedouro(hall, side, at)
	lean(hall, "circ_bebedouro", side, at)
	lean(hall, "circ_lixeira", side, at + 1.8)
	hang(hall, "circ_relogio", side, at, 7)
	if hall.k.rng:chance(0.6) then
		litter(hall, "circ_poca", at)
	end
end

local SCENE_ORDER = { "bebedouro", "cadeiras", "espera", "incendio", "infiltracao", "maca", "mudanca", "telefone" }

-- Trecho livre de porta nas duas paredes compridas: bom lugar para cena, cartaz e luz.
local function doorNear(hall: Hall, side: string, along: number, reach: number): boolean
	for _, door in hall.k.doors do
		if door.side == side and math.abs(door.along - along) < door.width / 2 + reach then
			return true
		end
	end
	return false
end

local function lights(hall: Hall, fixture: string, deadChance: number, height: number?)
	local k = hall.k
	local count = math.max(1, math.round(hall.length / LIGHT_STEP))
	local step = hall.length / count
	local previous = "on"
	for index = 1, count do
		local mode = "on"
		-- duas apagadas seguidas fariam um buraco preto: a luz ruim é ritmo, não ausência
		if count > 1 and previous == "on" then
			if k.rng:chance(deadChance) then
				mode = "dead"
			elseif k.rng:chance(0.28) then
				mode = "flicker"
			end
		end
		previous = if mode == "dead" then "dead" else "on"
		local x, z = point(hall, (index - 0.5) * step, hall.width / 2)
		k:light(fixture, x, z, {
			mode = mode,
			rot = if hall.along == "x" then 0 else 90,
			range = 24,
			brightness = 1,
			y = height,
		})
	end
end

local function emergency(hall: Hall)
	local k = hall.k
	local lamps = math.max(1, math.floor(hall.length / 45))
	for index = 1, lamps do
		local at = hall.length * (index - 0.5) / lamps
		local side = hall.sides[index % 2 + 1]
		local depth = 0.25
		local x, z = point(hall, at, if side == hall.sides[1] then depth else hall.width - depth)
		k:light("emergency", x, z, {
			y = math.min(EMERGENCY_HEIGHT, k.H - 1.2),
			rot = if side == "n" then 180 elseif side == "s" then 0 elseif side == "w" then 270 else 90,
			color = EMERGENCY_COLOR,
			circuit = "E",
			brightness = 0.55,
			range = 16,
		})
	end
end

local FACING: { [string]: number } = { n = 180, s = 0, w = 270, e = 90 }

local function vantages(hall: Hall)
	if hall.length < LONG then
		return
	end
	for index, side in hall.ends do
		local along = if index == 1 then 2 else hall.length - 2
		local x, z = point(hall, along, hall.width / 2)
		hall.k:spot("vantage", x, 0, z, FACING[side], nil)
	end
end

local function posters(hall: Hall)
	local k = hall.k
	local count = math.max(1, math.floor(hall.length / POSTER_STEP))
	for index = 1, count do
		local base = hall.length * (index - 0.5) / count
		local first = k.rng:int(1, 2)
		local done = false
		for try = 0, 15 do
			local side = hall.sides[(first + try) % 2 + 1]
			local at = base + math.floor(try / 2) * 1.7 * (if try % 4 < 2 then 1 else -1)
			if not done and at > 2 and at < hall.length - 2 and not doorNear(hall, side, at, 1.6) then
				-- o vazio reservado aqui impede quadro ou cartaz comum de cobrir a norma
				local clear = true
				for _, prop in k.layout.props do
					if prop.roomId == k.room.id and PropDefs[prop.kind].h + prop.y - k.room.floorY > POSTER_HEIGHT - 1.4 then
						local alongProp = if hall.along == "x" then prop.x - (k :: any)._ox else prop.z - (k :: any)._oz
						if math.abs(alongProp - at) < PropDefs[prop.kind].w / 2 + 1.3 then
							clear = false
						end
					end
				end
				if clear then
					local x, z = point(hall, at, if side == hall.sides[1] then 0.06 else hall.width - 0.06)
					k:spot("poster", x, POSTER_HEIGHT, z, FACING[side], nil)
					done = true
				end
			end
		end
	end
end

local function gauge(hall: Hall)
	local k = hall.k
	local side = hall.sides[k.rng:int(1, 2)]
	local prop = hang(hall, "circ_medidor", side, hall.length * k.rng:range(0.35, 0.65), HANG_MID)
	if prop then
		k:spot("gauge", prop.x - (k :: any)._ox, HANG_MID + 1, prop.z - (k :: any)._oz, prop.rot, { prop = prop })
	end
end

local function ambushes(hall: Hall)
	if hall.length < LONG then
		return
	end
	local x, z = point(hall, hall.length * hall.k.rng:range(0.3, 0.7), hall.width / 2)
	hall.k:spot("ambush", x, 0, z, if hall.along == "x" then 90 else 0, nil)
end

local Circulacao = {}

function Circulacao.corredor(k: K)
	local hall = hallOf(k)
	lights(hall, "tube", 0.26)
	emergency(hall)
	vantages(hall)
	ambushes(hall)
	if hall.length >= 20 then
		gauge(hall)
	end

	local bays = math.max(1, math.floor(hall.length / BAY))
	local deck: { string } = {}
	local side = k.rng:int(1, 2)
	for bay = 1, bays do
		if #deck == 0 then
			deck = k.rng:shuffle(table.clone(SCENE_ORDER))
		end
		local scene = table.remove(deck) :: string
		local at = hall.length * (bay - 0.5) / bays
		-- a cena procura a parede sem porta; o lado alterna para o corredor não virar fila
		side = 3 - side
		if doorNear(hall, hall.sides[side], at, 2) and not doorNear(hall, hall.sides[3 - side], at, 2) then
			side = 3 - side
		end
		Scenes[scene](hall, hall.sides[side], at)
	end
	posters(hall)
end

-- Galeria escavada: menos coisas, mais peso. Entulho, tambores, canos e luz de gaiola.
function Circulacao.tunel(k: K)
	local hall = hallOf(k)
	lights(hall, "cage", 0.3)
	emergency(hall)
	vantages(hall)
	ambushes(hall)
	local pieces = { "circ_entulho", "circ_tambor", "circ_tabuas", "circ_caixas", "circ_tambor", "circ_entulho" }
	k.rng:shuffle(pieces)
	local bays = math.max(1, math.floor(hall.length / 10))
	for bay = 1, bays do
		local at = hall.length * (bay - 0.5) / bays
		local side = hall.sides[(bay + k.room.id) % 2 + 1]
		local kind = pieces[(bay - 1) % #pieces + 1]
		lean(hall, kind, side, at)
		if kind == "circ_tambor" then
			lean(hall, kind, side, at + 2.2)
		end
		if bay % 2 == 0 then
			litter(hall, "circ_poca", at + 2)
		else
			hang(hall, "circ_canos", other(hall, side), at, 0.1)
		end
	end
	-- fundo sem saída: o canto para onde o Acompanhante leva
	for index, side in hall.ends do
		local closed = true
		for _, door in k.doors do
			if door.side == side then
				closed = false
			end
		end
		if closed then
			local x, z = point(hall, if index == 1 then 1.8 else hall.length - 1.8, hall.width / 2)
			k:spot("corner", x, 0, z, (FACING[side] + 180) % 360, nil)
			break
		end
	end
	posters(hall)
end

-- Escada: nada no chão (é rampa). Só luz em cada patamar e a norma na parede de quem desce.
function Circulacao.escada(k: K)
	local room = k.room
	local alongX = room.stairsAxis == "x"
	local length = if alongX then k.W else k.D
	local width = if alongX then k.D else k.W
	local low = math.min(room.floorY, room.floorY2 or room.floorY)
	local high = math.max(room.floorY, room.floorY2 or room.floorY)
	local ceiling = high + k.H - room.floorY
	local rot = if alongX then 0 else 90
	local function at(along: number, across: number): (number, number)
		if alongX then
			return along, across
		end
		return across, along
	end
	local x1, z1 = at(length * 0.22, width / 2)
	local x2, z2 = at(length * 0.8, width / 2)
	k:light("tube", x1, z1, { y = ceiling - 0.15, rot = rot, range = 26 })
	k:light("tube", x2, z2, { y = ceiling - 0.15, rot = rot, range = 30, mode = "flicker", brightness = 1.2 })
	local lowEnd = if (room.floorY2 or room.floorY) < room.floorY then length - 1.6 else 1.6
	local ex, ez = at(lowEnd, 0.25)
	k:light("emergency", ex, ez, {
		y = low - room.floorY + 6.6,
		rot = if alongX then 180 else 270,
		color = EMERGENCY_COLOR,
		circuit = "E",
		brightness = 0.6,
		range = 16,
	})
end

return Circulacao
