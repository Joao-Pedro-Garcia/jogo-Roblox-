--!strict
--[[
	Secrets — o que acontece nas salas que não constam na planta (GDD seção 6) e o ato final no Vão.
	Cada sala reage a quem entra; nenhuma é só uma sala com prêmio.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local Lines: any = require(Shared.Content.Lines)
local Net = require(Shared.Net)
local SecretsConfig = require(Shared.Config.Secrets)
local Api = require(script.Parent.Parent.Api)
local S = require(script.Parent.Parent.Services)
local Sfx = require(script.Parent.Parent.Sfx)
local Common = require(script.Parent.Parent.Expedition.Common)

local FINALE_FACILITY = "poco_zero"
local FRAGMENTS = { "a", "b", "c" }
local RETURN_HOLD = 5
local MODEL_SIZE = Vector3.new(9, 0, 7) -- superfície livre da maquete
local MODEL_EVERY = 0.5
local NAME_EVERY = 9
local DOLL_COLOR, EXTRA_COLOR = Color3.fromRGB(206, 190, 150), Color3.fromRGB(34, 28, 26)

local Secrets: any = { rate = 0.5, _exp = nil :: Api.Expedition?, _found = nil :: string? }

function Secrets:found(): string?
	return self._found
end
function Secrets:returned(): boolean
	return self._returned == true
end

-- os três fragmentos, somando o que cada pessoa da equipe já trouxe
function Secrets:finaleReady(facility: string, players: { Player }): boolean
	if facility ~= FINALE_FACILITY then
		return false
	end
	for _, id in FRAGMENTS do
		local has = false
		for _, player in players do
			local profile = S.Profiles:get(player)
			has = has or (profile ~= nil and (profile.fragments[id] == true or profile.fragments["fragmento_" .. id] == true))
		end
		if not has then
			return false
		end
	end
	return true
end

-- ===== a maquete: planta real, com bonecos nas posições reais e um a mais =====
function Secrets:_buildModel(exp: Api.Expedition, secret: any)
	local base: Model? = nil
	for _, prop in exp.layout.props do
		if prop.roomId == secret.roomId and prop.kind == "maquete_base" then
			base = exp.world.props[prop.id]
			self._top = exp.world.origin * CFrame.new(prop.x, prop.y + 2.9, prop.z) * CFrame.Angles(0, math.rad(prop.rot), 0)
		end
	end
	if not base then
		return
	end
	local layout = exp.layout
	local tile = Balance.TILE
	local width, depth = layout.width * tile, layout.depth * tile
	local scale = math.min(MODEL_SIZE.X / width, MODEL_SIZE.Z / depth)
	self._scale = scale
	self._center = Vector3.new(width / 2, 0, depth / 2)
	local folder = Instance.new("Folder")
	folder.Name = "Maquete"
	local function block(name: string, size: Vector3, at: Vector3, color: Color3): Part
		local part = Instance.new("Part")
		part.Name = name
		part.Size = size
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Material = Enum.Material.Wood
		part.Color = color
		part.CFrame = self._top * CFrame.new(at)
		part.Parent = folder
		return part
	end
	for _, room in layout.rooms do
		local w, d = (room.rect.x1 - room.rect.x0 + 1) * tile * scale, (room.rect.z1 - room.rect.z0 + 1) * tile * scale
		local x = ((room.rect.x0 - 1 + room.rect.x1) / 2 * tile - self._center.X) * scale
		local z = ((room.rect.z0 - 1 + room.rect.z1) / 2 * tile - self._center.Z) * scale
		local tall = if room.kind == "room" then 0.22 else 0.06
		local shade = if room.kind == "secret"
			then Color3.fromRGB(150, 52, 40)
			elseif room.kind == "room" then Color3.fromRGB(188, 164, 124)
			else Color3.fromRGB(120, 98, 70)
		block("Sala", Vector3.new(w - 0.04, tall, d - 0.04), Vector3.new(x, tall / 2, z), shade)
	end
	folder.Parent = exp.world.root
	exp.trove:add(folder)
	self._dolls = {}
	self._dollFolder = folder
	self._doll = block
end

function Secrets:_moveModel(exp: Api.Expedition)
	local function place(key: any, position: Vector3, color: Color3, tall: number)
		local doll = self._dolls[key]
		if not doll then
			doll = self._doll("Boneco", Vector3.new(0.1, tall, 0.1), Vector3.zero, color)
			doll.Material = Enum.Material.SmoothPlastic
			self._dolls[key] = doll
		end
		local at = (exp.world:toLocal(position) - self._center) * self._scale
		doll.CFrame = self._top * CFrame.new(at.X, 0.22 + tall / 2, at.Z)
	end
	local present: { [any]: boolean } = {}
	for _, member in S.Crew:all() do
		if (member.status == "active" or member.status == "captured") and member.roomId > 0 then
			present[member] = true
			place(member, member.position, DOLL_COLOR, 0.34)
		end
	end
	-- o boneco a mais: ninguém o esculpiu
	local creature = S.Creatures:list()[1]
	if creature then
		present.extra = true
		place("extra", creature.position, EXTRA_COLOR, 0.5)
	end
	for key, doll in self._dolls do
		if not present[key] then
			doll:Destroy()
			self._dolls[key] = nil
		end
	end
end

function Secrets:_propLabel(exp: Api.Expedition, kind: string, label: string, text: string)
	for _, prop in exp.layout.props do
		if prop.roomId == exp.layout.secret.roomId and prop.kind == kind and (kind ~= "cama_arrumada" or (prop.data and prop.data.sua)) then
			Common.setLabel(exp.world.props[prop.id], label, text)
		end
	end
end

-- ===== entrada =====
function Secrets:_enter(exp: Api.Expedition, member: Api.CrewMember)
	local secret = exp.layout.secret :: any
	local config = SecretsConfig[secret.id]
	if not self._found then
		self._found = config.name
		exp.secretFound = config.name
		Sfx.all("passagem_secreta", { volume = 0.5 })
		Common.toastCrew(`{config.name} — não consta na planta.`, "story")
		S.Vacancy:add(Balance.Vacancy.perArtifact * 0.5, "sala secreta", member.player)
	end
	S.Crew:stat(member.player, "secrets", 1)
	Net.fire(member.player, "Perceive", "respiro", {})
	if secret.id == "jantar" then
		-- alguém senta à cabeceira: a TV baixa o volume para ouvir
		S.Power:flicker(secret.roomId, 2)
		exp.trove:delay(6, function()
			if member.roomId == secret.roomId then
				Net.fire(member.player, "Toast", exp.rng:pick(Lines.Dinner), "story")
			end
		end)
	elseif secret.id == "vao" then
		Net.fire(member.player, "Perceive", "vazio", { seconds = 5 })
	end
end

function Secrets:tick(exp: Api.Expedition, dt: number)
	local secret = exp.layout.secret
	if not secret then
		return
	end
	local inside = 0
	for _, member in S.Crew:active() do
		if member.roomId == secret.roomId then
			inside += 1
			if not self._visited[member.userId] then
				self._visited[member.userId] = true
				self:_enter(exp, member)
			end
		end
	end
	if secret.id == "maquete" and self._top and inside > 0 then
		self._modelAt = (self._modelAt or 0) - dt
		if self._modelAt <= 0 then
			self._modelAt = MODEL_EVERY
			self:_moveModel(exp)
		end
	elseif secret.id == "quarto44" and inside > 0 then
		-- a etiqueta troca quando ninguém está lendo
		self._nameAt = (self._nameAt or 0) - dt
		if self._nameAt <= 0 then
			self._nameAt = NAME_EVERY
			local crew = S.Crew:active()
			self:_propLabel(exp, "cama_arrumada", "Nome", exp.rng:pick(crew).name)
		end
	end
end

-- ===== ato final =====
function Secrets:_wireFinale(exp: Api.Expedition, secret: any)
	local spot = nil
	for _, other in exp.layout.spots do
		if other.roomId == secret.roomId and other.kind == "artifact" then
			spot = other
		end
	end
	if not spot then
		return
	end
	local handle: Api.InteractHandle
	handle = S.Interact:add(Common.anchor(exp, spot.id, "Pedestal"), {
		action = "DEVOLVER A PRIMEIRA PEÇA",
		object = "ao lugar de onde saiu",
		hold = RETURN_HOLD,
		lineOfSight = false,
		run = function(player: Player)
			if self._returned then
				return
			end
			self._returned = true
			handle:setEnabled(false)
			S.Vacancy:add(-100, "devolução", player)
			S.Power:alarm(false)
			Sfx.all("inquilino_devolve")
			Net.fireAll("Perceive", "vazio", { seconds = 12 })
			Common.toastCrew("10. Quando tudo estiver no lugar, saia de mãos vazias.", "story")
			S.Radio:curator(Lines.FinaleReturned, 5)
			for _, creature in S.Creatures:list() do
				S.Creatures:despawn(creature.id)
			end
		end,
	})
	exp.trove:add(function()
		handle:destroy()
	end)
end

function Secrets:onExpedition(exp: Api.Expedition)
	self._exp, self._found, self._returned = exp, nil, false
	self._visited, self._top, self._dolls = {}, nil, {}
	self._modelAt, self._nameAt = 0, 0
	local secret = exp.layout.secret
	if not secret then
		return
	end
	if secret.id == "maquete" then
		self:_buildModel(exp, secret)
	elseif secret.id == "deposito1983" then
		local names = {}
		for _, member in S.Crew:all() do
			table.insert(names, member.name)
		end
		self:_propLabel(exp, "quadro_equipe", "Equipe", "EQUIPE DE RECOLHIMENTO\n17/08/1983\n\n" .. table.concat(names, "\n"))
	elseif secret.id == "vao" and exp.finale then
		self:_wireFinale(exp, secret)
	end
end

-- sem a devolução, foi uma expedição como as outras
function Secrets:onFinish(exp: Api.Expedition)
	exp.finale = exp.finale and self._returned == true
end

function Secrets:onCleanup(_exp: Api.Expedition)
	self._exp, self._top, self._dolls = nil, nil, {}
	self._found = nil
end

return Secrets
