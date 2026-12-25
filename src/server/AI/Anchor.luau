--!strict
-- Ponto de resgate invisível com interação própria. Some com a captura (state.trove).
local Api = require(script.Parent.Parent.Api)
local S = require(script.Parent.Parent.Services)

local Anchor = {}

function Anchor.add(state: any, position: Vector3, spec: Api.InteractSpec): Api.InteractHandle
	local part = Instance.new("Part")
	part.Name = "Resgate"
	part.Size = Vector3.new(1, 1, 1)
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CFrame = CFrame.new(position)
	local exp = S.Session.exp
	part.Parent = if exp then exp.world.root else nil
	state.trove:add(part)
	spec.lineOfSight = false
	local handle = S.Interact:add(part, spec)
	state.trove:add(function()
		handle:destroy()
	end)
	return handle
end

return Anchor
