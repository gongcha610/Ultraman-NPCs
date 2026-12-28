TOOL.Category="ufe.tuner.category"
TOOL.Name="#tool.ufe_tuner.name"
TOOL.Command=nil
TOOL.ConfigName=""
TOOL.Information={{name="left"},{name="right"}}

function TOOL:LeftClick()
    if SERVER then hook.Run("UFEOpenTuner",self:GetOwner()) end
    return true
end

function TOOL:RightClick(tr)
    local e=tr.Entity
    if not IsValid(e) or not (e.IsUFE or e.UFEUnit) then return false end
    if SERVER then
        local p=self:GetOwner()
        if p:KeyDown(IN_SPEED) then hook.Run("UFEControl",p,e)
        else net.Start("ufe_control") net.WriteEntity(e) net.Send(p) end
    end
    return true
end

function TOOL.BuildCPanel(panel)
    hook.Run("UFEBuildTunerPanel",panel)
end
