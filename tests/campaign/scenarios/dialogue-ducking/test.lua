-- Mission speech must stay audible over combat: Dialogue lines play louder than plain sounds and duck
-- everything else. The mission script is left out so only the test makes noise. Sections, separated by
-- 4 s of silence:  B: background combat  |  D: dialogue line alone  |  P: same line as a plain sound
--                    |  BD: background + dialogue  |  BP: background + plain line
-- Without RV_TEST_AUDIO this checks that the queue plays and finishes. tests/campaign/audio/ducking.sh
-- records the mix and measures the levels. Speech plays in real time, so at ludicrous speed a line lasts
-- ~100 game seconds: the finish wait is generous.
Line = "Mis_S1_SofiaCrushPentagon"

RVTest.Setup = function()
	USSR = Player.GetPlayer("Player")
	RA2.InitPlayer(USSR)
	local file = RA2Data.Speech[string.lower(Line)]
	if not file then return RVTest.Fail("speech " .. Line .. " not exported") end

	-- Silence the map's ambient emitters so only the test's sounds are recorded.
	Utils.Do(Map.ActorsInWorld, function(a)
		if string.sub(a.Type, 1, 7) == "ra2amb." then a.Destroy() end
	end)

	local noise = false
	local boom
	boom = function()
		if noise then Media.PlaySound("bgraatta.wav") end
		Trigger.AfterDelay(4, boom)
	end
	boom()

	local function background(seconds, fn)
		noise = true
		RVTest.After(seconds, function() noise = false; fn() end)
	end

	local function dialogue(fn)
		Dialogue.Play(file)
		RVTest.WaitFor("dialogue line to start", 5, function() return Dialogue.IsPlaying end, function()
			RVTest.WaitFor("dialogue line to finish", 150, function() return not Dialogue.IsPlaying end, fn)
		end)
	end

	RVTest.After(8, function()
		RVTest.Log("section B")
		background(3, function()
			RVTest.After(4, function()
				RVTest.Log("section D")
				dialogue(function()
					RVTest.After(4, function()
						RVTest.Log("section P")
						Media.PlaySound(file)
						RVTest.After(15, function()
							RVTest.After(4, function()
								RVTest.Log("section BD")
								noise = true
								dialogue(function()
									noise = false
									RVTest.After(4, function()
										RVTest.Log("section BP")
										noise = true
										Media.PlaySound(file)
										RVTest.After(15, function()
											noise = false
											RVTest.After(1, function() RVTest.Pass("dialogue played and finished") end)
										end)
									end)
								end)
							end)
						end)
					end)
				end)
			end)
		end)
	end)
end
