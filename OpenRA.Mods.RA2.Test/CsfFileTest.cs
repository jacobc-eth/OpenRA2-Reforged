using System.Collections.Generic;
using System.IO;
using System.Text;
using NUnit.Framework;
using OpenRA.Mods.RA2.FileFormats;

namespace OpenRA.Mods.RA2.Test
{
	[TestFixture]
	public class CsfFileTest
	{
		// Builds a CSF string table the way Westwood's tools write it: " FSC" header, then per label
		// " LBL" + pair count + name, and per value " RTS"/"WRTS" + char count + UTF-16 with every byte inverted.
		static byte[] BuildCsf(params (string Label, string[] Values, string Extra)[] labels)
		{
			using var ms = new MemoryStream();
			using var w = new BinaryWriter(ms);
			w.Write(Encoding.ASCII.GetBytes(" FSC"));
			w.Write(3);
			w.Write(labels.Length);
			w.Write(labels.Length);
			w.Write(0);
			w.Write(0);
			foreach (var (label, values, extra) in labels)
			{
				w.Write(Encoding.ASCII.GetBytes(" LBL"));
				w.Write(values.Length);
				w.Write(label.Length);
				w.Write(Encoding.ASCII.GetBytes(label));
				foreach (var v in values)
				{
					w.Write(Encoding.ASCII.GetBytes(extra != null ? "WRTS" : " RTS"));
					w.Write(v.Length);
					var data = Encoding.Unicode.GetBytes(v);
					for (var i = 0; i < data.Length; i++)
						data[i] = (byte)~data[i];
					w.Write(data);
					if (extra != null)
					{
						w.Write(extra.Length);
						w.Write(Encoding.ASCII.GetBytes(extra));
					}
				}
			}

			return ms.ToArray();
		}

		[Test]
		public void ReadsLabelsCaseInsensitively()
		{
			var csf = new CsfFile(new MemoryStream(BuildCsf(
				("MISSION:Test01a", new[] { "Objective 1: Destroy the base" }, null),
				("Name:Test", new[] { "Operation: Unit Test\nline two" }, null))));

			Assert.That(csf.Strings["mission:test01a"], Is.EqualTo("Objective 1: Destroy the base"));
			Assert.That(csf.Strings["NAME:TEST"], Is.EqualTo("Operation: Unit Test\nline two"));
		}

		[Test]
		public void SkipsWideStringExtraAndKeepsFirstValue()
		{
			var csf = new CsfFile(new MemoryStream(BuildCsf(
				("Speech:One", new[] { "first", "second" }, "speech01"),
				("After", new[] { "still aligned" }, null))));

			Assert.That(csf.Strings["Speech:One"], Is.EqualTo("first"));
			Assert.That(csf.Strings["After"], Is.EqualTo("still aligned"));
		}

		[Test]
		public void RejectsOtherFiles()
		{
			Assert.Throws<InvalidDataException>(() => new CsfFile(new MemoryStream(Encoding.ASCII.GetBytes("[Basic]\nName=x\n"))));
		}

		[Test]
		public void NonAsciiTextSurvives()
		{
			var csf = new CsfFile(new MemoryStream(BuildCsf(("Name:Ru", new[] { "Операция «Красный рассвет»" }, null))));
			Assert.That(csf.Strings["Name:Ru"], Is.EqualTo("Операция «Красный рассвет»"));
			Assert.That(csf.Strings, Has.Count.EqualTo(1));
			Assert.That(csf.Strings, Is.InstanceOf<Dictionary<string, string>>());
		}
	}
}
