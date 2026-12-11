using System;
using NUnit.Framework;
using OpenRA.Mods.RA2.Activities;

namespace OpenRA.Mods.RA2.Test
{
	[TestFixture]
	public class BallisticMissileFlyOldTest
	{
		// LaunchAngle values used by rv rules (128, 160, 192, 255) plus shallow/edge cases.
		static readonly int[] LaunchAngles = [16, 64, 128, 160, 192, 255];

		static int Norm(int a) => ((a % 1024) + 1024) % 1024;

		static int CircularDiff(int a, int b)
		{
			var d = Math.Abs(Norm(a) - Norm(b));
			return Math.Min(d, 1024 - d);
		}

		// The pre-fix float implementation, kept only as a reference for well-defined inputs (length >= 2).
		static int LegacyFloatFacing(int facing, WAngle launchAngle, int ticks, int length)
		{
			var at = (float)ticks / (length - 1);
			var attitude = launchAngle.Tan() * (1 - 2 * at) / (4 * 1024);
			var u = (facing % 512) / 512f;
			var scale = 2048 * u * (1 - u);
			return (int)(facing < 512 ? facing - scale * attitude : facing + scale * attitude);
		}

		[Test]
		public void MatchesLegacyFormulaForNormalFlights()
		{
			var worst = 0;
			foreach (var la in LaunchAngles)
				foreach (var length in new[] { 2, 3, 7, 25, 64, 200 })
					for (var facing = 0; facing < 1024; facing += 7)
						for (var ticks = 0; ticks < length; ticks++)
						{
							var expected = LegacyFloatFacing(facing, new WAngle(la), ticks, length);
							var actual = BallisticMissileFlyOld.EffectiveFacing(new WAngle(facing), new WAngle(la), ticks, length).Angle;
							worst = Math.Max(worst, CircularDiff(expected, actual));
						}

			// Integer truncation vs float truncation may differ by one angle unit; nothing more.
			Assert.That(worst, Is.LessThanOrEqualTo(1));
		}

		[Test]
		public void SingleTickFlightBehavesLikeShortestDefinedFlight()
		{
			// length == 1 (target closer than one step) used to divide by zero -> NaN/Infinity, which threw an
			// OverflowException on Mono (#5) and converts to different ints on x64 vs ARM64 (desync).
			foreach (var la in LaunchAngles)
				for (var facing = 0; facing < 1024; facing++)
					for (var ticks = 0; ticks <= 2; ticks++)
					{
						var single = BallisticMissileFlyOld.EffectiveFacing(new WAngle(facing), new WAngle(la), ticks, 1);
						var shortest = BallisticMissileFlyOld.EffectiveFacing(new WAngle(facing), new WAngle(la), ticks, 2);
						Assert.That(single, Is.EqualTo(shortest), $"facing={facing} launchAngle={la} ticks={ticks}");
					}
		}
	}
}
