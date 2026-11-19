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

namespace OpenRA.Mods.RA2.FileFormats
{
	/// <summary>
	/// Little-endian bit reader (bits are consumed from the least significant bit of each byte), as used by Bink.
	/// </summary>
	sealed class BinkBitReader
	{
		readonly byte[] data;
		readonly int start;
		readonly int endBit;
		int bit;

		public BinkBitReader(byte[] data, int offset, int length)
		{
			this.data = data;
			start = offset;
			endBit = length * 8;
			bit = 0;
		}

		public int Position => bit;
		public int Left => endBit - bit;

		public int Peek(int n)
		{
			// Up to 25 bits from any position.
			var bytePos = start + (bit >> 3);
			uint v = 0;
			for (var i = 0; i < 4; i++)
			{
				var idx = bytePos + i;
				if (idx < start + (endBit >> 3) + ((endBit & 7) != 0 ? 1 : 0) && idx < data.Length)
					v |= (uint)data[idx] << (8 * i);
			}

			return (int)((v >> (bit & 7)) & ((1u << n) - 1));
		}

		public int Read(int n)
		{
			if (n == 0)
				return 0;

			if (n > 24)
			{
				var lo = Read(16);
				return lo | (Read(n - 16) << 16);
			}

			var v = Peek(n);
			bit += n;
			return v;
		}

		public uint ReadLong(int n)
		{
			var lo = (uint)Read(16);
			return lo | ((uint)Read(n - 16) << 16);
		}

		public bool Read1() => Read(1) != 0;

		public void Skip(int n) => bit += n;

		public void Align32()
		{
			if ((bit & 31) != 0)
				bit += 32 - (bit & 31);
		}
	}

	/// <summary>
	/// Bink 1 video ('f'-'k' revisions, as used by Red Alert 2 / Yuri's Revenge cutscenes) and RDFT/DCT Bink audio.
	/// A C# port of FFmpeg's libavformat/bink.c, libavcodec/bink.c, binkdsp.c and binkaudio.c
	/// (LGPL 2.1+, Copyright (c) 2009 Konstantin Shishkov, (C) 2011 Peter Ross). Bink 'b' and Bink 2 are not supported.
	/// </summary>
	public sealed class BinkFile
	{
		public readonly int Width;
		public readonly int Height;
		public readonly int FrameCount;
		public readonly int FpsNum;
		public readonly int FpsDen;
		public readonly char Version;
		public readonly int AudioSampleRate;
		public readonly int AudioChannels;
		public readonly bool AudioUsesDct;

		readonly byte[] data;
		readonly int[] frameOffsets;
		readonly int[] frameSizes;
		readonly bool hasAlpha;
		readonly int audioTracks;

		public BinkFile(Stream s)
		{
			data = s.ReadAllBytes();
			var r = new BinaryReader(new MemoryStream(data));
			var tag = r.ReadUInt32();
			if ((tag & 0xFFFFFF) != 0x4B4942) // "BIK"
				throw new InvalidDataException("Not a Bink 1 file");

			Version = (char)(tag >> 24);
			if (Version < 'f' || Version > 'k')
				throw new InvalidDataException($"Unsupported Bink revision '{Version}'");

			var fileSize = r.ReadUInt32() + 8;
			FrameCount = (int)r.ReadUInt32();
			r.ReadUInt32(); // largest frame size
			r.ReadUInt32();
			Width = (int)r.ReadUInt32();
			Height = (int)r.ReadUInt32();
			FpsNum = (int)r.ReadUInt32();
			FpsDen = (int)r.ReadUInt32();
			var videoFlags = r.ReadUInt32();
			hasAlpha = (videoFlags & 0x00100000) != 0;
			audioTracks = (int)r.ReadUInt32();
			if (Version == 'k')
				r.ReadUInt32();

			if (audioTracks > 0)
			{
				r.BaseStream.Seek(4 * audioTracks, SeekOrigin.Current); // max decoded sizes
				for (var i = 0; i < audioTracks; i++)
				{
					var rate = r.ReadUInt16();
					var flags = r.ReadUInt16();
					if (i == 0)
					{
						AudioSampleRate = rate;
						AudioChannels = (flags & 0x2000) != 0 ? 2 : 1;
						AudioUsesDct = (flags & 0x1000) != 0;
					}
				}

				r.BaseStream.Seek(4 * audioTracks, SeekOrigin.Current); // track ids
			}

			frameOffsets = new int[FrameCount];
			frameSizes = new int[FrameCount];
			var next = r.ReadUInt32();
			for (var i = 0; i < FrameCount; i++)
			{
				var pos = next & ~1u;
				next = i == FrameCount - 1 ? fileSize : r.ReadUInt32();
				var end = next & ~1u;
				if (end <= pos || end > data.Length)
					throw new InvalidDataException("Invalid Bink frame index");

				frameOffsets[i] = (int)pos;
				frameSizes[i] = (int)(end - pos);
			}
		}

		// The DCT audio variant is not implemented (no RA2/YR movie uses it); such videos play silently.
		public bool HasAudio => audioTracks > 0 && AudioChannels > 0 && AudioSampleRate > 0 && !AudioUsesDct;

		/// <summary>Splits a frame packet into its first audio track's data and the video data.</summary>
		void SplitFrame(int frame, out int audioOffset, out int audioSize, out int videoOffset, out int videoSize)
		{
			var pos = frameOffsets[frame];
			var remain = frameSizes[frame];
			audioOffset = audioSize = 0;
			for (var t = 0; t < audioTracks; t++)
			{
				var size = BitConverter.ToInt32(data, pos);
				pos += 4;
				remain -= 4;
				if (size < 0 || size > remain)
					throw new InvalidDataException("Invalid Bink audio packet size");

				if (t == 0)
				{
					audioOffset = pos;
					audioSize = size;
				}

				pos += size;
				remain -= size;
			}

			videoOffset = pos;
			videoSize = remain;
		}

		public BinkVideoDecoder CreateVideoDecoder() => new(this);

		/// <summary>Decodes the whole first audio track to interleaved signed 16-bit PCM.</summary>
		public byte[] DecodeAudio()
		{
			if (!HasAudio)
				return [];

			var decoder = new BinkAudioDecoder(AudioSampleRate, AudioChannels, AudioUsesDct);
			var output = new MemoryStream();
			var w = new BinaryWriter(output);
			for (var f = 0; f < FrameCount; f++)
			{
				SplitFrame(f, out var offset, out var size, out _, out _);
				if (size >= 4)
					decoder.DecodePacket(data, offset, size, w);
			}

			return output.ToArray();
		}

		internal (int Offset, int Size) VideoPacket(int frame)
		{
			SplitFrame(frame, out _, out _, out var offset, out var size);
			return (offset, size);
		}

		internal byte[] Data => data;
		internal bool HasAlpha => hasAlpha;
	}

	public sealed class BinkVideoDecoder
	{
		const int SrcBlockTypes = 0;
		const int SrcSubBlockTypes = 1;
		const int SrcColors = 2;
		const int SrcPattern = 3;
		const int SrcXOff = 4;
		const int SrcYOff = 5;
		const int SrcIntraDC = 6;
		const int SrcInterDC = 7;
		const int SrcRun = 8;
		const int NumSources = 9;

		const int SkipBlock = 0;
		const int ScaledBlock = 1;
		const int MotionBlock = 2;
		const int RunBlock = 3;
		const int ResidueBlock = 4;
		const int IntraBlock = 5;
		const int FillBlock = 6;
		const int InterBlock = 7;
		const int PatternBlock = 8;
		const int RawBlock = 9;

		static readonly byte[] RleLens = [4, 8, 12, 32];

		// Huffman lookup per tree: index = next maxbits bits (LSB first) -> (symbol << 8) | length.
		static readonly int[][] TreeTables;
		static readonly int[] TreeMaxBits;

		static BinkVideoDecoder()
		{
			TreeTables = new int[16][];
			TreeMaxBits = new int[16];
			for (var t = 0; t < 16; t++)
			{
				var maxBits = BinkData.TreeLens[t * 16 + 15];
				TreeMaxBits[t] = maxBits;
				var table = new int[1 << maxBits];
				for (var s = 0; s < 16; s++)
				{
					var len = BinkData.TreeLens[t * 16 + s];
					var code = BinkData.TreeBits[t * 16 + s];
					for (var fill = 0; fill < 1 << (maxBits - len); fill++)
						table[code | (fill << len)] = (s << 8) | len;
				}

				TreeTables[t] = table;
			}
		}

		sealed class Tree
		{
			public int VlcNum;
			public readonly byte[] Syms = new byte[16];
		}

		sealed class Bundle
		{
			public int Len;
			public readonly Tree Tree = new();
			public byte[] Data;
			public int CurDec; // -1 = done for this plane
			public int CurPtr;
		}

		readonly BinkFile file;
		readonly int width, height;
		readonly bool swapPlanes;
		readonly char version;
		readonly int[] strides = new int[4];
		readonly int[] planeHeights = new int[4];
		byte[][] current = new byte[4][];
		byte[][] last = new byte[4][];
		bool haveLast;
		readonly Bundle[] bundles = new Bundle[NumSources];
		readonly Tree[] colHigh = new Tree[16];
		int colLastVal;

		readonly int[] dctBlock = new int[64];
		readonly short[] block = new short[64];
		readonly byte[] ublock = new byte[64];
		readonly int[] coefIdx = new int[64];
		readonly int[] tempIdct = new int[64];

		public int FrameIndex { get; private set; } = -1;

		internal BinkVideoDecoder(BinkFile file)
		{
			this.file = file;
			width = file.Width;
			height = file.Height;
			version = file.Version;
			swapPlanes = version >= 'h';

			var lumaStride = (width + 15) & ~15;
			var lumaHeight = (height + 15) & ~15;
			strides[0] = strides[3] = lumaStride;
			strides[1] = strides[2] = lumaStride / 2;
			planeHeights[0] = planeHeights[3] = lumaHeight;
			planeHeights[1] = planeHeights[2] = lumaHeight / 2;
			for (var p = 0; p < 4; p++)
			{
				current[p] = new byte[strides[p] * planeHeights[p]];
				last[p] = new byte[strides[p] * planeHeights[p]];
			}

			var blocks = ((width + 7) >> 3) * ((height + 7) >> 3);
			for (var i = 0; i < NumSources; i++)
				bundles[i] = new Bundle { Data = new byte[blocks * 64] };
			for (var i = 0; i < 16; i++)
				colHigh[i] = new Tree();
		}

		public void Reset()
		{
			FrameIndex = -1;
			haveLast = false;
		}

		public byte[] Y => last[0];
		public byte[] U => last[1];
		public byte[] V => last[2];
		public int LumaStride => strides[0];
		public int ChromaStride => strides[1];

		/// <summary>Decodes the next frame. On corrupt data the previous picture is kept.</summary>
		public void DecodeNext()
		{
			FrameIndex++;
			if (FrameIndex >= file.FrameCount)
				return;

			var (offset, size) = file.VideoPacket(FrameIndex);
			var gb = new BinkBitReader(file.Data, offset, size);
			try
			{
				if (file.HasAlpha)
				{
					if (version >= 'i')
						gb.Skip(32);
					DecodePlane(gb, 3, false);
				}

				if (version >= 'i')
					gb.Skip(32);

				for (var plane = 0; plane < 3; plane++)
				{
					var planeIdx = (plane == 0 || !swapPlanes) ? plane : (plane ^ 3);
					DecodePlane(gb, planeIdx, plane != 0);
					if (gb.Position >= size * 8)
						break;
				}
			}
			catch (Exception e) when (e is InvalidDataException or IndexOutOfRangeException)
			{
				// Keep the previous picture, like a player that drops a bad frame.
				return;
			}

			(current, last) = (last, current);
			haveLast = true;
		}

		static int Log2(int v)
		{
			var n = 0;
			while ((v >>= 1) != 0)
				n++;
			return n;
		}

		void InitLengths(int w, int bw)
		{
			w = (w + 7) & ~7;
			bundles[SrcBlockTypes].Len = Log2((w >> 3) + 511) + 1;
			bundles[SrcSubBlockTypes].Len = Log2((w >> 4) + 511) + 1;
			bundles[SrcColors].Len = Log2(bw * 64 + 511) + 1;
			bundles[SrcIntraDC].Len = bundles[SrcInterDC].Len = bundles[SrcXOff].Len = bundles[SrcYOff].Len = Log2((w >> 3) + 511) + 1;
			bundles[SrcPattern].Len = Log2((bw << 3) + 511) + 1;
			bundles[SrcRun].Len = Log2(bw * 48 + 511) + 1;
		}

		static void Merge(BinkBitReader gb, byte[] dst, int dstOff, byte[] src, int srcOff, int size)
		{
			var src2 = srcOff + size;
			var size2 = size;
			do
			{
				if (!gb.Read1())
				{
					dst[dstOff++] = src[srcOff++];
					size--;
				}
				else
				{
					dst[dstOff++] = src[src2++];
					size2--;
				}
			}
			while (size > 0 && size2 > 0);

			while (size-- > 0)
				dst[dstOff++] = src[srcOff++];
			while (size2-- > 0)
				dst[dstOff++] = src[src2++];
		}

		static void ReadTree(BinkBitReader gb, Tree tree)
		{
			if (gb.Left < 4)
				throw new InvalidDataException();

			tree.VlcNum = gb.Read(4);
			if (tree.VlcNum == 0)
			{
				for (var i = 0; i < 16; i++)
					tree.Syms[i] = (byte)i;
				return;
			}

			if (gb.Read1())
			{
				var len = gb.Read(3);
				var tmp1 = new byte[16];
				for (var i = 0; i <= len; i++)
				{
					tree.Syms[i] = (byte)gb.Read(4);
					tmp1[tree.Syms[i]] = 1;
				}

				for (var i = 0; i < 16 && len < 16 - 1; i++)
					if (tmp1[i] == 0)
						tree.Syms[++len] = (byte)i;
			}
			else
			{
				var len = gb.Read(2);
				var a = new byte[16];
				var b = new byte[16];
				for (var i = 0; i < 16; i++)
					a[i] = (byte)i;
				for (var i = 0; i <= len; i++)
				{
					var size = 1 << i;
					for (var t = 0; t < 16; t += size << 1)
						Merge(gb, b, t, a, t, size);
					(a, b) = (b, a);
				}

				Array.Copy(a, tree.Syms, 16);
			}
		}

		static int GetHuff(BinkBitReader gb, Tree tree)
		{
			var table = TreeTables[tree.VlcNum];
			var entry = table[gb.Peek(TreeMaxBits[tree.VlcNum])];
			gb.Skip(entry & 0xFF);
			return tree.Syms[entry >> 8];
		}

		void ReadBundle(BinkBitReader gb, int bundleNum)
		{
			if (bundleNum == SrcColors)
			{
				for (var i = 0; i < 16; i++)
					ReadTree(gb, colHigh[i]);
				colLastVal = 0;
			}

			if (bundleNum != SrcIntraDC && bundleNum != SrcInterDC)
				ReadTree(gb, bundles[bundleNum].Tree);

			bundles[bundleNum].CurDec = bundles[bundleNum].CurPtr = 0;
		}

		/// <summary>CHECK_READ_VAL: returns the number of values to decode, or 0 if nothing to do.</summary>
		static int CheckReadVal(BinkBitReader gb, Bundle b)
		{
			if (b.CurDec < 0 || b.CurDec > b.CurPtr)
				return 0;

			var t = gb.Read(b.Len);
			if (t == 0)
			{
				b.CurDec = -1;
				return 0;
			}

			return t;
		}

		static void ReadRuns(BinkBitReader gb, Bundle b)
		{
			var t = CheckReadVal(gb, b);
			if (t == 0)
				return;

			var end = b.CurDec + t;
			if (end > b.Data.Length)
				throw new InvalidDataException();

			if (gb.Read1())
			{
				var v = (byte)gb.Read(4);
				Array.Fill(b.Data, v, b.CurDec, t);
				b.CurDec += t;
			}
			else
				while (b.CurDec < end)
					b.Data[b.CurDec++] = (byte)GetHuff(gb, b.Tree);
		}

		static void ReadMotionValues(BinkBitReader gb, Bundle b)
		{
			var t = CheckReadVal(gb, b);
			if (t == 0)
				return;

			var end = b.CurDec + t;
			if (end > b.Data.Length)
				throw new InvalidDataException();

			if (gb.Read1())
			{
				var v = gb.Read(4);
				if (v != 0 && gb.Read1())
					v = -v;
				Array.Fill(b.Data, (byte)(sbyte)v, b.CurDec, t);
				b.CurDec += t;
			}
			else
			{
				while (b.CurDec < end)
				{
					var v = GetHuff(gb, b.Tree);
					if (v != 0 && gb.Read1())
						v = -v;
					b.Data[b.CurDec++] = (byte)(sbyte)v;
				}
			}
		}

		void ReadBlockTypes(BinkBitReader gb, Bundle b)
		{
			var t = CheckReadVal(gb, b);
			if (t == 0)
				return;

			if (version == 'k')
			{
				t ^= 0xBB;
				if (t == 0)
				{
					b.CurDec = -1;
					return;
				}
			}

			var end = b.CurDec + t;
			if (end > b.Data.Length)
				throw new InvalidDataException();

			if (gb.Read1())
			{
				var v = (byte)gb.Read(4);
				Array.Fill(b.Data, v, b.CurDec, t);
				b.CurDec += t;
			}
			else
			{
				var lastVal = 0;
				while (b.CurDec < end)
				{
					var v = GetHuff(gb, b.Tree);
					if (v < 12)
					{
						lastVal = v;
						b.Data[b.CurDec++] = (byte)v;
					}
					else
					{
						var run = RleLens[v - 12];
						if (end - b.CurDec < run)
							throw new InvalidDataException();
						Array.Fill(b.Data, (byte)lastVal, b.CurDec, run);
						b.CurDec += run;
					}
				}
			}
		}

		static void ReadPatterns(BinkBitReader gb, Bundle b)
		{
			var t = CheckReadVal(gb, b);
			if (t == 0)
				return;

			var end = b.CurDec + t;
			if (end > b.Data.Length)
				throw new InvalidDataException();

			while (b.CurDec < end)
			{
				var v = GetHuff(gb, b.Tree);
				v |= GetHuff(gb, b.Tree) << 4;
				b.Data[b.CurDec++] = (byte)v;
			}
		}

		void ReadColors(BinkBitReader gb, Bundle b)
		{
			var t = CheckReadVal(gb, b);
			if (t == 0)
				return;

			var end = b.CurDec + t;
			if (end > b.Data.Length)
				throw new InvalidDataException();

			if (gb.Read1())
			{
				colLastVal = GetHuff(gb, colHigh[colLastVal]);
				var v = (colLastVal << 4) | GetHuff(gb, b.Tree);
				if (version < 'i')
					v = FixOldColor(v);
				Array.Fill(b.Data, (byte)v, b.CurDec, t);
				b.CurDec += t;
			}
			else
			{
				while (b.CurDec < end)
				{
					colLastVal = GetHuff(gb, colHigh[colLastVal]);
					var v = (colLastVal << 4) | GetHuff(gb, b.Tree);
					if (version < 'i')
						v = FixOldColor(v);
					b.Data[b.CurDec++] = (byte)v;
				}
			}
		}

		static int FixOldColor(int v)
		{
			var sign = ((sbyte)(byte)v) >> 7;
			v = ((v & 0x7F) ^ sign) - sign;
			return v + 0x80;
		}

		static void ReadDCs(BinkBitReader gb, Bundle b, int startBits, bool hasSign)
		{
			var len = CheckReadVal(gb, b);
			if (len == 0)
				return;

			// DC values are stored as int16 pairs in the byte buffer.
			var dst = b.CurDec;
			var v = gb.Read(startBits - (hasSign ? 1 : 0));
			if (v != 0 && hasSign && gb.Read1())
				v = -v;

			if (dst + 2 > b.Data.Length)
				throw new InvalidDataException();

			WriteShort(b.Data, dst, v);
			dst += 2;
			len--;
			for (var i = 0; i < len; i += 8)
			{
				var len2 = Math.Min(len - i, 8);
				if (dst + 2 * len2 > b.Data.Length)
					throw new InvalidDataException();

				var bsize = gb.Read(4);
				if (bsize != 0)
				{
					for (var j = 0; j < len2; j++)
					{
						var v2 = gb.Read(bsize);
						if (v2 != 0 && gb.Read1())
							v2 = -v2;
						v += v2;
						if (v < -32768 || v > 32767)
							throw new InvalidDataException();
						WriteShort(b.Data, dst, v);
						dst += 2;
					}
				}
				else
				{
					for (var j = 0; j < len2; j++)
					{
						WriteShort(b.Data, dst, v);
						dst += 2;
					}
				}
			}

			b.CurDec = dst;
		}

		static void WriteShort(byte[] d, int i, int v)
		{
			d[i] = (byte)v;
			d[i + 1] = (byte)(v >> 8);
		}

		int GetValue(int bundle)
		{
			var b = bundles[bundle];
			if (bundle < SrcXOff || bundle == SrcRun)
				return b.Data[b.CurPtr++];
			if (bundle == SrcXOff || bundle == SrcYOff)
				return (sbyte)b.Data[b.CurPtr++];

			var ret = (short)(b.Data[b.CurPtr] | (b.Data[b.CurPtr + 1] << 8));
			b.CurPtr += 2;
			return ret;
		}

		int ReadDctCoeffs(BinkBitReader gb, int[] blk, byte[] scan, out int coefCount, int[] coefIdx)
		{
			Span<int> coefList = stackalloc int[128];
			Span<int> modeList = stackalloc int[128];
			int listStart = 64, listEnd = 64;
			coefCount = 0;

			if (gb.Left < 4)
				throw new InvalidDataException();

			coefList[listEnd] = 4; modeList[listEnd++] = 0;
			coefList[listEnd] = 24; modeList[listEnd++] = 0;
			coefList[listEnd] = 44; modeList[listEnd++] = 0;
			coefList[listEnd] = 1; modeList[listEnd++] = 3;
			coefList[listEnd] = 2; modeList[listEnd++] = 3;
			coefList[listEnd] = 3; modeList[listEnd++] = 3;

			for (var bits = gb.Read(4) - 1; bits >= 0; bits--)
			{
				var listPos = listStart;
				while (listPos < listEnd)
				{
					if ((modeList[listPos] | coefList[listPos]) == 0 || !gb.Read1())
					{
						listPos++;
						continue;
					}

					var ccoef = coefList[listPos];
					var mode = modeList[listPos];
					switch (mode)
					{
						case 0:
						case 2:
							if (mode == 0)
							{
								coefList[listPos] = ccoef + 4;
								modeList[listPos] = 1;
							}
							else
							{
								coefList[listPos] = 0;
								modeList[listPos++] = 0;
							}

							for (var i = 0; i < 4; i++, ccoef++)
							{
								if (gb.Read1())
								{
									coefList[--listStart] = ccoef;
									modeList[listStart] = 3;
								}
								else
								{
									int t;
									if (bits == 0)
										t = 1 - (gb.Read(1) << 1);
									else
									{
										t = gb.Read(bits) | (1 << bits);
										if (gb.Read1())
											t = -t;
									}

									blk[scan[ccoef]] = t;
									coefIdx[coefCount++] = ccoef;
								}
							}

							break;
						case 1:
							modeList[listPos] = 2;
							for (var i = 0; i < 3; i++)
							{
								ccoef += 4;
								coefList[listEnd] = ccoef;
								modeList[listEnd++] = 2;
							}

							break;
						case 3:
						{
							int t;
							if (bits == 0)
								t = 1 - (gb.Read(1) << 1);
							else
							{
								t = gb.Read(bits) | (1 << bits);
								if (gb.Read1())
									t = -t;
							}

							blk[scan[ccoef]] = t;
							coefIdx[coefCount++] = ccoef;
							coefList[listPos] = 0;
							modeList[listPos++] = 0;
							break;
						}
					}
				}
			}

			return gb.Read(4);
		}

		static void Unquantize(int[] blk, int[] quant, int quantOffset, int coefCount, int[] coefIdx, byte[] scan)
		{
			blk[0] = unchecked((int)((uint)blk[0] * (uint)quant[quantOffset])) >> 11;
			for (var i = 0; i < coefCount; i++)
			{
				var idx = coefIdx[i];
				blk[scan[idx]] = unchecked((int)((uint)blk[scan[idx]] * (uint)quant[quantOffset + idx])) >> 11;
			}
		}

		static void ReadResidue(BinkBitReader gb, short[] blk, int masksCount)
		{
			Span<int> coefList = stackalloc int[128];
			Span<int> modeList = stackalloc int[128];
			Span<int> nzCoeff = stackalloc int[64];
			int listStart = 64, listEnd = 64, nzCount = 0;
			var scan = BinkData.Scan;

			coefList[listEnd] = 4; modeList[listEnd++] = 0;
			coefList[listEnd] = 24; modeList[listEnd++] = 0;
			coefList[listEnd] = 44; modeList[listEnd++] = 0;
			coefList[listEnd] = 0; modeList[listEnd++] = 2;

			for (var mask = 1 << gb.Read(3); mask != 0; mask >>= 1)
			{
				for (var i = 0; i < nzCount; i++)
				{
					if (!gb.Read1())
						continue;
					if (blk[nzCoeff[i]] < 0)
						blk[nzCoeff[i]] -= (short)mask;
					else
						blk[nzCoeff[i]] += (short)mask;
					if (--masksCount < 0)
						return;
				}

				var listPos = listStart;
				while (listPos < listEnd)
				{
					if ((coefList[listPos] | modeList[listPos]) == 0 || !gb.Read1())
					{
						listPos++;
						continue;
					}

					var ccoef = coefList[listPos];
					var mode = modeList[listPos];
					switch (mode)
					{
						case 0:
						case 2:
							if (mode == 0)
							{
								coefList[listPos] = ccoef + 4;
								modeList[listPos] = 1;
							}
							else
							{
								coefList[listPos] = 0;
								modeList[listPos++] = 0;
							}

							for (var i = 0; i < 4; i++, ccoef++)
							{
								if (gb.Read1())
								{
									coefList[--listStart] = ccoef;
									modeList[listStart] = 3;
								}
								else
								{
									nzCoeff[nzCount++] = scan[ccoef];
									blk[scan[ccoef]] = (short)(gb.Read1() ? -mask : mask);
									if (--masksCount < 0)
										return;
								}
							}

							break;
						case 1:
							modeList[listPos] = 2;
							for (var i = 0; i < 3; i++)
							{
								ccoef += 4;
								coefList[listEnd] = ccoef;
								modeList[listEnd++] = 2;
							}

							break;
						case 3:
							nzCoeff[nzCount++] = scan[ccoef];
							blk[scan[ccoef]] = (short)(gb.Read1() ? -mask : mask);
							coefList[listPos] = 0;
							modeList[listPos++] = 0;
							if (--masksCount < 0)
								return;
							break;
					}
				}
			}
		}

		// ---- DSP (binkdsp.c) ----
		const int A1 = 2896;
		const int A2 = 2217;
		const int A3 = 3784;
		const int A4 = -5352;

		static int Mul(int x, int y) => unchecked(x * y) >> 11;

		static void IdctTransform(int[] dst, int dOff, int dStep, int[] src, int sOff, int sStep, bool row)
		{
			var s0 = src[sOff]; var s1 = src[sOff + sStep]; var s2 = src[sOff + 2 * sStep]; var s3 = src[sOff + 3 * sStep];
			var s4 = src[sOff + 4 * sStep]; var s5 = src[sOff + 5 * sStep]; var s6 = src[sOff + 6 * sStep]; var s7 = src[sOff + 7 * sStep];
			unchecked
			{
				var a0 = s0 + s4;
				var a1 = s0 - s4;
				var a2 = s2 + s6;
				var a3 = Mul(A1, s2 - s6);
				var a4 = s5 + s3;
				var a5 = s5 - s3;
				var a6 = s1 + s7;
				var a7 = s1 - s7;
				var b0 = a4 + a6;
				var b1 = Mul(A3, a5 + a7);
				var b2 = Mul(A4, a5) - b0 + b1;
				var b3 = Mul(A1, a6 - a4) - b2;
				var b4 = Mul(A2, a7) + b3 - b1;
				int M(int x) => row ? (x + 0x7F) >> 8 : x;
				dst[dOff] = M(a0 + a2 + b0);
				dst[dOff + dStep] = M(a1 + a3 - a2 + b2);
				dst[dOff + 2 * dStep] = M(a1 - a3 + a2 + b3);
				dst[dOff + 3 * dStep] = M(a0 - a2 - b4);
				dst[dOff + 4 * dStep] = M(a0 - a2 + b4);
				dst[dOff + 5 * dStep] = M(a1 - a3 + a2 - b3);
				dst[dOff + 6 * dStep] = M(a1 + a3 - a2 - b2);
				dst[dOff + 7 * dStep] = M(a0 + a2 - b0);
			}
		}

		void IdctColumns(int[] blk)
		{
			for (var i = 0; i < 8; i++)
			{
				if ((blk[i + 8] | blk[i + 16] | blk[i + 24] | blk[i + 32] | blk[i + 40] | blk[i + 48] | blk[i + 56]) == 0)
				{
					for (var k = 0; k < 8; k++)
						tempIdct[i + 8 * k] = blk[i];
				}
				else
					IdctTransform(tempIdct, i, 8, blk, i, 8, false);
			}
		}

		void IdctPut(byte[] dst, int dOff, int stride, int[] blk)
		{
			IdctColumns(blk);
			var row = new int[8];
			for (var i = 0; i < 8; i++)
			{
				IdctTransform(row, 0, 1, tempIdct, 8 * i, 1, true);
				for (var j = 0; j < 8; j++)
					dst[dOff + i * stride + j] = (byte)row[j];
			}
		}

		void IdctAdd(byte[] dst, int dOff, int stride, int[] blk)
		{
			IdctColumns(blk);
			for (var i = 0; i < 8; i++)
				IdctTransform(blk, 8 * i, 1, tempIdct, 8 * i, 1, true);
			for (var i = 0; i < 8; i++)
				for (var j = 0; j < 8; j++)
					dst[dOff + i * stride + j] = (byte)(dst[dOff + i * stride + j] + blk[8 * i + j]);
		}

		static void ScaleBlock(byte[] src, byte[] dst, int dOff, int stride)
		{
			for (var j = 0; j < 8; j++)
			{
				var r1 = dOff + 2 * j * stride;
				var r2 = r1 + stride;
				for (var i = 0; i < 8; i++)
				{
					var v = src[j * 8 + i];
					dst[r1 + 2 * i] = dst[r1 + 2 * i + 1] = dst[r2 + 2 * i] = dst[r2 + 2 * i + 1] = v;
				}
			}
		}

		static void AddPixels8(byte[] dst, int dOff, short[] blk, int stride)
		{
			for (var i = 0; i < 8; i++)
				for (var j = 0; j < 8; j++)
					dst[dOff + i * stride + j] = (byte)(dst[dOff + i * stride + j] + blk[8 * i + j]);
		}

		static void Copy8x8(byte[] dst, int dOff, byte[] src, int sOff, int stride)
		{
			for (var i = 0; i < 8; i++)
				Buffer.BlockCopy(src, sOff + i * stride, dst, dOff + i * stride, 8);
		}

		static void Fill(byte[] dst, int dOff, int value, int stride, int size)
		{
			for (var i = 0; i < size; i++)
				Array.Fill(dst, (byte)value, dOff + i * stride, size);
		}

		void PutPixels(byte[] dst, int dOff, byte[] prevPlane, int prevOff, int stride, int refEnd)
		{
			var xoff = GetValue(SrcXOff);
			var yoff = GetValue(SrcYOff);
			var r = prevOff + xoff + yoff * stride;
			if (r < 0 || r > refEnd)
				throw new InvalidDataException("Copy out of bounds");
			Copy8x8(dst, dOff, prevPlane, r, stride);
		}

		void DecodePlane(BinkBitReader gb, int planeIdx, bool isChroma)
		{
			var stride = strides[planeIdx];
			var bw = isChroma ? (width + 15) >> 4 : (width + 7) >> 3;
			var bh = isChroma ? (height + 15) >> 4 : (height + 7) >> 3;
			var w = width >> (isChroma ? 1 : 0);
			var h = height >> (isChroma ? 1 : 0);
			var dst = current[planeIdx];

			if (version == 'k' && gb.Read1())
			{
				var fill = (byte)gb.Read(8);
				for (var i = 0; i < h; i++)
					Array.Fill(dst, fill, i * stride, w);
				gb.Align32();
				return;
			}

			InitLengths(Math.Max(w, 8), bw);
			for (var i = 0; i < NumSources; i++)
				ReadBundle(gb, i);

			var prevPlane = haveLast ? last[planeIdx] : dst;
			var refEnd = (bw - 1 + stride * (bh - 1)) * 8;
			Span<int> coordmap = stackalloc int[64];
			for (var i = 0; i < 64; i++)
				coordmap[i] = (i & 7) + (i >> 3) * stride;

			for (var by = 0; by < bh; by++)
			{
				ReadBlockTypes(gb, bundles[SrcBlockTypes]);
				ReadBlockTypes(gb, bundles[SrcSubBlockTypes]);
				ReadColors(gb, bundles[SrcColors]);
				ReadPatterns(gb, bundles[SrcPattern]);
				ReadMotionValues(gb, bundles[SrcXOff]);
				ReadMotionValues(gb, bundles[SrcYOff]);
				ReadDCs(gb, bundles[SrcIntraDC], 11, false);
				ReadDCs(gb, bundles[SrcInterDC], 11, true);
				ReadRuns(gb, bundles[SrcRun]);

				var dOff = 8 * by * stride;
				var pOff = dOff;
				for (var bx = 0; bx < bw; bx++, dOff += 8, pOff += 8)
				{
					var blk = GetValue(SrcBlockTypes);

					// 16x16 block type on odd line means part of the already decoded block, so skip it
					if (((by & 1) != 0 || (bx & 1) != 0) && blk == ScaledBlock)
					{
						bx++;
						dOff += 8;
						pOff += 8;
						continue;
					}

					switch (blk)
					{
						case SkipBlock:
							Copy8x8(dst, dOff, prevPlane, pOff, stride);
							break;
						case ScaledBlock:
						{
							blk = GetValue(SrcSubBlockTypes);
							switch (blk)
							{
								case RunBlock:
								{
									if (gb.Left < 4)
										throw new InvalidDataException();
									var scan = gb.Read(4) * 64;
									var i = 0;
									do
									{
										var run = GetValue(SrcRun) + 1;
										i += run;
										if (i > 64)
											throw new InvalidDataException();
										if (gb.Read1())
										{
											var v = GetValue(SrcColors);
											for (var j = 0; j < run; j++)
												ublock[BinkData.Patterns[scan++]] = (byte)v;
										}
										else
											for (var j = 0; j < run; j++)
												ublock[BinkData.Patterns[scan++]] = (byte)GetValue(SrcColors);
									}
									while (i < 63);
									if (i == 63)
										ublock[BinkData.Patterns[scan]] = (byte)GetValue(SrcColors);
									break;
								}

								case IntraBlock:
								{
									Array.Clear(dctBlock);
									dctBlock[0] = GetValue(SrcIntraDC);
									var q = ReadDctCoeffs(gb, dctBlock, BinkData.Scan, out var count, coefIdx);
									Unquantize(dctBlock, BinkData.IntraQuant, q * 64, count, coefIdx, BinkData.Scan);
									IdctPut(ublock, 0, 8, dctBlock);
									break;
								}

								case FillBlock:
									Fill(dst, dOff, GetValue(SrcColors), stride, 16);
									break;
								case PatternBlock:
								{
									var c0 = GetValue(SrcColors);
									var c1 = GetValue(SrcColors);
									for (var j = 0; j < 8; j++)
									{
										var v = GetValue(SrcPattern);
										for (var i = 0; i < 8; i++, v >>= 1)
											ublock[i + j * 8] = (byte)((v & 1) != 0 ? c1 : c0);
									}

									break;
								}

								case RawBlock:
									for (var j = 0; j < 8; j++)
										for (var i = 0; i < 8; i++)
											ublock[i + j * 8] = (byte)GetValue(SrcColors);
									break;
								default:
									throw new InvalidDataException($"Incorrect 16x16 block type {blk}");
							}

							if (blk != FillBlock)
								ScaleBlock(ublock, dst, dOff, stride);
							bx++;
							dOff += 8;
							pOff += 8;
							break;
						}

						case MotionBlock:
							PutPixels(dst, dOff, prevPlane, pOff, stride, refEnd);
							break;
						case RunBlock:
						{
							var scan = gb.Read(4) * 64;
							var i = 0;
							do
							{
								var run = GetValue(SrcRun) + 1;
								i += run;
								if (i > 64)
									throw new InvalidDataException();
								if (gb.Read1())
								{
									var v = GetValue(SrcColors);
									for (var j = 0; j < run; j++)
										dst[dOff + coordmap[BinkData.Patterns[scan++]]] = (byte)v;
								}
								else
									for (var j = 0; j < run; j++)
										dst[dOff + coordmap[BinkData.Patterns[scan++]]] = (byte)GetValue(SrcColors);
							}
							while (i < 63);
							if (i == 63)
								dst[dOff + coordmap[BinkData.Patterns[scan]]] = (byte)GetValue(SrcColors);
							break;
						}

						case ResidueBlock:
						{
							PutPixels(dst, dOff, prevPlane, pOff, stride, refEnd);
							Array.Clear(block);
							var v = gb.Read(7);
							ReadResidue(gb, block, v);
							AddPixels8(dst, dOff, block, stride);
							break;
						}

						case IntraBlock:
						{
							Array.Clear(dctBlock);
							dctBlock[0] = GetValue(SrcIntraDC);
							var q = ReadDctCoeffs(gb, dctBlock, BinkData.Scan, out var count, coefIdx);
							Unquantize(dctBlock, BinkData.IntraQuant, q * 64, count, coefIdx, BinkData.Scan);
							IdctPut(dst, dOff, stride, dctBlock);
							break;
						}

						case FillBlock:
							Fill(dst, dOff, GetValue(SrcColors), stride, 8);
							break;
						case InterBlock:
						{
							PutPixels(dst, dOff, prevPlane, pOff, stride, refEnd);
							Array.Clear(dctBlock);
							dctBlock[0] = GetValue(SrcInterDC);
							var q = ReadDctCoeffs(gb, dctBlock, BinkData.Scan, out var count, coefIdx);
							Unquantize(dctBlock, BinkData.InterQuant, q * 64, count, coefIdx, BinkData.Scan);
							IdctAdd(dst, dOff, stride, dctBlock);
							break;
						}

						case PatternBlock:
						{
							var c0 = GetValue(SrcColors);
							var c1 = GetValue(SrcColors);
							for (var i = 0; i < 8; i++)
							{
								var v = GetValue(SrcPattern);
								for (var j = 0; j < 8; j++, v >>= 1)
									dst[dOff + i * stride + j] = (byte)((v & 1) != 0 ? c1 : c0);
							}

							break;
						}

						case RawBlock:
						{
							var b = bundles[SrcColors];
							for (var i = 0; i < 8; i++)
								Buffer.BlockCopy(b.Data, b.CurPtr + i * 8, dst, dOff + i * stride, 8);
							b.CurPtr += 64;
							break;
						}

						default:
							throw new InvalidDataException($"Unknown block type {blk}");
					}
				}
			}

			gb.Align32();
		}
	}

	/// <summary>Bink audio (RDFT variant) to interleaved 16-bit PCM.</summary>
	sealed class BinkAudioDecoder
	{
		static readonly byte[] RleLengthTab = [2, 3, 4, 5, 6, 8, 9, 10, 11, 12, 13, 14, 15, 16, 32, 64];
		const int MaxChannels = 2;

		readonly bool useDct;
		readonly int channels;       // decoder channels (1 for RDFT: samples are interleaved)
		readonly int frameLen;
		readonly int overlapLen;
		readonly int blockSize;
		readonly int numBands;
		readonly float root;
		readonly int[] bands = new int[26];
		readonly float[] quantTable = new float[96];
		readonly float[][] previous;
		readonly float[] coeffs;
		readonly float[][] output;
		bool first = true;

		// Transform scratch.
		readonly double[] re, im;
		readonly double[] cosTable, sinTable;
		readonly int[] bitrev;

		public BinkAudioDecoder(int sampleRate, int streamChannels, bool useDct)
		{
			this.useDct = useDct;
			int bits;
			if (sampleRate < 22050)
				bits = 9;
			else if (sampleRate < 44100)
				bits = 10;
			else
				bits = 11;

			if (!useDct)
			{
				// Audio is already interleaved for the RDFT variant.
				sampleRate *= streamChannels;
				channels = 1;
				bits += streamChannels == 2 ? 1 : 0;
			}
			else
				channels = streamChannels;

			frameLen = 1 << bits;
			overlapLen = frameLen / 16;
			blockSize = (frameLen - overlapLen) * Math.Min(MaxChannels, channels);
			var sampleRateHalf = (int)((sampleRate + 1L) / 2);
			root = useDct ? (float)(frameLen / (Math.Sqrt(frameLen) * 32768.0)) : (float)(2.0 / (Math.Sqrt(frameLen) * 32768.0));
			for (var i = 0; i < 96; i++)
				quantTable[i] = MathF.Exp(i * 0.15289164787221953823f) * root;

			for (numBands = 1; numBands < 25; numBands++)
				if (sampleRateHalf <= BinkData.WmaCriticalFreqs[numBands - 1])
					break;

			bands[0] = 2;
			for (var i = 1; i < numBands; i++)
				bands[i] = (BinkData.WmaCriticalFreqs[i - 1] * frameLen / sampleRateHalf) & ~1;
			bands[numBands] = frameLen;

			previous = new float[Math.Max(channels, 1)][];
			output = new float[Math.Max(channels, 1)][];
			for (var c = 0; c < previous.Length; c++)
			{
				previous[c] = new float[overlapLen];
				output[c] = new float[frameLen];
			}

			coeffs = new float[frameLen + 2];

			var n = frameLen;
			re = new double[n];
			im = new double[n];
			cosTable = new double[n / 2];
			sinTable = new double[n / 2];
			for (var i = 0; i < n / 2; i++)
			{
				cosTable[i] = Math.Cos(2 * Math.PI * i / n);
				sinTable[i] = Math.Sin(2 * Math.PI * i / n);
			}

			bitrev = new int[n];
			var logN = 0;
			while ((1 << logN) < n)
				logN++;
			for (var i = 0; i < n; i++)
			{
				var r = 0;
				for (var b = 0; b < logN; b++)
					if ((i & (1 << b)) != 0)
						r |= 1 << (logN - 1 - b);
				bitrev[i] = r;
			}
		}

		static float GetFloat(BinkBitReader gb)
		{
			var power = gb.Read(5);
			var f = MathF.ScaleB(gb.Read(23), power - 23);
			return gb.Read1() ? -f : f;
		}

		public void DecodePacket(byte[] data, int offset, int size, BinaryWriter w)
		{
			var gb = new BinkBitReader(data, offset, size);
			gb.Skip(32); // reported decoded size
			while (gb.Left > 0)
			{
				if (!DecodeBlock(gb))
					return;

				gb.Align32();
				var samplesPerChannel = blockSize / Math.Min(channels, MaxChannels);
				if (channels == 1)
					for (var i = 0; i < blockSize; i++)
						w.Write(ToShort(output[0][i]));
				else
					for (var i = 0; i < samplesPerChannel; i++)
						for (var c = 0; c < channels; c++)
							w.Write(ToShort(output[c][i]));
			}
		}

		static short ToShort(float f)
		{
			var v = (int)MathF.Round(f * 32768f);
			return (short)Math.Clamp(v, short.MinValue, short.MaxValue);
		}

		bool DecodeBlock(BinkBitReader gb)
		{
			Span<float> quant = stackalloc float[25];
			if (useDct)
				gb.Skip(2);

			for (var ch = 0; ch < channels; ch++)
			{
				if (gb.Left < 58)
					return false;

				coeffs[0] = GetFloat(gb) * root;
				coeffs[1] = GetFloat(gb) * root;

				if (gb.Left < numBands * 8)
					return false;
				for (var i = 0; i < numBands; i++)
					quant[i] = quantTable[Math.Min(gb.Read(8), 95)];

				var k = 0;
				var q = quant[0];
				var idx = 2;
				while (idx < frameLen)
				{
					int j;
					if (gb.Read1())
						j = idx + RleLengthTab[gb.Read(4)] * 8;
					else
						j = idx + 8;

					j = Math.Min(j, frameLen);
					var width = gb.Read(4);
					if (width == 0)
					{
						Array.Clear(coeffs, idx, j - idx);
						idx = j;
						while (bands[k] < idx)
							q = quant[k++];
					}
					else
					{
						while (idx < j)
						{
							if (bands[k] == idx)
								q = quant[k++];
							var coeff = gb.Read(width);
							if (coeff != 0)
								coeffs[idx] = gb.Read1() ? -q * coeff : q * coeff;
							else
								coeffs[idx] = 0;
							idx++;
						}
					}
				}

				for (var i = 2; i < frameLen; i += 2)
					coeffs[i + 1] *= -1;
				coeffs[frameLen] = coeffs[1];
				coeffs[frameLen + 1] = coeffs[1] = 0;
				InverseRdft(output[ch]);
			}

			for (var ch = 0; ch < channels; ch++)
			{
				var count = overlapLen * channels;
				if (!first)
				{
					var j = ch;
					for (var i = 0; i < overlapLen; i++, j += channels)
						output[ch][i] = (previous[ch][i] * (count - j) + output[ch][i] * j) / count;
				}

				Array.Copy(output[ch], frameLen - overlapLen, previous[ch], 0, overlapLen);
			}

			first = false;
			return true;
		}

		void Fft(bool inverse)
		{
			var n = re.Length;
			for (var i = 0; i < n; i++)
			{
				var r = bitrev[i];
				if (r > i)
				{
					(re[i], re[r]) = (re[r], re[i]);
					(im[i], im[r]) = (im[r], im[i]);
				}
			}

			for (var size = 2; size <= n; size <<= 1)
			{
				var half = size >> 1;
				var step = n / size;
				for (var start = 0; start < n; start += size)
				{
					for (var k = 0; k < half; k++)
					{
						var c = cosTable[k * step];
						var s = inverse ? sinTable[k * step] : -sinTable[k * step];
						var a = start + k;
						var b = a + half;
						var tr = re[b] * c - im[b] * s;
						var ti = re[b] * s + im[b] * c;
						re[b] = re[a] - tr;
						im[b] = im[a] - ti;
						re[a] += tr;
						im[a] += ti;
					}
				}
			}
		}

		/// <summary>av_tx AV_TX_FLOAT_RDFT, inverse (complex to real), scale 0.5. Input: coeffs[0..N+1] as N/2+1 complex bins.</summary>
		void InverseRdft(float[] dst)
		{
			var n = frameLen;
			for (var k = 0; k <= n / 2; k++)
			{
				re[k] = coeffs[2 * k];
				im[k] = coeffs[2 * k + 1];
			}

			for (var k = n / 2 + 1; k < n; k++)
			{
				re[k] = re[n - k];
				im[k] = -im[n - k];
			}

			Fft(true);
			for (var i = 0; i < n; i++)
				dst[i] = (float)(re[i] * 0.5);
		}
	}
}
