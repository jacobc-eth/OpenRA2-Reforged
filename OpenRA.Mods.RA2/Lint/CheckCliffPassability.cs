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
using System.Linq;
using OpenRA.Mods.Common.Lint;
using OpenRA.Mods.Common.Terrain;
using OpenRA.Mods.Common.Traits;
using OpenRA.Traits;

namespace OpenRA.Mods.RA2.Lint
{
	/// <summary>
	/// Warns about possible walkable cliffs (#6): two neighbouring flat cells that a locomotor can both enter
	/// but whose heights differ by more than one level. Cliff faces are normally impassable through their
	/// tiles' terrain type or CliffBackImpassabilityLayer (emulated here, as it only runs in-game).
	/// Ramp, slope and bridge templates legitimately rise faster and are skipped. Reported as a warning for
	/// map authors to review: a height jump between flat tiles is suspicious, not proof of a bug.
	/// </summary>
	public class CheckCliffPassability : ILintMapPass
	{
		// Ramps change height by one level per cell; anything steeper is a cliff face.
		public const int MaxPassableHeightStep = 1;

		static readonly CVec[] Neighbours = [new(1, 0), new(0, 1), new(1, 1), new(1, -1)];

		public void Run(Action<string> emitError, Action<string> emitWarning, ModData modData, Map map)
		{
			if (map.Grid.MaximumTerrainHeight == 0)
				return;

			foreach (var (locomotor, cells) in FindCliffSteps(map))
				emitWarning($"Locomotor `{locomotor}` can cross {cells.Count} cliff step(s) (height change > {MaxPassableHeightStep}), " +
					$"e.g. {string.Join(", ", cells.Take(5).Select(p => $"{p.From}->{p.To}"))}.");
		}

		public static IEnumerable<(string Locomotor, List<(CPos From, CPos To)> Cells)> FindCliffSteps(Map map)
		{
			var terrainInfo = map.Rules.TerrainInfo;
			var templates = (terrainInfo as ITemplatedTerrainInfo)?.Templates;

			// Templates whose cells may legitimately rise more than one level per cell.
			bool IsSlopeTile(CPos cell)
			{
				if (templates == null || !templates.TryGetValue(map.Tiles[cell].Type, out var template))
					return false;

				return template.Categories.Any(c => c.Contains("Ramp", StringComparison.OrdinalIgnoreCase)
					|| c.Contains("Slope", StringComparison.OrdinalIgnoreCase)
					|| c.Contains("Bridge", StringComparison.OrdinalIgnoreCase));
			}

			var worldInfo = map.Rules.Actors[SystemActors.World];

			// Emulate CliffBackImpassabilityLayer: cells hidden behind higher terrain become impassable.
			// CliffBackImpassabilityLayerInfo is internal to the engine; match it by name.
			var cliffBack = new HashSet<MPos>();
			var hasCliffBack = worldInfo.TraitInfos<TraitInfo>().Any(t => t.GetType().Name == "CliffBackImpassabilityLayerInfo");
			if (hasCliffBack)
			{
				foreach (var uv in map.AllCells.MapCoords)
				{
					var testCells = map.ProjectedCellsCovering(uv).SelectMany(map.Unproject);
					if (testCells.Any(x => x.V >= uv.V + 4))
						cliffBack.Add(uv);
				}
			}

			foreach (var locomotor in worldInfo.TraitInfos<LocomotorInfo>())
			{
				bool Passable(CPos cell)
				{
					var uv = cell.ToMPos(map);
					if (!map.Contains(cell) || cliffBack.Contains(uv))
						return false;

					var type = terrainInfo.TerrainTypes[map.GetTerrainIndex(cell)].Type;
					return locomotor.TerrainSpeeds.TryGetValue(type, out var ti) && ti.Speed > 0;
				}

				var steps = new List<(CPos, CPos)>();
				foreach (var uv in map.AllCells.MapCoords)
				{
					var cell = uv.ToCPos(map);
					if (!Passable(cell) || IsSlopeTile(cell))
						continue;

					var height = map.Height[uv];
					foreach (var offset in Neighbours)
					{
						var other = cell + offset;
						if (!Passable(other) || IsSlopeTile(other))
							continue;

						if (Math.Abs(height - map.Height[other]) > MaxPassableHeightStep)
							steps.Add((cell, other));
					}
				}

				if (steps.Count > 0)
					yield return (locomotor.Name, steps);
			}
		}
	}
}
