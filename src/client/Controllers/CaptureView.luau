--!strict
--[[
	CaptureView — toca a cena de captura no tempo do servidor. A mesma linha do tempo roda em todos os clientes a partir de `t0`:
	a vítima vê em primeira pessoa; quem está perto vê o corpo dela (Creatures/Victim) e a criatura no lugar de verdade.
	A cena em si está em Creatures/Captures/<Criatura>; aqui ficam relógio, câmera, corpo, cortina, som abafado e limpeza.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Creatures = require(Shared.Config.Creatures)
local Net = require(Shared.Net)
local Progress = require(Shared.Config.Progress)
local Struggle = require(Shared.Config.Struggle)
local Trove = require(Shared.Util.Trove)
local Client = script.Parent.Parent
local C = require(Client.Registry)
local Glance = require(Client.Senses.Glance)
local Screen = require(Client.Senses.Screen)
local Victim = require(Client.Creatures.Victim)
local Shell = require(Client.Creatures.Shell)
local Veil = require(Client.Creatures.Veil)
local Balance = require(Shared.Config.Balance)

local player = Players.LocalPlayer
local WITNESS = 150 -- studs: além disso o corpo não é encenado (e passa a ser quando alguém se aproxima)
local FELT = 90 -- até onde a captura mexe com a visão de quem está perto
local REMAINS = 6 -- corpos desfeitos que ficam no mapa; o mais velho some
local LATE = 1.2 -- acontecimentos mais velhos que isto não tocam (quem entrou no meio)
local FILES = {
	surdina = "Surdina",
	plantonista = "Plantonista",
	observado = "Observado",
	arquivista = "Arquivista",
	acompanhante = "Acompanhante",
	inquilino = "Inquilino",
}

local CaptureView: any = { _runs = {} :: { [number]: any } }

function CaptureView:active(): boolean
	return next(self._runs) ~= nil
end
function CaptureView:victim(): boolean
	return self._runs[player.UserId] ~= nil
end
-- sou eu quem está com esta criatura?
function CaptureView:victimOf(creatureId: string): boolean
	local run = self._runs[player.UserId]
	return run ~= nil and run.event.creatureId == creatureId
end
function CaptureView:list(): { any }
	local out = {}
	for userId, run in self._runs do
		if run.phase == "hold" then
			table.insert(out, {
				userId = userId,
				kind = run.event.kind,
				position = self:_whereabouts(run),
				left = math.max(0, (run.event.left or 0) - run.t),
				solo = run.event.solo == true,
				t = run.t,
				last = run.pulled or -10,
				batch = run.batch or 0,
			})
		end
	end
	return out
end

-- onde a pessoa está AGORA: levada, ela anda com a criatura, e o evento só diz de onde saiu
function CaptureView:_whereabouts(run: any): Vector3
	local ctx = run.ctx
	if run.phase == "hold" and ctx.data.route and not ctx.data.arrived and ctx.creatureAlive() then
		return ctx.creature().Position
	end
	return ctx.base.Position
end

local function resetAllowed(allowed: boolean)
	pcall(function()
		game:GetService("StarterGui"):SetCore("ResetButtonCallback", allowed)
	end)
end

local function keepFolder(): Instance
	local map = Workspace:FindFirstChild("Expedicao") or Workspace
	local folder = map:FindFirstChild("MarcasDeCaptura")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "MarcasDeCaptura"
		folder.Parent = map
	end
	return folder :: Instance
end

function CaptureView:_begin(event: any): any
	local victim = Players:GetPlayerByUserId(event.victim)
	local me = event.victim == player.UserId
	local trove = Trove.new()
	local props = Instance.new("Folder")
	props.Name = "CenaDeCaptura"
	props.Parent = Workspace
	trove:add(props)
	local uniform = victim and victim:GetAttribute("Uniform")
	local cosmetic = Progress.Cosmetics[if type(uniform) == "string" then uniform else "uni_padrao"] or Progress.Cosmetics.uni_padrao
	local run: any = { event = event, me = me, trove = trove, phase = "", t = 0, fired = {}, look = Vector2.zero, muffled = 0 }
	local ctx: any = {
		frame = event.cframe,
		base = event.cframe,
		data = event.data or {},
		duration = event.duration,
		me = me,
		props = props,
		keep = keepFolder(),
		mem = {},
		cloth = cosmetic.color,
		shell = Balance.Dismantle and C.State.settings.lightScenes ~= true, -- o corpo se desfaz em peças ocas
	}
	function ctx.creatureAlive(): boolean
		return C.CreatureView:frame(event.creatureId) ~= nil
	end
	function ctx.creature(): CFrame
		local frame = C.CreatureView:frame(event.creatureId)
		if frame then
			ctx.mem.lastCreature = frame
		end
		return frame or ctx.mem.lastCreature or ctx.frame * CFrame.new(0, 0, -5) * CFrame.Angles(0, math.pi, 0)
	end
	function ctx.joint(name: string): CFrame
		local rig = C.CreatureView:rig(event.creatureId)
		return if rig then rig:joint(name) else ctx.creature() * CFrame.new(0, Creatures[event.kind].height * 0.75, 0)
	end
	function ctx.shake(amount: number, seconds: number)
		local camera = Workspace.CurrentCamera
		local distance = if me then 0 else (camera.CFrame.Position - ctx.base.Position).Magnitude
		local near = math.clamp(1 - distance / 60, 0, 1)
		C.CameraFx:shake(amount * (if me then 1 else 0.5 * near), seconds)
	end
	function ctx.muffle(amount: number, seconds: number)
		run.muffleGoal, run.muffleRate = amount, 1 / math.max(seconds, 0.05)
	end
	function ctx.flash()
		if me and C.State.settings.reduceFlashes ~= true then
			Screen.flash(1, 0.9)
		elseif me then
			C.UI:fade(0.6, 0.15)
			task.delay(0.3, function()
				C.UI:fade(0, 0.5)
			end)
		end
	end
	-- cortina só para a vítima
	function ctx.fade(target: number, seconds: number)
		if me then
			run.curtain = target > 0
			C.UI:fade(target, seconds)
		end
	end
	function ctx.grade(drain: number, contrast: number)
		if me then
			Screen.set("captura", { saturation = -drain, contrast = contrast, vignette = 0.35 * drain } :: any)
		end
	end
	run.ctx = ctx
	run.scene = (require :: any)(Client.Creatures.Captures[FILES[event.kind]])
	run.trove:add(function()
		if ctx.victim then
			local remains = run.phase == "death" and ctx.victim.pieces ~= nil
			for _, piece in ctx.victim.pieces or {} do
				if piece.hold and run.event.kind == "acompanhante" then
					piece:release(0, ctx.base.Position.Y, 0.8)
				end
				piece:step(math.huge)
			end
			ctx.victim:destroy(run.leaveBody)
			if (run.leaveBody or remains) and ctx.victim.model.Parent then
				ctx.victim.model.Parent = ctx.keep
				if remains then
					ctx.victim.model.Name = "Casca"
					local old = {}
					for _, item in ctx.keep:GetChildren() do
						if item.Name == "Casca" then
							table.insert(old, item)
						end
					end
					for index = 1, #old - REMAINS do
						old[index]:Destroy()
					end
				end
			elseif not remains and not run.leaveBody then
				ctx.victim.model:Destroy()
			end
			ctx.victim = nil
		end
		C.Audio:muffle("captura" .. event.victim, 0)
		if me then
			Screen.set("captura", nil)
			C.Movement:lock("captura", false)
			C.Viewmodel:setHidden("captura", false)
			if C.CameraFx:active() then
				C.CameraFx:cinematic(nil, 0.35)
			end
			if run.curtain then
				C.UI:fade(0, 1.2)
			end
			resetAllowed(true)
		end
		if victim then
			if run.phase == "death" then
				Veil.farewell(victim)
			else
				Veil.release(victim)
			end
		end
	end)
	run.player = victim
	self._runs[event.victim] = run
	self:_embody(run)
	if me then
		C.UI:close()
		C.Movement:lock("captura", true)
		C.Viewmodel:setHidden("captura", true)
		self:_film(run)
		resetAllowed(false)
	else
		local near = 1 - (Workspace.CurrentCamera.CFrame.Position - ctx.base.Position).Magnitude / FELT
		if near > 0 then
			C.Perception:distort(0.35 * math.min(1, near * 2))
		end
	end
	return run
end

function CaptureView:_film(run: any)
	C.CameraFx:cinematic(function(_t: number, dt: number): CFrame
		return self:_eye(run, dt)
	end, 0.28)
end

-- Garante que a cópia existe e é do corpo atual. O corpo pode chegar depois (streaming, reforço) ou ser trocado no meio (queda).
function CaptureView:_embody(run: any)
	local ctx, who = run.ctx, run.player
	if not who or (ctx.victim and ctx.victim.pieces) then
		return
	end
	local character = who.Character
	if character == run.character then
		return
	end
	local far = not run.me and (Workspace.CurrentCamera.CFrame.Position - self:_whereabouts(run)).Magnitude > WITNESS
	if not character or far or not character:FindFirstChild("HumanoidRootPart") or not character:FindFirstChild("Head") then
		return
	end
	if ctx.victim then
		ctx.victim:destroy()
	end
	ctx.victim = Victim.new(character, ctx.props)
	local first = run.character == nil
	run.character, run.faded = character, nil
	Veil.hide(who)
	if run.me and not first then
		self:_film(run) -- o corpo novo devolveu a câmera ao jogo: retoma a cena
	end
end

function CaptureView:_eye(run: any, dt: number): CFrame
	local part = run.part
	local frame = if part and part.eye then part.eye(run.ctx, run.t) else run.eye or run.ctx.base * CFrame.new(0, 4.9, 0)
	run.eye = frame
	-- presa, mas ainda dona dos olhos: o olhar cede alguns graus e volta
	local limit = part and part.look
	if limit then
		local look = run.look - Glance.read(dt, C.State.settings.sensitivity) * 0.6
		look = Vector2.new(math.clamp(look.X, -limit[1], limit[1]), math.clamp(look.Y, -limit[2], limit[2]))
		run.look = look:Lerp(Vector2.zero, 1 - math.exp(-0.9 * dt))
		frame *= CFrame.Angles(0, math.rad(run.look.X), 0) * CFrame.Angles(math.rad(run.look.Y), 0, 0)
	end
	return frame
end

function CaptureView:_event(event: any)
	if type(event) ~= "table" or not Creatures[event.kind] then
		return
	end
	local run = self._runs[event.victim]
	if not run then
		if event.phase == "rescue" then
			return
		end
		run = self:_begin(event)
	end
	local ctx = run.ctx
	run.event, run.phase = event, event.phase
	ctx.base = event.cframe
	ctx.duration = event.duration
	if event.phase == "hold" and event.data then
		ctx.data = event.data
	elseif event.data then
		for key, value in event.data do
			ctx.data[key] = value
		end
	end
	ctx.mem.from, ctx.mem.eye = run.bodyRoot, run.eye
	run.part = run.scene[event.phase]
	run.t0, run.t = event.t0, 0
	run.fired, run.broken = {}, {}
	run.leaveBody = event.phase == "death" and run.part.keepBody == true
	if event.phase == "rescue" and run.me then
		run.curtain = false
		C.UI:fade(0, 0.2)
	end
end

function CaptureView:_finish(userId: number)
	local run = self._runs[userId]
	if run then
		self._runs[userId] = nil
		run.trove:clean()
	end
end

-- arranca cada membro na sua hora e leva as peças soltas
function CaptureView:_break(run: any, list: { any }, t: number)
	local ctx = run.ctx
	local floor = ctx.base.Position.Y
	for index, item in list do
		if not run.broken[index] and t >= item.at then
			run.broken[index] = true
			local root, pose, scale, flat = run.part.body(ctx, t)
			ctx.victim:pose(root, if item.straight then {} else pose, scale, flat)
			local toss = ctx.base:VectorToWorldSpace(item.toss)
			local piece = ctx.victim:detach(item.limb, toss, item.at, floor)
			ctx.victim:pose(root, pose, scale, flat)
			if piece then
				piece.follow = item.follow
				run.shards = run.shards or {}
				for _, shard in Shell.shards(piece.start, item.at, floor, ctx.props) do
					table.insert(run.shards, shard)
				end
				if t - item.at < LATE then
					C.Audio:play("casca_quebra", piece.start.Position)
					C.Fx:emit("dust", CFrame.new(piece.start.Position), nil)
					ctx.shake(0.5, 0.3)
				end
			end
		end
	end
	for index, piece in ctx.victim.pieces or {} do
		if piece.follow then
			local at = piece.follow(ctx, t)
			if at then
				piece.hold = at
			elseif piece.hold then
				piece:release(t, floor, 0.8)
				piece.follow = nil
			end
		end
		if piece:step(t) and t - piece.born - piece.fall < 0.6 then
			C.Audio:play("casca_cai", piece.at.Position, { speed = 0.92 + index * 0.05 })
		end
	end
	for _, shard in run.shards or {} do
		shard:step(t)
	end
end

function CaptureView:_run(run: any, dt: number)
	-- a deixa do Observado é a própria luz: apaga e acende no compasso que o servidor julga
	if run.me and run.phase == "hold" and run.event.solo and run.event.kind == "observado" then
		local dark = Struggle.dark(Struggle.Of.observado, run.t)
		run.ctx.grade(if dark then 0.2 else 0.9, if dark then -0.35 else 0.15)
	end
	if run.me then
		Glance.hold(true)
	end
	self:_embody(run)
	local ctx, part = run.ctx, run.part
	run.t = math.max(0, Workspace:GetServerTimeNow() - run.t0)
	local t = run.t
	for index, beat in part.beats or {} do
		if not run.fired[index] and t >= beat[1] then
			run.fired[index] = true
			if t - beat[1] < LATE then
				local ok, err = pcall(beat[2], ctx)
				if not ok then
					warn(`[Captura] {run.event.kind}/{run.phase}: {err}`)
				end
			end
		end
	end
	if part.step then
		part.step(ctx, t, dt)
	end
	if ctx.shell and part.pieces and ctx.victim then
		self:_break(run, part.pieces, t)
	end
	if ctx.victim then
		local fading = if ctx.shell and part.pieces then part.fadeShell else part.fadeBody
		local fade = if fading then fading(t) else 0
		-- em primeira pessoa o próprio corpo não aparece
		if run.me then
			fade = 1
		end
		if fade ~= run.faded then
			run.faded = fade
			ctx.victim:fade(fade)
		end
		if part.body then
			local root, pose, scale, flat = part.body(ctx, t)
			run.bodyRoot = root
			if fade < 1 then
				ctx.victim:pose(root, pose, scale, flat)
			end
		end
	end
	if run.muffleGoal then
		local step = dt * run.muffleRate
		run.muffled += math.clamp(run.muffleGoal - run.muffled, -step, step)
		local distance = if run.me then 0 else (Workspace.CurrentCamera.CFrame.Position - ctx.base.Position).Magnitude
		C.Audio:muffle("captura" .. run.event.victim, run.muffled * math.clamp(1.4 - distance / 80, 0, 1))
	end
	if (run.phase == "rescue" or run.phase == "death") and t >= run.event.duration + 0.15 then
		self:_finish(run.event.victim)
	elseif run.phase == "grab" and t > run.event.duration + 4 then
		self:_finish(run.event.victim) -- o servidor sumiu com a captura sem avisar
	end
end

function CaptureView:render(dt: number)
	Veil.step()
	for userId, run in table.clone(self._runs) :: { [number]: any } do
		local ok, err = pcall(self._run, self, run, dt)
		if not ok then
			warn(`[Captura] {run.event.kind}/{run.phase}: {err}`)
			self:_finish(userId)
		end
	end
end

function CaptureView:clear()
	for userId in table.clone(self._runs) :: { [number]: any } do
		self:_finish(userId)
	end
end

function CaptureView:start()
	-- sozinho, ninguém virá: cada aperto é um puxão. Toque em qualquer lugar também vale
	local function pull()
		local run = self._runs[player.UserId]
		if run and run.phase == "hold" and run.event.solo then
			local rule = Struggle.Of[run.event.kind]
			run.batch = if run.t - (run.pulled or -10) >= rule.gap then 1 else (run.batch or 0) + 1
			run.pulled = run.t
			Net.send("Struggle")
			C.CameraFx:shake(0.12, 0.18)
		end
	end
	C.Input.Began:Connect(function(action: string)
		if action == "UsePrimary" or action == "Run" then
			pull()
		end
	end)
	game:GetService("UserInputService").TouchTap:Connect(pull)
	Net.listen("Capture", function(event: any)
		self:_event(event)
	end)
	C.State.Changed:Connect(function(key: string)
		if key == "phase" and not C.State:inExpedition() then
			self:clear()
		end
	end)
	Players.PlayerRemoving:Connect(function(who: Player)
		self:_finish(who.UserId)
	end)
end

return CaptureView
