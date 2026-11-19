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

using System.Linq;
using OpenRA.Scripting;

namespace OpenRA.Mods.RA2.Scripting
{
	[ScriptGlobal("Selection")]
	public class SelectionGlobal : ScriptGlobal
	{
		public SelectionGlobal(ScriptContext context)
			: base(context) { }

		[Desc("True if the local player currently has this actor selected. The selection is local UI state:",
			"use it only for single-player hints (the original campaign's \"Selected by player\" triggers).")]
		public bool Contains(Actor actor)
		{
			return actor != null && Context.World.Selection.Contains(actor);
		}

		[Desc("The actors the local player currently has selected (see Contains).")]
		public Actor[] Actors => Context.World.Selection.Actors.ToArray();
	}
}
