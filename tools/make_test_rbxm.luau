-- Builds a small synthetic .rbxm so tools/bake_meshes.luau can be tested offline.
local fs = require('@lune/fs')
local r = require('@lune/roblox')

local m = r.Instance.new('Model')
m.Name = 'coupe_body'
local p = r.Instance.new('MeshPart')
p.Name = 'Body'
p.Size = r.Vector3.new(7.26, 4.92, 16.5)
p.MeshId = 'rbxassetid://123456789'
p.Parent = m

fs.writeFile('/tmp/rbxmtest/coupe_body.rbxm', r.serializeModel({ m }))
print('wrote test rbxm')
