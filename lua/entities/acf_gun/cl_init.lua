
include("shared.lua")

local ACE_GunInfoWhileSeated = CreateClientConVar("ace_gun_info_while_seated", 0, true, false)

local RED_HOT_TEMPERATURE = 525
local FULL_GLOW_TEMPERATURE = 1100

local GunHeatGlowMaterial = CreateMaterial("ACE_GunHeatGlow", "UnlitGeneric", {
	["$basetexture"] = "models/debug/debugwhite",
	["$model"] = "1",
	["$translucent"] = "1",
	["$vertexcolor"] = "1",
	["$vertexalpha"] = "1",
	["$additive"] = "1"
})

local DrawOverheatGlow
local UpdateOverheatSmoke

killicon.Add("acf_gun", "HUD/killicons/acf_gun", ACE.KillIconColor)

function ENT:Initialize()

	self.BaseClass.Initialize( self )

	self.LastFire	= 0
	self.Reload	= 1
	self.CloseTime  = 1
	self.Rate	= 1
	self.RateScale  = 1
	self.FireAnim	= self:LookupSequence( "shoot" )
	self.CloseAnim  = self:LookupSequence( "load" )
	self.LastThink  = 0
end

-- copied from base_wire_entity: DoNormalDraw's notip arg isn't accessible from ENT:Draw defined there.
function ENT:Draw()

	local lply = LocalPlayer()
	local hideBubble = not ACE_GunInfoWhileSeated:GetBool() and IsValid(lply) and lply:InVehicle()

	self.BaseClass.DoNormalDraw(self, false, hideBubble)
	DrawOverheatGlow(self)
	Wire_Render(self)

	if self.GetBeamLength and (not self.GetShowBeam or self:GetShowBeam()) then
		-- Every SENT that has GetBeamLength should draw a tracer. Some of them have the GetShowBeam boolean
		Wire_DrawTracerBeam( self, 1, self.GetBeamHighlight and self:GetBeamHighlight() or false )
	end

end

-- Applies custom caliber collision and visuals. Checked from Think so it also
-- covers late joiners and a client physics object that has been lost.
local function UpdateCaliberScale(Gun)
	local Scale = Gun:GetNWFloat("ACE_ModelScale", 1)
	if Scale == 1 then return end
	if Gun.ACE_AppliedScale == Scale and IsValid(Gun:GetPhysicsObject()) then return end
	if not Gun:ACE_ApplyScaledCollision(Scale) then return end

	local Phys = Gun:GetPhysicsObject()
	Phys:EnableMotion(false)
	Phys:Sleep()

	local Mat = Matrix()
	Mat:Scale(Vector(Scale, Scale, Scale))
	Gun:EnableMatrix("RenderMultiply", Mat)
	Gun:SetRenderBounds(Gun:GetCollisionBounds())
	Gun:DrawShadow(false)

	Gun.ACE_AppliedScale = Scale
end

DrawOverheatGlow = function(Gun)
	local Temperature = Gun:GetNWFloat("ACE_GunTemperature", 20)
	if Temperature <= RED_HOT_TEMPERATURE then return end

	local HeatScale = math.Clamp(
		(Temperature - RED_HOT_TEMPERATURE) / (FULL_GLOW_TEMPERATURE - RED_HOT_TEMPERATURE),
		0,
		1
	)

	render.MaterialOverride(GunHeatGlowMaterial)
	render.SetColorModulation(1, 0.025 + HeatScale * 0.12, 0.003)
	render.SetBlend(0.12 + HeatScale * 0.3)
	Gun:DrawModel()
	render.SetBlend(1)
	render.SetColorModulation(1, 1, 1)
	render.MaterialOverride()
end

local function GetGunMuzzle(Gun)
	local Attachment = "muzzle"
	local Classes = ACE.Classes and ACE.Classes.GunClass
	local ClassData = Classes and Classes[Gun:GetNWString("Class", "")]
	local LongBarrel = ClassData and ClassData.longbarrel

	if LongBarrel and Gun:GetBodygroup(LongBarrel.index) == LongBarrel.submodel then
		Attachment = LongBarrel.newpos
	end

	local AttachmentID = Gun:LookupAttachment(Attachment)
	if AttachmentID and AttachmentID > 0 then
		local Muzzle = Gun:GetAttachment(AttachmentID)
		if Muzzle and Muzzle.Pos then
			return Muzzle.Pos, Muzzle.Ang and Muzzle.Ang:Forward() or Gun:GetForward()
		end
	end

	return Gun:WorldSpaceCenter() + Gun:GetForward() * Gun:BoundingRadius(), Gun:GetForward()
end

UpdateOverheatSmoke = function(Gun)
	local Temperature = Gun:GetNWFloat("ACE_GunTemperature", 20)
	if Temperature <= RED_HOT_TEMPERATURE then
		Gun.ACE_NextOverheatSmoke = nil
		return
	end

	if Gun:WaterLevel() == 3 then return end

	local CaliberMM = math.max(Gun:GetNWFloat("ACE_VisualCaliber", Gun:GetNWInt("Caliber", 1)) * 10, 1)
	local CaliberScale = math.Clamp(math.sqrt(CaliberMM / 20), 0.45, 3.5)
	local HeatScale = math.Clamp(
		(Temperature - RED_HOT_TEMPERATURE) / (FULL_GLOW_TEMPERATURE - RED_HOT_TEMPERATURE),
		0,
		1
	)

	local Now = CurTime()
	local Interval = math.Clamp(0.65 / CaliberScale, 0.12, 0.65)
	if Gun.ACE_NextOverheatSmoke and Now < Gun.ACE_NextOverheatSmoke then return end
	Gun.ACE_NextOverheatSmoke = Now + Interval

	local Origin, Direction = GetGunMuzzle(Gun)
	local Emitter = ParticleEmitter(Origin)
	if not Emitter then return end

	local ParticleCount = math.Clamp(math.ceil(CaliberScale * 1.5), 1, 6)
	local GunVelocity = Gun:GetVelocity()

	for _ = 1, ParticleCount do
		local Smoke = Emitter:Add("particles/smokey", Origin + Direction * 2)
		if Smoke then
			local ParticleScale = CaliberScale * math.Rand(0.8, 1.2)

			Smoke:SetVelocity(
				Direction * math.Rand(8, 18)
				+ GunVelocity * 0.55
				+ VectorRand() * (4 * ParticleScale)
				+ Vector(0, 0, 12 + HeatScale * 18)
			)
			Smoke:SetLifeTime(0)
			Smoke:SetDieTime(math.Rand(1.4, 2.1) + HeatScale * 0.45)
			Smoke:SetStartAlpha(35 + HeatScale * 15)
			Smoke:SetEndAlpha(0)
			Smoke:SetStartSize(2.5 * ParticleScale)
			Smoke:SetEndSize(15 * ParticleScale)
			Smoke:SetRoll(math.Rand(0, 360))
			Smoke:SetRollDelta(math.Rand(-0.15, 0.15))
			Smoke:SetAirResistance(30)
			Smoke:SetGravity(Vector(0, 0, 18 + HeatScale * 18))
			Smoke:SetColor(75 + HeatScale * 10, 75 + HeatScale * 8, 75 + HeatScale * 5)
		end
	end

	Emitter:Finish()
end

-- The client physics object does not follow the entity by itself (same approach
-- as ace_scalability). Unscaled guns return nothing and keep default behaviour.
function ENT:CalcAbsolutePosition(Position, Angles)
	if not self.ACE_AppliedScale then return end

	local Phys = self:GetPhysicsObject()
	if IsValid(Phys) then
		Phys:SetPos(self:GetPos())
		Phys:SetAngles(self:GetAngles())
		Phys:EnableMotion(false)
		Phys:Sleep()
	end

	return Position, Angles
end

function ENT:Think()

	self.BaseClass.Think( self )

	UpdateCaliberScale( self )
	UpdateOverheatSmoke( self )

	local SinceFire = CurTime() - self.LastFire
	self:SetCycle( math.min( SinceFire * self.Rate / self.RateScale, 1 ) )
	if CurTime() > self.LastFire + self.CloseTime and self.CloseAnim then
		-- Reset only on an actual sequence change: re-resetting every Think restarts the
		-- close animation each tick, which strobes the gun (seen on auto first-load guns).
		if self:GetSequence() ~= self.CloseAnim then
			self:ResetSequence( self.CloseAnim )
		end
		local cycle = ( SinceFire - self.CloseTime ) * self.Rate / self.RateScale
		self:SetCycle( math.min( cycle, 1 ) )
		self.Rate = 1 / math.max( self.Reload - self.CloseTime, 0.05 ) -- Base anim time is 1s, rate is in 1/10 of a second
		-- Once the close animation has finished, freeze playback so nothing can advance or
		-- loop it between Thinks; the clamped SetCycle above pins the finished pose.
		self:SetPlaybackRate( cycle >= 1 and 0 or self.Rate )
	end

end

function ENT:Animate( _, ReloadTime, LoadOnly )

	if self.CloseAnim and self.CloseAnim > 0 then
		self.CloseTime = math.max(ReloadTime-0.75,ReloadTime * 0.75)
	else
		self.CloseTime = ReloadTime
		self.CloseAnim = nil
	end

	self:ResetSequence( self.FireAnim )
	self:SetCycle( 0 )
	self.RateScale = self:SequenceDuration()
	if LoadOnly then
		self.Rate = 1000000
	else
		self.Rate = 1 / math.Clamp(self.CloseTime,0.1,1.5)	--Base anim time is 1s, rate is in 1/10 of a second
	end
	self:SetPlaybackRate( self.Rate )
	self.LastFire = CurTime()
	self.Reload = ReloadTime

end

function ACE_GunGUICreate( Table )

	acemenupanel:CPanelText("Name", Table.name, "DermaDefaultBold")

	local GunDisplay = acemenupanel.CData.DisplayModel

	GunDisplay = vgui.Create( "DModelPanel", acemenupanel.CustomDisplay )
	GunDisplay:SetModel( Table.model )
	GunDisplay:SetCamPos( Vector( 250, 500, 250 ) )
	GunDisplay:SetLookAt( Vector( 0, 0, 0 ) )
	GunDisplay:SetFOV( 20 )
	GunDisplay:SetSize(acemenupanel:GetWide(),acemenupanel:GetWide())
	GunDisplay.LayoutEntity = function() end
	acemenupanel.CustomDisplay:AddItem( GunDisplay )

	-- Subclass selector: only show it when this class has multiple variants.
	local Subclasses = ACE.GetGunSubclasses and ACE.GetGunSubclasses(Table.gunclass) or {}
	local SelectedSubclass = Table.subclass or "Standard"
	if #Subclasses > 1 then
		local SubclassCombo = vgui.Create("DComboBox", acemenupanel.CustomDisplay)
		SubclassCombo:SetValue(SelectedSubclass)
		SubclassCombo:SetSize(acemenupanel.CustomDisplay:GetWide(), 28)
		for _, Name in ipairs(Subclasses) do SubclassCombo:AddChoice(Name) end
		SubclassCombo.OnSelect = function(_, _, Name)
			if Name == SelectedSubclass then return end
			local Preset = ACE.GetGunSubclassPreset(Table.gunclass, Name, Table.caliber)
			if not Preset then return end
			RunConsoleCommand("acemenu_subclass", Name)
			RunConsoleCommand("acemenu_id", Preset.id)
			RunConsoleCommand("acemenu_caliber", "0")
			acemenupanel:UpdateDisplay(Preset)
		end
		acemenupanel.CustomDisplay:AddItem(SubclassCombo)
	end

	-- Slider bounds and interpolation are scoped to the selected subclass.
	if not Table.rack and isnumber(Table.caliber) then
		local Minimum, Maximum = ACE.GetGunCaliberBounds(Table.gunclass, SelectedSubclass)
		if Minimum and Maximum and Minimum > 0 and Maximum >= Minimum then
			local PreviewLabel = vgui.Create("DLabel", acemenupanel.CustomDisplay)
			PreviewLabel:SetDark(true)
			PreviewLabel:SetWrap(true)
			PreviewLabel:SetAutoStretchVertical(true)
			PreviewLabel:SetSize(acemenupanel.CustomDisplay:GetWide(), 42)

			local CaliberSlider = vgui.Create("DNumSlider", acemenupanel.CustomDisplay)
			CaliberSlider:SetText("Continuous caliber (mm)")
			CaliberSlider:SetMin(Minimum * 10)
			CaliberSlider:SetMax(Maximum * 10)
			CaliberSlider:SetDecimals(1)
			CaliberSlider:SetSize(acemenupanel.CustomDisplay:GetWide(), 35)
			CaliberSlider.OnValueChanged = function(_, Millimeters)
				Millimeters = math.Clamp(Millimeters, Minimum * 10, Maximum * 10)
				RunConsoleCommand("acemenu_caliber", string.format("%.1f", Millimeters))
				RunConsoleCommand("acemenu_subclass", SelectedSubclass)
				local Preview, ModelScale = ACE.InterpolateGunPreset(Table.id, Millimeters / 10, SelectedSubclass)
				if not Preview then return end
				PreviewLabel:SetText(string.format(
					"Preview: %.1fmm | %.1fkg | %s",
					Preview.caliber * 10, Preview.weight or 0, Preview.name or Table.name
				))
				if IsValid(GunDisplay.Entity) then
					GunDisplay:SetModel(Preview.model)
					if IsValid(GunDisplay.Entity) then GunDisplay.Entity:SetModelScale(ModelScale, 0) end
				end
			end
			acemenupanel.CustomDisplay:AddItem(CaliberSlider)
			acemenupanel.CustomDisplay:AddItem(PreviewLabel)
			CaliberSlider:SetValue(Table.caliber * 10)
		else
			RunConsoleCommand("acemenu_caliber", "0")
		end
	else
		RunConsoleCommand("acemenu_caliber", "0")
	end

	local GunClass = ACE.Classes.GunClass[Table.gunclass]
	acemenupanel:CPanelText("ClassDesc", GunClass.desc)
	acemenupanel:CPanelText("GunDesc", Table.desc)
	acemenupanel:CPanelText("Caliber", "Caliber: " .. (Table.caliber * 10) .. "mm")
	acemenupanel:CPanelText("Weight", "Weight: " .. Table.weight .. "kg")
	acemenupanel:CPanelText("Year", "Year: " .. Table.year)

	if Table.rack then -- if it is missile
		if Table.seekcone then acemenupanel:CPanelText("SeekCone", "Seek Cone: " .. Table.seekcone .. " degrees") end
		if Table.viewcone then acemenupanel:CPanelText("ViewCone", "View Cone: " .. Table.viewcone .. " degrees") end

		if Table.guidelay then acemenupanel:CPanelText("GuiDelay", "Minimum delay to start maneuvers: " .. Table.guidelay .. " seconds")
		else acemenupanel:CPanelText("GuiDelay", "With a guidance, this ordnance will start to do maneuvers with no delays") end


		if Table.guidance and #Table.guidance > 0 then

			local guitxt = ""
			for _, guidance in ipairs(Table.guidance) do
				if guidance ~= "Dumb" then
					guitxt = guitxt .. "- " .. guidance .. "\n"
				end
			end

			if guitxt ~= "" then
				acemenupanel:CPanelText("Guidances", "\nAvailable guidances: \n" .. guitxt )
			end
		end

		if Table.fuses and #Table.fuses > 0 then

			local guitxt = ""
			for _, fuses in ipairs(Table.fuses) do
				guitxt = guitxt .. "- " .. fuses .. "\n"
			end

			acemenupanel:CPanelText("Fuses", "Available fuses: \n" .. guitxt )
		end

	else -- if gun
		local RoundVolume = math.pi * (Table.caliber / 2) ^ 2 * Table.round.maxlength
		local RoF = 60 / (((RoundVolume / 500 ) ^ 0.60 ) * GunClass.rofmod * (Table.rofmod or 1)) --class and per-gun use same var name
		acemenupanel:CPanelText("Firerate", "RoF: " .. math.Round(RoF, 1) .. " rounds/min")

		if Table.maxrof then
			acemenupanel:CPanelText("Max_Rof", "Maximum RoF: " .. Table.maxrof .. " rounds/min")
		end
		if Table.magsize then acemenupanel:CPanelText("Magazine", "Magazine: " .. Table.magsize .. " rounds\nReload: " .. Table.magreload .. " s") end
		acemenupanel:CPanelText("Spread", "Spread: " .. (GunClass.spread * 1.5) .. " degrees")
		acemenupanel:CPanelText("Spread_Gunner", "Spread with gunner: " .. GunClass.spread .. " degrees")

	end

	acemenupanel.CustomDisplay:PerformLayout()

end
