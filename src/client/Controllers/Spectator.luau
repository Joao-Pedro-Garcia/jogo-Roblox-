--!strict
--[[
	Spectator — quem está Ausente (ou já saiu) acompanha os colegas por cima do ombro, como quem ainda anda no prédio.
	O alvo pertence ao servidor (ReplicationFocus): trocar de colega é ciclar entre os que ele mandou.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local C = require(script.Parent.Parent.Registry)

local Spectator: any = { targets = {} :: { number }, index = 1, active = false, _yaw = 0 }

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include

function Spectator:current(): Player?
	local id = self.targets[self.index]
	return if id then Players:GetPlayerByUserId(id) else nil
end

function Spectator:cycle(direction: number)
	local count = #self.targets
	if count > 1 then
		self.index = (self.index - 1 + direction) % count + 1
		self._smooth = nil
		local who = self:current()
		if who then
			Net.send("SpectateTarget", who.UserId) -- o servidor traz o cenário e o sinal para perto dele
		end
		C.UI:open("Spectator", { target = self:current(), count = count })
	end
end

function Spectator:signal()
	Net.send("SpectatorSignal")
end

function Spectator:_frame(dt: number): CFrame
	local who = self:current()
	local character = who and who.Character
	local head = character and character:FindFirstChild("Head")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not head or not root or not head:IsA("BasePart") or not root:IsA("BasePart") then
		return self._smooth or Workspace.CurrentCamera.CFrame
	end
	local look = root.CFrame.LookVector
	local pivot = head.Position + Vector3.new(0, 0.6, 0)
	local wanted = pivot - look * 6.5 + root.CFrame.RightVector * 1.6 + Vector3.new(0, 0.9, 0)
	local map = Workspace:FindFirstChild("Expedicao")
	if map then
		rayParams.FilterDescendantsInstances = { map }
		local hit = Workspace:Raycast(pivot, wanted - pivot, rayParams)
		if hit then
			wanted = pivot + (wanted - pivot).Unit * math.max(1, hit.Distance - 0.5)
		end
	end
	local goal = CFrame.lookAt(wanted, pivot + look * 7)
	local now = self._smooth or goal
	if (now.Position - goal.Position).Magnitude > 40 then
		now = goal
	end
	now = now:Lerp(goal, 1 - math.exp(-5 * dt))
	self._smooth = now
	return now
end

function Spectator:_set(data: any)
	local active = type(data) == "table" and data.active == true
	if active then
		local before = self:current()
		self.targets = if type(data.targets) == "table" then data.targets else {}
		self.index = 1
		if before then
			self.index = table.find(self.targets, before.UserId) or 1
		end
		C.UI:open("Spectator", { target = self:current(), count = #self.targets })
	else
		self.targets = {}
		C.UI:close("Spectator")
	end
	if active ~= self.active then
		self.active = active
		self._smooth = nil
		C.Movement:lock("plateia", active)
		C.Viewmodel:setHidden("plateia", active)
		C.CameraFx:cinematic(
			if active
				then function(_t: number, dt: number): CFrame
					return self:_frame(dt)
				end
				else nil,
			0.6
		)
	end
end

function Spectator:start()
	Net.listen("Spectate", function(data: any)
		self:_set(data)
	end)
	C.Input.Began:Connect(function(action: string)
		if not self.active then
			return
		end
		if action == "UsePrimary" or action == "NextSlot" then
			self:cycle(1)
		elseif action == "UseSecondary" or action == "PrevSlot" then
			self:cycle(-1)
		elseif action == "Drop" then
			self:signal()
		end
	end)
	-- cena de outra pessoa (captura, extração) pode ter tomado a câmera
	C.State.Changed:Connect(function(key: string)
		if key == "phase" and C.State.phase == "base" and self.active then
			self:_set({ active = false })
		end
	end)
end

return Spectator
