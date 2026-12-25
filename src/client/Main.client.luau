--!strict
-- Ponto de entrada do cliente.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
ReplicatedStorage:WaitForChild("State")

local Registry = require(script.Parent.Registry)
local controllers: any = Registry
local folder = script.Parent.Controllers

for _, name in Registry.Order do
	local module = folder:FindFirstChild(name)
	if not module then
		error(`[Cliente] controlador ausente: {name}`)
	end
	controllers[name] = require(module) :: any
end
for _, method in { "init", "start" } do
	for _, name in Registry.Order do
		local fn = controllers[name][method]
		if fn then
			local ok, err = pcall(fn, controllers[name])
			if not ok then
				warn(`[Cliente] {name}.{method}: {err}`)
			end
		end
	end
end

local failed: { [string]: number } = {}
RunService:BindToRenderStep("NonadaRender", Enum.RenderPriority.Camera.Value + 5, function(dt: number)
	for _, name in Registry.Order do
		local controller = controllers[name]
		if controller.render and (failed[name] or 0) < 20 then
			local ok, err = pcall(controller.render, controller, dt)
			if not ok then
				failed[name] = (failed[name] or 0) + 1
				warn(`[Cliente] {name}.render: {err}`)
			end
		end
	end
end)

Net.send("RequestState")
