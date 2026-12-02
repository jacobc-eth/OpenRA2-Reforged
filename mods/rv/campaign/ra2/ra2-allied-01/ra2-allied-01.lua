--[[
   Copyright (c) The OpenRA Developers and Contributors
   This file is part of OpenRA, which is free software. It is made
   available to you under the terms of the GNU General Public License
   as published by the Free Software Foundation, either version 3 of
   the License, or (at your option) any later version. For more
   information, see COPYING.
]]

-- Red Alert 2, Allied mission 1: "Operation: Lone Guardian" (New York).
-- A Lua re-implementation of the original map triggers (ALL01T.MAP). Map, briefing, text and speech are
-- converted from the player's own game files at startup; see ra2-campaign.lua and campaign/ra2/missions.yaml.
--
-- Flow (original trigger names in brackets):
--  1. Soviet amphibious transports land Conscripts near Liberty Island [Start Transports]; four
--     Dreadnoughts shell the Statue of Liberty [Mission Start]. Losing the statue now fails [Enable Failure 2].
--  2. Objective 1: destroy the four Dreadnoughts with Tanya [Enable Objective 1, Objective 1 Complete].
--  3. Reaching the island brings Soviet paratroopers and the island's GIs join you [Initial Paratroopers 1,
--     Enable GI's]; then a V3 destroys the statue anyway [V3 - Attacks Liberty] and Harriers hunt it.
--     Two minutes later surviving Dreadnoughts retreat; any that escape fail the mission [Dreadnought Retreat,
--     Enable Failure 3].
--  4. Objective 2: reach Fort Bradley, which is handed over to you [Change House 2a/2b].
--  5. Objective 3: destroy the Soviet supply base [Enable Objective 3, Enable Victory], under V3 salvos and
--     paratrooper raids. The bridge to the base must be repaired with an Engineer [Break Bridges,
--     Bridge Destroyed]; the Soviets start producing once it is [Disable Bridge Destroyed].
--  Tanya must survive throughout [Enable Failure].

-- Paratrooper raid interval (seconds) and attack group size by difficulty [Paratroopers 1-3, AI teams].
ParaInterval = { easy = 160, normal = 130, hard = 100 }
AttackGroupSize = { easy = 2, normal = 5, hard = 10 }

-- [General] CampaignMoneyDeltaEasy/Hard.
MoneyDelta = { easy = 1500, normal = 0, hard = -1500 }

SovietBaseTypes = { "nacnst", "napowr", "nahand", "narefn", "naradr", "naweap", "nayard", "nadept", "naheli",
	"nanrct", "natech", "naclon", "napsis", "nairon", "namisl", "naflak", "nalasr", "nabnkr", "naindp" }

-- Original labels used by this mission (the importer exports exactly the quoted names it finds):
-- "MISSION:All01a" "MISSION:All01b" "MISSION:All01h" "MISSION:All01i" "MISSION:All01f" "MISSION:All01p"
-- "MISSION:All01q" "MISSION:All01t" "MISSION:All01u" "MISSION:All01w" "MISSION:All01x" "MISSION:All05g"
-- "MISSION:All05k" "MISSION:All01n" "MISSION:All01o" "MISSION:All01s" "MISSION:Sov1b" "MISSION:Sov11e"
-- "Unit_Eva_Engineer" "_Amb_OceanHeavy" "_Amb_OceanLight" "_Amb_BirdsHarbor" "_Amb_BirdsBeach" "_Amb_BirdsPark"
-- "_Amb_BirdsTemperate1" "_Amb_UrbanMurmur1" "_Amb_UrbanMurmur2" "_Amb_WindCold" "Mis_A1_EvaProtectStatue" "Mis_A1_EvaReachFort" "Mis_A1_EvaControlFort"
-- "Mis_A1_EvaBridgeDestroyed" "Mis_A1_EvaRepairBridge" "Mis_A1_EvaTanyaDeath" "Mis_A1_EvaBarrelWarning"
-- "Mis_A1_EvaUrbanWarning" "Mis_A5_AllSoldier3" "EVA_CriticalStrucureLost" "TanyaAttackCommand"
-- "IntruderAttackCommand" "IntruderTakeOff" "NavalUnitEmerge"

WorldLoaded = function()
	Allies = Player.GetPlayer("Player")
	Soviets = Player.GetPlayer("BadGuy1")
	Navy = Player.GetPlayer("BadGuy2")
	Paratroopers = Player.GetPlayer("BadGuy3")
	FortBradley = Player.GetPlayer("Other1")
	IslandGIs = Player.GetPlayer("Other3")
	Neutral = Player.GetPlayer("Neutral")

	RA2.InitPlayer(Allies)
	Difficulty = Difficulty or "normal"
	Allies.Cash = math.max(0, Allies.Cash + MoneyDelta[Difficulty])

	Tanya = RA2.Tagged("Enable Failure")[1]
	Statue = RA2.Tagged("Enable Failure 2")[1]
	Dreadnoughts = Navy.GetActorsByType("dred")

	TanyaObjective = Allies.AddPrimaryObjective(UserInterface.GetFluentMessage("keep-tanya-alive"))
	RA2.FocusCamera(Tanya.CenterPosition)

	SetupIntro()
	SetupDreadnoughts()
	SetupStatue()
	SetupLibertyIsland()
	SetupFortBradley()
	SetupSovietBase()
	SetupHints()
	SetupAmbience()
	SetupTraffic()

	Trigger.OnKilled(Tanya, function()
		RA2.Speech("Mis_A1_EvaTanyaDeath")
		RA2.Message("MISSION:All05k", HSLColor.Red)
		Trigger.AfterDelay(DateTime.Seconds(5), function() Allies.MarkFailedObjective(TanyaObjective) end)
	end)
end

-- [Lock Input], [Mission Start 2/3], [Start Scroll], [Start Transports], [Unlock Input 1-4], [Initial Audio]
SetupIntro = function()
	RA2.Speech("EVA_EstablishBattlefieldControl")
	Utils.Do({ 1, 27, 49, 20 }, function(n) RA2.Reveal(n) end)
	RA2.Ping(1, HSLColor.Red)

	Trigger.AfterDelay(DateTime.Seconds(3), function() RA2.Sound("NukeSiren") end)
	Trigger.AfterDelay(DateTime.Seconds(5), function() RA2.Speech("Mis_A1_EvaProtectStatue") end)

	-- Two amphibious transports drop Conscripts on the south shore of Liberty Island.
	Trigger.AfterDelay(DateTime.Seconds(14), function()
		RA2.Sound("NavalUnitEmerge")
		-- The original start waypoints lie outside the playable area, where actors can't be created, so
		-- both transports enter at the closest map edge to the first one.
		local entry = Map.ClosestEdgeCell(RA2.WP(74))
		Utils.Do({ 75, 77 }, function(landing)
			local conscripts = { "e2", "e2", "e2", "e2", "e2" }
			local cargo = Reinforcements.ReinforceWithTransport(Soviets, "sapc", conscripts,
				{ entry, RA2.WP(landing) }, { entry })[2]
			Utils.Do(cargo, function(c)
				Trigger.OnAddedToWorld(c, function()
					LandedConscripts = (LandedConscripts or 0) + 1
					IdleHunt(c)
				end)
			end)
		end)
	end)

	-- [Unlock Input]: Tanya's briefing clip (movie 69).
	Trigger.AfterDelay(DateTime.Seconds(14), function() RA2.RadarMovie("a01_p03e.bik") end)

	Trigger.AfterDelay(DateTime.Seconds(20), function()
		if Tanya.IsDead then return end
		-- [Player - Tanya1]: she steps down to the shore, out from behind the buildings.
		if Tanya.IsIdle then Tanya.Move(RA2.WP(36)) end
		RA2.Sound("TanyaAttackCommand")
		RA2.Message("MISSION:All01q")
		RA2.Speech("EVA_BattlefieldControlOnline")
		RA2.Reveal(50)
		RA2.Flash({ Tanya })
	end)
end

-- [Mission Start], [Enable Objective 1], [Objective 1], [Objective 1 Complete]
SetupDreadnoughts = function()
	-- The fleet needs to see its target: computer players have shroud too.
	Actor.Create("camera.10c0", true, { Owner = Navy, Location = Statue.Location })
	Utils.Do(Dreadnoughts, function(d)
		d.Attack(Statue, true, true)
	end)

	Trigger.AfterDelay(DateTime.Seconds(44), function()
		if not DreadnoughtObjective then
			DreadnoughtObjective = Allies.AddPrimaryObjective(RA2.Text("MISSION:All01a"))
		end

		if DreadnoughtsDone then return end
		RA2.Message("MISSION:All01a")
		RA2.Ping(1, HSLColor.Red)
		RA2.Speech("EVA_NewObjectiveReceived")
		RA2.Flash(Dreadnoughts)
		RA2.Reminder("MISSION:All01a", 1, 120, function() return DreadnoughtsDone or DreadnoughtsLeft end)
	end)

	Trigger.OnAllKilled(Dreadnoughts, function()
		DreadnoughtsDone = true
		RA2.Speech("EVA_PrimaryObjectiveAchieved")
		if not DreadnoughtObjective then
			DreadnoughtObjective = Allies.AddPrimaryObjective(RA2.Text("MISSION:All01a"))
		end
		Allies.MarkCompletedObjective(DreadnoughtObjective)
	end)
end

-- [Dreadnought Retreat], [Enable Failure 3/3b]: any Dreadnought that escapes fails the mission.
DreadnoughtsRetreat = function()
	if DreadnoughtsDone then return end
	DreadnoughtsLeft = true
	local exit = RA2.WP(85)
	Utils.Do(RA2.Alive(Dreadnoughts), function(d)
		d.Stop()
		d.Move(exit, 1)
		d.CallFunc(function()
			if DreadnoughtsDone then return end
			RA2.Message("MISSION:All01a", HSLColor.Red)
			if not DreadnoughtObjective then
				DreadnoughtObjective = Allies.AddPrimaryObjective(RA2.Text("MISSION:All01a"))
			end
			Allies.MarkFailedObjective(DreadnoughtObjective)
		end)
		d.Destroy()
	end)
end

-- [Enable Failure 2]; the "about to be destroyed" warning is an unused original string, used here.
SetupStatue = function()
	StatueCritical = true
	local warned = false
	-- The statue starts the mission already damaged, so warn at half of its starting health.
	local startHealth = Statue.Health
	Trigger.OnDamaged(Statue, function()
		if not warned and StatueCritical and Statue.Health * 2 < startHealth then
			warned = true
			RA2.Message("MISSION:All01x", HSLColor.Red)
			RA2.Ping(0, HSLColor.Red)
		end
	end)

	-- The map gives the statue armour the V3's warhead does 50000% against: one V3 hit destroys it.
	Trigger.OnDamaged(Statue, function(self, attacker)
		if not StatueCritical and not Statue.IsDead and attacker and string.sub(attacker.Type, 1, 2) == "v3" then
			Statue.Kill()
		end
	end)

	Trigger.OnKilled(Statue, function()
		if StatueCritical then
			RA2.Speech("EVA_CriticalStrucureLost")
			RA2.Message("MISSION:All01w", HSLColor.Red)
			Trigger.AfterDelay(DateTime.Seconds(2), function()
				local statueObjective = Allies.AddPrimaryObjective(RA2.Text("MISSION:All01w"))
				Allies.MarkFailedObjective(statueObjective)
			end)
			return
		end

		-- Scripted destruction by the V3 [Play Statue Movie, Create Harriers b, Enable Retreat, Enable Objective 2b]
		Utils.Do(RA2.Alive(Dreadnoughts), function(d) d.Stop() end)
		-- [Play Soviet Movie 2]: Romanov's broadcast over the fallen statue (movie 67).
		Trigger.AfterDelay(DateTime.Seconds(5), function() RA2.RadarMovie("a01_p01e.bik") end)
		Trigger.AfterDelay(DateTime.Seconds(6), SendHarriers)
		Trigger.AfterDelay(DateTime.Seconds(68), AnnounceFortBradley)
		Trigger.AfterDelay(DateTime.Seconds(120), DreadnoughtsRetreat)
	end)
end

-- [Initial Paratroopers 1/1b], [Enable GI's], [ButtNugget], [Hint: GI], [Enable - Enable V3 - Liberty], [V3 - Attacks Liberty]
SetupLibertyIsland = function()
	RA2.OnCellTag("Initial Paratroopers 1", function()
		Utils.Do({ 53, 54, 55 }, function(n)
			RA2.Paradrop(Paratroopers, { "e2", "e2", "e2", "e2", "e2", "e2", "e2" }, RA2.WP(n), IdleHunt)
		end)

		Trigger.AfterDelay(DateTime.Seconds(6), function()
			RA2.Reveal(34)
			RA2.Ping(34, HSLColor.Red)
			RA2.Sound("AirRaidSiren")
			RA2.Message("MISSION:All01i", HSLColor.Red)
		end)

		-- The island garrison joins you.
		local gis = IslandGIs.GetActors()
		RA2.ChangeOwner(gis, Allies)
		Trigger.AfterDelay(DateTime.Seconds(1), function() RA2.Flash(gis) end)

		-- [Hint: GI], [Hint: GI 2-4]: the first time the player selects them.
		Trigger.AfterDelay(DateTime.Seconds(2), function()
			RA2.OnSelected(function(a) return a.Type == "e1" end, function()
				RA2.Message("MISSION:All01u")
				RA2.Ping(20)
				RA2.Flash(RA2.Alive(gis))
				Trigger.AfterDelay(DateTime.Seconds(8), function() RA2.Message("MISSION:All01t") end)
			end)
		end)

		Trigger.AfterDelay(DateTime.Seconds(7), function()
			StatueCritical = false
			if Statue.IsDead then return end
			Statue.GrantCondition("scripted-destruction")
			Actor.Create("camera.10c0", true, { Owner = Soviets, Location = Statue.Location })
			LibertyV3 = Reinforcements.Reinforce(Soviets, { "v3" }, { RA2.WP(82) })[1]
			LibertyV3.Attack(Statue, true, true)
			Trigger.AfterDelay(DateTime.Seconds(1), function() RA2.Reveal(40) end)
		end)
	end)
end

SendHarriers = function()
	RA2.Sound("IntruderTakeOff")
	local harriers = Reinforcements.Reinforce(FortBradley, { "orca", "orca", "orca" }, { Map.ClosestEdgeCell(RA2.WP(71)), RA2.WP(71) })
	Utils.Do(harriers, function(h)
		if LibertyV3 and not LibertyV3.IsDead then
			h.Attack(LibertyV3)
		end
		h.Move(Map.ClosestEdgeCell(RA2.WP(71)))
		h.Destroy()
	end)
	Trigger.AfterDelay(DateTime.Seconds(4), function() RA2.Sound("IntruderAttackCommand") end)
end

-- [Enable Objective 2b], [Enable Objective 2], [Objective 2], [Hint: First Bridge]
AnnounceFortBradley = function()
	if FortObjective then return end
	RA2.Speech("Mis_A1_EvaReachFort")
	FortObjective = Allies.AddPrimaryObjective(RA2.Text("MISSION:All01b"))
	if FortReached then
		Allies.MarkCompletedObjective(FortObjective)
		return
	end

	Trigger.AfterDelay(DateTime.Seconds(2), function()
		RA2.Message("MISSION:All01b")
		RA2.Ping(16)
		RA2.Reveal(16)
		RA2.Reminder("MISSION:All01b", 16, 120, function() return FortReached end)
	end)

	RA2.OnCellTag("Hint: First Bridge", function()
		if FortReached then return end
		RA2.Ping(80)
		RA2.Reveal(80)
		RA2.Speech("Mis_A1_EvaBridgeDestroyed")
	end)
end

-- [Change House 2a/2b], [Con Yard Destroyed], [Enable Objective 3], [Enable Salvos], [Create V3a-e]
SetupFortBradley = function()
	RA2.OnCellTag("Change House 2a", function()
		FortReached = true
		Utils.Do({ 10, 11, 13, 14, 15 }, function(n) RA2.Reveal(n) end)
		RA2.Ping(16)
		RA2.Speech("Mis_A1_EvaControlFort")

		Trigger.AfterDelay(DateTime.Seconds(2), function()
			local fort = RA2.Tagged("Change House 2b")
			RA2.ChangeOwner(fort, Allies)
			RA2.ChangeOwner(FortBradley.GetActorsByTypes({ "gapill", "nasam", "gapowr", "garefn", "gacnst", "dog", "e1" }), Allies)
			Allies.Cash = Allies.Cash + 2000

			if FortObjective then
				Allies.MarkCompletedObjective(FortObjective)
			end

			-- [Change House 2b]: Eva confirms contact with Fort Bradley (movie 68).
			RA2.RadarMovie("a01_p02e.bik")

			Reinforcements.Reinforce(Allies, { "cmin" }, { Map.ClosestEdgeCell(RA2.WP(4)), RA2.WP(4) })
			Trigger.AfterDelay(DateTime.Seconds(5), function() RA2.Message("MISSION:All01n") end)

			local conyard = Utils.Where(fort, function(a) return a.Type == "gacnst" end)[1]
			if conyard then
				Trigger.OnKilled(conyard, function()
					local units = { "engineer", "engineer", "engineer", "e1", "e1", "e1" }
					Reinforcements.Reinforce(Allies, units, { Map.ClosestEdgeCell(RA2.WP(16)), RA2.WP(16) }, 10)
					RA2.Ping(16, HSLColor.Green)
					RA2.Speech("EVA_ReinforcementsHaveArrived")
				end)
			end
		end)

		Trigger.AfterDelay(DateTime.Seconds(54), function()
			BaseObjective = Allies.AddPrimaryObjective(RA2.Text("MISSION:All01h"))
			if SovietBaseDestroyed then
				Victory()
				return
			end

			RA2.Message("MISSION:All01h")
			RA2.Ping(32, HSLColor.Red)
			RA2.Reveal(32)
			RA2.Reminder("MISSION:All01h", 32, 100, function() return SovietBaseDestroyed end)

			-- V3 rocket salvos on the fort's eastern approach.
			local salvos = { { 0, 95 }, { 6, 94 }, { 12, 93 }, { 18, 51 }, { 24, 12 } }
			Utils.Do(salvos, function(s)
				Trigger.AfterDelay(DateTime.Seconds(20 + s[1]), function()
					if SovietBaseDestroyed then return end
					local v3 = Reinforcements.Reinforce(Soviets, { "v3" }, { Map.ClosestEdgeCell(RA2.WP(s[2])), RA2.WP(s[2]) })[1]
					RA2.Ping(s[2], HSLColor.Red)
					v3.AttackMove(RA2.WP(96), 4)
					IdleHunt(v3)
					if s[1] == 12 then Utils.Do({ 93, 94, 95 }, function(n) RA2.Reveal(n) end) end
				end)
			end)
		end)
	end)
end

-- [Enemy Paratroopers], [Paratroopers 1-3], [Break Bridges], [Disable Bridge Destroyed], [Enable Victory]
SetupSovietBase = function()
	Soviets.Cash = math.max(Soviets.Cash, 20000)

	Trigger.AfterDelay(1, function()
		RA2.BreakBridge(80)
		BrokenAt79 = RA2.BreakBridge(79)
	end)

	RA2.OnCellTag("Enemy Paratroopers", function()
		local raid
		raid = function()
			if SovietBaseDestroyed then return end
			RA2.Reveal(25)
			RA2.Sound("AirRaidSiren")
			RA2.Message("MISSION:All01i", HSLColor.Red)
			RA2.Ping(17, HSLColor.Red)
			Utils.Do({ 17, 25 }, function(n)
				RA2.Paradrop(Soviets, { "e2", "e2", "e2", "e2" }, RA2.WP(n), IdleHunt)
			end)
			Trigger.AfterDelay(DateTime.Seconds(ParaInterval[Difficulty]), raid)
		end
		raid()
	end)

	-- The Soviets start producing once the bridge to their base is repaired (or the player gets there another way).
	local waitForBridge
	waitForBridge = function()
		local repaired = #RA2.BridgeSections(79, 1) >= BrokenAt79
		local intruders = RA2.ActorsNear(RA2.WP(32), 16, function(a)
			return a.Owner == Allies and a.HasProperty("Move")
		end)
		if repaired or #intruders > 0 then
			StartSovietProduction()
		else
			Trigger.AfterDelay(DateTime.Seconds(3), waitForBridge)
		end
	end
	Trigger.AfterDelay(DateTime.Seconds(10), waitForBridge)

	local checkBase
	checkBase = function()
		if #Soviets.GetActorsByTypes(SovietBaseTypes) == 0 then
			SovietBaseDestroyed = true
			RA2.Speech("EVA_PrimaryObjectiveAchieved")
			if BaseObjective then
				Trigger.AfterDelay(DateTime.Seconds(10), Victory)
			end
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(2), checkBase)
	end
	checkBase()
end

-- [Disable Bridge Destroyed] starts the AI: Conscript attack groups ([Conscript Attack (Medium/Hard)] AI
-- triggers: 2/5/10 Conscripts) and the same-sized groups guarding the base ([Conscripts Defense ...]).
StartSovietProduction = function()
	if SovietProduction then return end
	SovietProduction = true
	RA2.AIProduction(Soviets, { Factory = "nahand", Unit = "e2", AttackSize = AttackGroupSize[Difficulty],
		DefenseSize = AttackGroupSize[Difficulty], DefendCell = RA2.WP(32), Delay = DateTime.Seconds(3) })
end

Victory = function()
	if Won then return end
	Won = true
	Utils.Do({ DreadnoughtObjective, FortObjective, BaseObjective, TanyaObjective }, function(o)
		if o then Allies.MarkCompletedObjective(o) end
	end)
end

-- [Hint: Explosive Barrels], [Reveal Bonus 1/2], [Change House 4/5], [Create Thugs], [Create Crates],
-- [Bridge Destroyed / BridgeDestroyedB], [Bridge Hut Anim], [Repair Bridge Hint], [Hint: Barracks], [Hint: Production],
-- [Hint: Engineer 1-3], [Hint: Harvester], [Select Building 1/2], [Secret Hint], [Crate 1], [AllyUnderAttack 1-4]
SetupHints = function()
	RA2.OnCellTag("Hint: Explosive Barrels", function()
		RA2.Speech("Mis_A1_EvaBarrelWarning")
		RA2.Reveal(47)
		RA2.Ping(47)
	end)

	RA2.OnCellTag("Reveal Bonus 1", function()
		RA2.Reveal(28)
		RA2.Sound("Bonus")
		RA2.Message("MISSION:All05g")
		RA2.Ping(28, HSLColor.Green)
		Trigger.AfterDelay(DateTime.Seconds(2), function()
			RA2.Speech("Mis_A5_AllSoldier3")
			local patrol = RA2.Tagged("Change House 4")
			RA2.ChangeOwner(patrol, Allies)
			RA2.Flash(patrol)
		end)
	end)

	RA2.OnCellTag("Create Thugs", function()
		Utils.Do({ 64, 65 }, function(n)
			local thugs = Reinforcements.Reinforce(Soviets, { "e2", "e2", "e2", "e2" }, { RA2.WP(n) }, 5)
			Utils.Do(thugs, IdleHunt)
		end)
		RA2.Reveal(68)
		RA2.Reveal(69)
		RA2.Ping(63, HSLColor.Red)
		local cops = RA2.Tagged("Change House 5")
		RA2.ChangeOwner(cops, Allies)
		RA2.Flash(cops)
		StartTraffic()
	end)

	Utils.Do({ 8, 5, 21, 7 }, function(n)
		Actor.Create("crate", true, { Owner = Neutral, Location = RA2.WP(n) })
	end)

	RA2.OnCellTag("Secret Hint", function()
		RA2.Sound("Bonus")
		RA2.Message("MISSION:Sov11e")
		Utils.Do({ 41, 62, 43, 38 }, function(n)
			Actor.Create("crate", true, { Owner = Neutral, Location = RA2.WP(n) })
		end)
		RA2.Ping(62, HSLColor.Green)
	end)

	RA2.OnCellTag("Crate 1", function() RA2.Message("MISSION:Sov11g") end)

	-- Bridge repair. Without a Barracks the hint says to build one (for Engineers); with one, to use the hut.
	local bridgeFixed = function() return SovietProduction or #RA2.BridgeSections(79, 1) >= (BrokenAt79 or 1) end
	local hutHintsStarted = false
	local startHutHints = function()
		if hutHintsStarted then return end
		hutHintsStarted = true
		RA2.RepeatMarker(56, 4, bridgeFixed)
		RA2.RepeatMarker(59, 4, bridgeFixed)
		RA2.Every(45, function()
			RA2.Ping(56)
			RA2.Message("MISSION:All01f")
		end, bridgeFixed)
	end

	RA2.OnCellTag("BridgeDestroyedB", function()
		if bridgeFixed() then return end
		RA2.Speech("Mis_A1_EvaRepairBridge")
		RA2.Ping(35)
		if #Allies.GetActorsByType("gapile") > 0 then
			RA2.Message("MISSION:Sov1b")
		else
			RA2.Message("MISSION:All01f")
		end
		startHutHints()
	end)

	RA2.OnOwned({ "gapile" }, function()
		Trigger.AfterDelay(DateTime.Seconds(3), function() RA2.Message("MISSION:All01o") end)
	end)

	RA2.OnOwned({ "engineer" }, function()
		if bridgeFixed() then return end
		Trigger.AfterDelay(DateTime.Seconds(3), function()
			RA2.Flash(Allies.GetActorsByType("engineer"))
			RA2.Speech("Unit_Eva_Engineer")
		end)
		Trigger.AfterDelay(DateTime.Seconds(14), function()
			if bridgeFixed() then return end
			RA2.Message("MISSION:All01p")
			RA2.Ping(56)
			RA2.Ping(59)
			startHutHints()
		end)
	end)

	RA2.OnSelected(function(a) return a.Type == "cmin" end, function(miner)
		RA2.Message("MISSION:All01n")
		Trigger.AfterDelay(DateTime.Seconds(1), function() RA2.Flash({ miner }) end)
	end)

	-- [Select Building 1/2]: a civilian building the player garrisons becomes the player's.
	local garrisoned = function()
		return #Utils.Where(Allies.GetActors(), function(a) return string.sub(a.Type, 1, 2) == "ca" end) > 0
	end
	local checkGarrison
	checkGarrison = function()
		if garrisoned() then
			RA2.Message("MISSION:All01s")
			RA2.Ping(51)
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(2), checkGarrison)
	end
	checkGarrison()

	-- Allied buildings under fire get a radar ping (at most every 5 s each).
	Utils.Do({ { "AllyUnderAttack", 96 }, { "AllyUnderAttack3", 52 } }, function(t)
		local quiet = false
		Utils.Do(RA2.Tagged(t[1]), function(b)
			Trigger.OnDamaged(b, function()
				if quiet then return end
				quiet = true
				RA2.Ping(t[2], HSLColor.Red)
				Trigger.AfterDelay(DateTime.Seconds(5), function() quiet = false end)
			end)
		end)
	end)
end

-- [Start Ambient Sounds 1/2], [Stop Soviet Sound]
SetupAmbience = function()
	local sounds = {
		{ "_Amb_OceanHeavy", 1 }, { "_Amb_BirdsHarbor", 38 }, { "_Amb_BirdsHarbor", 39 }, { "_Amb_OceanHeavy", 40 },
		{ "_Amb_OceanHeavy", 41 }, { "_Amb_BirdsHarbor", 42 }, { "_Amb_BirdsHarbor", 43 }, { "_Amb_OceanLight", 44 },
		{ "_Amb_OceanHeavy", 45 }, { "_Amb_UrbanMurmur2", 42 }, { "_Amb_UrbanMurmur2", 91 }, { "_Amb_UrbanMurmur1", 21 },
		{ "_Amb_UrbanMurmur2", 7 }, { "_Amb_BirdsHarbor", 36 },
		{ "_Amb_BirdsHarbor", 41 }, { "_Amb_OceanHeavy", 22 }, { "_Amb_BirdsTemperate1", 33 }, { "_Amb_BirdsHarbor", 3 },
		{ "_Amb_OceanLight", 51 }, { "_Amb_BirdsBeach", 52 }, { "_Amb_OceanHeavy", 93 }, { "_Amb_BirdsHarbor", 95 },
		{ "_Amb_UrbanMurmur1", 32 }, { "_Amb_BirdsPark", 16 }, { "_Amb_WindCold", 40 }
	}
	Utils.Do(sounds, function(s) RA2.Ambient(s[1], s[2]) end)

	local conyard = RA2.Tagged("Stop Soviet Sound")[1]
	if conyard then
		Trigger.OnKilled(conyard, function() RA2.StopAmbient(32) end)
	end
end

-- [Enable Cargo 1-4], [Cargo Plane 1-4]: Soviet cargo planes cross the map.
-- [Enable Traffic 1/2], [Traffic 1/2], [Create Cop Car]: police cars once the city fighting starts.
SetupTraffic = function()
	local flights = { { 30, 83, 84 }, { 55, 85, 86 }, { 80, 87, 86 }, { 100, 89, 88 } }
	Utils.Do(flights, function(f)
		local fly = function() RA2.Traffic(Soviets, "pdplane", { f[2], f[3] }, true) end
		Trigger.AfterDelay(DateTime.Seconds(f[1]), function()
			fly()
			RA2.Every(125, fly, function() return SovietBaseDestroyed end)
		end)
	end)
end

StartTraffic = function()
	local civilians = Player.GetPlayer("Civilian1")
	Trigger.AfterDelay(DateTime.Seconds(2), function()
		local cop = Reinforcements.Reinforce(FortBradley, { "cop" }, { RA2.WP(66) })[1]
		cop.Move(RA2.WP(67))
	end)

	local routes = { { 30, 110, { 90, 91, 92, 83 } }, { 52, 130, { 97, 100, 73, 29, 44 } } }
	Utils.Do(routes, function(r)
		local drive = function() RA2.Traffic(civilians, "cop", r[3]) end
		Trigger.AfterDelay(DateTime.Seconds(r[1]), function()
			drive()
			RA2.Every(r[2], drive)
		end)
	end)
end
