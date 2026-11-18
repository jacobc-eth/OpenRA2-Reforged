using System;
using System.IO;
using System.Security.Cryptography;
using NUnit.Framework;
using OpenRA.Mods.Common.FileFormats;

namespace OpenRA.Mods.RA2.Test
{
	/// <summary>
	/// Extracts the files the content installer needs from real RA2 / Yuri's Revenge discs and compares
	/// them with known-good copies (SHA-1 of cabextract output). Skipped unless the extracted disc
	/// directories are available: set RV_TEST_RA2_DISC / RV_TEST_YR_DISC to the disc root.
	/// </summary>
	[TestFixture]
	public class MSCabCompressionTest
	{
		static string DiscDir(string variable, string fallback)
		{
			var dir = Environment.GetEnvironmentVariable(variable) ?? fallback;
			if (!Directory.Exists(dir))
				Assert.Ignore($"{variable} not set / disc not available at {dir}");

			return dir;
		}

		static string FindCaseInsensitive(string dir, params string[] parts)
		{
			foreach (var part in parts)
			{
				var match = Array.Find(Directory.GetFileSystemEntries(dir),
					e => string.Equals(Path.GetFileName(e), part, StringComparison.OrdinalIgnoreCase));
				dir = match ?? throw new FileNotFoundException(part);
			}

			return dir;
		}

		static string Sha1Of(MSCabCompression cab, string file)
		{
			using var ms = new MemoryStream();
			cab.ExtractFile(file, ms);
			ms.Position = 0;
			return Convert.ToHexString(SHA1.HashData(ms)).ToLowerInvariant();
		}

		[Test]
		public void ExtractsFilesSpanningAMultiVolumeCabinetSet()
		{
			// Yuri's Revenge: langmd.mix spans Game1-3.cab, ra2md.mix spans Game3-6.cab (MSZIP).
			var disc = DiscDir("RV_TEST_YR_DISC", "/home/omarchy/Work/.openra-install/stage/cd/yr");
			var first = FindCaseInsensitive(disc, "Install", "Game1.cab");
			var dir = Path.GetDirectoryName(first);

			using var source = File.OpenRead(first);
			using var cab = new MSCabCompression(source, name => File.OpenRead(FindCaseInsensitive(dir, name)));

			Assert.That(Sha1Of(cab, "langmd.mix"), Is.EqualTo("f7a69d95ee302a7374dad11a7c6018b66c8e6e67"));
			Assert.That(Sha1Of(cab, "ra2md.mix"), Is.EqualTo("091bd7f219836a330b2339e3f8606954b4a9b01f"));
		}

		[Test]
		public void MultiVolumeSetWithoutResolverFailsClearly()
		{
			var disc = DiscDir("RV_TEST_YR_DISC", "/home/omarchy/Work/.openra-install/stage/cd/yr");
			using var source = File.OpenRead(FindCaseInsensitive(disc, "Install", "Game1.cab"));
			Assert.Throws<InvalidDataException>(() => new MSCabCompression(source));
		}

		[Test]
		public void ExtractsFromASingleCabinet()
		{
			// Red Alert 2 Install/Game1.CAB: ra2.mix and language.mix.
			var disc = DiscDir("RV_TEST_RA2_DISC", "/home/omarchy/Work/.openra-install/stage/cd/ra2");
			using var source = File.OpenRead(FindCaseInsensitive(disc, "INSTALL", "Game1.CAB"));
			using var cab = new MSCabCompression(source);

			Assert.That(Sha1Of(cab, "language.mix"), Is.EqualTo(ExpectedSha1("ra2", "language.mix")));
			Assert.That(Sha1Of(cab, "ra2.mix"), Is.EqualTo(ExpectedSha1("ra2", "ra2.mix")));
		}

		// Reference copies installed with cabextract.
		static string ExpectedSha1(string contentDir, string file)
		{
			var path = Path.Combine(Environment.GetEnvironmentVariable("HOME") ?? "", ".config/openra/Content", contentDir, file);
			if (!File.Exists(path))
				Assert.Ignore($"reference copy {path} not available");

			using var f = File.OpenRead(path);
			return Convert.ToHexString(SHA1.HashData(f)).ToLowerInvariant();
		}
	}
}
