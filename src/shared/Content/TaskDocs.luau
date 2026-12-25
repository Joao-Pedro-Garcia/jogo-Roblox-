--!strict
--[[
	Papéis que resolvem tarefas: ordem de serviço (válvulas), relação de patrimônio (inventário) e a hora certa (relógios).
	Regra: quem achou o papel consegue ditá-lo pelo rádio em uma frase. A cor da história vem depois da informação.
]]
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Types = require(Shared.Types)
local Rng = require(Shared.Util.Rng)

export type TaskDoc = { title: string, body: string, style: string }

local ORDINALS = { "PRIMEIRO", "SEGUNDO", "TERCEIRO", "QUARTO", "QUINTO", "SEXTO" }

local function valves(plan: Types.TaskPlan, rng: Rng.Rng): TaskDoc
	local lines = {}
	for index, color in plan.data.order :: { string } do
		table.insert(lines, (ORDINALS[index] or tostring(index)) .. " — registro " .. color:upper())
	end
	local reason = rng:pick({
		"Água na galeria até o joelho. O pessoal da limpeza reclama que ela está parada demais.",
		"Infiltração na galeria. A mancha voltou no mesmo lugar, com o mesmo contorno, depois de três pinturas.",
		"Cano assobiando de madrugada. Não é ar: o senhor do turno anterior reconheceu a música.",
	})
	local warning = rng:pick({
		"Fora de ordem, a pressão volta pelo caminho errado e o prédio inteiro sente. Errou: feche tudo e recomece.",
		"Abrir fora de ordem faz bater a tubulação. Bate no prédio todo, e o prédio todo escuta.",
		"Respeitar a sequência. Da última vez que inverteram, a água subiu trazendo um sapato que não era de ninguém.",
	})
	return {
		title = "Ordem de serviço nº " .. rng:int(112, 988),
		body = "MANUTENÇÃO — DRENAGEM DA GALERIA\n\n"
			.. reason
			.. "\n\nAbrir os registros nesta ordem:\n"
			.. table.concat(lines, "\n")
			.. "\n\n"
			.. warning
			.. "\n\nExecutado por: ________",
		style = "form",
	}
end

-- As quatro etiquetas certas constam, embaralhadas entre bens que já não existem; a errada não aparece em lugar nenhum.
local RETIRED = {
	"Cadeira giratória (baixada em 1974)",
	"Cortina de linho (baixada em 1969)",
	"Piano de armário (baixado em 1971)",
	"Filtro de barro (baixado em 1976)",
	"Cabideiro de seis ganchos (baixado em 1977)",
}

local function inventory(plan: Types.TaskPlan, rng: Rng.Rng): TaskDoc
	local items = plan.data.items :: { { tag: string, name: string } }
	local taken: { [string]: boolean } = {}
	for _, item in items do
		taken[item.tag] = true
	end
	local rows = {}
	for index, item in items do
		if index ~= plan.data.wrong then
			table.insert(rows, { tag = item.tag, name = item.name })
		end
	end
	-- a etiqueta do bem baixado segue o formato das outras e nunca coincide com uma delas
	local sample = items[1].tag
	local prefix, digits = sample:match("^(.-)(%d+)$")
	if prefix and digits then
		for _, name in rng:shuffle(table.clone(RETIRED)) do
			if #rows >= #items + 1 then
				break
			end
			local tag
			repeat
				tag = prefix .. string.format("%0" .. #digits .. "d", rng:int(1, 10 ^ #digits - 1))
			until not taken[tag]
			taken[tag] = true
			table.insert(rows, { tag = tag, name = name })
		end
	end
	table.sort(rows, function(a, b)
		return a.tag < b.tag
	end)
	local lines = {}
	for _, row in rows do
		table.insert(lines, row.tag .. " — " .. row.name)
	end
	return {
		title = "Relação de patrimônio",
		body = "BENS DESTE PAVIMENTO\n\n"
			.. table.concat(lines, "\n")
			.. "\n\nO que não consta nesta relação não é nosso. "
			.. rng:pick({
				"Achando etiqueta que não conste, dar baixa nela, sem sentar, sem abrir e sem agradecer.",
				"Etiqueta fora da lista: dar baixa imediatamente. Não adianta procurar a nota fiscal.",
				"Se um objeto não constar, dar baixa. Se ele constar amanhã, dar baixa de novo.",
			})
			.. "\n\nConferido por: C. Amparo",
		style = "form",
	}
end

local function clocks(plan: Types.TaskPlan, rng: Rng.Rng, case: Types.Case): TaskDoc
	local hour = tostring(plan.data.target or case.time)
	local texts = {
		"Os três relógios pararam na mesma hora, e cada um diz uma diferente.\n\nA hora certa é "
			.. hour
			.. ". Eu estava olhando para o pulso.\n\nAcertem todos para "
			.. hour
			.. " e o prédio para de perguntar.",
		"Para quem vier depois de mim:\n\nAcertar os três relógios em "
			.. hour
			.. ". Nem um minuto antes.\n\nEnquanto um deles mentir, aquela hora continua acontecendo no corredor.",
		"Já dei corda, já troquei a mola, já pedi com educação. Eles só querem ser postos em "
			.. hour
			.. ", os três.\n\nFoi quando a pessoa faltou. Deixem o relógio dizer isso, e ele volta a andar.",
	}
	return { title = "A hora certa", body = rng:pick(texts), style = "handwritten" }
end

local TaskDocs = {}

-- nil para tarefas que se resolvem sem papel
function TaskDocs.make(taskId: string, plan: Types.TaskPlan, rng: Rng.Rng, case: Types.Case): TaskDoc?
	if taskId == "valvulas" then
		return valves(plan, rng)
	elseif taskId == "inventario" then
		return inventory(plan, rng)
	elseif taskId == "relogios" then
		return clocks(plan, rng, case)
	end
	return nil
end

return TaskDocs
