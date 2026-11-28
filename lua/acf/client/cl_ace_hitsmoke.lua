-- Controls the smoke, sparks and flashes made by AP impact, penetration and ricochet effects on props.
-- World surfaces are not affected.

ACE = ACE or {}

local SmokeMode = CreateClientConVar( "ace_prop_hit_smoke", "1", true, false, "Smoke from shells hitting props: 0 = none, 1 = reduced (scales with caliber), 2 = original.", 0, 2 )

local FadeStartCaliber = 2     -- cm. Reduced mode: smoke strength is 0 here...
local FullCaliber      = 10    -- cm. ...and full strength from here up.
local MinScale         = 0.1   -- Anything fainter than this is not spawned at all.
local PuffInterval     = 0.5   -- Seconds before the same spot can smoke again.
local PuffRadiusSqr    = 100 * 100 -- Source units, squared.

local RecentPuffs = {}

--- Gets the smoke strength for one hit effect. Call once per effect, because a non-zero result in reduced mode is recorded.
-- @param Origin Vector Hit position.
-- @param Caliber number Shell caliber in cm.
-- @param OnProp boolean True if the hit surface is not the world.
-- @return number Alpha multiplier from 0 to 1. 0 means the smoke should not be spawned.
function ACE.GetHitSmokeScale( Origin, Caliber, OnProp )
	if not OnProp then return 1 end

	local Mode = SmokeMode:GetInt()
	if Mode >= 2 then return 1 end
	if Mode <= 0 then return 0 end

	local Scale = math.Clamp( (Caliber - FadeStartCaliber) / (FullCaliber - FadeStartCaliber), 0, 1 )
	if Scale < MinScale then return 0 end

	local Now = CurTime()

	for Index = #RecentPuffs, 1, -1 do
		local Puff = RecentPuffs[Index]

		if Now - Puff.Time >= PuffInterval or Now < Puff.Time then -- CurTime restarts on map change
			table.remove( RecentPuffs, Index )
		elseif Puff.Scale >= Scale and Puff.Origin:DistToSqr( Origin ) < PuffRadiusSqr then
			return 0
		end
	end

	RecentPuffs[#RecentPuffs + 1] = { Origin = Origin, Time = Now, Scale = Scale }

	return Scale
end

local SparkMode = CreateClientConVar( "ace_prop_hit_sparks", "1", true, false, "Sparks and flashes from shells hitting props: 0 = none, 1 = reduced, 2 = original.", 0, 2 )

local OriginalSparks = { Enabled = true, Reach = 1, Width = 1, FlashSize = 1, FlashAlpha = 1, FlashLife = math.huge }

local ReducedSparks = {
	Enabled    = true,
	Reach      = 0.25, -- Spark speed and streak length.
	Width      = 0.6,  -- Spark thickness.
	FlashSize  = 0.3,  -- Center flash and glow size.
	FlashAlpha = 0.6,
	FlashLife  = 0.08  -- Longest a flash or glow can last, in seconds.
}

local NoSparks = { Enabled = false, Reach = 0, Width = 0, FlashSize = 0, FlashAlpha = 0, FlashLife = 0 }

--- Gets the spark and flash multipliers for one hit effect. Do not modify the returned table.
-- @param OnProp boolean True if the hit surface is not the world.
-- @return table Fields: Enabled, Reach, Width, FlashSize, FlashAlpha, FlashLife.
function ACE.GetHitSparkSettings( OnProp )
	if not OnProp then return OriginalSparks end

	local Mode = SparkMode:GetInt()
	if Mode >= 2 then return OriginalSparks end
	if Mode <= 0 then return NoSparks end

	return ReducedSparks
end
