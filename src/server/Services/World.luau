--!strict
--[[
	World — monta o mapa da expedição e mantém vivos os medidores de Vacância das paredes
	(o ponteiro é um "Mecanismo" com Level; aqui só se publica o valor, o cliente anima).
]]
local Api = require(script.Parent.Parent.Api)
local S = require(script.Parent.Parent.Services)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Types = require(ReplicatedStorage:WaitForChild("Shared").Types)
local WorldFolder = script.Parent.Parent.World
local WorldBuilder = require(WorldFolder.WorldBuilder)

local FULL = 100 -- Vacância máxima
local NEEDLE_STEP = 0.01

local World: any = {
	rate = 1,
	report = nil :: WorldBuilder.Report?, -- números da última montagem (diagnóstico)
	_gauges = {} :: { Model },
	_level = -1,
}

local function builders(): any
	local ok, result = pcall(function()
		return require(WorldFolder.Props) :: any
	end)
	if ok then
		return result
	end
	S.Log:error("World", `construtores de objetos não carregaram: {result}`)
	return {}
end

function World:build(layout: Types.Layout, origin: CFrame): Api.WorldHandle
	local began = os.clock()
	local handle, report = WorldBuilder.build(layout, origin, builders(), function(message)
		S.Log:warn("World", message)
	end)
	self.report = report
	S.Log:info(
		"World",
		string.format(
			"%s: %d peças (%d de estrutura, %d podadas) em %.1f s",
			layout.facility,
			report.parts,
			report.structure,
			report.pruned,
			os.clock() - began
		)
	)
	return handle
end

function World:onExpedition(exp: Api.Expedition)
	self._gauges = {}
	self._level = -1
	for _, spot in exp.layout.spots do
		local model = if spot.kind == "gauge" and spot.propId then exp.world.props[spot.propId] else nil
		if model then
			table.insert(self._gauges, model)
		end
	end
end

function World:tick(_exp: Api.Expedition, _dt: number)
	local level = math.clamp(S.Vacancy.value / FULL, 0, 1)
	if math.abs(level - self._level) < NEEDLE_STEP then
		return
	end
	self._level = level
	for _, model in self._gauges do
		model:SetAttribute("Level", level)
	end
end

function World:onCleanup(_exp: Api.Expedition)
	self._gauges = {}
end

return World
