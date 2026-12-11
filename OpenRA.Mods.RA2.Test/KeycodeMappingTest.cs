using NUnit.Framework;
using OpenRA.Platforms.Default;

namespace OpenRA.Mods.RA2.Test
{
	[TestFixture]
	public class KeycodeMappingTest
	{
		// SDL scancodes are USB HID usage ids.
		const int ScancodeH = 11;
		const int ScancodeA = 4;
		const int Scancode1 = 30;
		const int Scancode0 = 39;
		const int ScancodeApostrophe = 52;
		const int ScancodeSemicolon = 51;
		const int ScancodeF1 = 58;

		[Test]
		public void NonLatinLetterMapsToPhysicalUsKey()
		{
			// #133: Russian layout, the H key reports 'р' (U+0440 = 1088). Must match the "H" hotkey.
			Assert.That(KeycodeMapping.FromSdl(0x0440, ScancodeH), Is.EqualTo(Keycode.H));

			// Greek layout, A key reports 'α'.
			Assert.That(KeycodeMapping.FromSdl(0x03B1, ScancodeA), Is.EqualTo(Keycode.A));
		}

		[Test]
		public void NonAsciiPunctuationAndDigitsMapToPhysicalUsKey()
		{
			// German layout: 'ä' on the apostrophe key, 'ö' on the semicolon key.
			Assert.That(KeycodeMapping.FromSdl(0x00E4, ScancodeApostrophe), Is.EqualTo(Keycode.QUOTE));
			Assert.That(KeycodeMapping.FromSdl(0x00F6, ScancodeSemicolon), Is.EqualTo(Keycode.SEMICOLON));

			// French AZERTY: the digit row reports accented letters ('à' on 0, 'é' on 2).
			Assert.That(KeycodeMapping.FromSdl(0x00E0, Scancode0), Is.EqualTo(Keycode.NUMBER_0));
			Assert.That(KeycodeMapping.FromSdl(0x00E9, Scancode1 + 1), Is.EqualTo(Keycode.NUMBER_2));
		}

		[Test]
		public void AsciiAndSpecialKeysAreUnchanged()
		{
			// A Latin layout already reports the right character, even if it differs from the US position
			// (e.g. QWERTZ 'z' on the US 'y' key) - keep the user's layout for Latin characters.
			Assert.That(KeycodeMapping.FromSdl('z', 28), Is.EqualTo(Keycode.Z));
			Assert.That(KeycodeMapping.FromSdl('h', ScancodeH), Is.EqualTo(Keycode.H));

			// Non-character keys carry SDLK_SCANCODE_MASK.
			var f1 = (1 << 30) | ScancodeF1;
			Assert.That(KeycodeMapping.FromSdl(f1, ScancodeF1), Is.EqualTo((Keycode)f1));
			Assert.That(KeycodeMapping.FromSdl(f1, ScancodeF1), Is.EqualTo(Keycode.F1));
		}
	}
}
