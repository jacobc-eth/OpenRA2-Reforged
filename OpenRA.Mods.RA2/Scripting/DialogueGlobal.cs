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

using OpenRA.Mods.RA2.Traits;
using OpenRA.Scripting;

namespace OpenRA.Mods.RA2.Scripting
{
	[ScriptGlobal("Dialogue")]
	public class DialogueGlobal : ScriptGlobal
	{
		readonly DialogueQueue queue;

		public DialogueGlobal(ScriptContext context)
			: base(context)
		{
			queue = context.World.WorldActor.TraitOrDefault<DialogueQueue>();
		}

		[Desc("Queue a dialogue line (sound file). Lines play one after another, louder than effects, with the",
			"music ducked. Falls back to a plain sound if the world has no DialogueQueue trait.")]
		public void Play(string file, double volume = 1.0)
		{
			if (queue != null)
				queue.Enqueue(file, (float)volume);
			else
				Game.Sound.Play(SoundType.UI, file);
		}

		[Desc("True while a dialogue line is playing or queued.")]
		public bool IsPlaying => queue != null && queue.IsPlaying;
	}
}
