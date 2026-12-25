--!strict
-- Filled in by tools/bake_meshes.luau from the uploaded .rbxm packages.
-- Empty means the build falls back to the runtime loader (or to plain parts).
local Baked = {}

Baked.Parts = {} :: { { file: string, name: string, mesh: number, size: { number } } }

function Baked.find(key: string): { file: string, name: string, mesh: number, size: { number } }?
	for _, entry in ipairs(Baked.Parts) do
		local base = entry.file:gsub('%.rbxm$', ''):gsub('%.rbxmx$', '')
		if base == key then
			return entry
		end
	end
	return nil
end

return Baked
