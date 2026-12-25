--!strict
--[[
	Preferências do jogador: chaves, limites e textos. O cliente monta a tela a partir daqui; o servidor valida e grava.
	Puro: serve igual nos dois lados e nos testes.
]]
export type Setting = {
	id: string,
	name: string,
	desc: string,
	kind: string, -- "number" | "boolean" | "option"
	default: any,
	min: number?,
	max: number?,
	step: number?,
	options: { { id: string, name: string } }?,
}

local Settings = {}

Settings.Defs = {
	sensitivity = {
		id = "sensitivity",
		name = "Sensibilidade do olhar",
		desc = "Vale para mouse, toque e controle.",
		kind = "number",
		default = 1,
		min = 0.2,
		max = 3,
		step = 0.05,
	},
	fov = {
		id = "fov",
		name = "Campo de visão",
		desc = "Em graus. Mais aberto enxerga mais dos lados.",
		kind = "number",
		default = 72,
		min = 60,
		max = 95,
		step = 1,
	},
	headBob = {
		id = "headBob",
		name = "Balanço da câmera",
		desc = "Diminua se o movimento causar enjoo. Zero desliga.",
		kind = "number",
		default = 1,
		min = 0,
		max = 1,
		step = 0.05,
	},
	volume = {
		id = "volume",
		name = "Volume geral",
		desc = "O som é a sua melhor pista. Prefira fones de ouvido.",
		kind = "number",
		default = 0.8,
		min = 0,
		max = 1,
		step = 0.05,
	},
	captions = {
		id = "captions",
		name = "Legendas de sons",
		desc = "Descreve em texto vozes, passos e ruídos importantes.",
		kind = "boolean",
		default = true,
	},
	reduceFlashes = {
		id = "reduceFlashes",
		name = "Reduzir clarões",
		desc = "Suaviza clarões, luzes piscando e cortes bruscos.",
		kind = "boolean",
		default = false,
	},
	lightScenes = {
		id = "lightScenes",
		name = "Cenas mais leves",
		desc = "Nas mortes, o corpo apenas some, em vez de se partir como louça. Nunca há sangue.",
		kind = "boolean",
		default = false,
	},
	quality = {
		id = "quality",
		name = "Qualidade das luzes",
		desc = "Quantas luzes e sombras ficam ativas ao mesmo tempo. Automática acompanha o aparelho.",
		kind = "option",
		default = "auto",
		options = {
			{ id = "auto", name = "Automática" },
			{ id = "low", name = "Baixa" },
			{ id = "medium", name = "Média" },
			{ id = "high", name = "Alta" },
		},
	},
} :: { [string]: Setting }

-- ordem na tela
Settings.Order = { "sensitivity", "fov", "headBob", "volume", "captions", "reduceFlashes", "lightScenes", "quality" }

-- Devolve o valor aceito (preso aos limites e arredondado ao passo) ou nil se a chave ou o tipo não servem.
function Settings.normalize(key: string, value: any): any
	local def = Settings.Defs[key]
	if not def then
		return nil
	end
	if def.kind == "boolean" then
		return if type(value) == "boolean" then value else nil
	elseif def.kind == "option" then
		if def.options then
			for _, option in def.options do
				if option.id == value then
					return value
				end
			end
		end
		return nil
	end
	if type(value) ~= "number" or value ~= value then
		return nil
	end
	local min, max, step = def.min or 0, def.max or 1, def.step or 0.01
	local clamped = math.clamp(value, min, max)
	local stepped = min + math.round((clamped - min) / step) * step
	-- três casas bastam e evitam gravar 0.7000000000000001
	return math.clamp(math.round(stepped * 1000) / 1000, min, max)
end

function Settings.defaults(): { [string]: any }
	local out = {}
	for key, def in Settings.Defs do
		out[key] = def.default
	end
	return out
end

-- Completa com o padrão o que faltar ou não for válido.
function Settings.fill(stored: any): { [string]: any }
	local out = Settings.defaults()
	if type(stored) == "table" then
		for key in Settings.Defs do
			local value = Settings.normalize(key, stored[key])
			if value ~= nil then
				out[key] = value
			end
		end
	end
	return out
end

return Settings
