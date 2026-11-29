-- Plays the Soviet 09 trigger chain to victory: the opening drops and patrols, the Psi-Corps landing, the
-- President's arrival, the radar hand-over, turning an American soldier (hint switched off, Grizzlies
-- react), taking the outpost's Barracks, Battle Lab and airport (spy hint, build list), the objective
-- announcement and finally mind-controlling the President.
-- map.yaml Bounds 2,24,58,108 (u = (x - y) / 2, v = x + y).
InPlayableArea = function(c)
	local u, v = math.floor((c.X - c.Y) / 2), c.X + c.Y
	return u >= 2 and u < 60 and v >= 24 and v < 132
end

RVTest.Setup = function()
	RVTest.Expect(RA2Data.Strings["mission:sov09a"] ~= nil, "objective text exported from ra2.csf")
	RVTest.Expect(RA2Data.Strings["mission:sov09d"] ~= nil, "spy hint exported")
	RVTest.Expect(RA2Data.Speech["eva_criticalunitlost"] ~= nil, "EVA lines exported from eva.ini")
	RVTest.Expect(Barracks ~= nil and Barracks.Type == "gapile", "outpost Barracks found")
	RVTest.Expect(Lab ~= nil and Lab.Type == "gatech", "outpost Battle Lab found")
	RVTest.Expect(Airport ~= nil, "airport found")
	RVTest.Expect(#RA2.Tagged("Txt Disable US Remind") == 4, "four tagged American soldiers")
	RVTest.Expect(ExtraEngineer ~= nil and not ExtraEngineer.IsDead, "extra Engineer at the outpost")
	if RVTest.Done then return end

	Trigger.OnPlayerLost(Latin, function() RVTest.Fail("player lost") end)
	Trigger.OnPlayerWon(Latin, function()
		if not PresCaptured then return RVTest.Fail("won before the President was taken") end
		RVTest.Pass("mission won (freed IFVs reassigned " .. tostring(FreedIFVs or 0) .. ", walkers " .. tostring(CivilianWalkers or 0) .. ")")
	end)

	RVTest.WaitFor("Psi-Corps landed", 60, function()
		return #Latin.GetActorsByType("yuri") == YuriDropSize[Difficulty] and #PsiCorps == YuriDropSize[Difficulty]
	end, function()
		RVTest.WaitFor("President and bodyguards", 20, function()
			return President ~= nil and #SecretService.GetActorsByType("ssrv") == 2
		end, function()
			local start = President.Location
			RVTest.WaitFor("radar handed over", 40, function() return RadarTower ~= nil and RadarTower.Owner == Latin end, function()
				RVTest.Expect(President.Location ~= start, "President paces")
				RVTest.Expect((ParatroopersLanded or 0) >= 10, "Soviet paratroopers dropped (" .. tostring(ParatroopersLanded) .. ")")
				TurnSoldiers()
			end)
		end)
	end)
end

TurnSoldiers = function()
	-- Mind control can't be ordered from Lua: hand the tagged British Engineer over directly.
	local engineer = Map.NamedActor("Infantry14")
	engineer.Owner = Latin
	RVTest.WaitFor("'use America's soldiers' reminder switched off", 5, function() return USRemindOff end, function()
		local tank = America.GetActorsByType("mtnk")[1]
		local victim = America.GetActorsByType("dog")[1]
		victim.Owner = Latin
		RVTest.WaitFor("Grizzlies react [Reactive Defense]", 5, function() return DefendersSent end, function()
			Barracks.Owner = Latin
			Lab.Owner = Latin
			Airport.Owner = Latin
			RVTest.WaitFor("spy hint", 10, function() return SpyHint end, function()
				RVTest.WaitFor("airport speech", 10, function() return AirportTaken end, function()
					RVTest.Expect(Latin.HasPrerequisites({ "gapile", "gatech", "infantry.allies" }), "player has the outpost's tech")
					WaitForObjective()
				end)
			end)
		end)
	end)
end

WaitForObjective = function()
	RVTest.WaitFor("objective announced", 60, function() return ObjectiveAnnounced end, function()
		RVTest.WaitFor("bases pinged (Easy/Normal only)", 60, function()
			return Difficulty == "hard" or (BasesPinged or 0) >= 1
		end, function()
			RVTest.Expect(Difficulty ~= "hard" or BasesPinged == nil, "no base pings on Hard")
			RVTest.Expect(not PresHurt, "President unhurt")
			-- The target the player's Yuris must reach (soviet-09-balance shows real Psi-Corps Troopers taking him).
			RVTest.Expect(InPlayableArea(President.Location), "President inside the playable area")
			RVTest.Expect(InPlayableArea(Barracks.Location) and InPlayableArea(Lab.Location), "outpost inside the playable area")
			President.Owner = Latin
			RVTest.WaitFor("President captured", 5, function() return PresCaptured end, function()
				RVTest.WaitFor("victory", 20, function() return false end, function() end)
			end)
		end)
	end)
end
