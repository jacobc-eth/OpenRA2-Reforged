#region Copyright & License Information
/*
 * Copyright (c) The OpenRA Developers and Contributors
 * This file is part of OpenRA, which is free software. It is made
 * available to you under the terms of the GNU General Public License
 * as published by the Free Software Foundation, either version 3 of
 * the License, or (at your option) any later version. For more
 * information, see COPYING.
 */
#endregion

using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;
using OpenRA.FileSystem;
using OpenRA.Mods.Common;
using OpenRA.Mods.Common.FileFormats;
using OpenRA.Mods.Common.Terrain;
using OpenRA.Mods.Common.Traits;
using OpenRA.Mods.RA2.FileFormats;
using OpenRA.Primitives;
using OpenRA.Traits;

namespace OpenRA.Mods.RA2.UtilityCommands
{
	/// <summary>
	/// Converts original Red Alert 2 campaign maps into OpenRA missions at install/run time, so that no EA-owned data
	/// (terrain, placements, briefings, dialogue) has to be shipped with the mod. Only our own Lua and rules come from
	/// the mod; everything else is read from the player's game files.
	/// </summary>
	class ImportRA2MissionCommand : ImportRA2MapCommand, IUtilityCommand
	{
		public const string ManifestPath = "rv|campaign/ra2/missions.yaml";
		public const string DefaultOutput = "^SupportDir|maps/rv-campaign";

		string IUtilityCommand.Name => "--import-ra2-missions";
		bool IUtilityCommand.ValidateArguments(string[] args) => true;

		[Desc("[OUTPUT_DIR]", "Convert the original RA2 campaign missions listed in campaign/ra2/missions.yaml from the installed game files.")]
		void IUtilityCommand.Run(Utility utility, string[] args)
		{
			Game.ModData = utility.ModData;
			var output = args.Length > 1 ? args[1] : Platform.ResolvePath(DefaultOutput);
			foreach (var m in ImportAll(utility.ModData, output, force: true))
				Console.WriteLine(m);
		}

		/// <summary>Imports every mission whose source map is available. Returns the names of the written map folders.</summary>
		// Bump when the conversion itself changes, so existing installs regenerate their missions.
		const string ImporterVersion = "12";

		public static List<string> ImportAll(ModData modData, string outputDir, Action<string> log = null, bool force = false)
		{
			log ??= Console.WriteLine;
			var written = new List<string>();
			var fs = modData.DefaultFileSystem;
			if (!fs.Exists(ManifestPath))
				return written;

			CsfFile csf = null;
			var missions = MiniYaml.FromStream(fs.Open(ManifestPath), ManifestPath);
			foreach (var mission in missions)
			{
				var source = mission.Value.NodeWithKeyOrDefault("Source")?.Value.Value;
				if (source == null || !fs.Exists(source))
					continue;

				try
				{
					// Only regenerate when the game files, our mission files or the converter changed.
					var dir = Path.Combine(outputDir, mission.Key);
					var stampFile = Path.Combine(dir, "import.stamp");
					var stamp = Stamp(fs, mission);
					if (!force && File.Exists(stampFile) && File.ReadAllText(stampFile) == stamp)
						continue;

					csf ??= new CsfFile(fs.Open("ra2.csf"));
					new ImportRA2MissionCommand().Import(modData, mission, csf, dir);
					File.WriteAllText(stampFile, stamp);
					written.Add(mission.Key);
				}
				catch (Exception e)
				{
					log($"Failed to import campaign mission {mission.Key}: {e.Message}");
					Log.Write("debug", $"Failed to import campaign mission {mission.Key}");
					Log.Write("debug", e);
				}
			}

			return written;
		}

		static string Stamp(IReadOnlyFileSystem fs, MiniYamlNode mission)
		{
			using var ms = new MemoryStream();
			void Add(byte[] b) => ms.Write(b, 0, b.Length);
			Add(Encoding.UTF8.GetBytes(ImporterVersion + "\n" + string.Join("\n", mission.Value.ToLines(mission.Key))));
			var info = mission.Value.ToDictionary();
			var source = fs.Open(info["Source"].Value).ReadAllBytes();
			Add(source);

			// Regenerate when the movies get installed or removed.
			var basic = new IniFile(new MemoryStream(source)).GetSection("Basic", true);
			foreach (var key in new[] { "Intro", "Brief", "Win", "Lose" })
				Add(Encoding.UTF8.GetBytes(key + fs.Exists(basic.GetValue(key, "<none>").ToLowerInvariant() + ".bik")));
			foreach (var f in info.GetValueOrDefault("Files")?.Value?.Split(',', StringSplitOptions.TrimEntries | StringSplitOptions.RemoveEmptyEntries) ?? [])
				Add(fs.Open(info["Template"].Value + "/" + f).ReadAllBytes());
			foreach (var key in new[] { "SharedScripts", "SharedRules", "SharedSequences" })
				foreach (var f in info.GetValueOrDefault(key)?.Value?.Split(',', StringSplitOptions.TrimEntries | StringSplitOptions.RemoveEmptyEntries) ?? [])
					Add(fs.Open(f).ReadAllBytes());

			return CryptoUtil.SHA1Hash(ms.ToArray());
		}

		// RA2 trigger house numbers index the 13 rules.ini countries followed by the map's own [Countries].
		static readonly Dictionary<string, string> AlliedFactions = new()
		{
			{ "Americans", "america" }, { "British", "england" }, { "French", "france" }, { "Germans", "germany" }, { "Alliance", "korea" },
		};

		static readonly Dictionary<string, string> SovietFactions = new()
		{
			{ "Russians", "russia" }, { "Confederation", "cuba" }, { "Africans", "libya" }, { "Arabs", "iraq" },
		};

		// Overlays/objects the skirmish importer doesn't know: wooden high bridges (BRIDGEB1/2, overlay ids 237/238;
		// e.g. SOV01T's west crossing) and the snow theater's night lamp.
		Dictionary<byte, string> overlayToActor;
		protected override Dictionary<byte, string> OverlayToActor => overlayToActor ??=
			new(base.OverlayToActor) { [0xED] = "bridgb1", [0xEE] = "bridgb2" };

		Dictionary<string, string> replaceActors;
		protected override Dictionary<string, string> ReplaceActors => replaceActors ??=
			new(base.ReplaceActors)
			{
				["snonitlamp"] = "galite.white",

				// RA2's urban "Stop!" casino signs (SOV03U, SOV09U) have no art in the player's files: use RV's casino props.
				["casin01w"] = "casin03e", ["casin01e"] = "casin03e", ["casin01s"] = "casin03s",
			};

		string[] lampActors;
		protected override string[] LampActors => lampActors ??= [.. base.LampActors, "SNONITLAMP"];

		// The skirmish importer hides the bottom rows of LocalSize; campaign maps start the player's units
		// there (Tanya in ALL01T, the MCV in SOV01T), which left them outside the playable area.
		protected override int2 UninteractableMargin { get; } = new int2(0, 0);

		readonly Dictionary<string, string> houseToPlayer = new(StringComparer.OrdinalIgnoreCase);
		readonly Dictionary<string, string> countryToPlayer = new(StringComparer.OrdinalIgnoreCase);
		readonly Dictionary<string, List<string>> tagToActors = [];
		readonly List<(string Actor, string Mission)> actorMissions = [];
		readonly List<(int Index, CPos Cell)> waypoints = [];
		readonly StringBuilder ambientRules = new();

		// Actors defined by the campaign's shared rules (e.g. RA2's Psychic Beacon) are valid map actors too.
		readonly HashSet<string> campaignActors = [];
		int2 size;

		void Import(ModData modData, MiniYamlNode mission, CsfFile csf, string outputDir)
		{
			Game.ModData = modData;
			var fs = modData.DefaultFileSystem;
			var info = mission.Value.ToDictionary();
			string Get(string key, string def = null) => info.TryGetValue(key, out var v) ? v.Value : def;

			// Actors defined by the campaign's shared rules or the mission's own rules files may be placed even
			// though the mod doesn't have them (e.g. RA2's Psychic Amplifier, a mission-only unit variant).
			var missionRules = (Get("Files") ?? "").Split(',', StringSplitOptions.TrimEntries | StringSplitOptions.RemoveEmptyEntries)
				.Where(f => f.EndsWith(".yaml", StringComparison.Ordinal))
				.Select(f => Get("Template") + "/" + f);
			foreach (var f in (Get("SharedRules") ?? "").Split(',', StringSplitOptions.TrimEntries | StringSplitOptions.RemoveEmptyEntries).Concat(missionRules))
				if (fs.Exists(f))
					foreach (var node in MiniYaml.FromStream(fs.Open(f), f))
						campaignActors.Add(node.Key.ToLowerInvariant());

			var file = new IniFile(fs.Open(Get("Source")));
			var rules = new IniFile(fs.Open("rules.ini"));
			var mapSection = file.GetSection("Map");
			var tileset = mapSection.GetValue("Theater", "");
			var iniSize = mapSection.GetValue("Size", "0, 0, 0, 0").Split(',').Select(int.Parse).ToArray();
			var iniBounds = mapSection.GetValue("LocalSize", "0, 0, 0, 0").Split(',').Select(int.Parse).ToArray();

			if (!modData.DefaultTerrainInfo.TryGetValue(tileset, out var terrainInfo))
				throw new InvalidDataException($"Unknown tileset {tileset}");

			var usedAreaSize = new Size(iniSize[2], 2 * iniSize[3]);
			var mapCanvasSize = new Size(usedAreaSize.Width + Cordon.Left + Cordon.Right, usedAreaSize.Height + Cordon.Top + Cordon.Bottom);

			string Text(string label) => label != null && csf.Strings.TryGetValue(label, out var t) ? t : null;

			var map = new Map(modData, terrainInfo, mapCanvasSize)
			{
				Title = (Get("TitlePrefix") is string prefix ? prefix + ": " : "") + (Text(Get("Title")) ?? mission.Key),
				Author = "Westwood Studios (converted from your game files)",
				RequiresMod = modData.Manifest.Id,
				Visibility = MapVisibility.MissionSelector,
				Categories = ["Campaign"],
			};

			size = new int2(iniSize[2], iniSize[3]);
			var players = ReadPlayers(file, rules);

			ReadTiles(map, file, size);
			ReadActors(map, file, "Structures", size);
			ReadActors(map, file, "Units", size);
			ReadActors(map, file, "Infantry", size);
			ReadActors(map, file, "Aircraft", size);
			ReadTerrainActors(map, file, size);
			ReadWaypoints(map, file, size);
			ReadOverlay(map, file, size);
			ReadLighting(map, file);
			ReadLamps(map, file);
			ApplyOccupancyOverrides(map, file);
			AddElevatedBridges(map);
			AddTerrainOverrides(map, fs);

			map.PlayerDefinitions = players.ToMiniYaml();

			// LocalSize.X counts half-diamonds from the left: the skirmish importer's bounds cut the leftmost
			// column, where ALL01T starts Tanya. Widen by one column each side (MapSize has the room).
			var view = PlayerViewBounds(file, iniBounds);
			SetInteractableBounds(map, [view[0] - 1, view[1], view[2] + 2, view[3]]);

			if (Get("SharedSequences") is string sequences)
				map.SequenceDefinitions = new MiniYaml(sequences);

			var sharedRules = Get("SharedRules") is string sr ? sr + ", " : "";
			map.RuleDefinitions = new MiniYaml("rv|rules/campaign-rules.yaml, " + sharedRules + "rules.yaml, briefing.yaml, ambient.yaml",
				map.RuleDefinitions?.Nodes ?? []);

			// Rebuild from scratch so removed/renamed files don't linger between versions.
			if (Directory.Exists(outputDir))
				Directory.Delete(outputDir, true);

			var package = new Folder(outputDir);
			map.Save(package);

			// Mission files from the mod.
			var templateDir = Get("Template");
			var luaSources = new StringBuilder();
			foreach (var f in (Get("Files") ?? "").Split(',', StringSplitOptions.TrimEntries | StringSplitOptions.RemoveEmptyEntries))
			{
				var data = fs.Open(templateDir + "/" + f).ReadAllBytes();
				package.Update(f, data);
				if (f.EndsWith(".lua", StringComparison.Ordinal))
					luaSources.Append(Encoding.UTF8.GetString(data));
			}

			foreach (var f in (Get("SharedScripts") ?? "").Split(',', StringSplitOptions.TrimEntries | StringSplitOptions.RemoveEmptyEntries))
				luaSources.Append(Encoding.UTF8.GetString(fs.Open(f).ReadAllBytes()));

			var briefing = Text(Get("Briefing")) ?? "";
			var missionData = "World:\n\tMissionData:\n\t\tBriefing: " + EscapeYaml(briefing) + "\n";

			// [Basic] movies (Bink, from movies01/02.mix): Intro plays before the mission; Brief is the briefing movie,
			// which RA2 also plays before the mission when there is no Intro; Win/Lose play at the end.
			string Movie(string key)
			{
				var name = file.GetSection("Basic").GetValue(key, "<none>").ToLowerInvariant();
				return name != "<none>" && fs.Exists(name + ".bik") ? name + ".bik" : null;
			}

			var introMovie = Movie("Intro");
			var briefMovie = Movie("Brief");
			if ((introMovie ?? briefMovie) is string start)
				missionData += "\t\tStartVideo: " + start + "\n";
			if (briefMovie != null)
				missionData += "\t\tBriefingVideo: " + briefMovie + "\n";
			if (Movie("Win") is string win)
				missionData += "\t\tWinVideo: " + win + "\n";
			if (Movie("Lose") is string lose)
				missionData += "\t\tLossVideo: " + lose + "\n";

			// Next: the mission that starts automatically after this one is won (folder name).
			if (Get("Next") is string next)
				missionData += "\t\tNextMission: " + next + "\n";

			package.Update("briefing.yaml", Encoding.UTF8.GetBytes(missionData));

			var playerSide = file.GetSection(file.GetSection("Basic").GetValue("Player", "Player House"), true).GetValue("Country", "Player");
			var isSoviet = file.GetSection(playerSide, true).GetValue("Side", "GDI") == "Nod";
			package.Update("mission-data.lua", Encoding.UTF8.GetBytes(
				GenerateLua(fs, file, csf, isSoviet, luaSources.ToString(), map)));
			package.Update("ambient.yaml", Encoding.UTF8.GetBytes(ambientRules.ToString()));
		}

		// "Resize Player View" (trigger action 40: x, y, w, h in params 2-5, same units as [Map] LocalSize)
		// widens the playable area during the mission (ALL05S, ALL11T, SOV10T put their objectives there).
		// OpenRA can't change the bounds at runtime, so the map gets the union of LocalSize and every
		// resize rectangle; the shroud still hides the extra area until it is revealed.
		static int[] PlayerViewBounds(IniFile file, int[] localSize)
		{
			int left = localSize[0], top = localSize[1];
			int right = left + localSize[2], bottom = top + localSize[3];
			foreach (var kv in file.GetSection("Actions", true))
			{
				var f = kv.Value.Split(',');
				if (f.Length == 0 || !int.TryParse(f[0], out var count))
					continue;

				for (var i = 0; i < count && 1 + i * 8 + 7 < f.Length; i++)
				{
					var a = f.Skip(1 + i * 8).Take(8).ToArray();
					if (a[0].Trim() != "40")
						continue;

					var r = a.Skip(3).Take(4).Select(v => Exts.ParseInt32Invariant(v.Trim())).ToArray();
					left = Math.Min(left, r[0]);
					top = Math.Min(top, r[1]);
					right = Math.Max(right, r[0] + r[2]);
					bottom = Math.Max(bottom, r[1] + r[3]);
				}
			}

			return [left, top, right - left, bottom - top];
		}

		MapPlayers ReadPlayers(IniFile file, IniFile rules)
		{
			var players = new MapPlayers();
			players.Players.Add("Neutral", new PlayerReference { Name = "Neutral", OwnsWorld = true, NonCombatant = true, Faction = "Random" });

			var playerHouse = file.GetSection("Basic").GetValue("Player", "Player House");
			var houses = file.GetSection("Houses", true).Select(kv => kv.Value).ToList();
			var colors = rules.GetSection("Colors", true);

			foreach (var house in houses)
			{
				var hs = file.GetSection(house, true);
				var country = hs.GetValue("Country", house.Replace(" House", ""));

				// Maps either define their own countries (Player, BadGuy1, ... with ParentCountry/Side) or use the
				// rules.ini countries directly as houses (Americans, Russians, Neutral, ...).
				var cs = file.GetSection(country, true);
				if (!cs.Contains("Side"))
					cs = rules.GetSection(country, true);
				var side = cs.GetValue("Side", "GDI");
				var parent = cs.GetValue("ParentCountry", country);
				var civilian = side == "Civilian" || parent == "Neutral" || parent == "Special";

				// "Neutral" is OpenRA's world owner: rename the map's own Neutral/Special houses.
				var name = country is "Neutral" or "Special" or "Creeps" ? country + "House" : country;
				houseToPlayer[house] = name;
				countryToPlayer[country] = name;

				string faction;
				if (civilian)
					faction = "america";
				else if (side == "Nod")
					faction = SovietFactions.GetValueOrDefault(parent, "russia");
				else
					faction = AlliedFactions.GetValueOrDefault(parent, "america");

				var pr = new PlayerReference
				{
					Name = name,
					Faction = faction,
					LockFaction = true,
					LockColor = true,
					Color = HsvColor(colors.GetValue(hs.GetValue("Color", "Grey"), "0,0,131")),
					NonCombatant = civilian,
				};

				if (house == playerHouse)
				{
					pr.Playable = true;
					pr.Required = true;
					pr.AllowBots = false;
					pr.LockSpawn = true;
					pr.LockTeam = true;
				}

				players.Players.Add(name, pr);
			}

			// RA2 alliances are per house and may be asymmetric; OpenRA's are per player too.
			foreach (var house in houses)
			{
				var pr = players.Players[houseToPlayer[house]];
				var allies = file.GetSection(house, true).GetValue("Allies", "")
					.Split(',', StringSplitOptions.TrimEntries | StringSplitOptions.RemoveEmptyEntries)
					.Where(h => h != house && houseToPlayer.ContainsKey(h))
					.Select(h => houseToPlayer[h]).ToArray();

				// Civilian houses stay neutral to everyone: RA2 lists them as allies of every side, but in RV an
				// allied building can't be garrisoned for its occupants' side (ChangeOwnerOnGarrisoner), so troops in
				// civilian buildings never changed sides or fired.
				if (pr.NonCombatant)
				{
					pr.Allies = [];
					continue;
				}

				pr.Allies = allies.Where(a => !players.Players[a].NonCombatant).ToArray();

				pr.Enemies = houses
					.Select(h => players.Players[houseToPlayer[h]])
					.Where(o => o != pr && !o.NonCombatant && !allies.Contains(o.Name)
						&& !file.GetSection(HouseOf(o.Name), true).GetValue("Allies", "").Contains(house))
					.Select(o => o.Name).ToArray();
			}

			return players;
		}

		string HouseOf(string player) => houseToPlayer.First(kv => kv.Value == player).Key;

		static Color HsvColor(string hsv)
		{
			var p = hsv.Split(',').Select(x => int.Parse(x.Trim(), NumberFormatInfo.InvariantInfo)).ToArray();
			return Color.FromAhsv(p[0] / 255f, p[1] / 255f, p[2] / 255f);
		}

		protected override void ReadActors(Map map, IniFile file, string type, int2 fullSize)
		{
			var nodes = new List<MiniYamlNode>();
			var section = file.GetSection(type, true);
			var prefix = type == "Infantry" ? "Infantry" : type.TrimEnd('s');
			var tagField = type switch { "Structures" => 6, "Infantry" => 8, _ => 7 };
			var missionField = type switch { "Structures" => -1, _ => 6 };

			foreach (var kv in section)
			{
				var entries = kv.Value.Split(',');
				var isDeployed = false;
				var name = entries[1].ToLowerInvariant();
				if (DeployableActors.TryGetValue(name, out var n))
				{
					name = n;
					isDeployed = true;
				}

				if (ReplaceActors.TryGetValue(name, out var replacement))
					name = replacement;

				if (!map.Rules.Actors.ContainsKey(name) && !campaignActors.Contains(name))
				{
					Console.WriteLine($"Ignoring unknown actor type: `{name}`");
					continue;
				}

				var health = Exts.ParseInt16Invariant(entries[2]);
				var cell = ToMPos(Exts.ParseInt32Invariant(entries[3]), Exts.ParseInt32Invariant(entries[4]), fullSize.X).ToCPos(map);
				var facing = (byte)(224 - Exts.ParseByteInvariant(entries[type == "Infantry" ? 7 : 5]));
				var owner = houseToPlayer.GetValueOrDefault(entries[0], "Neutral");

				var ar = new ActorReference(name)
				{
					new LocationInit(cell),
					new OwnerInit(owner)
				};

				if (type == "Infantry")
				{
					var subcell = Exts.ParseByteInvariant(entries[5]) switch { 2 => 3, 3 => 1, 4 => 2, _ => 0 };
					if (subcell != 0)
						ar.Add(new SubCellInit((SubCell)subcell));
				}

				if (health != 256)
					ar.Add(new HealthInit(100 * health / 256));

				ar.Add(new FacingInit(WAngle.FromFacing(facing)));
				if (isDeployed)
					ar.Add(new DeployStateInit(DeployState.Deployed));

				var actorName = prefix + kv.Key;
				nodes.Add(new MiniYamlNode(actorName, ar.Save()));

				if (entries.Length > tagField && entries[tagField] != "None")
				{
					if (!tagToActors.TryGetValue(entries[tagField], out var list))
						tagToActors[entries[tagField]] = list = [];
					list.Add(actorName);
				}

				if (missionField > 0 && entries.Length > missionField)
					actorMissions.Add((actorName, entries[missionField]));
			}

			map.ActorDefinitions = map.ActorDefinitions.Concat(nodes).ToArray();
		}

		// Trait types that make an RV building garrisonable (see ^GarrisonableBuilding). AutoTarget and its
		// priorities only exist to let the garrison shoot, and AutoTarget requires the attack trait.
		static readonly string[] GarrisonTraits =
		[
			"Garrisonable", "ChangeOwnerOnGarrisoner", "WithGarrisonPipsDecoration", "AttackOpenTopped",
			"AutoTarget", "AutoTargetPriority"
		];

		// Maps override rules per type. RV makes most civilian buildings garrisonable, but missions turn that
		// off for buildings that are objectives (CanBeOccupied=no): in SOV01T the Pentagon wings, which Soviet
		// infantry then tried to garrison instead of attacking. Apply that override by removing the garrison.
		void ApplyOccupancyOverrides(Map map, IniFile file)
		{
			var nodes = new List<MiniYamlNode>();
			foreach (var section in file.Sections)
			{
				var value = section.GetValue("CanBeOccupied", null);
				if (value == null || !value.Trim().Equals("no", StringComparison.OrdinalIgnoreCase))
					continue;

				var name = section.Name.ToLowerInvariant();
				if (!Game.ModData.DefaultRules.Actors.TryGetValue(name, out var actor) || !actor.HasTraitInfo<OpenRA.Mods.AS.Traits.GarrisonableInfo>())
					continue;

				// Traits that only apply while garrisoned go too; "not garrisoned" traits become unconditional.
				var loaded = actor.TraitInfo<OpenRA.Mods.AS.Traits.GarrisonableInfo>().LoadedCondition;
				var removals = new List<MiniYamlNode>();
				foreach (var t in actor.TraitInfos<TraitInfo>())
				{
					var type = t.GetType().Name;
					type = type.EndsWith("Info", StringComparison.Ordinal) ? type[..^4] : type;
					var key = type + (t.InstanceName != null ? "@" + t.InstanceName : "");
					var condition = (t as ConditionalTraitInfo)?.RequiresCondition?.Expression?.Replace(" ", "");
					if (GarrisonTraits.Contains(type) || (loaded != null && condition == loaded))
						removals.Add(new MiniYamlNode("-" + key, ""));
					else if (loaded != null && condition == "!" + loaded)
						removals.Add(new MiniYamlNode(key, new MiniYaml("", [new("RequiresCondition", "true")])));
				}

				if (removals.Count > 0)
					nodes.Add(new MiniYamlNode(name, new MiniYaml("", removals)));
			}

			if (nodes.Count == 0)
				return;

			// Merge with nodes an earlier step may have written for the same actor (duplicate keys are invalid).
			var rules = map.RuleDefinitions ?? new MiniYaml("");
			var merged = rules.Nodes.ToList();
			foreach (var n in nodes)
			{
				var i = merged.FindIndex(m => m.Key == n.Key);
				if (i < 0)
					merged.Add(n);
				else
					merged[i] = new MiniYamlNode(n.Key, new MiniYaml(merged[i].Value.Value, merged[i].Value.Nodes.Concat(n.Value.Nodes)));
			}

			map.RuleDefinitions = new MiniYaml(rules.Value, merged);
		}

		// The base importer writes a map's lamp overrides ([INYELWLAMP] etc.) under the RA2 name, but the lamps
		// themselves are imported as RV's replacement actors (galite.yellow, ...), so the overrides never applied
		// and every lamp used RV's much stronger defaults: a bright yellow wash over SOV01T's start area.
		protected override void ReadLamps(Map map, IniFile file)
		{
			var lightingTypes = new Dictionary<string, string>()
			{
				{ "LightIntensity", "Intensity" },
				{ "LightRedTint", "RedTint" },
				{ "LightGreenTint", "GreenTint" },
				{ "LightBlueTint", "BlueTint" },
			};

			var nodes = new List<MiniYamlNode>();
			foreach (var lamp in LampActors)
			{
				var lightingNodes = new List<MiniYamlNode>();
				foreach (var kv in file.GetSection(lamp, true))
				{
					if (kv.Key == "LightVisibility")
					{
						var visibility = FieldLoader.GetValue<int>(kv.Key, kv.Value);
						lightingNodes.Add(new MiniYamlNode("Range", FieldSaver.FormatValue(new WDist(visibility * 4))));
					}
					else if (lightingTypes.TryGetValue(kv.Key, out var lightingType))
					{
						var value = FieldLoader.GetValue<float>(kv.Key, kv.Value.Replace(',', '.'));
						lightingNodes.Add(new MiniYamlNode(lightingType, FieldSaver.FormatValue(value)));
					}
				}

				if (lightingNodes.Count == 0)
					continue;

				var name = lamp.ToLowerInvariant();
				if (ReplaceActors.TryGetValue(name, out var replacement))
					name = replacement;

				if (!map.Rules.Actors.ContainsKey(name))
					continue;

				nodes.Add(new MiniYamlNode(name, new MiniYaml("",
				[
					new MiniYamlNode("TerrainLightSource", new MiniYaml("", lightingNodes))
				])));
			}

			map.RuleDefinitions = (map.RuleDefinitions ?? new MiniYaml("")).WithNodesAppended(nodes);
		}

		// High bridges are overlays (one bridge1/bridge2 piece per cell). RV's skirmish maps get their walkable
		// ElevatedBridgePlaceholder definitions by hand; generate them from each straight run of pieces:
		// bridge1/bridgb1 run along X, bridge2/bridgb2 along Y, three cells wide, with an end cell beyond each side.
		void AddElevatedBridges(Map map)
		{
			var pieces = new List<(string Type, CPos Cell)>();
			foreach (var node in map.ActorDefinitions)
			{
				var type = node.Value.Value;
				if (type is "bridge1" or "bridge2" or "bridgb1" or "bridgb2")
				{
					var loc = node.Value.NodeWithKeyOrDefault("Location")?.Value.Value;
					if (loc != null)
						pieces.Add((type, FieldLoader.GetValue<CPos>("Location", loc)));
				}
			}

			var nodes = new List<MiniYamlNode> { new("ElevatedBridgeLayer", "") };
			var done = new HashSet<CPos>();
			var index = 0;
			foreach (var (type, start) in pieces.OrderBy(p => p.Cell.X).ThenBy(p => p.Cell.Y))
			{
				if (done.Contains(start))
					continue;

				var alongX = type.EndsWith('1');
				var step = alongX ? new CVec(1, 0) : new CVec(0, 1);
				var cells = new List<CPos>();
				for (var c = start; pieces.Any(p => p.Cell == c && p.Type == type); c += step)
				{
					cells.Add(c);
					done.Add(c);
				}

				var across = alongX ? new CVec(0, 1) : new CVec(1, 0);
				var location = start - step - across;
				var length = cells.Count + 1;
				var endA = start - step;
				var endB = cells[^1] + step;

				// The deck sits at the height of the ground the bridge ends rest on.
				var height = 0;
				foreach (var end in new[] { endA, endB })
					for (var i = -1; i <= 1; i++)
						if (map.Height.Contains(end + across * i))
							height = Math.Max(height, map.Height[end + across * i]);

				nodes.Add(new MiniYamlNode("ElevatedBridgePlaceholder@ra2bridge" + index++, new MiniYaml("",
				[
					new("Location", FieldSaver.FormatValue(location)),
					new("Orientation", alongX ? "X" : "Y"),
					new("Length", FieldSaver.FormatValue(length)),
					new("Height", FieldSaver.FormatValue(height)),
				])));
			}

			if (index == 0)
				return;

			// Merge into the World node the lighting import may already have added (duplicate keys are invalid).
			var rules = map.RuleDefinitions ?? new MiniYaml("");
			var world = rules.Nodes.FirstOrDefault(n => n.Key == "World");
			var others = rules.Nodes.Where(n => n != world);
			var worldNodes = (world?.Value.Nodes ?? []).Concat(nodes).ToList();
			map.RuleDefinitions = new MiniYaml(rules.Value, others.Append(new MiniYamlNode("World", new MiniYaml("", worldNodes))));
		}

		// RA2 terrain types from the TMP tile headers, as mapped by LegacyTilesetImporter.
		static readonly string[] TmpTerrainTypes =
		[
			"Clear", "Clear", "Ice", "Ice", "Ice", "Road", "Rail", "Impassable", "Impassable",
			"Water", "Water", "Road", "DirtRoad", "Clear", "Rough", "Cliff"
		];

		// The mod's tilesets make the tunnel tile sets impassable (no tunnels in multiplayer), but the campaign
		// maps use RA2's passable tunnel *floor* tiles as pavement: e.g. the whole yard around the Soviet 01
		// airport, so engineers could never reach it. Restore the original terrain type for any cell the mod
		// blocks but RA2 let units walk on.
		void AddTerrainOverrides(Map map, IReadOnlyFileSystem fs)
		{
			var terrainInfo = (ITemplatedTerrainInfo)Game.ModData.DefaultTerrainInfo[map.Tileset];

			// Read RA2's own tiles: Yuri's Revenge mixes are mounted first and its copies of some tiles
			// (e.g. dtunn01.urb) changed the land type to impassable.
			IReadOnlyPackage theater = null;
			var theaterMix = map.Tileset switch { "URBAN" => "isourb.mix", "TEMPERATE" => "isotemp.mix", "SNOW" => "isosnow.mix", _ => null };
			if (theaterMix != null && fs is OpenRA.FileSystem.FileSystem mounted && fs.Exists("ra2|" + theaterMix))
				theater = mounted.OpenPackage("ra2|" + theaterMix);
			var tmpCache = new Dictionary<string, byte[]>();
			var overrides = new Dictionary<string, List<CPos>>();
			string[] blocked = ["Cliff", "Impassable"];

			byte[] LandTypes(string image)
			{
				if (tmpCache.TryGetValue(image, out var cached))
					return cached;

				byte[] result = null;
				var s = theater?.GetStream(image);
				if (s != null || fs.TryOpen(image, out s))
				{
					using (s)
					{
						var width = s.ReadInt32();
						var height = s.ReadInt32();
						s.ReadInt32();
						s.ReadInt32();
						var offsets = new int[width * height];
						for (var i = 0; i < offsets.Length; i++)
							offsets[i] = s.ReadInt32();

						result = new byte[offsets.Length];
						for (var i = 0; i < offsets.Length; i++)
						{
							result[i] = byte.MaxValue;
							if (offsets[i] == 0)
								continue;

							// TMP tile header: land type is byte 41.
							s.Position = offsets[i] + 41;
							result[i] = s.ReadUInt8();
						}
					}
				}

				tmpCache[image] = result;
				return result;
			}

			foreach (var cell in map.AllCells)
			{
				var uv = cell.ToMPos(map);
				if (!map.Tiles.Contains(uv))
					continue;

				var tile = map.Tiles[uv];
				if (!terrainInfo.Templates.TryGetValue(tile.Type, out var template) || template is not DefaultTerrainTemplateInfo dt)
					continue;

				var tileInfo = template[tile.Index];
				if (tileInfo == null || dt.Images == null || dt.Images.Length == 0)
					continue;

				var current = terrainInfo.TerrainTypes[tileInfo.TerrainType].Type;
				if (!blocked.Contains(current))
					continue;

				var land = LandTypes(dt.Images[0]);
				if (land == null || tile.Index >= land.Length || land[tile.Index] >= TmpTerrainTypes.Length)
					continue;

				var original = TmpTerrainTypes[land[tile.Index]];
				if (blocked.Contains(original) || original == "Water" || !terrainInfo.TerrainTypes.Any(t => t.Type == original))
					continue;

				if (!overrides.TryGetValue(original, out var cells))
					overrides[original] = cells = [];

				cells.Add(cell);
			}

			if (overrides.Count == 0)
				return;

			var nodes = overrides.Select(o => new MiniYamlNode("TerrainOverride@" + o.Key, new MiniYaml("",
			[
				new("TerrainType", o.Key),
				new("Cells", FieldSaver.FormatValue(o.Value.ToArray())),
			]))).ToList();

			var rules = map.RuleDefinitions ?? new MiniYaml("");
			var world = rules.Nodes.FirstOrDefault(n => n.Key == "World");
			var others = rules.Nodes.Where(n => n != world);
			var worldNodes = (world?.Value.Nodes ?? []).Concat(nodes).ToList();
			map.RuleDefinitions = new MiniYaml(rules.Value, others.Append(new MiniYamlNode("World", new MiniYaml("", worldNodes))));
		}

		protected override void ReadWaypoints(Map map, IniFile file, int2 fullSize)
		{
			var nodes = new List<MiniYamlNode>();
			foreach (var kv in file.GetSection("Waypoints", true))
			{
				var pos = Exts.ParseInt32Invariant(kv.Value);
				var ry = pos / 1000;
				var rx = pos - ry * 1000;
				var cell = ToMPos(rx, ry, fullSize.X).ToCPos(map);
				var index = Exts.ParseInt32Invariant(kv.Key);
				waypoints.Add((index, cell));

				if (map.Contains(cell))
					nodes.Add(new MiniYamlNode("wp" + index, new ActorReference("waypoint")
					{
						new LocationInit(cell),
						new OwnerInit("Neutral")
					}.Save()));
			}

			map.ActorDefinitions = map.ActorDefinitions.Concat(nodes).ToArray();
		}

		string GenerateLua(IReadOnlyFileSystem fs, IniFile file, CsfFile csf, bool soviet, string luaSources, Map map)
		{
			var sb = new StringBuilder();
			sb.AppendLine("-- Generated at runtime from your Red Alert 2 game files. Do not edit or redistribute.");
			sb.AppendLine("RA2Data = {}");

			sb.AppendLine("RA2Data.Waypoints = {");
			foreach (var (index, cell) in waypoints.OrderBy(w => w.Index))
				sb.AppendLine(CultureInfo.InvariantCulture, $"\t[{index}] = CPos.New({cell.X}, {cell.Y}),");
			sb.AppendLine("}");

			// Trigger names, keyed by tag id.
			var triggers = file.GetSection("Triggers", true).ToDictionary(kv => kv.Key, kv => kv.Value.Split(',')[2]);
			var tagTrigger = file.GetSection("Tags", true).ToDictionary(kv => kv.Key, kv =>
			{
				var t = kv.Value.Split(',')[2];
				return triggers.GetValueOrDefault(t, t);
			});

			var cellTags = new Dictionary<string, List<CPos>>();
			foreach (var kv in file.GetSection("CellTags", true))
			{
				var pos = Exts.ParseInt32Invariant(kv.Key);
				var ry = pos / 1000;
				var rx = pos - ry * 1000;
				var trigger = tagTrigger.GetValueOrDefault(kv.Value, kv.Value);
				if (!cellTags.TryGetValue(trigger, out var cells))
					cellTags[trigger] = cells = [];
				cells.Add(ToMPos(rx, ry, size.X).ToCPos(map));
			}

			sb.AppendLine("RA2Data.CellTags = {");
			foreach (var kv in cellTags.OrderBy(kv => kv.Key, StringComparer.Ordinal))
				sb.AppendLine($"\t[{LuaString(kv.Key)}] = {{ " +
					string.Join(", ", kv.Value.Select(c => string.Create(CultureInfo.InvariantCulture, $"CPos.New({c.X}, {c.Y})"))) + " },");
			sb.AppendLine("}");

			sb.AppendLine("RA2Data.TaggedActors = {");
			var byTrigger = new Dictionary<string, List<string>>();
			foreach (var kv in tagToActors)
			{
				var trigger = tagTrigger.GetValueOrDefault(kv.Key, kv.Key);
				if (!byTrigger.TryGetValue(trigger, out var list))
					byTrigger[trigger] = list = [];
				list.AddRange(kv.Value);
			}

			foreach (var kv in byTrigger.OrderBy(kv => kv.Key, StringComparer.Ordinal))
				sb.AppendLine($"\t[{LuaString(kv.Key)}] = {{ " + string.Join(", ", kv.Value.Select(LuaString)) + " },");
			sb.AppendLine("}");

			// House starting credits are stored in hundreds.
			sb.AppendLine("RA2Data.Credits = {");
			foreach (var kv in houseToPlayer)
				if (int.TryParse(file.GetSection(kv.Key, true).GetValue("Credits", "0"), out var credits))
					sb.AppendLine(CultureInfo.InvariantCulture, $"\t[{LuaString(kv.Value)}] = {credits * 100},");
			sb.AppendLine("}");

			sb.AppendLine("RA2Data.ActorMissions = {");
			foreach (var (actor, m) in actorMissions)
				sb.AppendLine($"\t[{LuaString(actor)}] = {LuaString(m)},");
			sb.AppendLine("}");

			// Only export the strings, speech and sounds our scripts actually reference.
			var referenced = new HashSet<string>(
				Regex.Matches(luaSources, "\"([^\"\\\\\\n]+)\"").Select(m => m.Groups[1].Value),
				StringComparer.OrdinalIgnoreCase);

			sb.AppendLine("RA2Data.Strings = {");
			foreach (var label in referenced.Where(csf.Strings.ContainsKey).OrderBy(x => x, StringComparer.OrdinalIgnoreCase))
				sb.AppendLine($"\t[{LuaString(label.ToLowerInvariant())}] = {LuaString(csf.Strings[label])},");
			sb.AppendLine("}");

			var eva = new IniFile(fs.Open("eva.ini"));
			sb.AppendLine("RA2Data.Speech = {");
			foreach (var key in referenced.OrderBy(x => x, StringComparer.OrdinalIgnoreCase))
			{
				var s = eva.GetSection(key, true);
				var wav = s.GetValue(soviet ? "Russian" : "Allied", null) ?? s.GetValue("Allied", null);
				if (!string.IsNullOrEmpty(wav))
					sb.AppendLine($"\t[{LuaString(key.ToLowerInvariant())}] = {LuaString(wav.Trim() + ".wav")},");
			}

			sb.AppendLine("}");

			var sound = new IniFile(fs.Open("sound.ini"));
			var sounds = new StringBuilder("RA2Data.Sounds = {\n");
			var ambients = new StringBuilder("RA2Data.Ambients = {\n");
			foreach (var key in referenced.OrderBy(x => x, StringComparer.OrdinalIgnoreCase))
			{
				var s = sound.GetSection(key, true);
				var names = s.GetValue("Sounds", "").Split(' ', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries)
					.Select(x => x.TrimStart('$', '~', '#').ToLowerInvariant() + ".wav")
					.Where(fs.Exists).ToArray();
				if (names.Length == 0)
					continue;

				var lower = key.ToLowerInvariant();
				if (!lower.StartsWith("_amb_", StringComparison.Ordinal))
				{
					sounds.AppendLine($"\t[{LuaString(lower)}] = {{ " + string.Join(", ", names.Select(LuaString)) + " },");
					continue;
				}

				// Ambient loops ("Play Sound Effect At" _Amb_* in the original) become emitter actors with AmbientSound.
				// RA2 Volume is 0-100; Delay is a min/max pause in milliseconds between random samples.
				var actor = "ra2amb." + lower[1..];
				var volume = Exts.ParseInt32Invariant(s.GetValue("Volume", "100").Trim()) / 100f;
				var delay = s.GetValue("Delay", "").Split(' ', StringSplitOptions.RemoveEmptyEntries)
					.Select(x => Math.Max(1, Exts.ParseInt32Invariant(x) / 40)).ToArray();
				ambientRules.AppendLine(actor + ":");
				ambientRules.AppendLine("\tInherits: ^RA2AmbientSound");
				ambientRules.AppendLine("\tAmbientSound:");
				ambientRules.AppendLine("\t\tSoundFiles: " + string.Join(", ", names));
				ambientRules.AppendLine("\t\tVolume: " + FieldSaver.FormatValue(volume));
				if (delay.Length > 0)
					ambientRules.AppendLine("\t\tInterval: " + string.Join(", ", delay.Length == 1 ? new[] { delay[0], delay[0] } : delay.Take(2).ToArray()));
				ambientRules.AppendLine();
				ambients.AppendLine($"\t[{LuaString(lower)}] = {LuaString(actor)},");
			}

			sb.Append(sounds).AppendLine("}");
			sb.Append(ambients).AppendLine("}");
			return sb.ToString();
		}

		static string LuaString(string s)
		{
			var sb = new StringBuilder("\"");
			foreach (var c in s)
			{
				switch (c)
				{
					case '\\': sb.Append("\\\\"); break;
					case '"': sb.Append("\\\""); break;
					case '\n': sb.Append("\\n"); break;
					case '\r': break;
					case '\t': sb.Append(' '); break;
					default: sb.Append(c); break;
				}
			}

			return sb.Append('"').ToString();
		}

		static string EscapeYaml(string s)
		{
			// MiniYaml: '#' starts a comment and MissionData turns a literal "\n" into a line break.
			return s.Replace("\r", "").Replace("\n", "\\n").Replace("\t", " ").Replace("#", "\\#").Trim();
		}
	}
}
