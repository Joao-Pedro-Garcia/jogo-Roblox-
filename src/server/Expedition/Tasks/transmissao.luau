--!strict
-- Transmissão: o medidor mostra a frequência, o console sintoniza. Ela muda, e o medidor fica longe do console.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local Creatures = require(Shared.Config.Creatures)
local Sectors = require(Shared.Config.Sectors)
local Common = require(script.Parent.Parent.Common)
local TaskContext = require(script.Parent.Parent.TaskContext)
local Sfx = require(script.Parent.Parent.Parent.Sfx)
local S = require(script.Parent.Parent.Parent.Services)

local MIN_TENTHS, MAX_TENTHS = 874, 1079 -- 87,4 a 107,9 MHz, em décimos para comparar sem erro de arredondamento
local SOLO_PERIOD = 1.6 -- sozinho, a frequência dura mais: é preciso ir do medidor ao console
local GRACE = 3 -- a frequência anterior ainda vale por um instante (quem ditou não tem culpa)
local TRY_GAP = 1.2 -- entre tentativas, para o dial não virar força bruta

local function format(tenths: number): string
	return `{tenths // 10}.{tenths % 10}`
end

-- Uma verdade pequena sobre uma lacuna que a equipe ainda não acertou. Elimina, nunca aponta.
local function hint(ctx: TaskContext.Context): string
	local case = ctx.exp.layout.case
	local grade = S.Investigation:grade()
	local options: { string } = {}
	if not grade.who then
		for _, staff in case.candidates do
			if staff.id ~= case.answer.who then
				table.insert(options, `{staff.name}, crachá {staff.badge}, bateu o ponto de saída. Não é quem falta.`)
			end
		end
	end
	if not grade.where then
		for _, place in case.places do
			if place ~= case.answer.where then
				table.insert(options, `Setor {Sectors[place].name}: conferido e lacrado antes do ocorrido. Ninguém estava lá.`)
			end
		end
	end
	if not grade.what then
		for _, entity in case.entities do
			if entity ~= case.answer.what then
				table.insert(options, `Naquela noite não faltou {Creatures[entity].fills}. O que veio, veio por outra falta.`)
			end
		end
	end
	if #options == 0 then
		return "O relatório de vocês confere com o nosso."
	end
	return ctx.exp.rng:pick(options)
end

return function(ctx: TaskContext.Context): TaskContext.Run
	local rng = ctx.exp.rng:fork("transmissao")
	local base: number = ctx.plan.data.period or 45
	local console = ctx:role("console")[1]
	local meter = ctx:role("meter")[1]
	local frequency = rng:int(MIN_TENTHS, MAX_TENTHS)
	local previous = -1
	local changedAt = os.clock()
	local lastTry: { [Player]: number } = {}

	local function show()
		Common.setLabel(meter.prop, "Leitura", format(frequency))
	end
	show()
	Common.setLabel(console.prop, "Leitura", "---.-")

	ctx:interact(console, {
		action = "SINTONIZAR",
		object = "Console de transmissão",
		run = function(player)
			ctx:open(player, "console", "TaskConsole", { min = MIN_TENTHS / 10, max = MAX_TENTHS / 10, step = 0.1 }, console)
		end,
	})
	ctx:interact(meter, {
		action = "LER",
		object = "Medidor de linha",
		run = function(player)
			ctx:join(player)
			Common.toast(
				player,
				`O ponteiro marca {string.gsub(format(frequency), "%.", ",")}. Não vai ficar aí por muito tempo.`,
				"info"
			)
		end,
	})

	return {
		progress = function()
			return "sem sinal"
		end,
		tick = function()
			local period = if #S.Crew:active() <= 1 then base * SOLO_PERIOD else base
			if os.clock() - changedAt >= period then
				previous = frequency
				changedAt = os.clock()
				repeat
					frequency = rng:int(MIN_TENTHS, MAX_TENTHS)
				until frequency ~= previous
				show()
				Sfx.at("vacuometro_tique", meter.position, { range = 40 })
			end
		end,
		input = function(player, stepId, value)
			if not ctx:panelPoint(player, stepId) then
				return
			end
			local number = tonumber(value)
			if not number or os.clock() - (lastTry[player] or -TRY_GAP) < TRY_GAP then
				return
			end
			lastTry[player] = os.clock()
			local tenths = math.round(number * 10)
			if tenths < MIN_TENTHS or tenths > MAX_TENTHS then
				return
			end
			Sfx.at("console_sintonia", console.position)
			S.Noise:emit(console.position, Balance.Noise.radio, "console", player)
			Common.setLabel(console.prop, "Leitura", format(tenths))
			if tenths == frequency or (tenths == previous and os.clock() - changedAt <= GRACE) then
				ctx:join(player)
				Common.mechanism(console.prop, true)
				Sfx.at("transmissao_ok", console.position)
				S.Radio:curator("Sinal recebido. " .. hint(ctx), 1.5)
				ctx:complete()
			else
				Common.toast(player, "Só estática. A frequência é outra.", "bad")
			end
		end,
	}
end
