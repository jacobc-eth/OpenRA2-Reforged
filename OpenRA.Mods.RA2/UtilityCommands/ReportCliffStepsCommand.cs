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
using System.Linq;
using OpenRA.FileSystem;
using OpenRA.Mods.Common.Terrain;
using OpenRA.Mods.RA2.Lint;

namespace OpenRA.Mods.RA2.UtilityCommands
{
	sealed class ReportCliffStepsCommand : IUtilityCommand
	{
		string IUtilityCommand.Name => "--report-cliff-steps";

		bool IUtilityCommand.ValidateArguments(string[] args) { return args.Length >= 2; }

		[Desc("MAPFILE [LOCOMOTOR]", "List passable cliff steps on a map with the tile templates and terrain types involved.")]
		void IUtilityCommand.Run(Utility utility, string[] args)
		{
			var modData = Game.ModData = utility.ModData;
			using var package = new Folder(Platform.EngineDir).OpenPackage(args[1], modData.ModFiles);
			var map = new Map(modData, package);
			var locomotor = args.Length > 2 ? args[2] : "tracked";
			var terrain = (ITemplatedTerrainInfo)map.Rules.TerrainInfo;

			string Describe(CPos c)
			{
				var tile = map.Tiles[c];
				var template = terrain.Templates.TryGetValue(tile.Type, out var t) ? t : null;
				var category = template?.Categories.FirstOrDefault() ?? "?";
				var type = map.Rules.TerrainInfo.TerrainTypes[map.GetTerrainIndex(c)].Type;
				return $"{c} h={map.Height[c]} template={tile.Type}#{tile.Index} [{category}] terrain={type}";
			}

			var all = CheckCliffPassability.FindCliffSteps(map).ToList();
			Console.WriteLine($"{map.Title}: grid height {map.Grid.MaximumTerrainHeight}, locomotors with steps: {string.Join(", ", all.Select(a => $"{a.Locomotor}={a.Cells.Count}"))}");
			foreach (var (name, steps) in all.Where(s => s.Locomotor == locomotor))
			{
				Console.WriteLine($"{map.Title}: {steps.Count} passable cliff step(s) for {name}");
				foreach (var (from, to) in steps)
					Console.WriteLine($"  {Describe(from)}  ->  {Describe(to)}");
			}
		}
	}
}
