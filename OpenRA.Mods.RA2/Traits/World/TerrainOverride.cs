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

using OpenRA.Graphics;
using OpenRA.Traits;

namespace OpenRA.Mods.RA2.Traits
{
	[TraitLocation(SystemActors.World)]
	[Desc("Overrides the terrain type of individual cells when the map loads. Used by converted RA2 campaign maps",
		"where the original tile is passable but the mod's tileset marks it impassable (e.g. tunnel floor tiles",
		"used as pavement around the Soviet 01 airport).")]
	public class TerrainOverrideInfo : TraitInfo
	{
		[FieldLoader.Require]
		[Desc("Terrain type to apply.")]
		public readonly string TerrainType = null;

		[FieldLoader.Require]
		[Desc("Cells to change.")]
		public readonly CPos[] Cells = [];

		public override object Create(ActorInitializer init) { return new TerrainOverride(this); }
	}

	public class TerrainOverride : IWorldLoaded
	{
		readonly TerrainOverrideInfo info;

		public TerrainOverride(TerrainOverrideInfo info)
		{
			this.info = info;
		}

		void IWorldLoaded.WorldLoaded(World w, WorldRenderer wr)
		{
			var index = w.Map.Rules.TerrainInfo.GetTerrainIndex(info.TerrainType);
			foreach (var cell in info.Cells)
				if (w.Map.CustomTerrain.Contains(cell) && w.Map.CustomTerrain[cell] == byte.MaxValue)
					w.Map.CustomTerrain[cell] = index;
		}
	}
}
