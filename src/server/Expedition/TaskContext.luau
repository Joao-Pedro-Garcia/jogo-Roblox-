--!strict
--[[
	TaskContext — o que toda tarefa precisa: pontos físicos, participantes, painel, erro e conclusão.
	Cada tarefa (Expedition/Tasks/<id>.luau) devolve `function(ctx) -> Run`.

	PAINÉIS (Net TaskPanel → cliente, Net TaskInput → servidor):
	  TaskPanel { taskId, stepId, ui, data }   ·   ui = "TaskClock" | "TaskConsole" | "TaskInventory"
	    TaskClock      data = { current = "HH:MM", options = { "HH:MM" x4 }, index, total }    resposta: a hora escolhida
	    TaskConsole    data = { min = 87.4, max = 107.9, step = 0.1 }                          resposta: número da frequência
	    TaskInventory  data = { tag, name, checked, total }                                    resposta: "baixa"
	  TaskInput (taskId, stepId, value). O servidor só aceita de quem abriu o painel, está perto e ativo.
	  TaskPanel { taskId, stepId, close = true } fecha o painel (acertou, ou a tarefa acabou).
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local Net = require(Shared.Net)
local Types = require(Shared.Types)
local Common = require(script.Parent.Common)
local S = require(script.Parent.Parent.Services)
local Api = require(script.Parent.Parent.Api)

export type Point = {
	index: number, -- posição em plan.points
	role: string,
	spotId: number,
	roomId: number,
	position: Vector3,
	prop: Model?,
	part: BasePart,
}
export type Run = {
	progress: () -> string,
	tick: ((dt: number) -> ())?,
	input: ((player: Player, stepId: string, value: any) -> ())?,
	stop: (() -> ())?, -- ao concluir
}
export type Context = {
	exp: Api.Expedition,
	plan: Types.TaskPlan,
	points: { Point },
	helpers: { [Player]: boolean },
	done: boolean,
	role: (self: Context, role: string) -> { Point },
	interact: (self: Context, point: Point, spec: Api.InteractSpec) -> Api.InteractHandle,
	open: (self: Context, player: Player, stepId: string, ui: string, data: { [string]: any }, point: Point) -> (),
	close: (self: Context, player: Player, stepId: string) -> (),
	panelPoint: (self: Context, player: Player, stepId: string) -> Point?,
	join: (self: Context, player: Player) -> (),
	mistake: (self: Context, player: Player?, reason: string) -> (),
	changed: (self: Context) -> (),
	complete: (self: Context) -> (),
	_open: { [Player]: { stepId: string, point: Point } },
	_onComplete: () -> (),
}

local Context = {}
Context.__index = Context

function Context.new(exp: Api.Expedition, plan: Types.TaskPlan, onComplete: () -> ()): Context
	local self: any = setmetatable({
		exp = exp,
		plan = plan,
		points = {},
		helpers = {},
		done = false,
		_open = {},
		_onComplete = onComplete,
	}, Context)
	for index, point in plan.points do
		self.points[index] = {
			index = index,
			role = point.role,
			spotId = point.spotId,
			roomId = point.roomId,
			position = exp.world:spotCFrame(point.spotId).Position,
			prop = Common.propOf(exp, point.spotId),
			part = Common.anchor(exp, point.spotId, "Tarefa"),
		}
	end
	return self
end

function Context:role(role: string): { Point }
	local out = {}
	for _, point: Point in self.points do
		if point.role == role then
			table.insert(out, point)
		end
	end
	return out
end

function Context:interact(point: Point, spec: Api.InteractSpec): Api.InteractHandle
	local can = spec.can
	spec.lineOfSight = false -- o móvel taparia o próprio ponto; a parede é conferida pela sala
	spec.can = function(player: Player): (boolean, string?)
		if self.done then
			return false, nil
		end
		local ok, reason = Common.sameRoom(self.exp, player, point.roomId)
		if not ok then
			return false, reason
		end
		if can then
			return can(player)
		end
		return true
	end
	return S.Interact:add(point.part, spec)
end

function Context:open(player: Player, stepId: string, ui: string, data: { [string]: any }, point: Point)
	self._open[player] = { stepId = stepId, point = point }
	Net.fire(player, "TaskPanel", { taskId = self.plan.id, stepId = stepId, ui = ui, data = data })
end

function Context:close(player: Player, stepId: string)
	self._open[player] = nil
	Net.fire(player, "TaskPanel", { taskId = self.plan.id, stepId = stepId, close = true })
end

-- Ponto do painel aberto por esta pessoa, só se ela ainda estiver ali. É o que impede concluir tarefa de longe.
function Context:panelPoint(player: Player, stepId: string): Point?
	local open = self._open[player]
	if not open or open.stepId ~= stepId then
		return nil
	end
	local at = Common.position(player)
	local reach = Balance.Interact.distance + Balance.Interact.tolerance
	if not at or (at - open.point.position).Magnitude > reach then
		return nil
	end
	return open.point
end

function Context:join(player: Player)
	self.helpers[player] = true
end

function Context:mistake(player: Player?, reason: string)
	S.Vacancy:add(Balance.Vacancy.wrongAction, reason, player)
end

function Context:changed()
	S.Investigation:sync()
end

function Context:complete()
	if self.done then
		return
	end
	self.done = true
	for player, open in self._open do
		Net.fire(player, "TaskPanel", { taskId = self.plan.id, stepId = open.stepId, close = true })
	end
	table.clear(self._open)
	self._onComplete()
end

return Context
