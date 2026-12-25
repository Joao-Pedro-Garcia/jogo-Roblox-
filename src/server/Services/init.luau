--!strict
-- Registro de serviços. Main preenche; todos os outros só leem. Ver Api.luau para as assinaturas.
local Api = require(script.Parent.Api)

local Services = {
	-- ordem de init/start e de cada etapa do ciclo de vida
	Order = {
		"Log",
		"Profiles",
		"Guard",
		"World",
		"Session",
		"Interact",
		"Power",
		"Doors",
		"Noise",
		"Vacancy",
		"Crew",
		"Inventory",
		"Equipment",
		"Loot",
		"Radio",
		"Investigation",
		"Tasks",
		"Secrets",
		"Capture",
		"Creatures",
		"Director",
		"Occurrence",
		"Extraction",
		"Results",
		"Base",
	},
}

return (Services :: any) :: Api.Services
