local root = rime_api.get_user_data_dir().."/"
local version,dict=nil,{}
local function reload()
  local f=io.open(root.."buci_library.tsv","r")
  if not f then return end
  local rev=f:read("*l")
  if rev and rev~=version then
    local nextdict={}
    for line in f:lines() do
      local w,p,d,cat,score,stamp,deleted=line:match("^([^\t]+)\t([a-z ]+)\t([a-z]+)\t([^\t]+)\t(%d+)\t(%d+)\t(%d+)$")
      if w and deleted=="0" then
        for _,k in ipairs({"f"..p:gsub(" ",""),"d"..d}) do
          local list=nextdict[k] or {}
          list[#list+1]={w,tonumber(score),tonumber(stamp)}
          nextdict[k]=list
        end
      end
    end
    for _,list in pairs(nextdict) do
      if #list>1 then table.sort(list,function(a,b) if a[2]==b[2] then return a[3]>b[3] end return a[2]>b[2] end) end
    end
    dict,version=nextdict,rev
  end
  f:close()
end
return function(input,seg,env)
  if #input<2 or not seg:has_tag("abc") then return end
  reload()
  local key=(env.engine.schema.schema_id=="luna_pinyin_simp" and "f" or "d")..input:gsub("'","")
  local seen={}
  for _,row in ipairs(dict[key] or {}) do
    if not seen[row[1]] then
      local c=Candidate("buci",seg.start,seg._end,row[1],"")
      c.quality=row[2]
      yield(c)
      seen[row[1]]=true
    end
  end
end

