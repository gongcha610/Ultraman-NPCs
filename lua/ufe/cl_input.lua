-- Read the controller only while this player is using the changer or driving a fighter.
return function(weapon)
local mode=CreateClientConVar("ufe_input_mode","0",true,false,"Ultraman controls: 0 auto, 1 keyboard, 2 gamepad",0,2)
local pad={}
local lastPad=false
local exitAt,look
local function down(n) return input.IsButtonDown(JOYSTICK_FIRST_BUTTON+n-1) end
local function pov(n) return input.IsButtonDown(JOYSTICK_FIRST_POV_BUTTON+n) end
local function axis(n)
    local v=input.GetAnalogValue(n)/32768
    if math.abs(v)<.23 then return 0 end
    return (v>0 and v-.23 or v+.23)/.77
end
function pad.active()
    return mode:GetInt()==2 or mode:GetInt()==0 and lastPad
end
local function using(p)
    local w=p:GetActiveWeapon()
    return IsValid(w) and w:GetClass()==weapon
end
-- In Source's stock layout B reloads, Y toggles the flashlight and the D-pad
-- can undo props. Suppress those binds here without changing the user's keys.
hook.Add("PlayerBindPress","ufe_pad",function(p,bind,pressed,code)
    if code and code>=JOYSTICK_FIRST_BUTTON and code<=JOYSTICK_LAST
        and (IsValid(p:GetNWEntity("ufe_drive")) or using(p)) then return true end
end)
local face={IN_JUMP,IN_ATTACK2,IN_ATTACK,IN_USE,IN_DUCK,IN_SPEED,IN_ZOOM}
local keys={[KEY_H]=IN_ZOOM,[KEY_J]=IN_ATTACK,[KEY_K]=IN_USE,[KEY_I]=IN_JUMP,[KEY_L]=IN_ATTACK2}
hook.Add("CreateMove","ufe_pad",function(cmd)
    local p=LocalPlayer()
    if not IsValid(p) then return end
    local actor=p:GetNWEntity("ufe_drive")
    local drive=IsValid(actor)
    if not (drive or using(p)) or vgui.CursorVisible() or p:IsTyping() or gui.IsGameUIVisible() or gui.IsConsoleVisible() then
        if drive and vgui.CursorVisible() then cmd:SetButtons(bit.band(cmd:GetButtons(),bit.bnot(IN_ATTACK+IN_ATTACK2))) end
        exitAt,look=nil,nil
        return
    end
    local flags=cmd:GetButtons()
    if mode:GetInt()~=1 then
        local x,y,u,r=axis(ANALOG_JOY_X),axis(ANALOG_JOY_Y),axis(ANALOG_JOY_U),axis(ANALOG_JOY_R)
        local bits=0
        if drive then
            for i,key in ipairs(face) do if down(i) then bits=bit.bor(bits,key) end end
            if down(10) then bits=bit.bor(bits,IN_WALK) end
            if down(9) then
                exitAt=exitAt or RealTime()+.7
                if RealTime()>=exitAt then bits=bit.bor(bits,IN_RELOAD) end
            else exitAt=nil end
        else
            if down(1) then bits=IN_ATTACK
            elseif down(2) then bits=p:GetActiveWeapon():GetNWFloat("ufe_raise",0)>0 and IN_RELOAD or IN_ATTACK2 end
            exitAt=nil
        end
        if y<-.18 or pov(0) then bits=bit.bor(bits,IN_FORWARD) end
        if y>.18 or pov(2) then bits=bit.bor(bits,IN_BACK) end
        if x<-.18 or pov(3) then bits=bit.bor(bits,IN_MOVELEFT) end
        if x>.18 or pov(1) then bits=bit.bor(bits,IN_MOVERIGHT) end
        if bits~=0 or exitAt or x~=0 or y~=0 or u~=0 or r~=0 then
            lastPad=true
            cmd:SetImpulse(0)
            if drive then cmd:ClearMovement() end
            cmd:SetButtons(bits)
            local ang=look or cmd:GetViewAngles()
            local speed=engine.TickInterval()*170
            look=Angle(math.Clamp(ang.p+r*speed,-84,84),ang.y-u*speed,0)
            cmd:SetViewAngles(look)
            return
        end
    else exitAt=nil end
    look=nil
    if drive and mode:GetInt()~=2 then
        -- Keep the server actions shared with the pad. Aircraft still use Space to climb.
        if not actor.UFEUnit then
            if bit.band(flags,IN_JUMP)~=0 then flags=bit.bor(bit.band(flags,bit.bnot(IN_JUMP)),IN_ZOOM) end
            if input.IsKeyDown(KEY_G) then flags=bit.bor(flags,IN_ATTACK,IN_USE) end
            if input.IsKeyDown(KEY_F) then
                flags=bit.bor(flags,IN_JUMP)
                cmd:SetImpulse(0)
            end
        end
        for code,key in pairs(keys) do
            if input.IsKeyDown(code) then flags=bit.bor(flags,key) end
        end
        cmd:SetButtons(flags)
    end
    if flags~=0 or math.abs(cmd:GetMouseX())+math.abs(cmd:GetMouseY())>1 then lastPad=false end
end)
function pad.navigate(f,list)
    local ready,focus,wait=false,nil,0
    local tick=f.Think
    function f:Think()
        if tick then tick(self) end
        if mode:GetInt()==1 then return end
        local y=axis(ANALOG_JOY_Y)
        local move=(pov(0) or y<-.33) and -1 or (pov(2) or y>.33) and 1 or 0
        if not down(1) and not down(2) then ready=true end
        if ready and down(2) then self:Close() return end
        if not pad.active() and move==0 and not down(1) then return end
        lastPad=true
        if focus and focus:IsVisible() and move==0 then
            wait=0
            if ready and down(1) then ready=false focus:DoClick() end
            return
        end
        if RealTime()<wait then return end
        local items,index={},0
        for _,b in ipairs(list:GetCanvas():GetChildren()) do
            if b:IsVisible() then
                items[#items+1]=b
                if b==focus then index=#items end
            end
        end
        if focus then focus.padFocus=false end
        if #items==0 then focus=nil return end
        focus=items[math.Clamp(index+move,1,#items)]
        focus.padFocus=true
        list:ScrollToChild(focus)
        wait=RealTime()+.18
    end
end
return pad
end
