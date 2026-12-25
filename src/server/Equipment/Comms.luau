--!strict
-- Rádio portátil. Receber custa pouco; falar e deixar o canal aberto gastam a bateria. O chiado aberto é barulho de verdade.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local Net = require(Shared.Net)
local Types = require(Shared.Types)
local Api = require(script.Parent.Parent.Api)
local S = require(script.Parent.Parent.Services)
local Sfx = require(script.Parent.Parent.Sfx)

type ItemStack = Types.ItemStack

local STANDBY = 0.35 -- fração do consumo de "ligado" só para escutar
local TALK_SECONDS = 8 -- cada transmissão gasta como 8 s de canal aberto

return function(E: any)
	local open: { [Player]: { stack: ItemStack, stop: () -> () } } = {}

	local function closeChannel(player: Player)
		local entry = open[player]
		if entry then
			open[player] = nil
			entry.stop()
			E:_stopLoop(player)
			player:SetAttribute("RadioOpen", false)
		end
	end

	local function openChannel(player: Player, stack: ItemStack)
		open[player] = {
			stack = stack,
			stop = S.Noise:continuous(function(): Vector3?
				local root = E:_root(player)
				return if root then root.Position else nil
			end, Balance.Noise.radio, "radio", player),
		}
		E:_startLoop(player, "radio_chiado", function(): BasePart?
			return if open[player] then E:_root(player) else nil
		end)
		player:SetAttribute("RadioOpen", true)
	end

	-- chamado pelo serviço Radio a cada transmissão
	function E._radioSpend(_self: any, player: Player)
		local stack = S.Inventory:has(player, "radio")
		if stack then
			(S.Inventory :: any):drain(player, stack, TALK_SECONDS / E:_capacity(player, "radio"))
			E:_animate(player, "raise")
		end
	end

	return {
		items = {
			radio = {
				primary = function(player: Player, stack: ItemStack)
					if (stack.charge or 0) <= 0 then
						E:_toast(player, "O rádio está sem carga.", "bad")
						return
					end
					Sfx.to(player, "radio_ptt")
					Net.fire(player, "OpenScreen", "Radio") -- a roda de mensagens é do cliente; a frase volta por RadioSend
				end,
				secondary = function(player: Player, stack: ItemStack)
					if not stack.on and (stack.charge or 0) <= 0 then
						E:_toast(player, "O rádio está sem carga.", "bad")
						return
					end
					stack.on = not stack.on
					S.Inventory:sync(player)
					E:_animate(player, "use")
					Sfx.to(player, if stack.on then "radio_ptt" else "radio_fim")
				end,
			},
		},
		-- O estado do canal segue o objeto: largar, dar, ser capturado ou acabar a bateria fecha o chiado sozinho.
		tick = function(_exp: Api.Expedition, dt: number)
			for player, entry in table.clone(open) do
				local member = S.Crew:member(player)
				local held = false
				for _, stack in S.Inventory:items(player) do
					held = held or stack == entry.stack
				end
				if not held or not entry.stack.on or not member or member.status ~= "active" then
					closeChannel(player)
				end
			end
			for _, member in S.Crew:active() do
				local player = member.player
				local stack = S.Inventory:has(player, "radio")
				for _, other in S.Inventory:items(player) do
					if other.id == "radio" and other.on then
						stack = other
					end
				end
				if stack and (stack.charge or 0) > 0 then
					local rate = if stack.on then 1 else STANDBY
					if not (S.Inventory :: any):drain(player, stack, rate * dt / E:_capacity(player, "radio")) then
						stack.on = false
						S.Inventory:sync(player)
						Sfx.to(player, "radio_fim")
						E:_toast(player, "O rádio ficou sem carga.", "bad")
					elseif stack.on and not open[player] then
						openChannel(player, stack)
					end
				end
			end
		end,
		forget = closeChannel,
		begin = function()
			for player in table.clone(open) do
				closeChannel(player)
			end
		end,
	}
end
