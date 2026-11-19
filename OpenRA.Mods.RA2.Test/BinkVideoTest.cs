using System;
using System.IO;
using NUnit.Framework;
using OpenRA.Mods.RA2.VideoLoaders;

namespace OpenRA.Mods.RA2.Test
{
	[TestFixture]
	public class BinkVideoTest
	{
		// Tests run against a real RA2 movie when one is available (RV_TEST_BINK=path/to/movie.bik);
		// RA2 files can't be shipped with the tests.
		static string MoviePath => Environment.GetEnvironmentVariable("RV_TEST_BINK");

		[Test]
		public void AdvancingPastTheLastFrameTerminates()
		{
			if (string.IsNullOrEmpty(MoviePath) || !File.Exists(MoviePath))
				Assert.Ignore("Set RV_TEST_BINK to an RA2 .bik file to run this test.");

			using var s = File.OpenRead(MoviePath);
			Assert.That(new BinkLoader().TryParseVideo(s, true, out var video), Is.True);

			// VideoPlayerWidget calls AdvanceFrame until CurrentFrameIndex reaches the target frame, which is
			// FrameCount at the end of playback. The index must get there (it used to stop at FrameCount - 1,
			// hanging the game when a radar movie ended).
			var guard = 0;
			while (video.CurrentFrameIndex < video.FrameCount && guard++ < video.FrameCount + 10)
				video.AdvanceFrame();

			Assert.That(video.CurrentFrameIndex, Is.EqualTo((int)video.FrameCount));
		}
	}
}
