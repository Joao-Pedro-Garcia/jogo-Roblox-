--!strict
--[[
	Amostra: a câmara só abre com o pedal pressionado. Vale pisar, segurar, ou deixar peso/calço nele.
	A grade nunca desce com alguém no vão; quem estiver dentro tem sempre o botão interno.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ItemModels = require(Shared.Models.ItemModels)
local Balance = require(Shared.Config.Balance)
local Common = require(script.Parent.Parent.Common)
local TaskContext = require(script.Parent.Parent.TaskContext)
local Sfx = require(script.Parent.Parent.Parent.Sfx)
local S = require(script.Parent.Parent.Parent.Services)
local Api = require(script.Parent.Parent.Parent.Api)

local PEDAL_RADIUS = 2.2
local MIN_WEIGHT = 3
local SAMPLE_TIME = 1.6
local PLACE_TIME = 0.6
local INSIDE_OPEN = 6 -- segundos de folga pelo botão interno

return function(ctx: TaskContext.Context): TaskContext.Run
	local exp = ctx.exp
	local pedal = ctx:role("deadman")[1]
	local sample = ctx:role("sample")[1]
	local artifact: string = ctx.plan.data.artifact
	local holders: { [Player]: boolean } = {}
	local weights: { Instance } = {}
	local wedgeModel: Model? = nil
	local open = false
	local pressed = false
	local overrideUntil = 0
	local take: Api.InteractHandle

	local display: Model? = nil
	do
		local model = ItemModels.build(artifact, exp.world:spotCFrame(sample.spotId))
		model.Parent = exp.world.root
		exp.trove:add(model)
		display = model
	end

	local function someoneInside(): boolean
		local prop = sample.prop
		if not prop then
			return false
		end
		local frame, size = prop:GetBoundingBox()
		return Common.playersInside(function(position)
			local p = frame:PointToObjectSpace(position)
			return math.abs(p.X) < size.X / 2 and math.abs(p.Y) < size.Y / 2 and math.abs(p.Z) < size.Z / 2
		end) ~= nil
	end

	local function onPedal(): boolean
		if wedgeModel then
			return true
		end
		for player in holders do
			if Common.isActive(player) then
				ctx:join(player)
				return true
			end
			holders[player] = nil
		end
		for _, member in S.Crew:active() do
			local at = Common.position(member.player)
			if at and Common.flat(at, pedal.position) <= PEDAL_RADIUS then
				ctx:join(member.player)
				return true
			end
		end
		for index = #weights, 1, -1 do
			local model = weights[index]
			if model.Parent == nil then
				table.remove(weights, index)
			end
		end
		return #weights > 0
	end

	local function update()
		local now = onPedal()
		if now ~= pressed then
			pressed = now
			Common.mechanism(pedal.prop, now)
			Sfx.at("pedal", pedal.position)
			ctx:changed()
		end
		local want = pressed or os.clock() < overrideUntil or (open and someoneInside())
		if want ~= open then
			open = want
			Common.mechanism(sample.prop, open)
			Sfx.at("camara_abrir", sample.position, { speed = if open then 1 else 0.85 })
			S.Noise:emit(sample.position, Balance.Noise.doorOpen, "chamber", nil)
			take:setEnabled(open)
		end
	end

	local function wedge(player: Player): boolean
		if wedgeModel or ctx.done then
			return false
		end
		local model = ItemModels.build("calco", exp.world:spotCFrame(pedal.spotId))
		model.Parent = exp.world.root
		exp.trove:add(model)
		wedgeModel = model
		ctx:join(player)
		Sfx.at("calco", pedal.position)
		update()
		return true
	end

	-- principal: segurar com a mão; secundária: deixar algo no lugar de si
	ctx:interact(pedal, {
		action = "SEGURAR",
		object = "Pedal de segurança",
		holding = function(player, isHolding)
			holders[player] = if isHolding then true else nil
			update()
		end,
		run = function() end,
	})
	ctx:interact(pedal, {
		action = "PRENDER",
		object = "Pedal, com peso ou calço",
		secondary = true,
		hold = PLACE_TIME,
		can = function(player)
			local hand = S.Inventory:hand(player)
			if not hand then
				return false, "As mãos estão vazias. O pedal quer peso."
			end
			if hand.id ~= "calco" and Common.weightOf(hand.id) < MIN_WEIGHT then
				return false, "Leve demais. O pedal volta."
			end
			return wedgeModel == nil, "O pedal já está preso."
		end,
		run = function(player)
			local hand = S.Inventory:hand(player)
			if not hand then
				return
			end
			if hand.id == "calco" then
				if S.Inventory:useCharge(player, hand.uid, 1) then
					wedge(player)
				end
				return
			end
			local stack = S.Inventory:remove(player, hand.uid)
			if stack then
				table.insert(weights, S.Loot:dropAt(stack, pedal.position, player))
				ctx:join(player)
				update()
			end
		end,
	})
	Common.registerTarget(pedal.prop or pedal.part, {
		calco = function(player)
			return Common.near(player, pedal.position) and wedge(player)
		end,
	})

	take = ctx:interact(sample, {
		action = "RECOLHER",
		object = "Amostra",
		hold = SAMPLE_TIME,
		enabled = false,
		run = function(player)
			if not open or ctx.done then
				return
			end
			local stack = S.Inventory:newStack(artifact)
			stack.room = sample.roomId
			local ok = S.Inventory:give(player, stack)
			if not ok then
				local at = Common.position(player)
				S.Loot:dropAt(stack, at or sample.position, player)
				Common.toast(player, "Sem espaço: a amostra ficou no chão.", "info")
			end
			if display then
				display:Destroy()
			end
			ctx:join(player)
			S.Vacancy:add(Balance.Vacancy.perArtifact, "sample", player)
			S.Creatures:event("itemTaken", { roomId = sample.roomId, player = player, stack = stack })
			take:setEnabled(false)
			ctx:complete()
		end,
	})

	local prop = sample.prop
	local inner = prop and prop:FindFirstChild("BotaoInterno", true)
	if inner and inner:IsA("BasePart") then
		exp.trove:add(S.Interact:add(inner, {
			action = "ABRIR",
			object = "Saída de emergência",
			distance = 6,
			lineOfSight = false,
			run = function()
				overrideUntil = os.clock() + INSIDE_OPEN
				update()
			end,
		}) :: any)
	end

	return {
		progress = function()
			return if open then "câmara aberta" else "câmara fechada"
		end,
		tick = update,
		-- a câmara fica aberta depois da coleta: ninguém pode ser trancado lá
		stop = function()
			Common.mechanism(sample.prop, true)
		end,
	}
end
