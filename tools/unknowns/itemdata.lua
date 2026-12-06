local ns = {}
local chunk = loadfile(arg[1] or "ItemData.lua")
chunk("BagsNasty", ns)
local D = ns.ItemData
local f = io.open("itemdata.tsv", "w")
for k, v in pairs(D.makes or {}) do f:write("makes\t", k, "\t", v, "\n") end
for k, v in pairs(D.summons or {}) do f:write("summons\t", k, "\t", v.drops or 0, "\n") end
for k, v in pairs(D.sameAs or {}) do f:write("sameAs\t", k, "\t", v, "\n") end
f:close()
