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

using System.Collections.Generic;
using OpenRA.Traits;

namespace OpenRA.Mods.RA2.Traits
{
	[TraitLocation(SystemActors.World)]
	[Desc("Plays scripted mission dialogue (EVA/advisor lines) one line at a time, louder than effects, and",
		"ducks the music while a line plays, like the original campaign. Used by the Lua global Dialogue.")]
	public class DialogueQueueInfo : TraitInfo
	{
		[Desc("Volume multiplier for dialogue relative to the sound volume setting.")]
		public readonly float Volume = 1.8f;

		[Desc("Music volume multiplier while dialogue plays.")]
		public readonly float MusicDuck = 0.35f;

		public override object Create(ActorInitializer init) { return new DialogueQueue(this); }
	}

	public class DialogueQueue : ITick, INotifyActorDisposing
	{
		readonly DialogueQueueInfo info;
		readonly Queue<(string File, float Volume)> queue = new();
		ISound current;
		bool ducked;

		public DialogueQueue(DialogueQueueInfo info)
		{
			this.info = info;
		}

		public bool IsPlaying => (current != null && !current.Complete) || queue.Count > 0;

		public void Enqueue(string file, float volume)
		{
			queue.Enqueue((file, volume));
		}

		void ITick.Tick(Actor self)
		{
			if (current != null && !current.Complete)
				return;

			current = null;
			while (current == null && queue.Count > 0)
			{
				var (file, volume) = queue.Dequeue();
				current = Game.Sound.Play(SoundType.UI, file, info.Volume * volume);
			}

			SetDucked(current != null);
		}

		void SetDucked(bool value)
		{
			if (ducked == value)
				return;

			ducked = value;
			Game.Sound.MusicVolumeModifier = value ? info.MusicDuck : 1f;
		}

		void INotifyActorDisposing.Disposing(Actor self)
		{
			// Never leave the music ducked after the game ends.
			SetDucked(false);
		}
	}
}
