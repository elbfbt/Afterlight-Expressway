--!strict
local Pack={}
Pack.BYTES=9
function Pack.encode(items)
    local b=buffer.create(#items*Pack.BYTES)
    for i,a in ipairs(items) do
        local o=(i-1)*Pack.BYTES
        buffer.writeu8(b,o,a.id)
        buffer.writeu16(b,o+1, math.clamp(math.floor(a.s*8+.5),0,65535))
        buffer.writei16(b,o+3,math.floor(a.x*64+.5))
        buffer.writeu16(b,o+5,math.floor(a.v*16+.5))
        buffer.writeu8(b,o+7,(a.signal+1)+(if a.brake then 4 else 0))
        buffer.writeu8(b,o+8,a.paint+(a.kind-1)*6)
    end
    return b
end
function Pack.decode(b:buffer)
    local n=buffer.len(b)
    if n%Pack.BYTES~=0 then return {} end
    local out={}
    for o=0,n-1,Pack.BYTES do
        local p=buffer.readu8(b,o+8)-1
        local f=buffer.readu8(b,o+7)
        table.insert(out,{
            id=buffer.readu8(b,o),s=buffer.readu16(b,o+1)/8,
            x=buffer.readi16(b,o+3)/64,v=buffer.readu16(b,o+5)/16,
            signal=f%4-1,brake=f>=4,paint=(p%6)+1,kind=math.floor(p/6)+1,
        })
    end
    return out
end
return Pack
