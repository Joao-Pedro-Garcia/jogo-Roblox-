--!strict
-- Nome sendo apagado pela Arquivista: some letra por letra, do fim para o começo. Mesma conta do servidor (Inventory), para as
-- duas etiquetas da mesma pessoa nunca discordarem. Regra pura.
local NameMask = {}

NameMask.BLANK = "▇"

function NameMask.apply(name: string, fraction: number): string
	if fraction <= 0 then
		return name
	end
	local letters: { string } = {}
	for _, code in utf8.codes(name) do
		table.insert(letters, utf8.char(code))
	end
	local kept = math.ceil(#letters * (1 - math.min(fraction, 1)))
	for index = kept + 1, #letters do
		letters[index] = NameMask.BLANK
	end
	return table.concat(letters)
end

return NameMask
