return function(roster,menu)
local bars=CreateClientConVar("ufe_health_bars","1",true,false,"Show targeted NPC and opponent health",0,1)
local white,black=color_white,Color(11,11,20)
local gold,steel=Color(255,193,36),Color(210,222,232)
local gloss=Material("vgui/gradient-u")
local glow=Material("sprites/light_glow02_add")
local art,fonts={},{}
local function sheet(key)
    local m=art[key]
    if not m then
        m=Material("ufe/tuner/fight/"..key..".png","smooth")
        art[key]=m
    end
    return m
end
local function font(size,clock)
    local id="UFEFight"..(clock and "Clock" or "Label")..size
    if not fonts[id] then
        surface.CreateFont(id,{font=clock and "Arial Black" or "Microsoft YaHei",size=size,
            weight=900,extended=true,antialias=true})
        fonts[id]=true
    end
    return id
end
local function caption(s,x,y,size,width,align,color,outline)
    local px=math.max(12,math.Round(size))
    local face=font(px)
    surface.SetFont(face)
    local w=surface.GetTextSize(s)
    while w>width and px>12 do
        px=math.max(12,math.min(px-1,math.floor(px*width/w)))
        face=font(px)
        surface.SetFont(face)
        w=surface.GetTextSize(s)
    end
    if w>width then
        local n=utf8.len(s)
        repeat n=n-1 until n<=1 or surface.GetTextSize(utf8.sub(s,1,n).."…")<=width
        s=utf8.sub(s,1,n).."…"
    end
    draw.SimpleTextOutlined(s,face,x,y,color or white,align,1,math.max(1,math.Round(size*.061)),outline or black)
    return math.min(w,width)
end

-- Screen coordinates run from the outside of each half towards the clock.
-- Mirror graphics and fill direction, but keep text upright.
local function side(edge,top,k,flip)
    local sign=flip and -1 or 1
    local function X(x)return math.Round(edge+sign*x*k)end
    local function Y(y)return math.Round(top+y*k)end
    local function uv(tex,x,y,w,h,u,v,a,b,c)
        local l,r=X(x),X(x+w)
        if flip then l,r,u,a=r,l,a,u end
        surface.SetMaterial(tex)
        surface.SetDrawColor(c or white)
        surface.DrawTexturedRectUV(l,Y(y),r-l,Y(y+h)-Y(y),u,v,a,b)
    end
    local function slice(id,x,y,w,h,s,t,a,b,c)
        local m=sheet(id)
        uv(m,x,y,w,h,(s+.5)/m:Width(),(t+.5)/m:Height(),(a-.5)/m:Width(),(b-.5)/m:Height(),c)
    end
    local function quad(a,b,l,r,y,z,c,mat)
        local x1,x2,x3,x4=X(a),X(b),X(l),X(r)
        if flip then x1,x2,x3,x4=x2,x1,x4,x3 end
        if mat then surface.SetMaterial(mat) else draw.NoTexture() end
        surface.SetDrawColor(c)
        surface.DrawPoly({{x=x1,y=Y(y),u=0,v=0},{x=x2,y=Y(y),u=1,v=0},
            {x=x4,y=Y(z),u=1,v=1},{x=x3,y=Y(z),u=0,v=1}})
    end
    local function clip(a,b)
        if not a then render.SetScissorRect(0,0,0,0,false) return end
        if flip then a,b=b,a end
        render.SetScissorRect(X(a),0,X(b),ScrH(),true)
    end
    return X,Y,slice,quad,clip
end

local aliases={gudon="gudo",tyrant="tai",agul2="agul",gaia2="gaia"}
local function portrait(key,x,y,w,h,slice)
    local d=roster[key]
    if d.g=="fe3" then
        local n=string.match(d.n,"^[^_]+")
        slice("fe3_"..(aliases[n] or n),x,y,w,h,0,21,56,78)
    else
        local size=d.g=="fe0" and 64 or 256
        slice(key,x,y,w,h,0,0,size,size)
    end
end
local function fighter(e)
    return IsValid(e) and e.IsUFE and e:Health()>0
end
-- Keep the last hit visible while the main gauge follows server health.
local function life(e,key,hp,max)
    local now=CurTime()
    local value=math.Clamp(hp/max,0,1)
    local b=e.UFEBarLoss
    if not b or b.key~=key or b.max~=max or now-b.seen>1 or value>b.hp then
        b={key=key,max=max,hp=value,top=value,hit=now}
        e.UFEBarLoss=b
    elseif value<b.hp then
        b.top,b.hit,b.hp=b.trail,now,value
    end
    b.seen=now
    b.trail=value+(b.top-value)*math.Clamp((b.hit+.60-now)/.42,0,1)
    return value,b.trail
end

local function stats(e)
    local key=e:GetUFEForm()
    if not roster[key] then key=e.UFEId end
    local d=roster[key]
    local hp,max=e:Health(),math.max(1,e:GetMaxHealth())
    local value,trail=life(e,key,hp,max)
    local tier,energy=e:GetUFEPowerTier(),e:GetUFEChargeLevel()*.01
    -- Charge is sent in whole percents. The tier changes at the exact cost.
    if d.gauge and d.gauge[tier] then energy=math.max(energy,d.gauge[tier]/d.gauge[#d.gauge]) end
    return key,e:GetNWString("UFEVariant",menu.lang.text(d.label)),hp.." / "..max,value,energy,e:GetUFEStunLevel()*.01,tier,d.gauge,trail
end

local function classic(e,edge,mid,k,flip)
    local X,Y,slice,q,clip=side(edge,17*k,k,flip)
    local key,name,val,hp,energy,stun,_,_,trail=stats(e)
    local n=math.abs(mid-edge)/k-99
    local a=flip and 2 or 0
    local fill=hp<.25 and Color(247,55,28) or Color(251,166,24)
    -- The small tabs precede a long inward-anchored life bar. The lower
    -- rail follows the opponent's actual stagger, including its decay.
    q(1,80,1,80,12,92,Color(25,40,61,180),gloss)
    q(3,80,1,78,89,92,steel)
    portrait(key,0,0,80,92,slice)
    q(92,n-9,102,n,33,51,Color(52,52,65,175))
    q(92,n-9,102,n,31,48,steel)
    q(95,n-10,103,n-3,33,46,Color(63,62,64))
    if trail>hp then
        clip(95+(1-trail)*(n-98),n)
        q(95,n-10,103,n-3,33,46,Color(222,49,23))
        clip()
    end
    clip(95+(1-hp)*(n-98),n)
    q(95,n-10,103,n-3,33,46,fill)
    q(95,n-10,100,n-6,33,41,Color(255,250,170,210),gloss)
    clip()
    local tail=n-(n-100)*.61
    q(tail,n+9,tail+8,n+4,53,64,steel)
    q(tail+3,n+6,tail+9,n+3,54,62,Color(72,74,78))
    if stun>0 then
        clip(n+5-(n-tail+2)*stun,n+6)
        q(tail+3,n+6,tail+9,n+3,54,62,Color(223,26,38))
        q(tail+3,n+6,tail+8,n+4,54,59,Color(255,185,179,178),gloss)
        clip()
    end
    q(n-45,n-9,n-31,n+6,14,31,steel)
    q(n-41,n-10,n-31,n+3,17,30,Color(74,82,98))
    q(n-12,n+6,n+1,n+21,29,47,Color(122,133,142))
    for i=0,2 do
        local r=n-52-33*i
        q(r-31,r-3,r-19,r+9,14,31,Color(56,57,67))
        q(r-28,r-4,r-18,r+6,15,29,Color(176,185,201))
        if energy*3>i then
            clip(r+6-34*math.min(energy*3-i,1),r+7)
            q(r-28,r-4,r-18,r+6,15,29,Color(0,132,112))
            clip()
        end
        q(r-28,r-4,r-23,r+1,15,22,Color(235,249,255,135),gloss)
    end
    caption(name,X(91),Y(14),26*k,(n-249)*k,a,white)
    caption(val,X(108),Y(61),15*k,(tail-110)*k,a,white,Color(41,43,56))
end

local function rebirth(e,edge,mid,k,flip)
    local X,Y,slice,q,clip=side(edge,0,k,flip)
    local _,name,val,hp,energy,_,tier,limits,trail=stats(e)
    local w=math.abs(mid-edge)/k
    local y=ScrH()/k-77
    local span=w-166
    slice("fer_1",42,28,span,46,0,0,137,40,black)
    slice("fer_1",42,28,span,46,0,0,137,40)
    slice("fer_1",56,36,span-29,27,8,174,127,197,Color(184,150,72,148))
    if energy>0 then
        clip(52,54+energy*(span-24))
        slice("fer_1",56,36,span-29,27,8,46,127,69)
        clip()
    end
    local full=tier>=(limits and #limits or 3)
    local u=(full or tier==1) and 227 or 196
    local v=(full or tier==2) and 196 or 155
    local _,_,digit=side(X(33),0,k,false)
    digit("fer_1",-14,35,31,38,u,v,u+28,v+31,black)
    digit("fer_1",-15,33,31,38,u,v,u+28,v+31)
    local len=w-99
    for j=1,3 do slice("fer_2",0,y,len,54,18,7,224,40,black) end
    slice("fer_2",0,y,len,54,18,7,224,40)
    slice("fer_2",len*.01,y+5,len*.146,32,226,92,256,112)
    local start=len*.103
    if trail>hp then
        clip(start+len*.84*(1-trail),len)
        slice("fer_2",start,y+8,len*.84,34,39,52,213,73,Color(255,65,43))
        clip()
    end
    if hp>0 then
        clip(start+len*.84*(1-hp),len)
        slice("fer_2",start,y+8,len*.84,34,39,52,213,73,hp<.25 and Color(255,82,61) or white)
        clip()
    end
    local dir=flip and 2 or 0
    caption(string.upper(name),X(len*.28),Y(y+3),22*k,len*.71*k,dir,white,Color(20,20,84))
    caption(val,X(len*.29),Y(y+47),16*k,len*.63*k,dir,steel,Color(20,20,58))
end
local function zero(e,edge,k,flip)
    local X,Y,slice,q,clip=side(edge,ScrH()-50*k,k,flip)
    local key,name,val,hp,energy,_,tier,limits,trail=stats(e)
    slice("fe0_corner",0,-14,64.4,64,0,0,64,64)
    slice("fe0_frame",64,18,176,32,0,96,176,128)
    slice("fe0_light",0,-14,62,64,0,0,62,64,Color(115,215,255,230))
    portrait(key,0,-14,64,64,slice)
    -- Red/orange damage trail behind the green band. Use the individual
    -- energy thresholds rather than assuming equal thirds.
    local function slab(c)
        q(70,126,75,137,25,29,c)
        q(75,199,81,205,29,35,c)
    end
    slab(Color(83,44,27))
    if trail>hp then
        clip(70+(1-trail)*135,205)
        slab(Color(242,88,16))
        clip()
    end
    clip(70+(1-hp)*135,205)
    slab(Color(191,210,19))
    q(70,126,75,137,25,29,Color(255,248,143,165),gloss)
    q(75,199,78,202,29,32,Color(255,248,143,125),gloss)
    clip()
    for x=73,198,4 do
        local t=x<125 and 25 or 29
        q(x,x+.45,x+35-t,x+35.45-t,t,35,Color(79,49,10,51))
    end
    local last=0
    for i=1,limits and #limits or 3 do
        local part=limits and limits[i]/limits[#limits] or i/3
        local a,b=205-122*part,205-122*last
        q(a,b-.4,a+4,b+3.6,36,40,black)
        if energy>last then
            clip(205-122*energy,210)
            if i==1 then
                slice("fe0_power",a,36,b-a+4,4,0,0,128,4)
            else
                q(a,b-.4,a+4,b+3.6,36,40,i==2 and Color(33,202,24) or Color(246,201,40))
            end
            clip()
        end
        last=part
    end
    local dir=flip and 2 or 0
    local used=caption(val,X(201),Y(20),6.8*k,54*k,2-dir,tier>0 and white or steel)
    caption(name,X(68),Y(15),8.5*k,130*k-used,dir,white)
end

local function clock(style,x,k,elapsed)
    local y=style==1 and 70*k or ScrH()-(style==2 and 49 or 24)*k
    local time=string.format("%d:%02d",math.floor(elapsed/60),math.floor(elapsed%60))
    if style==1 then
        for _,flip in ipairs({false,true}) do
            local _,_,_,q=side(x,y,k,flip)
            q(0,88,0,35,-3,56,Color(36,38,42,192))
            q(0,86,0,34,-4,52,steel)
            q(0,82,0,31,-4,48,Color(47,48,52))
            q(0,74,0,29,-4,42,Color(156,163,169))
            q(68,117,85,100,-40,-22,steel)
            q(85,100,67,81,-22,-4,Color(55,59,68))
            q(73,110,86,96,-36,-22,Color(88,93,102))
            q(0,55,0,89,-31,0,Color(239,210,127))
            q(0,89,0,56,0,33,Color(127,83,40))
            q(0,50,0,79,-27,0,Color(133,82,17))
            q(0,79,0,50,0,28,Color(220,179,102))
            q(0,47,0,74,-23,0,Color(82,57,38))
            q(0,74,0,47,0,24,Color(64,47,27))
            q(0,46,0,70,-20,0,Color(50,158,216))
            q(0,70,0,46,0,20,Color(46,130,200))
            q(0,46,0,70,-20,0,Color(171,233,255,175),gloss)
        end
    end
    if style==3 and #time<=5 then
        local _,_,slice=side(x,y,k,false)
        draw.RoundedBox(11*k,x-22*k,y-11*k,44*k,22*k,Color(184,197,182))
        draw.RoundedBox(10*k,x-21*k,y-10*k,42*k,20*k,Color(20,63,30))
        render.PushFilterMag(TEXFILTER.POINT)
        local width=#time==4 and 10 or 8
        local pos=-width*(#time-.54)/2
        for i=1,#time do
            local n=tonumber(string.sub(time,i,i)) or 10
            local u,v=n%6*10,n>=6 and 18 or 0
            local w=n==10 and .46 or 1
            slice("fe0_clock",pos,-9,width*w,18,u,v,u+10*w,v+18)
            pos=pos+width*w
        end
        render.PopFilterMag()
        return
    end
    local small=style==3
    local size=small and 11 or style==2 and 32 or 39
    if #time>4 then size=size*4/#time end
    local ink=small and Color(170,244,161) or white
    local shadow=small and Color(28,55,42) or Color(23,35,97)
    draw.SimpleTextOutlined(time,font(math.max(14,math.Round(size*k)),true),x,y,ink,1,1,math.max(1,math.Round(k*(small and .65 or 2))),shadow)
end

local keys={{"J","X",-1,0,Color(248,103,206)},{"K","Y",0,-1,Color(29,239,178)},
    {"L","B",1,0,Color(255,82,66)},{"I","A",0,1,Color(101,176,255)}}
local function button(px,py,radius,k,tag,col,lit,flash)
    local function disk(r,c)
        draw.RoundedBox(r,px-r,py-r,r*2,r*2,c)
    end
    if lit then
        surface.SetMaterial(glow)
        surface.SetDrawColor(col.r,col.g,col.b,220)
        surface.DrawTexturedRect(px-radius*3,py-radius*3,radius*6,radius*6)
        for j=1,3 do
            disk(radius+j*k*3,Color(col.r,col.g,col.b,(60+flash*45)/j))
        end
    end
    disk(radius+1.5*k,black)
    disk(radius,lit and col or Color(111,116,123))
    disk(radius-2*k,lit and Color(col.r*.32,col.g*.27,col.b*.3) or black)
    if flash>0 then disk(radius-3*k,Color(col.r,col.g,col.b,flash*120)) end
    draw.SimpleTextOutlined(tag,font(math.max(12,math.Round(radius*1.25)),true),px,py,lit and white or steel,1,1,1,black)
end

function menu.finishHUD(p,names,pad)
    local k=math.min(ScrW()/1280,ScrH()/720)
    local x,y=ScrW()*.318,175*k
    local pick=p:GetNWInt("ufe_pick",0)
    local left=math.Clamp((p:GetNWFloat("ufe_deadline",0)-CurTime())/math.max(.01,p:GetNWFloat("ufe_window",1.6)),0,1)
    local pulse=.14+.12*math.sin(CurTime()*12)
    for i,d in ipairs(keys) do
        local px,py=x+53*k*d[3],y+46*k*d[4]
        local on=names[i] and (pick==0 or pick==i)
        -- Light the available keys in succession, without discarding early inputs.
        local beat=1-left-(i-1)*.067
        local flash=pick==i and 1 or on and math.max(pulse,1-math.abs(beat)*8) or 0
        local radius=(pick==i and 24 or 19+2*flash)*k
        button(px,py,radius,k,d[pad and 2 or 1],d[5],on,flash)
        if names[i] then
            local tx=px+30*k*d[3]
            caption(menu.lang.text(names[i]),tx,py+31*k*d[4],20*k,216*k,1-d[3],pick==i and gold or on and white or steel)
        end
    end
    local page=p:GetNWString("ufe_page","")
    if page~="" then
        caption((pad and "LB  " or "Ctrl  ")..page.."  ›",x+44*k,y-45*k,17*k,127*k,0,white)
    end
    menu.rect(x-23*k,y-3*k,46*k,6*k,black)
    menu.rect(x-22*k,y-2*k,44*k*left,4*k,gold)
end

function menu.chargeHUD(p,style,text,pad)
    local k=math.min(ScrW()/1280,ScrH()/720)
    local edge=ScrW()*.5-math.min(ScrW()*.4785,655*k)
    local bar=math.min(ScrW()/480,ScrH()/270)
    local side=p:GetNWInt("ufe_side",0)
    local arrows=side==0 and {"↑","↔","↓"} or side>0 and {"→","↓","←"} or {"←","↓","→"}
    for j,line in ipairs(string.Explode("\n",text)) do
        if line:sub(1,1)=="@" then
            caption((pad and "LB  " or "Ctrl  ")..line:sub(2).."  ›",edge+54*k,(59+34*j)*k,18*k,128*k,0,white)
            break
        end
        local i=tonumber(string.sub(line,1,1))
        local active=string.sub(line,2,2)=="+"
        local col=active and Color(157,244,136) or Color(154,157,169)
        local x,y=edge+68*k,(59+34*j)*k
        local tag=keys[i][pad and 2 or 1]
        if style==3 then
            x,y=ScrW()*.5-164*bar,ScrH()-47*bar
            tag=arrows[i].." + "..(pad and "B" or "L")
        end
        local w=style==3 and 72 or 34
        if style==3 then
            draw.RoundedBox(7*k,x-w*k*.5,y-14*k,w*k,28*k,Color(10,33,35,236))
            caption(tag,x,y,22*k,w*k,1,col)
        else
            button(x,y,14*k,k,tag,keys[i][5],active,active and .28 or 0)
        end
        caption(menu.lang.text(string.sub(line,3)),x+(w*.5+8)*k,y,21*k,335*k,0,active and white or steel)
    end
end

hook.Add("HUDPaint","ufe_health_bars",function()
    local p=LocalPlayer()
    if not bars:GetBool() or vgui.CursorVisible() or not IsValid(p) then return end
    local driver=p:GetNWEntity("ufe_drive")
    local e=IsValid(driver) and driver or p:GetEyeTrace().Entity
    if not fighter(e) then return end
    local foe=e:GetNWEntity("UFECurrentOpponent")
    if e==driver and fighter(p:GetNWEntity("ufe_duel")) then foe=p:GetNWEntity("ufe_duel") end
    local style=e==driver and menu.finishOptions(p) and 1 or menu.fightStyle(roster[e.UFEId].g)
    local mid=math.floor(ScrW()*.5)
    local k=math.min(ScrW()/1280,ScrH()/720)
    if style==3 then k=math.min(ScrW()/480,ScrH()/270) end
    local half=style==3 and 240*k or math.min(mid*.957,655*k)
    local function drawSide(actor,flip)
        local x=flip and mid+half or mid-half
        if style==1 then classic(actor,x,mid,k,flip)
        elseif style==2 then rebirth(actor,x,mid,k,flip)
        else zero(actor,x,k,flip) end
    end
    drawSide(e,false)
    if fighter(foe) then
        drawSide(foe,true)
        local since=math.max(e:GetNWFloat("UFEFightSince",0),foe:GetNWEntity("UFECurrentOpponent")==e and foe:GetNWFloat("UFEFightSince",0) or 0)
        clock(style,mid,k,since>0 and math.max(0,CurTime()-since) or 0)
    end
end)
end
