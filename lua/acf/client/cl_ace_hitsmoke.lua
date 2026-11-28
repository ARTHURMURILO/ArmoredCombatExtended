-- Controls the smoke, sparks and flashes made by AP impact, penetration and ricochet effects on props.
-- World surfaces are only affected in one way: below spark mode 2, rounds that stop never spark.

ACE = ACE or {}

local SmokeMode = CreateClientConVar( "ace_prop_hit_smoke", "1", true, false, "Smoke from shells hitting props: 0 = none, 1 = reduced (scales with caliber), 2 = original.", 0, 2 )

local FadeStartCaliber = 2     -- cm. Reduced mode: smoke strength is 0 here...
local FullCaliber      = 10    -- cm. ...and full strength from here up. Smoke duration is also 1x at this size.
local MinScale         = 0.1   -- Anything fainter than this is not spawned at all.
local PuffInterval     = 0.5   -- Seconds before the same spot can smoke again.
local PuffRadiusSqr    = 100 * 100 -- Source units, squared.

local MinSizingCaliber = 0.5   -- cm. Floor for the scaling curves, so tiny projectiles don't get a zero duration.

local RecentPuffs = {}

local function GetSizingRatio( Caliber, Reference )
	return math.max( Caliber, MinSizingCaliber ) / Reference
end

--- Gets the smoke strength for one hit effect. Call once per effect, because a non-zero result in reduced mode is recorded.
-- @param Origin Vector Hit position.
-- @param Caliber number Shell caliber in cm.
-- @param OnProp boolean True if the hit surface is not the world.
-- @return number Alpha multiplier from 0 to 1. 0 means the smoke should not be spawned.
-- @return number Duration multiplier, which grows with caliber in reduced mode.
function ACE.GetHitSmokeScale( Origin, Caliber, OnProp )
	if not OnProp then return 1, 1 end

	local Mode = SmokeMode:GetInt()
	if Mode >= 2 then return 1, 1 end
	if Mode <= 0 then return 0, 0 end

	local Scale = math.Clamp( (Caliber - FadeStartCaliber) / (FullCaliber - FadeStartCaliber), 0, 1 )
	if Scale < MinScale then return 0, 0 end

	local Now = CurTime()

	for Index = #RecentPuffs, 1, -1 do
		local Puff = RecentPuffs[Index]

		if Now - Puff.Time >= PuffInterval or Now < Puff.Time then -- CurTime restarts on map change
			table.remove( RecentPuffs, Index )
		elseif Puff.Scale >= Scale and Puff.Origin:DistToSqr( Origin ) < PuffRadiusSqr then
			return 0, 0
		end
	end

	RecentPuffs[#RecentPuffs + 1] = { Origin = Origin, Time = Now, Scale = Scale }

	return Scale, math.sqrt( GetSizingRatio( Caliber, FullCaliber ) )
end

local SparkMode = CreateClientConVar( "ace_prop_hit_sparks", "1", true, false, "Sparks and flashes from shells: 0 = none on props, 1 = reduced on props, 2 = original. Below 2, rounds that stop never spark.", 0, 2 )

-- Sparks and flashes are already sized in proportion to caliber by the effect files.
-- These values scale that result, and add caliber scaling where the original used fixed numbers.
local ReferenceCaliber   = 2    -- cm.
local ReachMultiplier    = 0.25 -- Spark speed, and the length of streaks already sized by caliber.
local WidthMultiplier    = 0.6  -- Spark thickness.
local FlashMultiplier    = 0.3  -- Center flash and glow size.
local FlashAlpha         = 0.6
local ReferenceFlashLife = 0.08 -- Flash and glow duration in seconds at the reference caliber.
local SizeExponent       = 0.5  -- How fast fixed streak lengths and flash durations grow with caliber.
local LifeExponent       = 0.25 -- How fast spark lifetime grows with caliber.

-- A nil FlashLife keeps each flash's original duration.
local OriginalSparks = { Enabled = true, Reach = 1, StreakReach = 1, Width = 1, Life = 1, FlashSize = 1, FlashAlpha = 1 }

local NoSparks = { Enabled = false, Reach = 0, StreakReach = 0, Width = 0, Life = 0, FlashSize = 0, FlashAlpha = 0, FlashLife = 0 }

--- Gets the spark and flash settings for one hit effect. Do not modify the returned table.
-- @param OnProp boolean True if the hit surface is not the world.
-- @param Caliber number Shell caliber in cm.
-- @return table Fields: Enabled, Reach, StreakReach, Width, Life, FlashSize, FlashAlpha, FlashLife.
function ACE.GetHitSparkSettings( OnProp, Caliber )
	if not OnProp then return OriginalSparks end

	local Mode = SparkMode:GetInt()
	if Mode >= 2 then return OriginalSparks end
	if Mode <= 0 then return NoSparks end

	local Ratio = GetSizingRatio( Caliber, ReferenceCaliber )
	local SizeScale = Ratio ^ SizeExponent

	return {
		Enabled     = true,
		Reach       = ReachMultiplier,
		StreakReach = ReachMultiplier * SizeScale,
		Width       = WidthMultiplier,
		Life        = Ratio ^ LifeExponent,
		FlashSize   = FlashMultiplier,
		FlashAlpha  = FlashAlpha,
		FlashLife   = ReferenceFlashLife * SizeScale
	}
end

--- Whether a round that stops (no penetration or ricochet) should throw sparks. This applies to every surface.
-- @return boolean True only when the spark setting is 2 (original).
function ACE.StoppedHitHasSparks()
	return SparkMode:GetInt() >= 2
end
