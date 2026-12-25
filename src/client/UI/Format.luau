--!strict
-- Números como se escreve no Brasil. Puro.
local Format = {}

function Format.thousands(value: number): string
	local digits = tostring(math.floor(math.abs(value) + 0.5))
	local grouped = digits:reverse():gsub("(%d%d%d)", "%1."):reverse()
	if grouped:sub(1, 1) == "." then
		grouped = grouped:sub(2)
	end
	return if value <= -0.5 then "-" .. grouped else grouped
end

function Format.vales(value: number): string
	return `{Format.thousands(value)} {if math.floor(value + 0.5) == 1 then "vale" else "vales"}`
end

function Format.clock(seconds: number): string
	local whole = math.max(0, math.floor(seconds))
	return string.format("%02d:%02d", whole // 60, whole % 60)
end

function Format.frequency(value: number): string
	return (string.format("%.1f", value):gsub("%.", ","))
end

return Format
