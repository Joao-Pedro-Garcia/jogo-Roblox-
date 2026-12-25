--!strict
--[[
	Furnish — chama o kit de cada sala e confere na hora se ela ficou usável: pontos prometidos e portas ligadas entre si.
	Sala ruim é refeita com outra semente; na última tentativa os pontos que faltam ganham um apoio simples.
]]
local Shared = script.Parent.Parent
local Balance = require(Shared.Config.Balance)
local Facilities = require(Shared.Config.Facilities)
local RoomTypes = require(Shared.Config.RoomTypes)
local Types = require(Shared.Types)
local Rng = require(Shared.Util.Rng)
local Kit = require(script.Parent.Kit)
local PropDefs: any = require(script.Parent.PropDefs)
local Nav = require(script.Parent.Nav)

local Furnish = {}
local TRIES = 8
local EMPTY = 0.13 -- fração do piso com móveis; abaixo disto a sala parece esquecida pelo cenógrafo
-- apoio improvisado para cada tipo de ponto (o que a sala deveria ter tido)
local STAND: { [string]: string } =
	{ paper = "caixa_papelao", loot = "caixa_papelao", supply = "caixa_papelao", artifact = "pedestal_peca" }

local function kitOf(typeId: string): (k: Kit.Kit) -> ()
	local file, name = RoomTypes[typeId].kit:match("^(%w+)%.(%w+)$")
	return (require :: any)((script.Parent.Kits :: any)[file])[name]
end

local function truncate(list: { any }, size: number)
	for index = #list, size + 1, -1 do
		list[index] = nil
	end
end

local function density(layout: Types.Layout, room: Types.Room, firstProp: number): number
	local used = 0
	for index = firstProp, #layout.props do
		local prop = layout.props[index]
		local def = PropDefs[prop.kind]
		if def.solid and prop.y - room.floorY < 6 then
			used += def.w * def.d
		end
	end
	local rect = room.rect
	return used / ((rect.x1 - rect.x0 + 1) * (rect.z1 - rect.z0 + 1) * Balance.TILE ^ 2)
end

-- As portas da sala se alcançam umas às outras?
local function linked(layout: Types.Layout, room: Types.Room, firstProp: number): boolean
	local props = table.move(layout.props, firstProp, #layout.props, 1, {})
	local mask = Nav.maskOf(layout, room, props)
	local start = Nav.doorCells(mask, layout.doors[room.doors[1]])
	if #start == 0 then
		return false
	end
	local seen = Nav.flood(mask, start)
	for _, id in room.doors do
		local ok = false
		for _, index in Nav.doorCells(mask, layout.doors[id]) do
			ok = ok or seen[index] == true
		end
		if not ok then
			return false
		end
	end
	-- pontos ao alcance da mão a partir do chão que se alcança
	for index = #layout.spots, 1, -1 do
		local spot = layout.spots[index]
		if spot.roomId ~= room.id then
			break
		end
		if spot.kind ~= "vantage" and spot.kind ~= "poster" and spot.kind ~= "gauge" and spot.kind ~= "ambush" then
			local reach = if spot.kind == "corner" or spot.kind == "bigloot" or spot.kind == "spawn" then 2.6 else 6.5
			local near = false
			for cell in seen do
				local x, z = Nav.cellCenter(mask, cell)
				if (x - spot.x) ^ 2 + (z - spot.z) ^ 2 <= reach * reach then
					near = true
					break
				end
			end
			if not near then
				return false
			end
		end
	end
	return true
end

local function missing(k: Kit.Kit, provides: { [string]: number }): { [string]: number }
	local out = {}
	for need, amount in provides do
		local lack = amount - k:count(need)
		if lack > 0 then
			out[need] = lack
		end
	end
	return out
end

local function patch(k: Kit.Kit, lacks: { [string]: number }, warnings: { string }): boolean
	for need, lack in lacks do
		for _ = 1, lack do
			local done = false
			for _ = 1, 40 do
				local x, z = k.rng:range(2, k.W - 2), k.rng:range(2, k.D - 2)
				if STAND[need] then
					local stand = k:place(STAND[need], x, z, k.rng:pick({ 0, 90, 180, 270 }), { gap = 2.6 })
					if stand then
						k:spotOn(stand, need, 0, 0)
						done = true
					end
				elseif need == "corner" or need == "bigloot" or need == "vantage" or need == "ambush" then
					if k:free(x, z, 2.6, 2.6, 0.2) then
						k:spot(need, x, 0, z, 0)
						done = true
					end
				elseif need == "hide" or need == "cabinet" then
					local prop =
						k:wall(if need == "hide" then "armario_aco" else "arquivo_aco", k.rng:pick({ "n", "s", "w", "e" }), k.rng:next())
					if prop then
						k:spotOn(prop, need, 0, if need == "hide" then 0 else -2, { dy = 0 })
						done = true
					end
				elseif need == "poster" or need == "gauge" then
					local frame = k:hang(
						if need == "poster" then "moldura_norma" else "medidor_vacancia",
						k.rng:pick({ "n", "s", "w", "e" }),
						k.rng:next(),
						3.4
					)
					if frame then
						k:spotOn(frame, need, 0, -0.1, { dy = 1.6 })
						done = true
					end
				end
				if done then
					break
				end
			end
			if not done then
				return false
			end
			table.insert(warnings, `{k.room.typeId}: ponto "{need}" improvisado`)
		end
	end
	return true
end

function Furnish.run(layout: Types.Layout, rng: Rng.Rng, warnings: { string }): (boolean, string?)
	local facility = Facilities[layout.facility]
	for id, room in layout.rooms do
		local build = kitOf(room.typeId)
		local provides = RoomTypes[room.typeId].provides
		local props, spots, lights = #layout.props, #layout.spots, #layout.lights
		local good, why = false, ""
		for attempt = 1, TRIES do
			truncate(layout.props, props)
			truncate(layout.spots, spots)
			truncate(layout.lights, lights)
			local k = Kit.new(layout, room, facility, rng:fork(`sala{id}.{attempt}`))
			build(k)
			local lacks = missing(k, provides)
			if next(lacks) and (attempt < TRIES or not patch(k, lacks, warnings)) then
				local names = {}
				for need in lacks do
					table.insert(names, need)
				end
				table.sort(names)
				why = "falta " .. table.concat(names, ",")
			elseif #room.doors > 0 and not linked(layout, room, props + 1) then
				why = "passagem bloqueada"
			elseif room.kind == "room" and room.sector ~= "saida" and attempt < TRIES and density(layout, room, props + 1) < EMPTY then
				why = "sala vazia demais"
			else
				good = true
				break
			end
		end
		if not good then
			return false, `{room.typeId}: {why}`
		end
	end
	return true, nil
end

return Furnish
