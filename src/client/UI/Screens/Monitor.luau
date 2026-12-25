--!strict
-- Monitor do Depósito 9: a expedição em curso vista por quem ficou.
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Facilities = require(Shared.Config.Facilities)
local Client = script.Parent.Parent.Parent
local Components = require(Client.UI.Components)
local Logic = require(Client.UI.BaseLogic)
local Parts = require(Client.UI.BaseParts)
local Theme = require(Client.UI.Theme)
local text = Components.text
local Color, Text = Theme.Color, Theme.Text
local STATUS = { active = "EM SERVIÇO", captured = "RETIDO", absent = "AUSENTE", extracted = "SAIU", left = "DESLIGADO" }

return {
	build = function(host: any, data: any, ctx: any): any
		return Parts.screen(host, ctx, function(trove)
			local desk =
				Parts.desk(host, ctx, trove, { title = "Monitor", code = "CIRCUITO FECHADO", kind = "crt", width = 860, height = 520 })
			local list = Components.list({ gap = 8, color = Color.amberDim, Parent = desk.body })
			local info = data or {}
			local facility = Facilities[info.facility] or Facilities.barro_preto
			local function line(order: number, value: string, size: number?, color: Color3?): any
				return text({
					style = "terminal",
					size = size or Text.body,
					color = color or Color.amber,
					text = value,
					LayoutOrder = order,
					Parent = list,
				})
			end
			line(1, Components.upper(facility.name), Text.lead)
			local clock = line(2, "")
			local band = line(3, "")
			if not info.active then
				clock.Text = "NENHUMA EQUIPE EM SERVIÇO"
				band.Text = "SINAL DE FUNDO: RESPIRAÇÃO"
			end
			for index, member in info.crew or {} do
				local status = STATUS[member.status] or "—"
				line(
					10 + index,
					`{status}{string.rep(".", math.max(2, 14 - #status))} {member.name}`,
					nil,
					if member.status == "active" then Color.amber else Color.amberDim
				)
			end
			local state = ReplicatedStorage:FindFirstChild("State")
			desk:status("ATUALIZAÇÃO CONTÍNUA. NÃO TOCAR NO VIDRO.")
			return {
				focus = desk.close,
				render = function()
					if info.active and state then
						clock.Text = `EM SERVIÇO HÁ {Logic.clock(math.max(0, Workspace:GetServerTimeNow() - (info.startedAt or 0)))}`
						local vacancy = state:GetAttribute("Vacancy")
						local value = if type(vacancy) == "number" then vacancy else 0
						local _, name = Logic.vacancyBand(value)
						band.Text = `VACÂNCIA {math.floor(value)}: {name}`
					end
				end,
			}
		end)
	end,
}
