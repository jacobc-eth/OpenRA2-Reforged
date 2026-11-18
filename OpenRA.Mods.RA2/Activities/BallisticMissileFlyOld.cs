#region Copyright & License Information
/*
 * Copyright 2015- OpenRA.Mods.AS Developers (see AUTHORS)
 * This file is a part of a third-party plugin for OpenRA, which is
 * free software. It is made available to you under the terms of the
 * GNU General Public License as published by the Free Software
 * Foundation. For more information, see COPYING.
 */
#endregion

using System;
using System.Collections.Generic;
using OpenRA.Activities;
using OpenRA.Mods.RA2.Traits;
using OpenRA.Traits;

namespace OpenRA.Mods.RA2.Activities
{
	public class BallisticMissileFlyOld : Activity
	{
		readonly BallisticMissileOld bm;
		readonly WPos initPos;
		readonly WPos targetPos;
		readonly int length;
		readonly WAngle facing;
		int ticks;

		public BallisticMissileFlyOld(Actor self, Target t, BallisticMissileOld bm)
		{
			this.bm = bm;
			initPos = self.CenterPosition;
			targetPos = t.CenterPosition;
			length = Math.Max((targetPos - initPos).Length / this.bm.Info.Speed, 1);
			facing = (targetPos - initPos).Yaw;
		}

		protected override void OnFirstRun(Actor self)
		{
			if (bm.Info.LaunchSounds.Length > 0)
			{
				var pos = self.CenterPosition;
				if (bm.Info.AudibleThroughFog || (!self.World.ShroudObscures(pos) && !self.World.FogObscures(pos)))
					Game.Sound.Play(SoundType.World, bm.Info.LaunchSounds, self.World, pos, null, bm.Info.SoundVolume);
			}
		}

		WAngle GetEffectiveFacing()
		{
			return EffectiveFacing(facing, bm.Info.LaunchAngle, ticks, length);
		}

		/// <summary>
		/// Visual/flight facing of the missile along its arc. Integer-only so the result is identical on
		/// every platform: the previous float version divided by (length - 1), producing NaN/Infinity for
		/// missiles fired at very close targets (length == 1). Casting those to int threw on Mono (#5) and
		/// differs between x64 and ARM64 on .NET, which desyncs mixed-architecture games.
		/// </summary>
		public static WAngle EffectiveFacing(WAngle facing, WAngle launchAngle, int ticks, int length)
		{
			// Progress through the flight is ticks / den; guard the single-tick flight.
			var den = Math.Max(length - 1, 1);

			// attitude = tan(launchAngle) * (1 - 2 * progress) / 4096, kept as attitudeNum / (4096 * den).
			var attitudeNum = launchAngle.Tan() * (den - 2L * ticks);

			// scale = 2048 * u * (1 - u) with u = a / 512, i.e. a * (512 - a) / 128.
			var a = facing.Angle % 512;
			var delta = (long)a * (512 - a) * attitudeNum / (128L * 4096 * den);

			return new WAngle((int)(facing.Angle < 512 ? facing.Angle - delta : facing.Angle + delta));
		}

		public override bool Tick(Actor self)
		{
			var d = targetPos - self.CenterPosition;
			var move = bm.FlyStep(bm.Facing);

			if (d.HorizontalLengthSquared < move.HorizontalLengthSquared)
			{
				// Snap to the target position to prevent overshooting.
				bm.SetPosition(self, targetPos);
				Queue(new CallFunc(() => self.Kill(self, bm.Info.DamageTypes)));
				return true;
			}

			var pos = WPos.LerpQuadratic(initPos, targetPos, bm.Info.LaunchAngle, ticks, length);
			bm.SetPosition(self, pos);
			bm.Facing = GetEffectiveFacing();

			ticks++;
			return false;
		}

		public override IEnumerable<Target> GetTargets(Actor self)
		{
			yield return Target.FromPos(targetPos);
		}
	}
}
