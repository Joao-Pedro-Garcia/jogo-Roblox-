--!strict
--[[
	Shell — o corpo oco. Quem uma criatura esvazia vira casca: os membros são arrancados com um estalo de louça e, por dentro, não há nada.
	REGRA DE CONTEÚDO (não afrouxar): nunca sangue, osso, órgão ou carne; a ponta é sempre um vão preto com borda de gesso; a cabeça nunca é
	arrancada. Desligável por jogador (Ajustes > Cenas mais leves) e para todos (Balance.Dismantle).
	Tudo é função do tempo da cena: quem chega no meio vê o mesmo braço no mesmo lugar.
]]
local Workspace = game:GetService("Workspace")

local Shell = {}
Shell.__index = Shell

local GRAVITY = 92
local BOUNCE, DRAG = 0.3, 0.35
local PLASTER, HOLLOW = Color3.fromRGB(214, 206, 190), Color3.fromRGB(9, 9, 10)
local SHARDS = 5

local function disc(radius: number, thick: number, color: Color3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = "Oco"
	part.Shape = Enum.PartType.Cylinder
	part.Size = Vector3.new(thick, radius * 2, radius * 2)
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = false, false, false, false
	part.Parent = parent
	return part
end

-- borda de gesso e, dentro dela, o vazio. `at` = CFrame com o eixo Y ao longo do membro
function Shell.socket(radius: number, parent: Instance): { { part: BasePart, offset: CFrame } }
	local turn = CFrame.Angles(0, 0, math.rad(90))
	return {
		{ part = disc(radius, 0.12, PLASTER, parent), offset = turn },
		{ part = disc(radius * 0.76, 0.16, HOLLOW, parent), offset = turn },
	}
end

--[[ Uma peça solta. `parts` = { {part, offset} } em relação a `start`; `toss` = velocidade inicial (studs/s);
	`born` = instante da cena; `floor` = altura do chão ]]
function Shell.new(
	parts: { { part: BasePart, offset: CFrame } },
	start: CFrame,
	toss: Vector3,
	born: number,
	floor: number,
	thick: number,
	seed: number
): any
	-- não atravessa parede: encurta o arremesso até o que houver na frente
	local flat = Vector3.new(toss.X, 0, toss.Z)
	if flat.Magnitude > 0.1 then
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { Workspace:FindFirstChild("Expedicao") or Workspace } :: { Instance }
		local hit = Workspace:Raycast(start.Position, flat.Unit * 14, params)
		if hit then
			local room = math.max(0, hit.Distance - 1.2)
			local air = 0.62 -- tempo típico de voo mais o quique
			local limit = room / air
			if flat.Magnitude > limit then
				toss = flat.Unit * limit + Vector3.new(0, toss.Y, 0)
			end
		end
	end
	-- cai no que houver embaixo de onde vai parar: chão, mesa, degrau
	local below = RaycastParams.new()
	below.FilterType = Enum.RaycastFilterType.Include
	below.FilterDescendantsInstances = { Workspace:FindFirstChild("Expedicao") or Workspace } :: { Instance }
	local ground = Workspace:Raycast(start.Position + Vector3.new(toss.X, 0, toss.Z) * 0.45, Vector3.new(0, -16, 0), below)
	local rest = (if ground then ground.Position.Y else floor) + thick / 2
	local height = math.max(0, start.Y - rest)
	local fall = (toss.Y + math.sqrt(toss.Y * toss.Y + 2 * GRAVITY * height)) / GRAVITY
	local hop = (GRAVITY * fall - toss.Y) * BOUNCE
	return setmetatable({
		parts = parts,
		start = start,
		toss = toss,
		born = born,
		rest = rest,
		fall = fall,
		hop = hop,
		done = fall + 2 * hop / GRAVITY,
		spin = Vector3.new(5 + seed % 3, 2 - seed % 4, 4 - seed % 5),
		lying = CFrame.Angles(0, seed * 1.9, 0) * CFrame.Angles(0, 0, math.rad(90)),
		landed = false,
		hold = nil :: CFrame?,
	}, Shell)
end

-- posição no instante `t` da cena. Devolve true uma única vez, quando toca o chão
function Shell:step(t: number): boolean
	if self.hold then
		self:put(self.hold)
		return false
	end
	local age = math.max(0, t - self.born)
	local a = math.min(age, self.fall)
	local at = self.start.Position + Vector3.new(self.toss.X * a, 0, self.toss.Z * a)
	local y = self.start.Y + self.toss.Y * a - GRAVITY * a * a / 2
	if age > self.fall then
		local b = math.min(age - self.fall, self.done - self.fall)
		y = self.rest + self.hop * b - GRAVITY * b * b / 2
		at += Vector3.new(self.toss.X, 0, self.toss.Z) * DRAG * b
	end
	local turning = math.min(age, self.done)
	local spin = self.spin * turning
	local loose = self.start.Rotation * CFrame.Angles(spin.X, spin.Y, spin.Z)
	local settle = math.clamp((age - self.fall * 0.7) / math.max(0.05, self.done - self.fall * 0.7), 0, 1)
	self:put(CFrame.new(at.X, math.max(y, self.rest), at.Z) * loose:Lerp(self.lying, settle * settle * (3 - 2 * settle)))
	if age >= self.fall and not self.landed then
		self.landed = true
		return true
	end
	return false
end

function Shell:put(frame: CFrame)
	self.at = frame
	for _, item in self.parts do
		if item.part.Parent then
			item.part.CFrame = frame * item.offset
		end
	end
end

-- solta uma peça que estava presa a alguma coisa (a mão de quem a levava)
function Shell:release(t: number, floor: number, thick: number)
	if self.hold then
		local again = Shell.new(self.parts, self.hold, Vector3.new(0, 0, 0), t, floor, thick, 3)
		again.landed = false
		for key, value in again :: any do
			self[key] = value
		end
		self.hold = nil
	end
end

-- lascas de gesso: poucas, pequenas, somem com a cena
function Shell.shards(at: CFrame, born: number, floor: number, parent: Instance): { any }
	local out = {}
	for index = 1, SHARDS do
		local angle = index * 2.4 + born * 7
		local part = Instance.new("Part")
		part.Name = "Lasca"
		part.Size = Vector3.new(0.1 + 0.05 * (index % 3), 0.05, 0.16)
		part.Color = PLASTER
		part.Material = Enum.Material.SmoothPlastic
		part.Anchored = true
		part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = false, false, false, false
		part.Parent = parent
		local toss = Vector3.new(math.cos(angle) * 6, 9 + index, math.sin(angle) * 6)
		table.insert(out, Shell.new({ { part = part, offset = CFrame.new() } }, at, toss, born, floor, 0.06, index))
	end
	return out
end

return Shell
