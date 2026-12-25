--!nocheck
-- Executa tests/*.spec.luau. Uso: lune run tools/sim/runner.luau [filtro]
local fs = require("@lune/fs")
local process = require("@lune/process")

local filter = process.args[1]
local passed, failed, failures = 0, 0, {}
local started = os.clock()
local names = fs.readDir("tests")
table.sort(names)
for _, name in names do
	if name:match("%.spec%.luau$") and (not filter or name:find(filter, 1, true)) then
		print("■ " .. name)
		local t = {}
		function t.ok(value, message)
			if not value then
				error(message or "esperava verdadeiro", 2)
			end
		end
		function t.eq(a, b, message)
			if a ~= b then
				error((message or "diferente") .. ": " .. tostring(a) .. " ~= " .. tostring(b), 2)
			end
		end
		function t.near(a, b, eps, message)
			if math.abs(a - b) > (eps or 1e-3) then
				error((message or "fora da tolerância") .. ": " .. tostring(a) .. " vs " .. tostring(b), 2)
			end
		end
		function t.throws(fn, message)
			if pcall(fn) then
				error(message or "esperava erro", 2)
			end
		end
		function t.test(title, fn)
			local at = os.clock()
			local ok, err = xpcall(fn, function(e)
				return tostring(e) .. "\n" .. debug.traceback("", 2)
			end)
			local ms = (os.clock() - at) * 1000
			if ok then
				passed += 1
				print(string.format("  ✓ %s (%.0f ms)", title, ms))
			else
				failed += 1
				table.insert(failures, name .. " › " .. title .. "\n" .. tostring(err))
				print(string.format("  ✗ %s (%.0f ms)", title, ms))
			end
		end
		local ok, err = pcall(function()
			require("../../tests/" .. name:gsub("%.luau$", ""))(t)
		end)
		if not ok then
			failed += 1
			table.insert(failures, name .. " não carregou\n" .. tostring(err))
		end
	end
end
for _, failure in failures do
	print("\n✗ " .. failure)
end
print(string.format("\n%d passaram, %d falharam (%.1f s)", passed, failed, os.clock() - started))
process.exit(if failed > 0 then 1 else 0)
