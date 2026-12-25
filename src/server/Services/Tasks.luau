--!strict
--[[
	Tasks — tarefas da expedição. A lógica de cada uma mora em Expedition/Tasks/<id>.luau; aqui ficam
	registro, relógio, painéis (protocolo em Expedition/TaskContext.luau), conclusão e crédito de quem ajudou.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local TasksConfig = require(Shared.Config.Tasks)
local Net = require(Shared.Net)
local Signal = require(Shared.Util.Signal)
local Common = require(script.Parent.Parent.Expedition.Common)
local TaskContext = require(script.Parent.Parent.Expedition.TaskContext)
local Sfx = require(script.Parent.Parent.Sfx)
local S = require(script.Parent.Parent.Services)
local Api = require(script.Parent.Parent.Api)

local MODULES: { [string]: (ctx: TaskContext.Context) -> TaskContext.Run } = {
	energia = require(script.Parent.Parent.Expedition.Tasks.energia),
	relogios = require(script.Parent.Parent.Expedition.Tasks.relogios),
	transmissao = require(script.Parent.Parent.Expedition.Tasks.transmissao),
	valvulas = require(script.Parent.Parent.Expedition.Tasks.valvulas),
	amostra = require(script.Parent.Parent.Expedition.Tasks.amostra),
	inventario = require(script.Parent.Parent.Expedition.Tasks.inventario),
}

type Entry = { id: string, ctx: TaskContext.Context, run: TaskContext.Run }

local Tasks: any = {
	Completed = Signal.new(),
	rate = 0.25,
	_entries = {} :: { Entry },
	_byId = {} :: { [string]: Entry },
	_exp = nil :: Api.Expedition?,
}

function Tasks:_finished(entry: Entry)
	local helpers = {}
	for player in entry.ctx.helpers do
		-- quem saiu do jogo no meio não recebe, mas também não segura a tarefa
		if player.Parent == Players then
			table.insert(helpers, player)
			S.Crew:stat(player, "tasks", 1)
		end
	end
	if entry.run.stop then
		entry.run.stop()
	end
	S.Vacancy:add(Balance.Vacancy.taskDone, "task", helpers[1])
	Sfx.all("ui_confirma")
	Common.toastCrew(`Tarefa concluída: {TasksConfig[entry.id].name}.`, "good")
	self.Completed:Fire(entry.id, helpers)
	S.Investigation:sync()
end

function Tasks:onExpedition(exp: Api.Expedition)
	self._exp = exp
	self._entries, self._byId = {}, {}
	for _, plan in exp.layout.tasks do
		local make = MODULES[plan.id]
		if not make then
			S.Log:error("Tasks", `tarefa desconhecida: {plan.id}`)
			continue
		end
		local entry: any = { id = plan.id }
		entry.ctx = TaskContext.new(exp, plan, function()
			self:_finished(entry)
		end)
		local ok, result = pcall(make, entry.ctx)
		if ok then
			entry.run = result
			table.insert(self._entries, entry)
			self._byId[plan.id] = entry
		else
			S.Log:error("Tasks", `não montou {plan.id}: {result}`)
		end
	end
end

function Tasks:tick(_exp: Api.Expedition, dt: number)
	for _, entry: Entry in self._entries do
		if not entry.ctx.done and entry.run.tick then
			entry.run.tick(dt)
		end
	end
end

function Tasks:list(): { { id: string, done: boolean, progress: string } }
	local out = {}
	for _, entry: Entry in self._entries do
		table.insert(out, {
			id = entry.id,
			done = entry.ctx.done,
			progress = if entry.ctx.done then "concluída" else entry.run.progress(),
		})
	end
	return out
end

function Tasks:isDone(id: string): boolean
	local entry = self._byId[id]
	return entry ~= nil and entry.ctx.done
end

function Tasks:doneCount(): number
	local total = 0
	for _, entry: Entry in self._entries do
		if entry.ctx.done then
			total += 1
		end
	end
	return total
end

function Tasks:init()
	Net.on("TaskInput", function(player: Player, taskId: string, stepId: string, value: any)
		local entry: Entry? = self._byId[taskId]
		local exp = self._exp
		if not entry or not exp or exp.over or entry.ctx.done or not entry.run.input or not Common.isActive(player) then
			return
		end
		entry.run.input(player, stepId, value)
	end)
end

function Tasks:playerRemoving(player: Player)
	for _, entry: Entry in self._entries do
		entry.ctx._open[player] = nil
	end
end

function Tasks:onCleanup(_exp: Api.Expedition)
	self._entries, self._byId = {}, {}
	self._exp = nil
end

return Tasks
