--!nocheck
--[[
	GodAim / AdapterRegistry
	Finds the first adapter module (child of the Adapters folder) whose
	IsSupported() returns true. Adapters are tried in descending Priority.
	Nothing is guessed: if no adapter claims the game, GodAim reports
	"unsupported" and stays idle.
]]

local Registry = {}

function Registry.Detect(folder)
	if not folder then
		return nil, "No Adapters folder"
	end

	local defs = {}
	for _, mod in folder:GetChildren() do
		if mod:IsA("ModuleScript") then
			local ok, def = pcall(require, mod)
			if ok and type(def) == "table" and type(def.IsSupported) == "function" and type(def.Create) == "function" then
				def._module = mod.Name
				table.insert(defs, def)
			else
				warn(("[GodAim] adapter '%s' is invalid: %s"):format(mod.Name, tostring(def)))
			end
		end
	end
	table.sort(defs, function(a, b)
		return (a.Priority or 0) > (b.Priority or 0)
	end)

	for _, def in defs do
		local okS, supported = pcall(def.IsSupported)
		if okS and supported then
			local okC, adapter = pcall(def.Create)
			if okC and type(adapter) == "table" then
				adapter.Name = adapter.Name or def.Name or def._module
				return adapter, adapter.Name
			end
			warn(("[GodAim] adapter '%s' failed to Create: %s"):format(def._module, tostring(adapter)))
		end
	end
	return nil, "No adapter in this game reported support"
end

return Registry
