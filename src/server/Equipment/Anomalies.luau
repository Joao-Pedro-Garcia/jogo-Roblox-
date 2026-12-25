--!strict
--[[
	Peças anômalas com vida própria. Efeitos passivos que são consulta (silence, darkness, unseen, slowVacancy, seat) ficam em
	Inventory:hasEffect e Equipment:concealment/roomHas; aqui estão os que AGEM: telefone, boneca, pedra, fita.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Artifacts = require(Shared.Config.Artifacts)
local Balance = require(Shared.Config.Balance)
local Sectors = require(Shared.Config.Sectors)
local Types = require(Shared.Types)
local Api = require(script.Parent.Parent.Api)
local S = require(script.Parent.Parent.Services)
local Sfx = require(script.Parent.Parent.Sfx)

type ItemStack = Types.ItemStack

-- telefone
local RING_EVERY = { 50, 70 }
local RING_GAP = 4
local RINGS = 3 -- “ATENDER ATÉ O TERCEIRO TOQUE.”
local UNANSWERED_NOISE = 85
-- boneca
local NAME_EVERY = 24
local NURSE_CHANCE = 0.22
local NURSE_NOISE = 55
-- pedra
local HEAVY_SECONDS = 600 -- tempo até o peso máximo
local HEAVY_STEP = 0.1 -- avisa a cada décimo
-- fita
local ECHO_SAMPLE = 0.45
local ECHO_MEMORY = 14
local ECHO_DELAY = 2.5
local ECHO_NOISE = 1.4 -- em relação ao passo andando
local STEP_VARIATIONS = 4

local VOICES = {
	"“A senhora ainda está na linha? Aqui continua sem ninguém.”",
	"“Quarenta e três saíram. Eu estou contando de novo.”",
	"“Diga à Íris que a mão dela esfriou.”",
	"“Não é engano. Nunca foi engano.”",
	"“O ramal que você procura está sentado do seu lado.”",
	"“Pode deixar o lugar vago. Já tem quem fique.”",
	"“Aqui é do turno da noite. O turno não acabou.”",
}

return function(E: any)
	local phones: { [string]: { nextAt: number, rings: number, nextRing: number } } = {}
	local dolls: { [string]: number } = {}
	local trails: { [Player]: { nextAt: number, points: { { at: Vector3, room: number } } } } = {}
	local nextEffectScan = 0

	-- O que a voz conta às vezes serve: onde ainda há algo a recolher.
	local function phoneLine(exp: Api.Expedition): string
		local rooms = {}
		for _, room in exp.layout.rooms do
			if S.Loot:remaining(room.id) > 0 and room.kind ~= "secret" then
				table.insert(rooms, room)
			end
		end
		if #rooms > 0 and exp.rng:chance(0.55) then
			local room = exp.rng:pick(rooms)
			return `“Ainda tem coisa no lugar em {room.label}. Não deixem vazio.”`
		end
		return exp.rng:pick(VOICES)
	end

	local function ringing(player: Player, stack: ItemStack, now: number)
		local exp = S.Session.exp :: Api.Expedition
		local phone = phones[stack.uid]
		if not phone then
			phones[stack.uid] = { nextAt = now + exp.rng:range(RING_EVERY[1], RING_EVERY[2]), rings = 0, nextRing = 0 }
			return
		end
		local root = E:_root(player)
		if not root or now < phone.nextAt or now < phone.nextRing then
			return
		end
		if phone.rings >= RINGS then
			-- ninguém atendeu: a campainha estoura e o lugar inteiro sabe
			phones[stack.uid] = nil
			stack.on = nil
			S.Inventory:sync(player)
			Sfx.at("telefone_toque", root, { volume = 1.6, range = 300 })
			S.Noise:emit(root.Position, UNANSWERED_NOISE, "phone", player)
			E:_toast(player, "O telefone parou de tocar. Alguém anotou onde você está.", "bad")
			return
		end
		phone.rings += 1
		phone.nextRing = now + RING_GAP
		if phone.rings == 1 then
			stack.on = true -- HandOn: o cliente sacode o gancho enquanto toca
			S.Inventory:sync(player)
			E:_toast(player, "O telefone está tocando. Pegue-o na mão e atenda.")
		end
		Sfx.at("telefone_toque", root)
		S.Noise:emit(root.Position, Balance.Noise.phone * 0.5, "phone", player)
	end

	local function answer(player: Player, stack: ItemStack)
		local phone = phones[stack.uid]
		local exp = S.Session.exp :: Api.Expedition
		if not phone or phone.rings == 0 then
			E:_toast(player, "A linha está muda. Do outro lado, alguém respira.", "story")
			return
		end
		phones[stack.uid] = nil
		stack.on = nil
		S.Inventory:sync(player)
		E:_animate(player, "raise")
		local root = E:_root(player)
		if root then
			Sfx.at("telefone_atender", root, { range = 40 })
		end
		E:_toast(player, phoneLine(exp), "story")
	end

	local function whisper(player: Player, stack: ItemStack, now: number)
		local due = dolls[stack.uid]
		if not due then
			dolls[stack.uid] = now + NAME_EVERY
			return
		end
		if now < due then
			return
		end
		dolls[stack.uid] = now + NAME_EVERY
		local exp = S.Session.exp :: Api.Expedition
		local root = E:_root(player)
		if not root then
			return
		end
		if exp.rng:chance(NURSE_CHANCE) then
			Sfx.at("telefone_toque", root, { volume = 0.7, speed = 1.3 })
			S.Noise:emit(root.Position, NURSE_NOISE, "voice", player)
			E:_toast(player, "A boneca chamou a enfermagem.", "bad")
			return
		end
		-- devolve letras a quem mais perdeu entre os que estão por perto
		local target, worst = player, (player:GetAttribute("NameMask") :: any) or 0
		for _, member in S.Crew:active() do
			local other = E:_root(member.player)
			local mask = (member.player:GetAttribute("NameMask") :: any) or 0
			if other and mask > worst and (other.Position - root.Position).Magnitude <= Balance.Radio.voiceRange then
				target, worst = member.player, mask
			end
		end
		if worst > 0 then
			S.Creatures:event("nameCalled", { target = target, by = player })
			E:_toast(target, `A boneca sussurra: “{target.DisplayName}”.`, "story")
		end
	end

	local function warm(player: Player, stack: ItemStack, dt: number)
		local before = stack.charge or 0
		if before >= 1 then
			return
		end
		stack.charge = math.min(1, before + dt / HEAVY_SECONDS)
		if math.floor(before / HEAVY_STEP) ~= math.floor((stack.charge :: number) / HEAVY_STEP) then
			S.Inventory:sync(player)
		end
	end

	-- A fita grava por onde a pessoa passou; ao trocar de sala, a sala anterior ouve os passos outra vez.
	local function record(exp: Api.Expedition, member: Api.CrewMember, now: number)
		local player = member.player
		local root = E:_root(player)
		local trail = trails[player]
		if not trail then
			trail = { nextAt = 0, points = {} }
			trails[player] = trail
		end
		if not root or now < trail.nextAt then
			return
		end
		trail.nextAt = now + ECHO_SAMPLE
		local at = exp.world:toLocal(root.Position)
		local room = exp.nav:roomAt(at.X, at.Z)
		local last = trail.points[#trail.points]
		if room == 0 or (last and (last.at - root.Position).Magnitude < 1.5) then
			return
		end
		if last and last.room ~= room then
			local steps = trail.points
			trail.points = {}
			local def = Sectors[exp.layout.rooms[last.room].sector]
			local sound = if def then def.floorSound else nil
			exp.trove:spawn(function()
				task.wait(ECHO_DELAY)
				for _, step in steps do
					if exp.over then
						return
					end
					if sound then
						Sfx.at(`{sound}_{exp.rng:int(1, STEP_VARIATIONS)}`, step.at, { range = 60 })
					end
					S.Noise:emit(step.at, Balance.Noise.walk * ECHO_NOISE, "echo", nil)
					task.wait(ECHO_SAMPLE)
				end
			end)
		end
		table.insert(trail.points, { at = root.Position, room = room })
		if #trail.points > ECHO_MEMORY then
			table.remove(trail.points, 1)
		end
	end

	local function reset()
		table.clear(phones)
		table.clear(dolls)
		table.clear(trails)
		nextEffectScan = 0
	end

	-- usar qualquer peça sem função própria mostra a etiqueta dela
	local function read(player: Player, stack: ItemStack)
		local artifact = Artifacts[stack.id]
		E:_toast(player, if artifact.rule then `Etiqueta: “{artifact.rule}”` else artifact.desc, "story")
		E:_animate(player, "read")
	end

	local items: { [string]: any } = {}
	for id in Artifacts do
		items[id] = { primary = read }
	end
	items.telefone_vivo = { primary = answer }
	items.chave_nenhuma = {
		primary = function(player: Player)
			E:_toast(player, "Fique com ela na mão e destranque uma porta. Qualquer uma. Uma vez.", "story")
		end,
	}

	return {
		items = items,
		tick = function(exp: Api.Expedition, _dt: number, now: number)
			if now < nextEffectScan then
				return
			end
			local step = 0.25
			nextEffectScan = now + step
			for _, member in S.Crew:active() do
				local player = member.player
				local echo = false
				for _, stack in S.Inventory:items(player) do
					local artifact = Artifacts[stack.id]
					local effect = if artifact then artifact.effect else nil
					if effect == "ringing" then
						ringing(player, stack, now)
					elseif effect == "namer" then
						whisper(player, stack, now)
					elseif effect == "heavier" then
						warm(player, stack, step)
					elseif effect == "echo" then
						echo = true
					end
				end
				if echo then
					record(exp, member, now)
				else
					trails[player] = nil
				end
			end
		end,
		forget = function(player: Player)
			trails[player] = nil
		end,
		begin = reset,
	}
end
