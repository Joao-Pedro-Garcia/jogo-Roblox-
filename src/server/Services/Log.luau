--!strict
-- Diagnóstico com repetição controlada: o mesmo erro em laço não inunda o console.
local Log = { history = {} :: { { level: string, tag: string, message: string, at: number, count: number } } }
local LIMIT = 200
local REPEAT_WINDOW = 10

local function push(level: string, tag: string, message: string)
	local now = os.clock()
	for index = #Log.history, math.max(1, #Log.history - 12), -1 do
		local entry = Log.history[index]
		if entry.level == level and entry.tag == tag and entry.message == message and now - entry.at < REPEAT_WINDOW then
			entry.count += 1
			return
		end
	end
	table.insert(Log.history, { level = level, tag = tag, message = message, at = now, count = 1 })
	if #Log.history > LIMIT then
		table.remove(Log.history, 1)
	end
	local line = `[{tag}] {message}`
	if level == "info" then
		print(line)
	else
		warn(if level == "error" then `ERRO {line}` else line)
	end
end

function Log:info(tag: string, message: string)
	push("info", tag, message)
end
function Log:warn(tag: string, message: string)
	push("warn", tag, message)
end
function Log:error(tag: string, message: string)
	push("error", tag, message)
end

return Log
