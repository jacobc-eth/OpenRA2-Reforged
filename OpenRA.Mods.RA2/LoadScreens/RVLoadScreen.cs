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
using System.IO;
using System.Linq;
using OpenRA.Mods.Common.LoadScreens;
using OpenRA.Mods.RA2.UtilityCommands;

namespace OpenRA.Mods.RA2.LoadScreens
{
	/// <summary>
	/// The standard logo load screen, plus a step that converts the original RA2 campaign maps from the player's
	/// game files (if installed) into the campaign map folder before the main menu opens.
	/// </summary>
	public sealed class RVLoadScreen : ILoadScreen
	{
		readonly LogoStripeLoadScreen inner = new();
		ModData modData;
		string campaignFolder;

		public void Init(ModData modData, Dictionary<string, string> info)
		{
			this.modData = modData;
			campaignFolder = info.GetValueOrDefault("CampaignFolder", ImportRA2MissionCommand.DefaultOutput);
			inner.Init(modData, info);
		}

		public void Display() => inner.Display();

		public bool BeforeLoad() => inner.BeforeLoad();

		public void StartGame(Arguments args)
		{
			// Test runners convert and patch the missions themselves (tests/campaign/run.sh); a re-import at
			// startup would wipe the patched folder if a mission file changed in the meantime.
			if (args.GetValue("Launch.SkipCampaignImport", "") == "True")
			{
				inner.StartGame(args);
				return;
			}

			try
			{
				var output = Platform.ResolvePath(campaignFolder);
				var written = ImportRA2MissionCommand.ImportAll(modData, output, s => Log.Write("debug", s));
				if (written.Count > 0)
				{
					// The map folders were already scanned before StartGame: register the (re)generated missions.
					var package = modData.MapCache.MapLocations.Keys
						.FirstOrDefault(p => Path.GetFullPath(p.Name) == Path.GetFullPath(output));
					if (package != null)
					{
						foreach (var m in written)
						{
							// The folder was rebuilt: retire the previews scanned from the old contents, or the
							// same folder would be listed twice (Launch.Map then fails with "more than one").
							var path = Path.GetFullPath(Path.Combine(package.Name, m));
							foreach (var stale in modData.MapCache.Where(p => p.Status == MapStatus.Available
								&& p.Path != null && Path.GetFullPath(p.Path) == path).ToList())
								stale.Invalidate();

							modData.MapCache.LoadMap(m, package, MapClassification.System, null);
						}
					}
				}
			}
			catch (Exception e)
			{
				Log.Write("debug", "Campaign import failed:");
				Log.Write("debug", e);
			}

			inner.StartGame(args);
		}

		public void Dispose() => inner.Dispose();
	}
}
