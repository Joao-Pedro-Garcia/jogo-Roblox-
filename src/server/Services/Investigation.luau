--!strict
--[[
	Investigation — papéis do caso, prancheta da equipe e relatório de três lacunas.
	Um papel lido por uma pessoa entra na prancheta de TODAS. O papel fica onde estava: reler não custa nada.
	Nada aqui revela a resposta: `clipboard()` é a única porta de saída para o cliente.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local Exits = require(Shared.Config.Exits)
local TasksConfig = require(Shared.Config.Tasks)
local ItemModels = require(Shared.Models.ItemModels)
local Net = require(Shared.Net)
local Types = require(Shared.Types)
local Common = require(script.Parent.Parent.Expedition.Common)
local Sfx = require(script.Parent.Parent.Sfx)
local S = require(script.Parent.Parent.Services)
local Api = require(script.Parent.Parent.Api)

type Paper = {
	id: string,
	title: string,
	body: string,
	style: string,
	category: string, -- "evidence" | "lore" | "recording" | "photo" | "rule"
	speaks: { string }?,
	kind: string?,
	rule: number?,
}

local SYNC_GAP = 0.25 -- no máximo 4 pranchetas por segundo
local READ_DISTANCE = 8
local PAPER_CATEGORIES = { evidence = true, lore = true, rule = true }
local FIELDS = { who = "QUEM", where = "ONDE", what = "O QUE" }
local MODEL_BY_STYLE: { [string]: string } = {
	form = "doc_form",
	memo = "doc_memo",
	handwritten = "doc_handwritten",
	tape = "doc_tape",
	photo = "doc_photo",
	terminal = "doc_terminal",
}

local Investigation: any = {
	report = {} :: Types.Report,
	_papers = {} :: { [number]: Paper }, -- por placement.id
	_found = {} :: { [string]: Paper },
	_order = {} :: { Paper },
	_rules = {} :: { [string]: boolean },
	_filled = {} :: { [string]: boolean },
	_exp = nil :: Api.Expedition?,
	_syncAt = 0,
	_pending = false,
}

-- Conteúdo narrativo é opcional para a mecânica: se faltar um texto, o papel some do mapa, mas a expedição continua.
local function content(name: string): any
	local folder = Shared:FindFirstChild("Content")
	local module = folder and folder:FindFirstChild(name)
	return if module and module:IsA("ModuleScript") then (require :: any)(module) else nil
end

function Investigation:_resolve(exp: Api.Expedition, placement: Types.Placement): Paper?
	local ref = placement.ref
	local data: any = placement.data or {}
	if placement.category == "rule" then
		local number = tonumber(string.match(ref, "%d+"))
		local rules = content("Rules")
		local rule = rules and number and rules[number]
		if not rule or not number then
			return nil
		end
		local body = rule.text .. (if rule.note and rule.note ~= "" then "\n\n" .. rule.note else "")
		return { id = "rule_" .. number, title = `Norma nº {number}`, body = body, style = "form", category = "rule", rule = number }
	end
	if data.document then
		local document = data.document
		return {
			id = ref,
			title = document.title,
			body = document.body,
			style = document.style or "form",
			category = "evidence",
			kind = "tarefa",
			speaks = {},
		}
	end
	if placement.category == "evidence" then
		for _, evidence in exp.layout.case.evidence do
			if evidence.id == ref then
				return {
					id = ref,
					title = evidence.title,
					body = evidence.body,
					style = evidence.style,
					category = "evidence",
					kind = evidence.kind,
					speaks = evidence.speaks,
				}
			end
		end
		return nil
	end
	local documents = content("Documents")
	local document = documents and documents[ref]
	if not document then
		return nil
	end
	return { id = ref, title = document.title, body = document.body, style = document.style, category = document.category or "lore" }
end

function Investigation:_materialize(exp: Api.Expedition, placement: Types.Placement, paper: Paper, folder: Folder)
	local modelId = if paper.rule then "poster_rule" else MODEL_BY_STYLE[paper.style] or "doc_form"
	local model = ItemModels.build(modelId, exp.world:spotCFrame(placement.spotId))
	model:SetAttribute("PaperId", placement.id)
	model:SetAttribute("Category", placement.category)
	model.Parent = folder
	exp.trove:add(model)
	S.Interact:add(model.PrimaryPart or model, {
		action = if paper.style == "tape" then "OUVIR" else "LER",
		object = paper.title,
		distance = READ_DISTANCE,
		-- papel em prateleira ficaria "atrás" do próprio móvel: a parede é conferida pela sala
		lineOfSight = false,
		can = function(player)
			return Common.sameRoom(exp, player, placement.roomId)
		end,
		run = function(player)
			self:collect(player, placement)
		end,
	})
end

function Investigation:onExpedition(exp: Api.Expedition)
	self._exp = exp
	self.report = {}
	self._papers, self._found, self._order, self._rules, self._filled = {}, {}, {}, {}, {}
	local folder = Instance.new("Folder")
	folder.Name = "Papeis"
	folder.Parent = exp.world.root
	exp.trove:add(folder)
	for _, placement in exp.layout.placements do
		if PAPER_CATEGORIES[placement.category] then
			local paper = self:_resolve(exp, placement)
			if paper then
				self._papers[placement.id] = paper
				self:_materialize(exp, placement, paper, folder)
			else
				S.Log:warn("Investigation", `papel sem conteúdo: {placement.category}/{placement.ref}`)
			end
		end
	end
end

function Investigation:onBegin(_exp: Api.Expedition)
	self:sync()
end

function Investigation:_announce(player: Player, paper: Paper)
	local name = player.DisplayName
	for _, member in S.Crew:all() do
		if member.player ~= player and member.status == "active" and S.Equipment:isOn(member.player, "radio") then
			Common.toast(member.player, `{name} encontrou: {paper.title}`, "info")
		end
	end
end

function Investigation:collect(player: Player, placement: Types.Placement)
	local paper = self._papers[placement.id]
	local exp = self._exp
	if not paper or not exp or exp.over then
		return
	end
	local isNew = self._found[paper.id] == nil
	Sfx.at("papel", exp.world:spotCFrame(placement.spotId).Position, { range = 40 })
	Net.fire(player, "Document", {
		id = paper.id,
		title = paper.title,
		body = paper.body,
		style = paper.style,
		category = paper.category,
		new = isNew,
	})
	if not isNew then
		return
	end
	self._found[paper.id] = paper
	table.insert(self._order, paper)
	if paper.rule then
		self._rules[tostring(paper.rule)] = true
	end
	S.Crew:stat(player, "documents", 1)
	S.Creatures:event("documentRead", { player = player, roomId = placement.roomId })
	self:_announce(player, paper)
	self:sync()
end

local function valid(case: Types.Case, field: string, value: string): boolean
	if field == "who" then
		for _, candidate in case.candidates do
			if candidate.id == value then
				return true
			end
		end
		return false
	end
	return table.find(if field == "where" then case.places else case.entities, value) ~= nil
end

function Investigation:setBlank(player: Player, field: string, value: string): boolean
	local exp = self._exp
	local member = S.Crew:member(player)
	if not exp or exp.over or exp.startedAt == 0 or not member or member.status ~= "active" then
		return false
	end
	if not FIELDS[field] or not valid(exp.layout.case, field, value) then
		return false
	end
	if self.report[field] == value then
		return true
	end
	self.report[field] = value
	Sfx.to(player, "ui_carimbo")
	Common.toastCrew(`{player.DisplayName} preencheu a lacuna {FIELDS[field]}.`, "info", player)
	-- preencher uma lacuna ocupa um vazio: alivia uma vez, esteja certa ou não (não denuncia a resposta)
	if not self._filled[field] then
		self._filled[field] = true
		S.Vacancy:add(Balance.Vacancy.blankCorrect, "blank", player)
	end
	self:sync()
	return true
end

function Investigation:grade(): { who: boolean, where: boolean, what: boolean }
	local exp = self._exp
	local answer: any = if exp then exp.layout.case.answer else {}
	local report = self.report
	return {
		who = report.who ~= nil and report.who == answer.who,
		where = report.where ~= nil and report.where == answer.where,
		what = report.what ~= nil and report.what == answer.what,
	}
end

function Investigation:count(): number
	return #self._order
end

function Investigation:hasRule(number: number): boolean
	return self._rules[tostring(number)] == true
end

-- Algum papel já lido traz este texto? (combinação de fechadura)
function Investigation:knowsText(text: string): boolean
	for _, paper in self._order do
		if string.find(paper.body, text, 1, true) then
			return true
		end
	end
	return false
end

-- Documentos de história que TODOS já têm: o gerador evita repeti-los.
function Investigation:ownedDocs(players: { Player }): { [string]: boolean }
	local owned: { [string]: boolean }? = nil
	for _, player in players do
		local profile = S.Profiles:get(player)
		local docs = if profile then profile.docs else {}
		local shared = {}
		for id in docs do
			if owned == nil or owned[id] then
				shared[id] = true
			end
		end
		owned = shared
	end
	return owned or {}
end

function Investigation:clipboard(): { [string]: any }
	local exp = self._exp
	if not exp then
		return { case = {}, report = {}, evidence = {}, documents = {}, rules = {}, tasks = {}, exits = {} }
	end
	local case = exp.layout.case
	local candidates = {}
	for _, staff in case.candidates do
		table.insert(candidates, {
			id = staff.id,
			name = staff.name,
			role = staff.role,
			badge = staff.badge,
			traits = staff.traits,
			extension = staff.extension,
		})
	end
	local evidence, documents = {}, {}
	for _, paper in self._order do
		if paper.category == "evidence" then
			table.insert(evidence, {
				id = paper.id,
				kind = paper.kind,
				title = paper.title,
				body = paper.body,
				style = paper.style,
				speaks = paper.speaks,
			})
		elseif paper.category ~= "rule" then
			table.insert(documents, { id = paper.id, title = paper.title, style = paper.style, category = paper.category })
		end
	end
	local tasks = {}
	for _, task in S.Tasks:list() do
		local def = TasksConfig[task.id]
		table.insert(tasks, {
			id = task.id,
			name = def.name,
			brief = def.brief,
			coop = def.coop,
			progress = task.progress,
			done = task.done,
		})
	end
	local exits = {}
	for _, exit in S.Extraction:exits() :: { any } do
		local def = Exits[exit.id]
		table.insert(exits, {
			id = exit.id,
			name = def.name,
			brief = def.brief,
			state = exit.state,
			eta = exit.eta,
			official = exit.official,
			known = exit.known == true,
			maxWeight = def.maxWeight,
		})
	end
	return {
		case = { number = case.number, candidates = candidates, places = case.places, entities = case.entities },
		report = { who = self.report.who, where = self.report.where, what = self.report.what },
		evidence = evidence,
		documents = documents,
		rules = table.clone(self._rules),
		tasks = tasks,
		exits = exits,
	}
end

function Investigation:_flush()
	self._pending = false
	self._syncAt = os.clock()
	if not self._exp then
		return
	end
	local board = self:clipboard()
	for _, member in S.Crew:all() do
		if member.status ~= "left" then
			Net.fire(member.player, "Clipboard", board)
		end
	end
end

function Investigation:sync(player: Player?)
	local exp = self._exp
	if not exp then
		return
	end
	if player then
		Net.fire(player, "Clipboard", self:clipboard())
		return
	end
	if self._pending then
		return
	end
	self._pending = true
	-- mesmo sem fila, espera o fim do quadro: várias mudanças juntas viram um envio só
	exp.trove:delay(math.max(0, self._syncAt + SYNC_GAP - os.clock()), function()
		self:_flush()
	end)
end

function Investigation:init()
	Net.on("Report", function(player: Player, field: string, value: string)
		self:setBlank(player, field, value)
	end)
end

function Investigation:onCleanup(_exp: Api.Expedition)
	self._exp = nil
	self._pending = false
	self._syncAt = 0
end

return Investigation
