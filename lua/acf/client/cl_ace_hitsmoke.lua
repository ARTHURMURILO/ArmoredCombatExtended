-- Controls the smoke made by AP impact, penetration and ricochet effects on props.
-- World surfaces, sparks and flashes are not affected.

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
