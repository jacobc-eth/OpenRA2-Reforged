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
using System.IO;
using OpenRA.Mods.RA2.FileFormats;

namespace OpenRA.Mods.RA2.UtilityCommands
{
	sealed class DumpBinkCommand : IUtilityCommand
	{
		string IUtilityCommand.Name => "--dump-bink";
		bool IUtilityCommand.ValidateArguments(string[] args) => args.Length >= 3;

		[Desc("FILENAME OUTPUT [FRAMES]", "Decode a Bink movie from the mod's file system to OUTPUT.yuv (raw yuv420p, all or the first FRAMES",
			"frames) and OUTPUT.pcm (s16le). Used to compare the decoder against FFmpeg.")]
		void IUtilityCommand.Run(Utility utility, string[] args)
		{
			var file = new BinkFile(utility.ModData.DefaultFileSystem.Open(args[1]));
			var frames = args.Length > 3 ? Math.Min(int.Parse(args[3]), file.FrameCount) : file.FrameCount;
			Console.WriteLine($"{args[1]}: Bink '{file.Version}' {file.Width}x{file.Height} {file.FrameCount} frames " +
				$"{file.FpsNum}/{file.FpsDen} fps, audio {(file.HasAudio ? $"{file.AudioSampleRate} Hz x{file.AudioChannels}" : "none")}");

			var sw = System.Diagnostics.Stopwatch.StartNew();
			var decoder = file.CreateVideoDecoder();
			using (var yuv = File.Create(args[2] + ".yuv"))
			{
				for (var f = 0; f < frames; f++)
				{
					decoder.DecodeNext();
					for (var y = 0; y < file.Height; y++)
						yuv.Write(decoder.Y, y * decoder.LumaStride, file.Width);
					for (var y = 0; y < file.Height / 2; y++)
						yuv.Write(decoder.U, y * decoder.ChromaStride, file.Width / 2);
					for (var y = 0; y < file.Height / 2; y++)
						yuv.Write(decoder.V, y * decoder.ChromaStride, file.Width / 2);
				}
			}

			Console.WriteLine($"video: {frames} frames in {sw.ElapsedMilliseconds} ms");
			sw.Restart();
			File.WriteAllBytes(args[2] + ".pcm", file.DecodeAudio());
			Console.WriteLine($"audio: {sw.ElapsedMilliseconds} ms");
		}
	}
}
