--!nocheck
--[[
	Desenha plantas em texto para inspeção.
	Uso: lune run tools/sim/plan_ascii.luau <instalacao> <seed> [quantas] [--plan]
	  --plan: só a planta baixa (sem mobiliar), para mexer em Gen/Plan.
	Legenda: cada ladrilho = 2 colunas. Letra = setor; '.' corredor; ':' túnel; '/' escada; '?' secreta; '#' parede maciça.
	Portas: '+' simples, '=' dupla/aberta, '%' portão ou deslizante, '~' escondida, 'X' trancada.
]]
local process = require("@lune/process")
local load = require("./Load")

local Facilities = load.shared("Config/Facilities")
local facilityId = process.args[1] or "barro_preto"
local seed = tonumber(process.args[2]) or 1
local count = tonumber(process.args[3]) or 1
local onlyPlan = table.find(process.args, "--plan") ~= nil

local LETTER = {
	entrada = "E",
	saida = "S",
	laboratorio = "L",
	enfermaria = "F",
	observacao = "O",
	contencao = "C",
	maquinas = "Q",
	subsolo = "U",
	arquivo = "A",
	escritorio = "W",
	administracao = "D",
	manutencao = "M",
}

local function letter(room)
	if room.kind == "corridor" then
		return if room.typeId == "tunel" then ":" else "."
	elseif room.kind == "stairs" then
		return "/"
	elseif room.kind == "secret" then
		return "?"
	end
	return LETTER[room.sector] or "x"
end

local function draw(layout)
	-- tela em cantos: ladrilho (x, z) ocupa 4 colunas x 2 linhas, com as divisas compartilhadas
	local COLS, LINES = 4, 2
	local w, d = layout.width, layout.depth
	local canvas = {}
	for line = 0, d * LINES do
		canvas[line] = table.create(w * COLS + 1, " ")
	end
	local function at(x, z)
		if x < 1 or z < 1 or x > w or z > d then
			return 0
		end
		return layout.grid[(x - 1) * d + z]
	end
	for x = 0, w do
		for z = 0, d do
			local here, right, below = at(x, z), at(x + 1, z), at(x, z + 1)
			if here ~= right and z >= 1 then
				for line = (z - 1) * LINES, z * LINES do
					canvas[line][x * COLS + 1] = "█"
				end
			end
			if here ~= below and x >= 1 then
				for col = (x - 1) * COLS + 1, x * COLS + 1 do
					canvas[z * LINES][col] = if canvas[z * LINES][col] == "█" then "█" else "▄"
				end
			end
			if x >= 1 and z >= 1 then
				local room = layout.rooms[here]
				local mark = if room then letter(room) else " "
				if mark == "." or mark == ":" or mark == "/" or mark == "?" then
					canvas[z * LINES - 1][(x - 1) * COLS + 3] = mark
				end
			end
		end
	end
	for id, room in layout.rooms do
		if room.kind == "room" then
			local text = letter(room) .. ":" .. room.typeId:gsub("^%w-_", ""):sub(1, (room.rect.x1 - room.rect.x0 + 1) * COLS - 4)
			local line = math.floor((room.rect.z0 + room.rect.z1) / 2) * LINES - 1
			local from = (room.rect.x0 - 1) * COLS + 3
			for index = 1, #text do
				canvas[line][from + index - 1] = text:sub(index, index)
			end
			local tag = tostring(id)
			for index = 1, #tag do
				canvas[line + 1][from + index - 1] = tag:sub(index, index)
			end
		end
	end
	local MARK = { open = "=", swing = "+", double = "=", sliding = "%", gate = "%", hidden = "~" }
	for _, door in layout.doors do
		local mark = if door.lock then "X" else MARK[door.kind]
		local half = door.width / 2 / 5
		if door.axis == "x" then
			local line = math.floor(door.z / 5 + 0.5) * LINES
			for col = math.floor((door.x / 5 - half) * COLS + 1.5), math.floor((door.x / 5 + half) * COLS + 0.5) do
				canvas[line][col] = if door.kind == "open" then " " else mark
			end
		else
			local col = math.floor(door.x / 5 + 0.5) * COLS + 1
			for line = math.ceil((door.z / 5 - half) * LINES + 0.01), math.floor((door.z / 5 + half) * LINES - 0.01) do
				canvas[line][col] = if door.kind == "open" then " " else mark
			end
		end
	end
	for line = 0, d * LINES do
		print(table.concat(canvas[line]))
	end
end

for index = seed, seed + count - 1 do
	local layout
	if onlyPlan then
		local reason
		local _request, _result
		layout, _request, _result, reason = load.shared("Gen/Generator").plan(index, facilityId, { players = 4 })
		if not layout then
			print(`seed {index}: planta recusada ({reason})`)
			continue
		end
	else
		layout = load.shared("Gen/Generator").generate(index, facilityId, { players = 4, ownedDocs = {}, finale = false })
	end
	print(`\n=== {Facilities[facilityId].name} · seed {index} · {layout.width}x{layout.depth} ladrilhos · {#layout.rooms} áreas · {#layout.doors} portas · tentativa {layout.attempts} ===`)
	draw(layout)
end
