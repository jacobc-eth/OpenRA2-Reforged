-- The opening fights with the player doing nothing: the starting force (31 GIs, 3 IFVs) must hold off the
-- armed hordes [CivAttack1-3], the Shock Trooper raid [ShockTroopIntro] and the southern base's first AI
-- teams [StartProduction2] for the first six minutes, losing no more than half of its GIs, as in the
-- original, where these waves are a nuisance rather than a threat.
local startGIs

local function count()
	local gis = #Allies.GetActorsByType("e1")
	-- The GI riding in the tutorial IFV counts too.
	if not GIIFV.IsDead and GIIFV.PassengerCount > 0 then gis = gis + 1 end
	return gis
end

RVTest.Setup = function()
	Trigger.OnPlayerLost(Allies, function() RVTest.Fail("player lost") end)
	RVTest.After(1, function() startGIs = count() end)
	for minute = 1, 6 do
		RVTest.After(minute * 60, function()
			local hordes = #Utils.Where(Hordes.GetActors(), function(a) return a.HasProperty("Health") end)
			RVTest.Log("minute " .. minute .. ": GIs " .. count() .. "/" .. startGIs .. ", IFVs " .. #Allies.GetActorsByType("fv")
				.. ", hordes alive " .. hordes .. " (sent " .. tostring(HordesSent) .. "), south base teams " .. tostring(AITeamsSent))
		end)
	end
	RVTest.After(361, function()
		local gis = count()
		RVTest.Expect(gis * 2 >= startGIs, "at least half the GIs survive six minutes (" .. gis .. "/" .. startGIs .. ")")
		RVTest.Pass("starting force held: " .. gis .. "/" .. startGIs .. " GIs, " .. #Allies.GetActorsByType("fv") .. "/3 IFVs")
	end)
end
