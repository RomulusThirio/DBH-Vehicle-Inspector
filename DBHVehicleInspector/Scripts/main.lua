-- DBH Vehicle Inspector v9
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
local function list(car,remaining,total,kit)
    local seen,empty,swaps={},{},{}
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
            local tune=classfield("TuningCarEquipable")
            if tune~="-" then
                kit.total=kit.total+1
                if cls(part)~=tune then
                    local title=label(tune:gsub("^BP_",""):gsub("^%w+_Imported_?",""))
                    title=title:gsub(" RL$"," Rear Left"):gsub(" RR$"," Rear Right")
                        :gsub(" L%d*$"," Left"):gsub(" R%d*$"," Right")
                    kit[#kit+1]=title..(valid(part) and " (replace)" or "")
                end
            end
            if correct==true and valid(expected) and prop(slot,"CanBeRemoved")==true then
                n=n+1
                local title=label(id)
                if id:match("^BP_Plate_%d+_C$") then title="License plate"
                elseif id:find("FrontBumper") then title="Front bumper"
                elseif id:find("RearBumper") then title="Rear bumper" end
                if not valid(part) then
                    empty[#empty+1]=title
                elseif cls(part)~=id then
                    swaps[#swaps+1]=title.." (non-stock)"
                end
            end
            if valid(part) then visit(part,depth+1) end
        end)
    end
    visit(car,0)
    log("original removable="..n.." empty="..#empty.." changed="..#swaps.." HUD="..remaining.."/"..total)
    table.sort(empty)
    table.sort(swaps)
    if n==total and #empty+#swaps==remaining then
        for _,v in ipairs(swaps) do empty[#empty+1]=v end
        return empty
    end
    if #empty==0 or #empty>remaining then return {"Parts not yet identified"} end
    local rows={"Check these slots"}
    for _,v in ipairs(empty) do rows[#rows+1]=v end
    if #empty<remaining then rows[#rows+1]="Unidentified: "..(remaining-#empty) end
    return rows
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
local function tuningText(w)
    return safe(function()
        local t=w.NbTuningParts
        if not valid(t) then return "" end
        local p=t
        for i=1,20 do
            if not valid(p) then break end
            if not p:IsVisible() then return "" end
            p=p:GetParent()
        end
        return t:GetText():ToString()
    end) or ""
end
local function imported(kit,status)
    local a,b=status:match("(%d+)%s*/%s*(%d+)")
    local count
    if a and tonumber(b)>0 and tonumber(a)<=tonumber(b) then count=tonumber(b)-tonumber(a) end
    if count==0 or status:lower():match("^%s*full kit%s*$") then return {"Imported - Full kit"} end
    if not kit then return {"Imported - Aim at vehicle body"} end
    table.sort(kit)
    if count then
        if #kit>count then return pages("Imported - Check slots",kit) end
        if count>#kit then kit[#kit+1]="Unidentified: "..(count-#kit) end
        return pages("Imported - Missing: "..count,kit)
    end
    if kit.total==0 then return {"Imported - No slots detected"} end
    if #kit==0 then return {"Imported - All detected parts fitted"} end
    return pages("Imported - Check slots",kit)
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
                local kit=car and {total=0} or nil
                if car then
                    local ok,items=pcall(list,car,missing,tonumber(b),kit)
                    if not ok then kit=nil; log("slots error "..tostring(items))
                    elseif items and missing>0 then entries=items end
                end
                local panels=pages("Original - "..msg,entries)
                local status=tuningText(w)
                log("imported HUD="..status.." detected="..(kit and kit.total or 0).." unmatched="..(kit and #kit or 0))
                local other=imported(kit,status)
                msg=panels[1]
                local row=StaticConstructObject(StaticFindObject("/Script/UMG.TextBlock"),t:GetOuter())
                assert(valid(row),"TextBlock unavailable")
                safe(function() row:SetFont(t.Font) end)
                row:SetText(FText(msg))
                row:SetVisibility(4)
                assert(valid(box:AddChildToVerticalBox(row)),"no slot")
                local current={row=row,panels=panels,page=1,other=other,otherPage=1}
                active=current
                log("added "..msg)
                local function check()
                    if active~=current then return end
                    local keep=safe(function()
                        return valid(t) and valid(pc) and valid(target) and valid(pc.ItemTargeted)
                            and pc.ItemTargeted:GetAddress()==target:GetAddress()
                            and tuningText(w)==status and t:GetText():ToString()==s and w.SuccessHorizontalBox:IsVisible()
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
        log("page "..a.page.."/"..#a.panels)
    end)
end
local function bind(key,fn)
    local ok,err=pcall(RegisterKeyBind,key,fn)
    if not ok then log("bind failed "..tostring(key).." "..tostring(err)) end
    return ok
end
local left=bind(Key.LEFT_ARROW or 0x25,function() navigate(-1) end)
local right=bind(Key.RIGHT_ARROW or 0x27,function() navigate(1) end)
local function switchKit()
    ExecuteInGameThread(function()
        local a=active
        if not a or not valid(a.row) then return end
        a.panels,a.other=a.other,a.panels
        a.page,a.otherPage=a.otherPage,a.page
        a.row:SetText(FText(a.panels[a.page]))
        log("kit "..a.panels[a.page])
    end)
end
local up=bind(Key.UP_ARROW or 0x26,switchKit)
local down=bind(Key.DOWN_ARROW or 0x28,switchKit)
log("v9 ready arrows="..tostring(left and right and up and down))
