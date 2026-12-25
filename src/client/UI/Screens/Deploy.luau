--!strict
--[[
	Deploy — a descida (ordem de serviço datilografada enquanto o mapa é montado), a chegada, a saída e o ato final.
	data = { kind = "deploy" | "arrived" | "extract" | "finale", data = {...} }
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Facilities = require(Shared.Config.Facilities)
local Occurrences = require(Shared.Config.Occurrences)
local Lines = require(Shared.Content.Lines) :: any
local Client = script.Parent.Parent.Parent
local C = require(Client.Registry)
local Components = require(Client.UI.Components)
local Theme = require(Client.UI.Theme)
local create, text = Components.create, Components.text
local Color, Text = Theme.Color, Theme.Text

local OUT = {
	extracted = { "ASSINADO", "Você saiu com alguma coisa nas mãos. A porta fecha atrás de você." },
	emptyHanded = { "MÃOS VAZIAS", "Você saiu com as mãos vazias. O livro registra. Alguém, em algum lugar, repara." },
	accompanied = { "ACOMPANHADO", "O vigia abriu a catraca duas vezes. Você jura que saiu sozinho." },
}
local EXIT_NAMES = { elevador = "Elevador de serviço", doca = "Doca de ambulâncias", escada = "Escada de incêndio" }

return {
	closable = false,
	dim = 1,
	transition = "none",
	sound = "",
	layer = Theme.Layer.fade + 1,
	build = function(host: any, data: any, ctx: any): any
		local trove = ctx.trove
		local info = data and data.data or {}
		local compact = Components.viewport().compact
		create("Frame", {
			BackgroundColor3 = Color.black,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1.6, 1.6),
			ZIndex = 0,
			Parent = host,
		})
		local column = create("Frame", {
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(if compact then 560 else 700, if compact then 320 else 420),
			ZIndex = 2,
			Parent = host,
		}, { Components.layout(false, if compact then 10 else 16) })
		local function line(props: any): any
			props.Parent = column
			return text(props)
		end
		local kind = data and data.kind or "deploy"
		local done = false
		local stop: (() -> ())? = nil

		if kind == "deploy" then
			local facility = Facilities[info.facility] or Facilities.barro_preto
			line({ style = "label", size = Text.small, color = Color.amberDim, text = "DEPÓSITO 9 · ORDEM DE SERVIÇO", LayoutOrder = 1 })
			line({
				style = "title",
				size = if compact then 34 else 46,
				color = Color.paperLight,
				text = Components.upper(facility.name),
				LayoutOrder = 2,
			})
			line({ size = Text.body, color = Color.paperDark, text = facility.place, LayoutOrder = 3 })
			local body = line({ size = Text.lead, color = Color.paper, text = facility.summary, LayoutOrder = 4 })
			stop = Components.typewriter(body, nil, 34)
			local tips = Lines.Tips or {}
			local tip = tips[math.random(1, math.max(1, #tips))]
			line({ style = "hand", size = Text.body, color = Color.greenLight, text = tip or "", LayoutOrder = 6 })
			local wait = line({ style = "terminal", size = Text.small, color = Color.amberDim, text = "", LayoutOrder = 7 })
			local loop = C.Audio:loop("elevador_loop", nil, { volume = 0.6 })
			trove:add(function()
				loop:stop(1.5)
			end)
			trove:spawn(function()
				local count = 0
				while not done do
					count += 1
					wait.Text = "DESCENDO" .. string.rep(".", count % 4)
					task.wait(0.4)
				end
			end)
		elseif kind == "finale" then
			line({ style = "title", size = 40, color = Color.paperLight, text = "NADA FALTA", LayoutOrder = 1 })
			local body = line({ size = Text.lead, color = Color.paper, text = Lines.FinaleReturned or "", LayoutOrder = 2 })
			stop = Components.typewriter(body, nil, 22)
			trove:delay(11, ctx.close)
		else
			local entry = OUT[info.outcome] or OUT.extracted
			line({
				style = "label",
				size = Text.small,
				color = Color.amberDim,
				text = Components.upper(EXIT_NAMES[info.exit] or "Saída"),
				LayoutOrder = 1,
			})
			local stamp = Components.stamp({
				text = entry[1],
				size = 40,
				color = if info.outcome == "extracted" then Color.greenLight else Color.stamp,
				LayoutOrder = 2,
			})
			stamp.Parent = column
			Components.slam(stamp, 0.5)
			local body = line({ size = Text.lead, color = Color.paper, text = entry[2], LayoutOrder = 3 })
			stop = Components.typewriter(body, nil, 30)
			trove:delay(5.5, ctx.close)
		end

		return {
			update = function(next: any)
				if next and next.kind == "arrived" and not done then
					done = true
					if stop then
						stop()
					end
					local briefing = next.data or {}
					Components.clear(column)
					line({
						style = "label",
						size = Text.small,
						color = Color.amberDim,
						text = `PROCESSO Nº {briefing.number or "—"}`,
						LayoutOrder = 1,
					})
					line({ size = Text.lead, color = Color.paper, text = briefing.briefing or "", LayoutOrder = 2 })
					line({ style = "title", size = Text.lead, color = Color.amber, text = "QUEM?   ONDE?   O QUÊ?", LayoutOrder = 3 })
					line({
						size = Text.small,
						color = Color.paperDark,
						text = `As respostas vão na prancheta ({C.Input:label("Clipboard")}). Não saia com as mãos vazias.`,
						LayoutOrder = 4,
					})
					local state = ReplicatedStorage:FindFirstChild("State")
					local day = Occurrences.List[tostring(state and state:GetAttribute("Occurrence"))]
					if day then
						line({
							size = Text.body,
							color = Color.greenLight,
							text = `OCORRÊNCIA DO DIA: {Components.upper(day.name)}. {day.order}`,
							LayoutOrder = 4,
						})
					end
					local entered = false
					local function enter()
						if entered then
							return
						end
						entered = true
						C.UI:fade(1, 0)
						ctx.close()
						C.UI:fade(0, 1.6)
					end
					Components.button({
						text = "Entrar",
						style = "crt",
						LayoutOrder = 5,
						Size = UDim2.fromOffset(200, Components.tap(44)),
						onActivate = enter,
						Parent = column,
					})
					trove:delay(9, enter)
				elseif next and next.kind ~= "arrived" then
					ctx.close()
					C.UI:open("Deploy", next)
				end
			end,
			-- quem já leu pode entrar antes
			back = function(): boolean
				if kind ~= "deploy" or done then
					ctx.close()
				end
				return true
			end,
		}
	end,
}
