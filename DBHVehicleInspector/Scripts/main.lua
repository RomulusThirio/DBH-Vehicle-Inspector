-- DBH Vehicle Inspector v5
local function log(s) print("[DBHVI] "..s.."\n") end
local function safe(f)
    local ok,v=pcall(f)
    if ok then return v end
end
local function valid(x) return x and safe(function() return x:IsValid() end) end
local function name(x) return x:GetFName():ToString() end
local function cls(x) return valid(x) and name(x:GetClass()) or "-" end
local function prop(o,k) return safe(function() return o:GetPropertyValue(k) end) end
local function vehicle(x)
    for i=1,6 do
        if not valid(x) then return end
        local c=x:GetClass()
        while valid(c) do
            if name(c)=="AVS_Template_Vehicle_C" then return x end
            c=c:GetSuperStruct()
        end
        x=safe(function() return x:GetAttachParentActor() end)
    end
end
local function label(s)
    return (s:gsub("_C$",""):gsub("^BP_",""):gsub("^Car",""):gsub("_"," ")
        :gsub("(%l)(%u)","%1 %2"):gsub(" FL$"," Front Left"):gsub(" FR$"," Front Right")
        :gsub(" BL$"," Rear Left"):gsub(" BR$"," Rear Right"))
end
local function list(car,remaining,total)
    local seen,empty,wrong={}, {}, {}
    local possible,byName,byAddress={},{},{}
    local n=0
    local function visit(actor,depth)
        if depth>5 then return end
        local slots=prop(actor,"CarEquipableComponents")
        if not slots then return end
        slots:ForEach(function(_,elem)
            local slot=elem:get()
            if not valid(slot) or seen[slot:GetAddress()] then return end
            seen[slot:GetAddress()]=true
            local original=prop(slot,"InitialCarEquipableActorClass")
            local expected=valid(original) and original or prop(slot,"CarEquipableActorClass")
            local part=prop(slot,"AttachedCarEquipableActor")
            local correct=prop(slot,"IsOriginalPart")
            local id=valid(expected) and name(expected) or "-"
            log(name(slot).." expected="..id.." fitted="..cls(part).." original="..tostring(correct))
            local function classfield(k)
                local v=prop(slot,k)
                return valid(v) and name(v) or "-"
            end
            log("detail "..name(slot).." parent="..cls(actor).." initial="..classfield("InitialCarEquipableActorClass")
                .." default="..classfield("CarEquipableActorClass").." tuning="..classfield("TuningCarEquipable")
                .." removable="..tostring(prop(slot,"CanBeRemoved")).." type="..tostring(prop(slot,"CarPart")))
            local record={empty=not valid(part),title=valid(expected) and (id:match("^BP_Plate_%d+_C$") and "License plate" or label(id)) or nil}
            byAddress[slot:GetAddress()]=record
            local key=name(slot)
            if byName[key]~=nil then byName[key]=false else byName[key]=record end
            if valid(expected) then
                n=n+1
                if not valid(part) then
                    local title=id:match("^BP_Plate_%d+_C$") and "License plate" or label(id)
                    empty[#empty+1]=title
                    if correct==true then possible[#possible+1]=title end
                elseif correct==false and cls(part)~=id then
                    wrong[#wrong+1]=label(id).." (replace)"
                end
            end
            if valid(part) then visit(part,depth+1) end
        end)
    end
    visit(car,0)
    log("slots="..n.." empty="..#empty.." mismatched="..#wrong.." HUD="..remaining)
    for _,k in ipairs({"MapEquipable","MapComponentEquipable","DetachedParts","AttachedActors"}) do
        local map=prop(car,k)
        if map then
            local count=safe(function() return map:GetArrayNum() end) or safe(function() return #map end)
            log(k.." size="..tostring(count))
        end
    end
    local function mapped()
        local map=prop(car,"MapComponentEquipable")
        if not map or #map~=total then return end
        local matched,used,missing=0,{},{}
        local function resolve(param)
            local x=param:get()
            if valid(x) then return byAddress[x:GetAddress()],name(x) end
            local k=safe(function() return x:ToString() end) or tostring(x)
            return byName[k],k
        end
        map:ForEach(function(k,v)
            local a,ka=resolve(k)
            local b,kb=resolve(v)
            local entry=a or b
            log("map "..ka.." -> "..kb)
            if entry and not used[entry] and not (a and b and a~=b) then
                used[entry]=true
                matched=matched+1
                if entry.empty then missing[#missing+1]=entry.title or "Unidentified part" end
            end
        end)
        log("mapped="..matched.." empty="..#missing)
        if matched==total and #missing==remaining then table.sort(missing); return missing end
    end
    local ok,result=pcall(mapped)
    if ok and result then return result end
    if not ok then log("map error "..tostring(result)) end
    if n~=total or #empty+#wrong~=remaining then
        table.sort(possible)
        if #possible==0 or #possible>remaining then return {"Parts not yet identified"} end
        local rows={"Check these slots"}
        for _,v in ipairs(possible) do rows[#rows+1]=v end
        if #possible<remaining then rows[#rows+1]="Unidentified: "..(remaining-#possible) end
        return rows
    end
    for _,v in ipairs(wrong) do empty[#empty+1]=v end
    table.sort(empty)
    return empty
end
local active
local function pages(header,items)
    local counts,keys={},{}
    local hint=items[1]=="Check these slots"
    if hint then header=header.."\nCheck these slots" end
    for i=hint and 2 or 1,#items do
        local k=items[i]
        if not counts[k] then keys[#keys+1]=k end
        counts[k]=(counts[k] or 0)+1
    end
    local out={}
    local total=math.max(1,math.ceil(#keys/7))
    for page=1,total do
        local lines={header}
        for i=7*page-6,math.min(#keys,7*page) do
            local k=keys[i]
            lines[#lines+1]=k..(counts[k]>1 and (" x"..counts[k]) or "")
        end
        if total>1 then lines[#lines+1]="[<]  "..page.." / "..total.."  [>]" end
        out[page]=table.concat(lines,"\n")
    end
    return out
end
local function clear()
    local a=active
    active=nil
    if a and valid(a.row) then a.row:RemoveFromParent() end
end
local function inspect()
    if active then clear(); return end
    local pc=require("UEHelpers").GetPlayerController()
    if not valid(pc) then return end
    local target=pc.ItemTargeted
    local car=vehicle(target)
    log("aim="..cls(target).." car="..cls(car))
    for _,w in ipairs(FindAllOf("WBP_OnFocus_C") or {}) do
        local t=valid(w) and w.OriginalTextBlock
        if valid(t) then
            local s=t:GetText():ToString()
            local a,b=s:match("^%s*(%d+)%s*/%s*(%d+)%s*$")
            local p,box=t,nil
            for i=1,20 do
                if not valid(p) then break end
                if not p:IsVisible() then box=nil; break end
                if cls(p)=="VerticalBox" and not box then box=p end
                p=p:GetParent()
            end
            if box and a and tonumber(b)>0 and tonumber(a)<=tonumber(b) then
                local missing=tonumber(b)-tonumber(a)
                log("visible "..s)
                local msg=missing==0 and "All original parts fitted" or ("Missing parts: "..missing)
                local entries={}
                if car and missing>0 then
                    local ok,items=pcall(list,car,missing,tonumber(b))
                    if not ok then log("slots error "..tostring(items))
                    elseif items then entries=items end
                end
                local panels=pages(msg,entries)
                msg=panels[1]
                local row=StaticConstructObject(StaticFindObject("/Script/UMG.TextBlock"),t:GetOuter())
                assert(valid(row),"TextBlock unavailable")
                safe(function() row:SetFont(t.Font) end)
                row:SetText(FText(msg))
                row:SetVisibility(4)
                assert(valid(box:AddChildToVerticalBox(row)),"no slot")
                local current={row=row,panels=panels,page=1}
                active=current
                log("added "..msg)
                local function check()
                    if active~=current then return end
                    local keep=safe(function()
                        return valid(t) and valid(pc) and valid(target) and valid(pc.ItemTargeted)
                            and pc.ItemTargeted:GetAddress()==target:GetAddress()
                            and t:GetText():ToString()==s and w.SuccessHorizontalBox:IsVisible()
                    end)
                    if not keep then clear(); return end
                    ExecuteWithDelay(300,function() ExecuteInGameThread(check) end)
                end
                ExecuteWithDelay(1500,function() ExecuteInGameThread(check) end)
                return
            end
        end
    end
    log("no visible counter")
end
RegisterKeyBind(Key.J,function()
    ExecuteInGameThread(function()
        local ok,e=pcall(inspect)
        if not ok then log("error "..tostring(e)) end
    end)
end)
local function navigate(delta)
    ExecuteInGameThread(function()
        local a=active
        if not a or #a.panels<2 or not valid(a.row) then return end
        a.page=(a.page-1+delta)%#a.panels+1
        a.row:SetText(FText(a.panels[a.page]))
    end)
end
RegisterKeyBind(Key.LEFT,function() navigate(-1) end)
RegisterKeyBind(Key.RIGHT,function() navigate(1) end)
log("v5 ready")
