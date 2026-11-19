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
		const string ImporterVersion = "3";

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
			Add(fs.Open(info["Source"].Value).ReadAllBytes());
			foreach (var f in info.GetValueOrDefault("Files")?.Value?.Split(',', StringSplitOptions.TrimEntries | StringSplitOptions.RemoveEmptyEntries) ?? [])
				Add(fs.Open(info["Template"].Value + "/" + f).ReadAllBytes());
			foreach (var key in new[] { "SharedScripts", "SharedRules" })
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

		// The skirmish importer hides the bottom rows of LocalSize; campaign maps start the player's units
		// there (Tanya in ALL01T, the MCV in SOV01T), which left them outside the playable area.
		protected override int2 UninteractableMargin { get; } = new int2(0, 0);

		readonly Dictionary<string, string> houseToPlayer = new(StringComparer.OrdinalIgnoreCase);
		readonly Dictionary<string, List<string>> tagToActors = [];
		readonly List<(string Actor, string Mission)> actorMissions = [];
		readonly List<(int Index, CPos Cell)> waypoints = [];
		int2 size;

		void Import(ModData modData, MiniYamlNode mission, CsfFile csf, string outputDir)
		{
			Game.ModData = modData;
			var fs = modData.DefaultFileSystem;
			var info = mission.Value.ToDictionary();
			string Get(string key, string def = null) => info.TryGetValue(key, out var v) ? v.Value : def;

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

			map.PlayerDefinitions = players.ToMiniYaml();

			// LocalSize.X counts half-diamonds from the left: the skirmish importer's bounds cut the leftmost
			// column, where ALL01T starts Tanya. Widen by one column each side (MapSize has the room).
			SetInteractableBounds(map, [iniBounds[0] - 1, iniBounds[1], iniBounds[2] + 2, iniBounds[3]]);

			var sharedRules = Get("SharedRules") is string sr ? sr + ", " : "";
			map.RuleDefinitions = new MiniYaml("rv|rules/campaign-rules.yaml, " + sharedRules + "rules.yaml, briefing.yaml",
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
			package.Update("briefing.yaml", Encoding.UTF8.GetBytes(
				"World:\n\tMissionData:\n\t\tBriefing: " + EscapeYaml(briefing) + "\n"));

			var playerSide = file.GetSection(file.GetSection("Basic").GetValue("Player", "Player House"), true).GetValue("Country", "Player");
			var isSoviet = file.GetSection(playerSide, true).GetValue("Side", "GDI") == "Nod";
			package.Update("mission-data.lua", Encoding.UTF8.GetBytes(
				GenerateLua(fs, file, csf, isSoviet, luaSources.ToString(), map)));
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
				var cs = file.GetSection(country, true);
				var side = cs.GetValue("Side", "GDI");
				var parent = cs.GetValue("ParentCountry", "");
				var civilian = side == "Civilian" || parent == "Neutral" || parent == "Special";
				houseToPlayer[house] = country;

				string faction;
				if (civilian)
					faction = "america";
				else if (side == "Nod")
					faction = SovietFactions.GetValueOrDefault(parent, "russia");
				else
					faction = AlliedFactions.GetValueOrDefault(parent, "america");

				var pr = new PlayerReference
				{
					Name = country,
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

				players.Players.Add(country, pr);
			}

			// RA2 alliances are per house and may be asymmetric; OpenRA's are per player too.
			foreach (var house in houses)
			{
				var pr = players.Players[houseToPlayer[house]];
				var allies = file.GetSection(house, true).GetValue("Allies", "")
					.Split(',', StringSplitOptions.TrimEntries | StringSplitOptions.RemoveEmptyEntries)
					.Where(h => h != house && houseToPlayer.ContainsKey(h))
					.Select(h => houseToPlayer[h]).ToArray();

				pr.Allies = allies;
				if (pr.NonCombatant)
					continue;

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

				if (!map.Rules.Actors.ContainsKey(name))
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
			sb.AppendLine("RA2Data.Sounds = {");
			foreach (var key in referenced.OrderBy(x => x, StringComparer.OrdinalIgnoreCase))
			{
				var s = sound.GetSection(key, true);
				var names = s.GetValue("Sounds", "").Split(' ', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries)
					.Select(x => x.TrimStart('$', '~', '#').ToLowerInvariant() + ".wav")
					.Where(fs.Exists).ToArray();
				if (names.Length > 0)
					sb.AppendLine($"\t[{LuaString(key.ToLowerInvariant())}] = {{ " + string.Join(", ", names.Select(LuaString)) + " },");
			}

			sb.AppendLine("}");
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
