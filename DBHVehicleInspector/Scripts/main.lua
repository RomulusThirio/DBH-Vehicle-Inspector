-- DBH Vehicle Inspector | read-only HUD discovery
local function log(s) print("[DBHVI] "..s.."\n") end
local function safe(f)
    local ok,v=pcall(f)
    if ok then return v end
end
local function valid(o) return o and safe(function() return o:IsValid() end) end
local function name(o) return o:GetFName():ToString() end
local rows={}
local function inspect()
    local seen={}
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
    local pc=require("UEHelpers").GetPlayerController()
    if not valid(pc) or not valid(pc.Pawn) then return end
    local function report(o,d)
        local ok,e=pcall(describe,o,d)
        if not ok then log(tostring(e)) end
    end
    local function show(w)
        local t=w.OriginalTextBlock
        if not valid(t) then return end
        local s=t:GetText():ToString()
        local a,b=s:match("^%s*(%d+)%s*/%s*(%d+)%s*$")
        if not a or tonumber(b)<1 or tonumber(a)>tonumber(b) then return end
        local p,box=t,nil
        for i=1,20 do
            if not valid(p) then break end
            local cn=name(p:GetClass())
            log(s.." parent "..cn.." "..name(p).." visible="..tostring(p:IsVisible()))
            if not p:IsVisible() then return end
            if cn=="VerticalBox" and not box then box=p end
            p=p:GetParent()
        end
        local size=safe(function() return t:GetCachedGeometry() end)
        local lib=StaticFindObject("/Script/UMG.Default__SlateBlueprintLibrary")
        if size and valid(lib) then
            local dims=safe(function() return lib:GetLocalSize(size) end)
            if dims and (dims.X<=0 or dims.Y<=0) then return end
        end
        local missing=tonumber(b)-tonumber(a)
        local msg=missing==0 and "All original parts fitted" or ("Missing parts: "..missing)
        log("visible "..s.." "..msg)
        if not box then error("No VerticalBox") end
        local row=StaticConstructObject(StaticFindObject("/Script/UMG.TextBlock"),t:GetOuter())
        if not valid(row) then error("TextBlock unavailable") end
        safe(function() row:SetFont(t.Font) end)
        row:SetText(FText(msg))
        row:SetVisibility(4)
        local slot=box:AddChildToVerticalBox(row)
        if not valid(slot) then error("Could not add row") end
        rows[#rows+1]={row=row,source=t,count=s}
        log("added count row")
    end
    for _,w in ipairs(FindAllOf("WBP_OnFocus_C") or {}) do
        if valid(w) then
            local ok,e=pcall(show,w)
            if not ok then log("panel error "..tostring(e)) end
        end
    end
    report(pc,1)
    safe(function() report(pc:GetHUD(),1) end)
    safe(function() report(pc.Pawn.AttachableComponent,1) end)
    local origin=pc.Pawn:K2_GetActorLocation()
    local candidates={}
    local function consider(actor)
        if not valid(actor) or actor:GetAddress()==pc.Pawn:GetAddress() then return end
        if candidates[actor:GetAddress()] then return end
        local v=actor:K2_GetActorLocation()
        local d=(origin.X-v.X)^2+(origin.Y-v.Y)^2+(origin.Z-v.Z)^2
        if d<1500^2 then candidates[actor:GetAddress()]={actor=actor,d=d} end
    end
    for _,class in ipairs({"Pawn","CarEquipableV2_C","CarWheelFL_C","CarSeatDriver_C","CarMovableHood_C","CarGlassFront_C"}) do
        local list=safe(function() return FindAllOf(class) end) or {}
        log(class.." instances "..#list)
        for _,v in ipairs(list) do
            safe(function() if class=="Pawn" then consider(v) else consider(v:GetOwner()) end end)
        end
    end
    local sorted={}
    for _,item in pairs(candidates) do sorted[#sorted+1]=item end
    table.sort(sorted,function(a,b) return a.d<b.d end)
    for i=1,math.min(4,#sorted) do
        local car=sorted[i].actor
        log("nearby "..name(car:GetClass()).." cm "..math.floor(math.sqrt(sorted[i].d)))
        report(car,1)
        safe(function()
            local components=car:K2_GetComponentsByClass(StaticFindObject("/Script/Engine.ActorComponent"))
            local types={}
            components:ForEach(function(_,element)
                local comp=element:get()
                local cn=name(comp:GetClass())
                if cn:match("_C$") then
                    log("component "..name(comp).." "..cn)
                    if not types[cn] then types[cn]=true; report(comp,1) end
                end
            end)
        end)
    end
    log("scan finished")
end
local function clear()
    for _,entry in ipairs(rows) do
        safe(function() if valid(entry.row) then entry.row:RemoveFromParent() end end)
    end
    rows={}
end
RegisterKeyBind(Key.J,function()
    ExecuteInGameThread(function()
        if #rows>0 then clear(); return end
        local ok,e=pcall(inspect)
        if not ok then log("scan error "..tostring(e)) end
        if #rows>0 then
            local active=rows
            ExecuteWithDelay(5000,function()
                ExecuteInGameThread(function() if rows==active then clear() end end)
            end)
        end
    end)
end)
log("v2 ready; aim at a vehicle and press J")
