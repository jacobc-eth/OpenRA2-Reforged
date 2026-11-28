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

namespace OpenRA.Mods.RA2.UtilityCommands
{
	sealed class ListPackageContentsCommand : IUtilityCommand
	{
		string IUtilityCommand.Name => "--list-package-contents";

		bool IUtilityCommand.ValidateArguments(string[] args) { return args.Length >= 2; }

		[Desc("PACKAGE", "List the files in a mounted package (e.g. maps02.mix), one per line. Names come from the",
			"package index or the global mix database; unknown entries are printed as hex ids.")]
		void IUtilityCommand.Run(Utility utility, string[] args)
		{
			var name = args[1];
			var packages = ((OpenRA.FileSystem.FileSystem)utility.ModData.DefaultFileSystem).MountedPackages
				.Where(p => p.Name.EndsWith(name, StringComparison.OrdinalIgnoreCase))
				.ToList();

			if (packages.Count == 0)
			{
				Console.WriteLine($"No mounted package named {name}.");
				return;
			}

			foreach (var p in packages)
			{
				Console.WriteLine($"# {p.Name}");
				foreach (var f in p.Contents.OrderBy(c => c, StringComparer.OrdinalIgnoreCase))
					Console.WriteLine(f);
			}
		}
	}
}
