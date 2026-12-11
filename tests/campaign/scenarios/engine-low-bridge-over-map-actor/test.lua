-- Regression (engine): a ground-level bridge placed over a map actor crashed the game while the map
-- loaded (NullReferenceException in Locomotor.MovementCostForCell from
-- GroundLevelBridge.KillInvalidActorsInFootprint, before the locomotors were initialised). Soviet 04's cow
-- pen is drawn with low-bridge overlays and four cows stand on it. rules.yaml restores the real bridge
-- footprint that the mission's workaround removes.
RVTest.Setup = function()
	local cows = Utils.Where(Map.ActorsInWorld, function(a) return a.Type == "cow" and not a.IsDead end)
	RVTest.After(2, function()
		local alive = Utils.Where(cows, function(c) return not c.IsDead end)
		RVTest.Pass("map loaded with the low bridge over map actors; cows alive " .. #alive .. "/" .. #cows)
	end)
end
