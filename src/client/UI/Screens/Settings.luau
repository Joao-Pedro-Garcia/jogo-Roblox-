--!strict
-- Ajustes: cada mudança vale na hora (C.State:setSetting) e é guardada no perfil pelo servidor.
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Settings = require(Shared.Config.Settings)
local Client = script.Parent.Parent.Parent
local C = require(Client.Registry)
local Components = require(Client.UI.Components)
local Parts = require(Client.UI.BaseParts)
local Theme = require(Client.UI.Theme)

local create, text = Components.create, Components.text
local Color, Text, Space = Theme.Color, Theme.Text, Theme.Space

local SUFFIX = { fov = "°" }
local ON_OFF = { { id = true, label = "Sim" }, { id = false, label = "Não" } }

local function reading(key: string): (value: number) -> string
	return function(value: number): string
		local suffix = (SUFFIX :: any)[key]
		return if suffix then `{math.round(value)}{suffix}` else `{math.round(value * 100)}%`
	end
end

local function compose(host: any, ctx: any, trove: Parts.Trove): any
	local desk = Parts.desk(host, ctx, trove, {
		title = "Ajustes",
		code = "FICHA DE ADAPTAÇÃO AO POSTO",
		width = 920,
		height = 640,
		holes = true,
	})
	desk:status("As mudanças valem na hora e ficam guardadas na sua ficha.")
	local list = Components.list({ gap = if desk.compact then Space.s else 10, Parent = desk.body })
	local setters: { [string]: (value: any) -> () } = {}
	local settings = C.State.settings :: any

	for index, key in Settings.Order do
		local def = Settings.Defs[key]
		local box = create("Frame", {
			Name = "Ajuste_" .. key,
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -Space.s, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = index * 2,
		})
		local left = Components.stack({ gap = 1, Size = UDim2.new(0.42, -Space.m, 0, 0) })
		text({ text = def.name, size = Text.body, LayoutOrder = 1, Parent = left })
		text({ text = def.desc, style = "label", size = Text.small, color = Color.inkSoft, LayoutOrder = 2, Parent = left })
		left.Parent = box
		local right = create("Frame", {
			BackgroundTransparency = 1,
			Position = UDim2.fromScale(0.42, 0),
			Size = UDim2.new(0.58, 0, 0, Components.tap(38)),
			Parent = box,
		})
		if def.kind == "number" then
			local _, set = Parts.slider(trove, {
				min = def.min,
				max = def.max,
				step = def.step,
				format = reading(key),
				value = settings[key],
				onChange = function(value: number)
					C.State:setSetting(key, value)
				end,
				Parent = right,
			})
			setters[key] = set
		else
			local options: { { id: any, label: string } } = ON_OFF :: any
			if def.options then
				options = {}
				for _, option in def.options do
					table.insert(options, { id = option.id, label = option.name })
				end
			end
			local mark: (value: any) -> ()
			local _, setter = Parts.choice({
				options = options,
				selected = settings[key],
				onSelect = function(value: any)
					C.State:setSetting(key, value)
					mark(settings[key]) -- mostra o que ficou valendo, não o que foi pedido
				end,
				Parent = right,
			})
			mark = setter
			setters[key] = setter
		end
		box.Parent = list
		Components.rule({
			thickness = 1,
			color = Color.line,
			Size = UDim2.new(1, -Space.s, 0, 1),
			LayoutOrder = index * 2 + 1,
			Parent = list,
		})
	end
	Components.button({
		Name = "Padrao",
		text = "Restaurar o padrão de fábrica",
		size = Text.small,
		LayoutOrder = 100,
		Size = UDim2.fromOffset(300, Components.tap(38)),
		onActivate = function()
			for key, value in Settings.defaults() do
				C.State:setSetting(key, value)
			end
			desk:status("Tudo de volta ao padrão.", "good")
		end,
		Parent = list,
	})
	-- o perfil pode chegar com a tela aberta, e o Menu também mexe em "reduzir clarões"
	trove:add(C.State.Changed:Connect(function(key: string)
		if key == "settings" then
			for name, set in setters do
				set(settings[name])
			end
		end
	end))
	return { focus = list:FindFirstChild("Menos", true) }
end

return {
	dim = 0.3, -- fundo claro o bastante para ver o efeito do ajuste
	build = function(host: any, _data: any, ctx: any): any
		return Parts.screen(host, ctx, function(trove)
			return compose(host, ctx, trove)
		end)
	end,
}
