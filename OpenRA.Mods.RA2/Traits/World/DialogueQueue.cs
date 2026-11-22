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
using OpenRA.Traits;

namespace OpenRA.Mods.RA2.Traits
{
	[TraitLocation(SystemActors.World)]
	[Desc("Plays scripted mission dialogue (EVA/advisor lines) one line at a time and turns the music and all other",
		"sounds down while a line or a radar movie plays, so instructions stay audible over combat. Used by the Lua",
		"global Dialogue.")]
	public class DialogueQueueInfo : TraitInfo
	{
		[Desc("Dialogue volume relative to the sound volume setting (the result is capped at full volume).")]
		public readonly float Volume = 2.0f;

		[Desc("Music volume multiplier while dialogue plays.")]
		public readonly float MusicDuck = 0.2f;

		[Desc("Volume multiplier for all other sounds (effects, unit voices, ambience) while dialogue plays.")]
		public readonly float SoundDuck = 0.15f;

		[Desc("Keep the other sounds down for this many ticks after a line ends, so back-to-back lines don't pump.")]
		public readonly int ReleaseDelay = 15;

		public override object Create(ActorInitializer init) { return new DialogueQueue(this); }
	}

	public class DialogueQueue : ITick, INotifyActorDisposing
	{
		readonly DialogueQueueInfo info;
		readonly Queue<(string File, float Volume)> queue = new();
		ISound current;
		bool ducked;
		int release;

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
			if (current != null && current.Complete)
				current = null;

			if (current == null && queue.Count > 0)
			{
				// Duck first: ducking rescales every playing sound, and the line itself must stay at full level.
				SetDucked(true);
				while (current == null && queue.Count > 0)
				{
					var (file, volume) = queue.Dequeue();
					current = Game.Sound.Play(SoundType.UI, file);
					if (current != null)
						current.Volume = Math.Min(1f, Game.Sound.SoundVolume * info.Volume * volume);
				}
			}

			if (current != null || Game.Sound.VideoPlaying)
			{
				release = info.ReleaseDelay;
				SetDucked(true);
			}
			else if (ducked && --release <= 0)
				SetDucked(false);
		}

		void SetDucked(bool value)
		{
			if (ducked == value)
				return;

			ducked = value;
			Game.Sound.MusicVolumeModifier = value ? info.MusicDuck : 1f;
			Game.Sound.DuckSounds(value ? info.SoundDuck : 1f, current);
		}

		void INotifyActorDisposing.Disposing(Actor self)
		{
			// Never leave the music or sounds ducked after the game ends.
			SetDucked(false);
		}
	}
}
