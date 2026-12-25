local base = rime_api.get_user_data_dir() .. "/"
local geo = {}
local function loadrows(f, tab)
  for line in f:lines() do
    local w,p,d = line:match("^([^\t]+)\t([^\t]+)\t([a-z]+)$")
    if w then
      for _,key in ipairs({"f"..p:gsub(" ",""),"d"..d}) do
        tab[key] = tab[key] or {}
        table.insert(tab[key],w)
      end
    end
  end
  f:close()
end
return function(input,seg,env)
  if #input < 2 or not seg:has_tag("abc") then return end
  local key = (env.engine.schema.schema_id == "luna_pinyin_simp" and "f" or "d") .. input:gsub("'", "")
  local personal,seen = {},{}
  local f=io.open(base.."buci.tsv","r")
  if not f then return end
  local enabled = f:read("*l") == "#geo=1"
  loadrows(f,personal)
  local function emit(tab,q)
    for _,w in ipairs(tab[key] or {}) do
      if not seen[w] then
        local c=Candidate("buci",seg.start,seg._end,w,"")
        c.quality=q
        yield(c)
        seen[w]=true
      end
    end
  end
  emit(personal,90)
  if enabled then
    if not next(geo) then
      local g=io.open(base.."buci_geo.tsv","r")
      if g then loadrows(g,geo) end
    end
    emit(geo,1)
  end
end
