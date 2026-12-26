-- DBH Vehicle Inspector | read-only HUD discovery
local function log(s) print("[DBHVI] "..s.."\n") end
local function safe(f)
    local ok,v=pcall(f)
    if ok then return v end
end
local function valid(o) return o and safe(function() return o:IsValid() end) end
local function name(o) return o:GetFName():ToString() end
local function inspect()
    local seen,widgets={},{}
    local function describe(o,depth)
        if not valid(o) or seen[o:GetAddress()] then return end
        seen[o:GetAddress()]=true
        local c=o:GetClass()
        log("object "..name(o).." : "..name(c))
        for i=1,6 do
            if not valid(c) or not name(c):match("_C$") then break end
            local fields={}
            c:ForEachProperty(function(p)
                local k=safe(function() return name(p) end) or p:GetName()
                local typ=safe(function() return p:GetClass():GetFName():ToString() end)
                    or safe(function() return p:GetClass():GetName() end) or "unknown"
                fields[#fields+1]=k..":"..typ
                if typ=="ObjectProperty" and depth>0 then
                    local ref=safe(function() return o:GetPropertyValue(k) end)
                    if valid(ref) then
                        local label=k.." -> "..name(ref:GetClass())
                        log(label)
                        local low=label:lower()
                        if low:find("car") or low:find("vehic") or low:find("target") or low:find("interact") or low:find("equipable") then
                            safe(function() describe(ref,depth-1) end)
                        end
                    end
                end
            end)
            log(name(c).." fields "..table.concat(fields,", "))
            local funcs={}
            c:ForEachFunction(function(f) funcs[#funcs+1]=name(f) end)
            log(name(c).." functions "..table.concat(funcs,", "))
            c=c:GetSuperStruct()
        end
    end
    log("scan start")
    for _,w in ipairs(FindAllOf("UserWidget") or {}) do
        if valid(w) and safe(function() return w:IsVisible() end) then
            local cn=name(w:GetClass())
            widgets[cn]=true
            if cn:lower():find("vehicle") or cn:lower():find("carinfo") then
                local ok,e=pcall(describe,w,2)
                if not ok then log(tostring(e)) end
            end
        end
    end
    for k in pairs(widgets) do log("widget "..k) end
    local found=0
    for _,t in ipairs(FindAllOf("TextBlock") or {}) do
        if valid(t) and safe(function() return t:IsVisible() end) then
            local s=safe(function() return t:GetText():ToString() end)
            local a,b=string.match(s or "","^%s*(%d+)%s*/%s*(%d+)%s*$")
            if a and tonumber(b)>10 then
                found=found+1
                log("counter candidate "..name(t).." "..a.."/"..b)
                local parent=t
                for i=1,6 do
                    parent=parent:GetOuter()
                    if not valid(parent) then break end
                    log("outer "..name(parent:GetClass()))
                    if name(parent:GetClass()):match("_C$") then
                        local ok,e=pcall(describe,parent,2)
                        if not ok then log(tostring(e)) end
                        break
                    end
                end
            end
        end
    end
    local pc=require("UEHelpers").GetPlayerController()
    if valid(pc) then
        local ok,e=pcall(describe,pc.Pawn,1)
        if not ok then log(tostring(e)) end
    end
    log("scan finished, candidate counters: "..found)
end
RegisterKeyBind(Key.J,function()
    ExecuteInGameThread(function()
        local ok,e=pcall(inspect)
        if not ok then log("scan error "..tostring(e)) end
    end)
end)
log("ready; aim at a vehicle and press J")
