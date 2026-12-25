--!strict
--[[
	Results — fecha a conta da expedição: junta o que cada serviço sabe, calcula (Data/Rewards) e paga cada perfil UMA vez.
	Três barreiras contra pagamento em dobro: resultado guardado por exp.id aqui, uid único por objeto no cálculo e
	`profile.processed` no próprio perfil (vale mesmo para quem reconecta ou troca de servidor).
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Documents: any = require(Shared.Content.Documents)
local Net = require(Shared.Net)
local Progress = require(Shared.Config.Progress)
local Types = require(Shared.Types)
local Rewards = require(script.Parent.Parent.Data.Rewards)
local Api = require(script.Parent.Parent.Api)
local S = require(script.Parent.Parent.Services)

local KEPT_RESULTS = 4 -- quantas expedições recentes ficam lembradas

local Results: any = {
	_built = {} :: { [string]: Types.ResultPayload },
	_order = {} :: { string },
	_captured = {} :: { [number]: { [string]: number } }, -- UserId -> criatura -> vezes
}

function Results:start()
	S.Crew.StatusChanged:Connect(function(member: Api.CrewMember, status: string)
		if status ~= "captured" then
			return
		end
		local state = S.Capture:of(member.player)
		if state then
			local kinds = self._captured[member.userId] or {}
			self._captured[member.userId] = kinds
			local kind = state.spec.creature
			kinds[kind] = (kinds[kind] or 0) + 1
		end
	end)
end

function Results:onExpedition(_exp: Api.Expedition)
	table.clear(self._captured)
end

-- ===== coleta =====
local COUNTED_VALUE = 1.5 -- peças retiradas durante o "inventário em curso"

local function haulOf(member: Api.CrewMember): { Rewards.Haul }
	local inventory: any = S.Inventory
	local out = {}
	for _, stack in inventory:extractedItems(member.player) :: { Types.ItemStack } do
		table.insert(
			out,
			{
				uid = stack.uid,
				id = stack.id,
				value = math.floor(inventory:valueOf(stack) * (if (S :: any).Occurrence:is("inventario_vivo") then COUNTED_VALUE else 1)),
			}
		)
	end
	return out
end

-- Só o que tem lugar no acervo: pistas do caso e ordens de serviço morrem com a expedição.
local function archive(clipboard: { [string]: any }): ({ string }, { string })
	local docs, rules = {}, {}
	for _, document in clipboard.documents or {} do
		if Documents[document.id] then
			table.insert(docs, document.id)
		end
	end
	for number, has in clipboard.rules or {} do
		if has then
			table.insert(rules, tostring(number))
		end
	end
	return docs, rules
end

function Results:_input(exp: Api.Expedition): Rewards.Input
	local members = {}
	for _, member in S.Crew:all() do
		local profile = S.Profiles:get(member.player)
		table.insert(
			members,
			{
				userId = member.userId,
				name = member.name,
				status = member.status,
				outcome = member.outcome,
				erased = member.erased,
				stats = member.stats :: any,
				haul = haulOf(member),
				captured = self._captured[member.userId] or {},
				history = if profile then profile.stats else nil,
			} :: Rewards.Member
		)
	end
	local docs, rules = archive(S.Investigation:clipboard())
	return {
		id = exp.id,
		facility = exp.facility,
		duration = exp:elapsed(),
		vacancyPeak = exp.vacancyPeak,
		bonus = (S :: any).Occurrence:bonus(),
		finale = exp.finale,
		secretFound = exp.secretFound or S.Secrets:found(),
		report = S.Investigation:grade(),
		answer = exp.layout.case.answer,
		tasksDone = S.Tasks:doneCount(),
		tasksTotal = #S.Tasks:list(),
		documents = S.Investigation:count(),
		docs = docs,
		rules = rules,
		members = members,
	}
end

-- ===== pagamento =====
local function announce(userId: number, earned: Rewards.Earned)
	local player = Players:GetPlayerByUserId(userId)
	if not player then
		return
	end
	for _, id in earned.trophies do
		Net.fire(player, "Toast", `Troféu: {(Progress.Trophies :: any)[id].name}`, "good")
	end
	for _, id in earned.titles do
		Net.fire(player, "Toast", `Novo título: {(Progress.Titles :: any)[id].name}`, "good")
	end
	if earned.sold > 0 then
		Net.fire(
			player,
			"Toast",
			`Seu depósito está cheio. A Curadoria comprou o excedente por {earned.soldValue} {if earned.soldValue == 1
				then "vale"
				else "vales"}.`,
			"info"
		)
	end
end

function Results:build(exp: Api.Expedition): Types.ResultPayload
	local built = self._built[exp.id]
	if built then
		return built
	end
	local payload, grants = Rewards.compute(self:_input(exp))
	self._built[exp.id] = payload
	table.insert(self._order, exp.id)
	if #self._order > KEPT_RESULTS then
		self._built[table.remove(self._order, 1) :: string] = nil
	end

	for _, entry in payload.crew do
		local userId, grant = entry.userId, grants[entry.userId]
		local personal: any = entry
		personal.earned = { titles = {}, trophies = {} }
		local told = false
		local profiles: any = S.Profiles
		profiles:deliver(userId, function(profile: Types.Profile): any
			local earned = Rewards.apply(profile, grant, os.time())
			if earned and not told then
				told = true
				-- perfil aberto: roda agora, antes de o resultado ser enviado, e a tela já mostra o que foi ganho
				personal.earned = { titles = earned.titles, trophies = earned.trophies }
				task.defer(announce, userId, earned)
			end
			return nil
		end)
	end
	return payload
end

return Results
