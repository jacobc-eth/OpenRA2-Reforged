-- Plays the Allied 03 trigger chain to victory: the IFV tutorial, the objective, garrisons, the armed
-- hordes, both Soviet AIs, the hunter squad, the bridge the Soviets repair, a monument's crates, both
-- reinforcement squads, then the Psychic Beacon falls and the President is flown out.
-- Player units are invulnerable here (rules.yaml) so the test checks logic, not combat.

-- Shorter timers (the mission reads Schedule in WorldLoaded, after this file is loaded).
Schedule.CivAttack1 = 40
Schedule.CivAttack2 = 60
Schedule.CivAttack3 = 70
Schedule.ShockIntro = 45
Schedule.Russian2Production = 50
Schedule.Russian1Production = 60
Schedule.ReinforcementsEast = 90
Schedule.ReinforcementsWest = 100

RVTest.Setup = function()
	RVTest.Expect(Beacon ~= nil and Beacon.Type == "napsyb", "Psychic Beacon found")
	RVTest.Expect(WhiteHouse ~= nil and WhiteHouse.Type == "cawash01", "White House found")
	RVTest.Expect(WreckedIFV and EngineerIFV and GIIFV, "the three IFVs found")
	RVTest.Expect(RA2Data.Strings["mission:all03a"] ~= nil, "objective text exported from ra2.csf")
	RVTest.Expect(RA2Data.Speech["unit_eva_ifv"] ~= nil, "EVA lines exported from eva.ini")
	RVTest.Expect(BridgeSectionsAtStart == 9, "nine intact sections on the hut's bridge (got " .. tostring(BridgeSectionsAtStart) .. ")")
	if RVTest.Done then return end

	Trigger.OnPlayerLost(Allies, function() RVTest.Fail("player lost") end)
	Trigger.OnPlayerWon(Allies, function()
		RVTest.Expect(Boarded, "the President boarded the helicopter")
		RVTest.Pass("mission won")
	end)

	local wreckHealth = WreckedIFV.Health
	RVTest.WaitFor("GI and Engineer board their IFVs", 30, function()
		return GIIFV.PassengerCount > 0 and EngineerIFV.PassengerCount > 0
	end, function()
		RVTest.WaitFor("repair IFV mends the wreck", 40, function() return WreckedIFV.Health > wreckHealth end, function() end)
	end)

	RVTest.WaitFor("objective given", 40, function() return BeaconObjective ~= nil end, function() end)
	RVTest.After(35, function()
		local garrisoned = Utils.Where(Russians.GetActors(), function(a) return string.sub(a.Type, 1, 4) == "cawa" end)
		RVTest.Log("Soviet-garrisoned buildings: " .. #garrisoned)
		RVTest.Expect(#garrisoned >= 3, "Conscripts garrisoned at least three buildings")
	end)

	RVTest.After(8, TestBridge)
	RVTest.After(10, TestMonument)
	RVTest.WaitFor("armed horde", 50, function() return (HordesSent or 0) >= 1 end, function()
		RVTest.WaitFor("all horde waves", 40, function() return HordesSent >= 6 end, function() end)
	end)
	RVTest.WaitFor("Soviet AI team attacks", 200, function() return (AITeamsSent or 0) >= 1 end, function() end)
	RVTest.After(20, function()
		Actor.Create("e1", true, { Owner = Allies, Location = CPos.New(104, 30) })
		RVTest.WaitFor("hunter squad after crossing the line", 10, function() return AttackPartySent end, function() end)
	end)
	RVTest.WaitFor("east reinforcements", 110, function() return EastSquad ~= nil end, function()
		RVTest.Expect(#EastSquad == 4, "four IFVs from the east")
		RVTest.WaitFor("east squad drives on to the Smithsonian", 40, function()
			return #RA2.ActorsNear(RA2.WP(49), 5, function(a) return a.Owner == Allies and a.Type == "fv" end) >= 4
		end, function() end)
		RVTest.WaitFor("west reinforcements", 30, function() return WestSquad ~= nil end, function()
			RVTest.Expect(#WestSquad == 6, "two Grizzlies, three IFVs and an Engineer from the west")
			RVTest.WaitFor("Engineer rides an IFV", 30, function() return WestSquad[5].PassengerCount > 0 end, Finale)
		end)
	end)
end

TestBridge = function()
	local onBridge = function(a) return RA2.IsBridgeSection(a) and a.Location.X == BridgeCell.X end
	local section = RA2.ActorsNear(BridgeCell, 0, RA2.IsBridgeSection)[1]
	RVTest.Expect(section ~= nil, "bridge section at the RepairBridge cell")
	if RVTest.Done then return end
	section.Kill()
	RVTest.WaitFor("Soviet Engineer sent to the hut", 30, function() return (BridgeEngineersSent or 0) >= 1 end, function()
		RVTest.WaitFor("bridge repaired by the Soviets", 200, function() return (BridgeRepairs or 0) >= 1 end, function()
			-- New sections enter the world at the end of the tick.
			RVTest.After(1, function()
				local intact = #RA2.ActorsNear(BridgeCell, 5, onBridge)
				RVTest.Expect(intact == 9, "all nine sections back (got " .. intact .. ")")
				local tank = Actor.Create("mtnk", true, { Owner = Allies, Location = CPos.New(106, 52) })
				tank.Move(CPos.New(106, 36))
				RVTest.WaitFor("a tank crosses the repaired bridge", 40, function() return tank.Location.Y <= 38 end, function()
					BridgeTested = true
				end)
			end)
		end)
	end)
end

TestMonument = function()
	local jefferson = RA2.Tagged("DestroyedJefferson")[1]
	-- What an Engineer's repair does (Lua can't order it).
	jefferson.Health = jefferson.MaxHealth
	RVTest.WaitFor("crates for the repaired Jefferson Memorial", 5, function() return MonumentsRepaired >= 1 end, function()
		RVTest.Expect(#RA2.ActorsNear(RA2.WP(9), 1, function(a) return a.Type == "crate.veteran" end) == 1, "veteran crate at wp9")
	end)
end

Finale = function()
	RVTest.WaitFor("bridge test done", 200, function() return BridgeTested end, function()
		Beacon.Kill()
		RVTest.WaitFor("President steps out", 30, function() return President ~= nil and President.IsInWorld end, function()
			RVTest.WaitFor("helicopter takes the President", 60, function() return Helicopter.PassengerCount >= 1 end, function() end)
		end)
		RVTest.After(90, function() RVTest.Fail("no victory 90 s after the Beacon fell") end)
	end)
end
