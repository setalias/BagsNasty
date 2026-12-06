dofile("sv.lua")
local out = io.open("harvest.tsv", "w")
local function clean(s) return (tostring(s or ""):gsub("[\t\r\n]", " ")) end
for id, it in pairs(BagsNastyHarvest.items) do
  local use = ""
  for _, l in ipairs(it.lines or {}) do
    local t = type(l) == "table" and (l.leftText or l[1]) or l
    if type(t) == "string" and t:find("^Use:") then use = t end
  end
  out:write(table.concat({id, clean(it.name), it.classID or "", it.subclassID or "", it.quality or "", it.sellPrice or "",
    it.bindType or "", it.maxStack or "", clean(use), clean(it.spell or "")}, "\t"), "\n")
end
out:close()
local L = io.open("learned.txt", "w")
for id in pairs((BagsNastyDB.learned or {}).items or {}) do L:write(id, "\n") end
L:close()
local k = io.open("keep.txt", "w")
for id in pairs(BagsNastyDB.keep or {}) do k:write(id, "\n") end
k:close()
-- sample a lines entry
for id, it in pairs(BagsNastyHarvest.items) do
  if it.lines and it.lines[2] then
    local l = it.lines[2]
    print(id, type(l), type(l)=="table" and (l.leftText or l[1]) or l)
    break
  end
end
