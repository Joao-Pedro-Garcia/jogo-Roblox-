--!strict
--[[
	Generator — junta as etapas e só devolve mapa aprovado pelo Validate.
	Cada tentativa usa uma semente derivada; a mesma seed com as mesmas opções dá sempre o mesmo Layout.
	  generate(seed, instalação, { players, ownedDocs, finale }) -> Types.Layout
	  navOf(layout) -> Nav (assinatura em Server/Api.luau)
]]
local Shared = script.Parent.Parent
local Facilities = require(Shared.Config.Facilities)
local RoomTypes = require(Shared.Config.RoomTypes)
local Tasks = require(Shared.Config.Tasks)
local Types = require(Shared.Types)
local Rng = require(Shared.Util.Rng)
local Distribute = require(script.Parent.Distribute)
local Furnish = require(script.Parent.Furnish)
local Nav = require(script.Parent.Nav)
local Plan = require(script.Parent.Plan)
local Validate = require(script.Parent.Validate)

local Generator = {}

export type Options = { players: number, ownedDocs: { [string]: boolean }?, finale: boolean? }

local MAX_ATTEMPTS = 40
local MAX_PLAYERS = 6
local FINALE_SECRET = "vao"
local ATTEMPT_STEP = 0x9E3779B1 -- afasta as sementes derivadas umas das outras

-- diagnóstico da última geração (testes e painel de desenvolvedor); não entra no Layout
Generator.report = { attempts = 0, reasons = {} :: { string }, warnings = {} :: { string } }

local navCache: { [Types.Layout]: Nav.Nav } = setmetatable({}, { __mode = "k" }) :: any

-- escolhe o que o prédio precisa abrigar antes de desenhá-lo
local function requestFor(rng: Rng.Rng, facility: Facilities.Facility, finale: boolean): Plan.Request
	local basementRooms = 0
	if rng:chance(facility.basement.chance) then
		basementRooms = rng:int(facility.basement.rooms[1], facility.basement.rooms[2])
	end
	-- as primeiras da lista combinam mais com a instalação
	local weights: { [string]: number } = {}
	for index, id in facility.tasks do
		local possible = true
		for _, role in Tasks[id].roles do -- registros só existem em número suficiente com subsolo
			local key, offers = "task:" .. role.role, 0
			for _, t in RoomTypes :: { [string]: RoomTypes.RoomType } do
				if (t.provides[key] or 0) > 0 then
					offers += if t.sector == "subsolo" then math.min(t.max, basementRooms) else t.max
				end
			end
			if offers < role.count then
				possible = false
			end
		end
		if possible then
			weights[id] = #facility.tasks + 3 - index
		end
	end
	local tasks = {}
	for _ = 1, rng:int(facility.taskCount[1], facility.taskCount[2]) do
		local id = rng:weighted(weights)
		if id then
			table.insert(tasks, id)
			weights[id] = nil
		end
	end
	local secret: string? = nil
	if finale and table.find(facility.secrets, FINALE_SECRET) then
		secret = FINALE_SECRET
	elseif rng:chance(facility.secretChance) then
		secret = rng:pick(facility.secrets)
	end
	local official = rng:pick(facility.exits.official)
	local others = {}
	for _, id in facility.exits.emergency do
		if id ~= official then
			table.insert(others, id)
		end
	end
	return {
		tasks = tasks,
		basementRooms = basementRooms,
		official = official,
		emergency = rng:pick(others),
		secret = secret,
		secretRequired = secret == FINALE_SECRET and finale,
	}
end

-- só a planta baixa, sem móveis nem conteúdo (ferramentas de inspeção)
function Generator.plan(seed: number, facilityId: string, options: Options): (Types.Layout?, Plan.Request, Plan.Result?, string?)
	local facility = Facilities[facilityId]
	if not facility then
		error(`Generator: instalação desconhecida "{facilityId}"`, 2)
	end
	local rng = Rng.new(seed)
	local request = requestFor(rng:fork("programa"), facility, options.finale == true)
	local result, reason = Plan.make(rng:fork("planta"), facility, request)
	if not result then
		return nil, request, nil, reason
	end
	local layout: any = {
		seed = seed,
		facility = facilityId,
		players = math.clamp(math.floor(options.players), 1, MAX_PLAYERS),
		width = result.width,
		depth = result.depth,
		grid = result.grid,
		rooms = result.rooms,
		doors = result.doors,
		props = {},
		spots = {},
		lights = {},
		placements = {},
		tasks = {},
		exits = {
			{ id = request.official, roomId = result.officialRoomId, official = true, data = {} },
			{ id = request.emergency, roomId = result.emergencyRoomId, official = false, data = {} },
		},
		secret = result.secret,
		entranceRoomId = result.entranceRoomId,
		attempts = 1,
	}
	return layout :: Types.Layout, request, result, nil
end

function Generator.generate(seed: number, facilityId: string, options: Options): Types.Layout
	local reasons: { string } = {}
	for attempt = 1, MAX_ATTEMPTS do
		local derived = bit32.band(seed + (attempt - 1) * ATTEMPT_STEP, 0xFFFFFFFF)
		local layout, request, _, reason = Generator.plan(derived, facilityId, options)
		if layout then
			local rng = Rng.new(derived)
			local warnings: { string } = {}
			local furnished, why = Furnish.run(layout, rng:fork("mobilia"), warnings)
			if furnished then
				local nav = Nav.new(layout)
				local placed, trouble = Distribute.run(layout, nav, rng:fork("conteudo"), {
					tasks = request.tasks,
					ownedDocs = options.ownedDocs or {},
					finale = options.finale == true,
				}, warnings)
				if placed then
					local ok, problems = Validate.check(layout, nav)
					if ok then
						layout.seed = seed
						layout.attempts = attempt
						navCache[layout] = nav
						Generator.report = { attempts = attempt, reasons = reasons, warnings = warnings }
						return layout
					end
					reason = "validação: " .. table.concat(problems, "; ")
				else
					reason = trouble
				end
			else
				reason = why
			end
		end
		table.insert(reasons, reason or "motivo desconhecido")
	end
	Generator.report = { attempts = MAX_ATTEMPTS, reasons = reasons, warnings = {} }
	error(`Generator: nenhuma das {MAX_ATTEMPTS} plantas de "{facilityId}" (seed {seed}) passou. Último motivo: {reasons[#reasons]}`, 2)
end

function Generator.navOf(layout: Types.Layout): Nav.Nav
	local nav = navCache[layout]
	if not nav then
		nav = Nav.new(layout)
		navCache[layout] = nav
	end
	nav:warm()
	return nav
end

return Generator
