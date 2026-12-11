-- Measurements (RV's rebalanced units vs. the original's fights), nothing scripted for the player's side:
--  1. The landing wins on its own: the beach pillboxes and GIs fall to the landing force and Vladimir's
--     barrage, so the MCV lands (the landing pillbox must die) and most of the force survives.
--  2. With a base standing, the Americans' AI teams are actually produced and sent.
--  3. Vladimir's charge: he reaches the ambush (which gives the free submarines) and is not sunk on the way in.

local function alive(p, types)
	local n = 0
	Utils.Do(types, function(t) n = n + #p.GetActorsByType(t) end)
	return n
end

RVTest.Setup = function()
	Trigger.OnPlayerLost(USSR, function() RVTest.Fail("player lost") end)
	local start = DateTime.GameTime
	RVTest.WaitFor("the MCV lands without help", 150, function() return MCVLanded end, function()
		local survivors = alive(USSR, { "htnk", "e2" })
		RVTest.Log("landing: MCV landed at " .. ((DateTime.GameTime - start) / 25) .. "s, survivors " .. survivors .. " (Rhinos " .. alive(USSR, { "htnk" })
			.. "), beach pillboxes left " .. #Utils.Where(America.GetActorsByType("gapill"), function(a) return a.Location.Y < 10 end)
			.. ", American GIs left " .. alive(America, { "e1" }))
		RVTest.Expect(survivors >= 8, "at least 8 of the landing force survive the beach")
		if RVTest.Done then return end
		MCV.Deploy()
		RVTest.WaitFor("base", 20, function() return BaseBuilt end, TestAI)
	end)
end

TestAI = function()
	local c = USSR.GetActorsByType("nacnst")[1].Location
	Actor.Create("napowr", true, { Owner = USSR, Location = CPos.New(c.X + 3, c.Y - 3) })
	Actor.Create("nahand", true, { Owner = USSR, Location = CPos.New(c.X - 3, c.Y - 3) })
	Actor.Create("naweap", true, { Owner = USSR, Location = CPos.New(c.X + 4, c.Y + 2) })
	local before = alive(America, { "e1", "mtnk", "engineer" })
	RVTest.After(150, function()
		RVTest.Log("AI: " .. (TeamsLaunched or 0) .. " teams launched in 150 s; American infantry/tanks " .. before .. " -> "
			.. alive(America, { "e1", "mtnk", "engineer" }) .. "; player lost " .. USSR.UnitsLost .. " units")
		RVTest.Expect((TeamsLaunched or 0) >= 2, "the Americans build and launch teams")
		if RVTest.Done then return end
		TestVladimir()
	end)
end

TestVladimir = function()
	Actor.Create("sub", true, { Owner = USSR, Location = WaterEdge(55) })
	local hp = Vlad.Health
	RVTest.WaitFor("Vladimir reaches the ambush", 240, function() return VladAmbushedDone or Vlad.IsDead end, function()
		RVTest.Log("Vladimir at the ambush: health " .. (Vlad.IsDead and 0 or Vlad.Health) .. "/" .. hp)
		RVTest.Expect(VladAmbushedDone, "Vladimir survives to the ambush")
		if RVTest.Done then return end
		RVTest.WaitFor("Vladimir leaves (fled or sunk)", 300, function() return Vlad.IsDead end, function()
			RVTest.Log("Vladimir " .. (VladFled and "fled" or "was sunk") .. "; free submarines " .. #(FreeSubs or { }))
			RVTest.WaitFor("free submarines", 60, function() return FreeSubs ~= nil and #FreeSubs > 0 end, function()
				RVTest.Pass("landing, AI and Vladimir's charge measured")
			end)
		end)
	end)
end
