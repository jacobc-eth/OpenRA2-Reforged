-- Plays the Soviet 05 trigger chain to victory: comrades handed over, patrols and the suicide GI, the three
-- discoveries (Flak Track, Tesla transport, Flak Track squad), the Allied air drop after every Allied unit is
-- dead, energizing the tower (it must then shoot), the final rush and the win.

KillAllies = function()
	Utils.Do(AlliedUnits(), function(a) if a.IsInWorld and not a.IsDead then a.Kill() end end)
end

RVTest.Setup = function()
	RVTest.Expect(Tower ~= nil and Tower.Type == "capars01", "Paris Tower found")
	RVTest.Expect(Barracks ~= nil, "Barracks found")
	RVTest.Expect(RA2Data.Strings["mission:sov05a"] ~= nil, "objective text exported from ra2.csf")
	RVTest.Expect(RA2Data.Speech["mis_s5_teslaguy"] ~= nil, "Tesla Trooper line exported from eva.ini")
	if RVTest.Done then return end
	-- Owner changes take effect at the end of the tick.
	RVTest.After(1, function()
		RVTest.Expect(#USSR.GetActorsByType("shk") == 4, "the comrades' four Tesla Troopers are the player's")
		RVTest.Expect(#USSR.GetActorsByType("tesla") == 1, "the comrades' Tesla Coil is the player's")
		RVTest.Expect(#Utils.Where(Comrades.GetActors(), function(a) return a.HasProperty("Health") end) == 0, "nothing left with the comrades' house")
	end)

	Trigger.OnPlayerLost(USSR, function() RVTest.Fail("player lost") end)
	Trigger.OnPlayerWon(USSR, function() RVTest.Pass("mission won (air drops " .. tostring(AirDrops) .. ")") end)

	RVTest.After(25, function()
		RVTest.Expect(SuicideGI ~= nil, "suicide GI sent")
		RVTest.Expect(#Allies.GetActorsByType("e1") >= 30, "GI patrols spawned (" .. #Allies.GetActorsByType("e1") .. " GIs)")
		local driving = Utils.Where(Drivers.GetActorsByType("pick"), function(t) return not t.IsIdle end)
		RVTest.Expect(#driving == 3, "three pickup trucks drive their loops (" .. #driving .. ")")
		TestDiscoveries()
	end)
end

Spot = function(actor)
	Actor.Create("camera.6c0", true, { Owner = USSR, Location = actor.Location })
end

TestDiscoveries = function()
	local htk = RA2.Tagged("Flak Trak 2 Discovered")[1]
	local truck = RA2.Tagged("Transport Discovered")[1]
	local building = RA2.Tagged("Full Trak Discovered")[1]
	Spot(htk)
	Spot(truck)
	Spot(building)
	RVTest.WaitFor("Flak Track joined", 10, function() return FlakTrackJoined and htk.Owner == USSR end, function()
		RVTest.WaitFor("Tesla transport arrived", 10, function() return TransportTeam ~= nil and #TransportTeam == 6 end, function()
			RVTest.WaitFor("Flak Track squad", 10, function() return FullTrakTeam ~= nil and #USSR.GetActorsByType("shk") >= 13 end, function()
				RVTest.WaitFor("transport unloaded its troopers", 90, function()
					return (TransportCraft.IsDead or not TransportCraft.HasPassengers)
						and Utils.All(TransportTeam, function(t) return t.IsDead or t.IsInWorld end)
				end, TestAirDrop)
			end)
		end)
	end)
end

TestAirDrop = function()
	KillAllies()
	RVTest.WaitFor("Allied air drop", 15, function() return (AirDrops or 0) == 1 end, function()
		RVTest.WaitFor("dropped Grizzlies and IFVs landed", 60, function()
			local inWorld = function(t) return #Utils.Where(Allies.GetActorsByType(t), function(a) return a.IsInWorld end) end
			return inWorld("mtnk") >= 2 and inWorld("fv") >= 3 and inWorld("e1") >= 6
		end, TestTower)
	end)
end

TestTower = function()
	local trooper = Utils.Where(USSR.GetActorsByType("shk"), function(a) return a.IsInWorld end)[1]
	-- Footprint triggers only see real movement: drop it next to the tower and walk in. (The comrades start
	-- busy with their original Guard mission; Teleport and Move only queue behind it, so stop it first.)
	trooper.Stop()
	trooper.Teleport(RA2.WP(7) + CVec.New(3, 0))
	trooper.Move(RA2.WP(7))
	Trooper = trooper
	RVTest.After(5, function() RVTest.Log("trooper at " .. Trooper.Location.X .. "," .. Trooper.Location.Y .. ", reached " .. tostring(TowerReached)) end)
	RVTest.WaitFor("tower energized", 150, function() return TowerEnergized and Tower.Owner == USSR end, function()
		RVTest.Expect(DefendObjective ~= nil, "objective 2 added")
		-- The energized tower must fry an Allied tank 12 cells away by itself.
		Target = Actor.Create("mtnk", true, { Owner = Allies, Location = Tower.Location + CVec.New(12, 2) })
		Target.Stance = "HoldFire"
		RVTest.WaitFor("the tower destroys a Grizzly", 20, function() return Target.IsDead end, function()
			RVTest.WaitFor("final rush", 20, function() return FinalRush and AlliesObjective ~= nil end, function()
				KillAllies()
				RVTest.WaitFor("allies beaten", 10, function() return AlliesBeaten end, function()
					RVTest.After(40, function() RVTest.Fail("no victory 40 s after the last Allied unit died") end)
				end)
			end)
		end)
	end)
end
