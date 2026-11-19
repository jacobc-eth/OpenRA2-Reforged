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
using OpenRA.Video;

namespace OpenRA.Mods.RA2.VideoLoaders
{
	public class BinkLoader : IVideoLoader
	{
		public bool TryParseVideo(Stream s, bool useFramePadding, out IVideo video)
		{
			video = null;
			if (!IsBink(s))
				return false;

			video = new BinkVideo(new BinkFile(s), useFramePadding);
			return true;
		}

		static bool IsBink(Stream s)
		{
			var start = s.Position;
			var magic = s.ReadASCII(3);
			s.Position = start;
			return magic == "BIK";
		}
	}

	/// <summary>Plays a Bink 1 movie through OpenRA's video player (BGRA frames, 16-bit PCM audio).</summary>
	public sealed class BinkVideo : IVideo
	{
		readonly BinkFile file;
		readonly BinkVideoDecoder decoder;
		readonly int stride;
		byte[] audio;

		public ushort FrameCount { get; }
		public byte Framerate { get; }
		public ushort Width { get; }
		public ushort Height { get; }
		public byte[] CurrentFrameData { get; }
		public int CurrentFrameIndex { get; private set; }

		public bool HasAudio => file.HasAudio;
		public byte[] AudioData => audio ??= file.DecodeAudio();
		public int AudioChannels => file.AudioChannels;
		public int SampleBits => 16;
		public int SampleRate => file.AudioSampleRate;

		public BinkVideo(BinkFile file, bool useFramePadding)
		{
			this.file = file;
			decoder = file.CreateVideoDecoder();
			Width = (ushort)file.Width;
			Height = (ushort)file.Height;
			FrameCount = (ushort)Math.Min(file.FrameCount, ushort.MaxValue);
			Framerate = (byte)Math.Clamp((int)Math.Round((double)file.FpsNum / file.FpsDen), 1, 255);

			// The video player uploads power-of-two textures.
			stride = useFramePadding ? Exts.NextPowerOf2(Width) : Width;
			var rows = useFramePadding ? Exts.NextPowerOf2(Height) : Height;
			CurrentFrameData = new byte[stride * rows * 4];

			if (HasAudio)
				audio = file.DecodeAudio();

			Reset();
		}

		public void AdvanceFrame()
		{
			// The player advances until CurrentFrameIndex reaches the frame it wants, which can be FrameCount at
			// the very end: always count, only decode real frames (stopping at FrameCount - 1 hung the game).
			CurrentFrameIndex++;
			if (CurrentFrameIndex >= FrameCount)
				return;

			decoder.DecodeNext();
			ConvertFrame();
		}

		public void Reset()
		{
			decoder.Reset();
			CurrentFrameIndex = 0;
			decoder.DecodeNext();
			ConvertFrame();
		}

		void ConvertFrame()
		{
			// BT.601 limited range YCbCr to BGRA.
			var y = decoder.Y;
			var u = decoder.U;
			var v = decoder.V;
			var ys = decoder.LumaStride;
			var cs = decoder.ChromaStride;
			var dst = CurrentFrameData;
			for (var row = 0; row < Height; row++)
			{
				var o = row * stride * 4;
				var yo = row * ys;
				var co = (row >> 1) * cs;
				for (var col = 0; col < Width; col++)
				{
					var c = 298 * (y[yo + col] - 16);
					var d = u[co + (col >> 1)] - 128;
					var e = v[co + (col >> 1)] - 128;
					dst[o++] = Clamp((c + 516 * d + 128) >> 8);
					dst[o++] = Clamp((c - 100 * d - 208 * e + 128) >> 8);
					dst[o++] = Clamp((c + 409 * e + 128) >> 8);
					dst[o++] = 255;
				}
			}
		}

		static byte Clamp(int v) => (byte)(v < 0 ? 0 : v > 255 ? 255 : v);
	}
}
