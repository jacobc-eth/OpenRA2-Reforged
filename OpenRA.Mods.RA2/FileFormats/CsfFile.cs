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
using System.Text;

namespace OpenRA.Mods.RA2.FileFormats
{
	/// <summary>Reads Westwood's compiled string tables (*.csf) used by Red Alert 2 / Yuri's Revenge.</summary>
	public class CsfFile
	{
		/// <summary>Label -> text. Labels are case-insensitive in the original game.</summary>
		public readonly Dictionary<string, string> Strings = new(StringComparer.OrdinalIgnoreCase);

		public CsfFile(Stream s)
		{
			if (Encoding.ASCII.GetString(s.ReadBytes(4)) != " FSC")
				throw new InvalidDataException("Not a CSF file");

			s.ReadInt32(); // version
			var labelCount = s.ReadInt32();
			s.ReadInt32(); // string count
			s.ReadInt32(); // unused
			s.ReadInt32(); // language

			for (var i = 0; i < labelCount; i++)
			{
				var tag = Encoding.ASCII.GetString(s.ReadBytes(4));
				if (tag != " LBL")
					throw new InvalidDataException($"Unexpected CSF chunk `{tag}` at label {i}");

				var pairs = s.ReadInt32();
				var label = Encoding.ASCII.GetString(s.ReadBytes(s.ReadInt32()));
				for (var j = 0; j < pairs; j++)
				{
					var kind = Encoding.ASCII.GetString(s.ReadBytes(4));
					var chars = s.ReadInt32();
					var data = s.ReadBytes(chars * 2);
					for (var k = 0; k < data.Length; k++)
						data[k] = (byte)~data[k];

					if (kind == "WRTS")
						s.ReadBytes(s.ReadInt32()); // extra (audio file name), unused
					else if (kind != " RTS")
						throw new InvalidDataException($"Unexpected CSF string chunk `{kind}` in `{label}`");

					// Only the first value of a label is ever used by the game.
					if (j == 0)
						Strings.TryAdd(label, Encoding.Unicode.GetString(data));
				}
			}
		}
	}
}
