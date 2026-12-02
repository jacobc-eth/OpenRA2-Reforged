-- Plays the Soviet 03 trigger chain to victory: patrols and garrisons at the start, a War Factory brings
-- Yuri's first Psi-Corps drop, capturing the Battle Lab sells it and puts the Psychic Beacon on its site,
-- the beacon is handed over with Yuri's reinforcements, the 5-minute timer runs with attack waves and the
-- final rush, and the Allied conversion wins the mission.

RVTest.Setup = function()
	RVTest.Expect(Lab ~= nil and Lab.Type == "gatech", "Battle Lab found")
	RVTest.Expect(MCV ~= nil, "MCV found")
	RVTest.Expect(RA2Data.Strings["mission:sov03a"] ~= nil, "objective text exported from ra2.csf")
	RVTest.Expect(RA2Data.Strings["mission:sov03d"] ~= nil, "timer text exported")
	RVTest.Expect(RA2Data.Speech["mis_s3_sofia1"] ~= nil, "Sofia's lines exported from eva.ini")
	if RVTest.Done then return end

	Trigger.OnPlayerLost(USSR, function() RVTest.Fail("player lost") end)
	Trigger.OnPlayerWon(USSR, function()
		if not Converted then return RVTest.Fail("won before the Allied conversion") end
		RVTest.Pass("mission won (AI teams built " .. tostring(AITeamsBuilt or 0) .. ", harass teams " .. tostring(HarassTeams or 0) .. ")")
	end)

	Trigger.OnDamaged(Lab, function(self, attacker)
		if not LabCaptured and not LabHitLogged then
			LabHitLogged = true
			RVTest.Log("lab damaged by " .. (attacker and (attacker.Type .. " of " .. attacker.Owner.Name) or "?"))
		end
	end)

	RVTest.After(10, function()
		RVTest.Expect(#America.GetActorsByType("fv") >= 9, "four IFV patrols out (" .. #America.GetActorsByType("fv") .. " IFVs)")
		RVTest.Expect(#RA2.Tagged("Rubblizer") == 0, "rubblized skyscrapers destroyed")
		RVTest.Expect(GarrisonOrders == 2, "two GIs sent to garrison buildings")
		-- [Build War_Yuri Appears]
		Actor.Create("naweap", true, { Owner = USSR, Location = RA2.WP(98) + CVec.New(4, -4) })
	end)

	RVTest.WaitFor("4 Psi-Corps troopers after the War Factory", 40, function()
		return #USSR.GetActorsByType("yuri") >= 4
	end, function()
		RVTest.After(30, CaptureLab)
	end)
end

CaptureLab = function()
	RVTest.Expect(not LabCaptured, "lab not captured yet")
	-- RV's engineers capture through an order Lua can't issue; hand the lab over directly.
	Lab.Owner = USSR
	local yuris = #USSR.GetActorsByType("yuri")
	RVTest.WaitFor("beacon placed on the lab's site", 30, function() return PsychicBeacon ~= nil end, function()
		RVTest.Expect(Lab.IsDead, "lab sold")
		RVTest.Expect(PsychicBeacon.Location == LabCell, "beacon on the lab's cell")
		RVTest.Expect(TimerRunning, "mission timer started")
		RVTest.Screenshot("beacon", PsychicBeacon.CenterPosition)
		RVTest.WaitFor("beacon handed over to the player", 15, function() return PsychicBeacon.Owner == USSR end, function()
			RVTest.WaitFor("Psi-Corps reinforcements", 60, function()
				return #USSR.GetActorsByType("yuri") >= yuris + 6 and #USSR.GetActorsByType("htnk") >= 4
			end, function()
				RVTest.Screenshot("beacon-defenders", PsychicBeacon.CenterPosition)
				RVTest.WaitFor("beacon attack waves", 70, function() return (SpawnedTeams or 0) >= 4 end, function()
					local garrisoned = #Utils.Where(Map.ActorsInWorld, function(a) return a.HasProperty("HasGarrisoners") and a.HasGarrisoners end)
					RVTest.Expect(garrisoned >= 2, "two buildings garrisoned by American GIs (" .. garrisoned .. ")")
					RVTest.WaitFor("final rush", 160, function() return FinalRush end, function()
						RVTest.WaitFor("beacon deployed", 120, function() return BeaconDeployed end, function()
							RVTest.WaitFor("Allied conversion", 20, function() return Converted end, function()
								-- Owner changes apply at the end of the frame: count a second later.
								RVTest.After(1, function()
									local left = Utils.Where(America.GetActors(), function(a) return a.HasProperty("Health") and not a.IsDead end)
									RVTest.Expect(#left == 0, "no Allied units left after the conversion (" .. #left .. ")")
									RVTest.WaitFor("victory", 40, function() return false end, function() end)
								end)
							end)
						end)
					end)
				end)
			end)
		end)
	end)
end
