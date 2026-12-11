-- Plays the Soviet 04 trigger chain to victory: the countdown and objective 1, the Harrier raids, the hints,
-- the paratroopers, the feint landings at the fishing village, the Allied fleet and MCV, the Allied AI building
-- its base and teams, the lighthouse, then the player's Rhinos, V3 and Typhoon subs destroy the Allied base with
-- real orders (it must be reachable and attackable) and the rest of the Allied forces is removed by script.
-- Player units are invulnerable here (rules.yaml) so the test checks logic, not combat.

Schedule.TimerStart = 5
Schedule.Invasion = 60
Schedule.InvasionParas = 50
Schedule.FleetArrival = 30
Schedule.MCVArrival = 10
Schedule.FlakHint = 20
Schedule.Harassment1 = 25
Schedule.Harassment2 = { easy = 0, normal = 40, hard = 30 }
-- The Allied base goes up fast until it has its first 12 buildings; after that (while the player attacks it)
-- rebuilding takes the real time.
local realNodeSeconds = NodeSeconds
NodeSeconds = function(type) if (NodesBuilt or 0) < 12 then return 2 end return realNodeSeconds(type) end
TeamInterval = { easy = 20, normal = 20, hard = 20 }

RVTest.Setup = function()
	RVTest.Expect(MCV ~= nil, "the player's MCV")
	RVTest.Expect(#USSR.GetActorsByType("nayard") == 1 and #USSR.GetActorsByType("napowr") == 1, "Naval Yard and Tesla Reactor")
	RVTest.Expect(#RA2.Tagged("Attacking Huts") >= 3 and #RA2.Tagged("Attacking Lighthouse") >= 1, "tagged villagers")
	RVTest.Expect(RA2Data.Strings["mission:sov04e"] ~= nil, "objective text exported from ra2.csf")
	RVTest.Expect(RA2Data.Speech["mis_s4_sofiatimerstarted"] ~= nil, "Zofia's lines exported")
	if RVTest.Done then return end

	Trigger.OnPlayerLost(USSR, function() RVTest.Fail("player lost") end)
	Trigger.OnPlayerWon(USSR, function()
		RVTest.Expect(AlliedAIStarted and (AITeamsSent or 0) + (DefenseTeamsBuilt or 0) >= 1, "the Allied AI built a team")
		RVTest.Expect(AlliesHunting and MapRevealed, "the Allies hunted once their base was gone")
		RVTest.Pass(string.format("mission won; %d landings, %d raids, %d base nodes, %d Allied units built",
			LandingsMade, HarassmentRaids, NodesBuilt, AlliedProduced))
	end)

	MCV.Move(CPos.New(68, 40))
	MCV.Deploy()
	-- A small base so the AI triggers' conditions hold (Rhinos, V3, War Factory, Barracks).
	Actor.Create("nahand", true, { Owner = USSR, Location = CPos.New(60, 44) })
	Utils.Do({ 1, 2, 3, 4 }, function(i) Actor.Create("htnk", true, { Owner = USSR, Location = CPos.New(70 + i, 36) }) end)
	Actor.Create("v3", true, { Owner = USSR, Location = CPos.New(66, 34) })

	RVTest.WaitFor("countdown and objective 1", 15, function() return BaseObjective ~= nil and InvasionAt ~= nil end, function() end)
	RVTest.WaitFor("Harrier raid", 40, function() return HarassmentRaids >= 1 end, function() end)
	RVTest.After(10, function()
		Actor.Create("naweap", true, { Owner = USSR, Location = CPos.New(58, 36) })
		RVTest.WaitFor("Terror Drone clip with the War Factory", 10, function() return TerrorDroneClip end, function() end)
		Actor.Create("hyd", true, { Owner = USSR, Location = RA2.WP(45) })
		RVTest.WaitFor("Sea Scorpion line", 10, function() return ScorpionHinted end, function() end)
	end)
	RVTest.WaitFor("Flak Cannon hint", 40, function() return FlakHinted end, function() end)
	RVTest.WaitFor("paratroopers at the beachhead", 90, function() return InvasionParas ~= nil and #InvasionParas >= 3 end, function()
		RVTest.Log("paratroopers landed: " .. #InvasionParas)
	end)
	RVTest.WaitFor("invasion begins", 90, function() return InvasionStarted end, function()
		RVTest.Expect(InvaderObjective ~= nil and USSR.IsObjectiveCompleted(BaseObjective), "objective 2 given, objective 1 done")
		RVTest.WaitFor("feint landings", 90, function() return (LandingsMade or 0) >= 4 end, function()
			RVTest.WaitFor("village panics", 10, function() return HutsAttacked end, function() end)
		end)
		RVTest.WaitFor("Allied fleet", 60, function() return FleetArrived end, function()
			RVTest.Expect(#Fleet == 4, "four destroyers")
			RVTest.WaitFor("Allied MCV ashore", 120, function() return AlliedMCV ~= nil end, function()
				RVTest.WaitFor("Allied Construction Yard and AI", 90, function() return AlliedAIStarted end, function()
					RVTest.WaitFor("lighthouse", 10, function() return LighthouseAttacked end, function() end)
					RVTest.WaitFor("Allied base nodes and a first AI team", 900, function()
						return NodesBuilt >= 10 and (AITeamsSent or 0) + (DefenseTeamsBuilt or 0) >= 1 and HarvesterSent
					end, WipeOut)
				end)
			end)
		end)
	end)
end

WipeOut = function()
	RVTest.Log("Allied teams: " .. table.concat(AITeamNames or { }, "; ") .. ", defence teams " .. (DefenseTeamsBuilt or 0))
	local army = Utils.Where(USSR.GetActors(), function(a) return not a.IsDead and (a.Type == "htnk" or a.Type == "v3") end)
	local subs = USSR.GetActorsByType("sub")
	local naval = { gayard = true }
	local buildings = function()
		return Utils.Where(Allies.GetActors(), function(a) return not a.IsDead and a.HasProperty("StartBuildingRepairs") end)
	end
	local clamp = function(v) return math.max(-4, math.min(4, v)) end
	-- Orders can only target what the player sees: close in with attack-move, attack once close.
	local go = function(u, t, range)
		local dx, dy = u.Location.X - t.Location.X, u.Location.Y - t.Location.Y
		-- Head for a free cell on this side of the building (its own cells can't be pathed to).
		local approach = CPos.New(t.Location.X + clamp(dx), t.Location.Y + clamp(dy))
		local there = math.abs(u.Location.X - approach.X) + math.abs(u.Location.Y - approach.Y) <= 2
		if there or math.abs(dx) + math.abs(dy) <= range then
			u.Attack(t, true, true)
		else
			u.AttackMove(approach, 2)
		end
	end
	local order
	order = function()
		if RVTest.Done or AlliesHunting then return end
		local left = buildings()
		local land = Utils.Where(left, function(b) return not naval[b.Type] end)
		local sea = Utils.Where(left, function(b) return naval[b.Type] end)
		local yard = Allies.GetActorsByType("gacnst")[1]
		Utils.Do(RA2.Alive(army), function(u)
			if not u.IsIdle then return end
			local t = yard or Nearest(u.Type == "v3" and left or land, u.Location)
			if t then go(u, t, u.Type == "v3" and 14 or 6) end
		end)
		-- The Typhoon subs take the Allied Naval Yard.
		Utils.Do(RA2.Alive(subs), function(u)
			if u.IsIdle and #sea > 0 then go(u, Nearest(sea, u.Location), 5) end
		end)
		Trigger.AfterDelay(DateTime.Seconds(3), order)
	end
	order()
	local report
	report = function()
		if RVTest.Done or AlliesHunting then return end
		local pos = ""
		Utils.Do(Utils.Concat(RA2.Alive(army), RA2.Alive(subs)), function(u) pos = pos .. u.Type .. "@" .. u.Location.X .. "," .. u.Location.Y .. (u.IsIdle and "i " or " ") end)
		local left = ""
		Utils.Do(buildings(), function(b) left = left .. b.Type .. "@" .. b.Location.X .. "," .. b.Location.Y .. " " end)
		RVTest.Log(string.format("assault: buildings %s; %d units; %s", left,
			#Utils.Where(Allies.GetActors(), function(a) return not a.IsDead and a.HasProperty("Move") end), pos))
		Trigger.AfterDelay(DateTime.Seconds(60), report)
	end
	report()
	RVTest.WaitFor("the player's tanks and subs destroy the Allied base", 900, function() return AlliesHunting end, function()
		RVTest.Expect(MapRevealed, "the map is revealed once the base is gone")
		local kill
		kill = function()
			Utils.Do(Allies.GetActors(), function(a)
				if not a.IsDead and a.HasProperty("Health") then a.Kill() end
			end)
			Trigger.AfterDelay(DateTime.Seconds(2), kill)
		end
		kill()
		RVTest.After(60, function() RVTest.Fail("no victory 60 s after the Allies were wiped out") end)
	end)
end
