using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;
using System.Net;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using System.Windows.Forms;
using Windows.Foundation;
using Windows.Media.Control;
using Windows.Storage.Streams;

namespace DynamicIslandBridge
{
    static class NativeMethods
    {
        public const byte VK_MEDIA_NEXT_TRACK = 0xB0;
        public const byte VK_MEDIA_PREV_TRACK = 0xB1;
        public const byte VK_MEDIA_PLAY_PAUSE = 0xB3;
        public const byte VK_VOLUME_MUTE = 0xAD;
        public const byte VK_VOLUME_DOWN = 0xAE;
        public const byte VK_VOLUME_UP = 0xAF;
        public const uint KEYEVENTF_EXTENDEDKEY = 0x0001;
        public const uint KEYEVENTF_KEYUP = 0x0002;

        [DllImport("user32.dll")]
        public static extern void keybd_event(byte bVk, byte bScan, uint dwFlags, UIntPtr dwExtraInfo);

        [DllImport("user32.dll", SetLastError = true)]
        public static extern bool DestroyIcon(IntPtr hIcon);

        public static void PressMediaKey(byte vk)
        {
            keybd_event(vk, 0, KEYEVENTF_EXTENDEDKEY, UIntPtr.Zero);
            keybd_event(vk, 0, KEYEVENTF_EXTENDEDKEY | KEYEVENTF_KEYUP, UIntPtr.Zero);
        }
    }

    static class AudioVolume
    {
        [ComImport]
        [Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")]
        private class MMDeviceEnumeratorComObject { }

        [ComImport]
        [Guid("A95664D2-9614-4F35-A746-DE8DB63617E6")]
        [InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IMMDeviceEnumerator
        {
            int NotImpl1();
            [PreserveSig]
            int GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice ppDevice);
        }

        [ComImport]
        [Guid("D666063F-1587-4E43-81F1-B948E807363F")]
        [InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IMMDevice
        {
            [PreserveSig]
            int Activate(ref Guid iid, int dwClsCtx, IntPtr pActivationParams, [MarshalAs(UnmanagedType.IUnknown)] out object ppInterface);
        }

        [ComImport]
        [Guid("5CDF2C82-841E-4546-9722-0CF74078229A")]
        [InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IAudioEndpointVolume
        {
            int RegisterControlChangeNotify();
            int UnregisterControlChangeNotify();
            int GetChannelCount();
            int SetMasterVolumeLevel();
            [PreserveSig]
            int SetMasterVolumeLevelScalar(float fLevel, ref Guid pguidEventContext);
            int GetMasterVolumeLevel();
            [PreserveSig]
            int GetMasterVolumeLevelScalar(out float pfLevel);
            int SetChannelVolumeLevel();
            int SetChannelVolumeLevelScalar();
            int GetChannelVolumeLevel();
            int GetChannelVolumeLevelScalar();
            [PreserveSig]
            int SetMute([MarshalAs(UnmanagedType.Bool)] bool bMute, ref Guid pguidEventContext);
            [PreserveSig]
            int GetMute([MarshalAs(UnmanagedType.Bool)] out bool pbMute);
        }

        private static IAudioEndpointVolume GetEndpoint()
        {
            IMMDeviceEnumerator enumerator = (IMMDeviceEnumerator)(new MMDeviceEnumeratorComObject());
            IMMDevice device;
            if (enumerator.GetDefaultAudioEndpoint(0, 1, out device) != 0 || device == null)
                return null;
            Guid iid = typeof(IAudioEndpointVolume).GUID;
            object volObj;
            if (device.Activate(ref iid, 23, IntPtr.Zero, out volObj) != 0 || volObj == null)
                return null;
            return volObj as IAudioEndpointVolume;
        }

        public static bool TryGet(out int percent, out bool muted)
        {
            percent = 100;
            muted = false;
            try
            {
                IAudioEndpointVolume ep = GetEndpoint();
                if (ep == null) return false;
                float level;
                if (ep.GetMasterVolumeLevelScalar(out level) != 0) return false;
                bool m;
                ep.GetMute(out m);
                percent = (int)Math.Round(Math.Max(0f, Math.Min(1f, level)) * 100f);
                muted = m;
                return true;
            }
            catch
            {
                return false;
            }
        }

        public static bool Adjust(int delta, out int percent, out bool muted)
        {
            percent = 100;
            muted = false;
            try
            {
                IAudioEndpointVolume ep = GetEndpoint();
                if (ep == null) return false;
                float level;
                if (ep.GetMasterVolumeLevelScalar(out level) != 0) return false;
                float next = Math.Max(0f, Math.Min(1f, level + delta / 100f));
                Guid ctx = Guid.Empty;
                ep.SetMasterVolumeLevelScalar(next, ref ctx);
                if (delta > 0) ep.SetMute(false, ref ctx);
                bool m;
                ep.GetMute(out m);
                percent = (int)Math.Round(next * 100f);
                muted = m;
                return true;
            }
            catch
            {
                if (delta > 0) NativeMethods.PressMediaKey(NativeMethods.VK_VOLUME_UP);
                else if (delta < 0) NativeMethods.PressMediaKey(NativeMethods.VK_VOLUME_DOWN);
                return true;
            }
        }

        public static bool Set(int value, out int percent, out bool muted)
        {
            percent = Math.Max(0, Math.Min(100, value));
            muted = false;
            try
            {
                IAudioEndpointVolume ep = GetEndpoint();
                if (ep == null) return false;
                Guid ctx = Guid.Empty;
                ep.SetMasterVolumeLevelScalar(percent / 100f, ref ctx);
                bool m;
                ep.GetMute(out m);
                muted = m;
                return true;
            }
            catch
            {
                return false;
            }
        }

        public static bool ToggleMute(out int percent, out bool muted)
        {
            percent = 100;
            muted = false;
            try
            {
                IAudioEndpointVolume ep = GetEndpoint();
                if (ep == null) return false;
                bool m;
                ep.GetMute(out m);
                Guid ctx = Guid.Empty;
                ep.SetMute(!m, ref ctx);
                float level;
                ep.GetMasterVolumeLevelScalar(out level);
                percent = (int)Math.Round(Math.Max(0f, Math.Min(1f, level)) * 100f);
                muted = !m;
                return true;
            }
            catch
            {
                NativeMethods.PressMediaKey(NativeMethods.VK_VOLUME_MUTE);
                return true;
            }
        }
    }

    class AudioAnalyzer
    {
        private const int AUDCLNT_SHAREMODE_SHARED = 0;
        private const int AUDCLNT_STREAMFLAGS_LOOPBACK = 0x00020000;
        private const uint AUDCLNT_BUFFERFLAGS_SILENT = 0x2;
        private const int WINDOW_SIZE = 512;
        private static readonly double[] BAND_FREQS = new double[] { 48, 82, 130, 210, 340, 560, 1000, 1900 };
        private static readonly Guid KSDATAFORMAT_SUBTYPE_IEEE_FLOAT = new Guid("00000003-0000-0010-8000-00aa00389b71");
        private static readonly Guid KSDATAFORMAT_SUBTYPE_PCM = new Guid("00000001-0000-0010-8000-00aa00389b71");

        [ComImport]
        [Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")]
        private class MMDeviceEnumeratorComObject { }

        [ComImport]
        [Guid("A95664D2-9614-4F35-A746-DE8DB63617E6")]
        [InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IMMDeviceEnumerator
        {
            int EnumAudioEndpoints();
            [PreserveSig]
            int GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice ppDevice);
        }

        [ComImport]
        [Guid("D666063F-1587-4E43-81F1-B948E807363F")]
        [InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IMMDevice
        {
            [PreserveSig]
            int Activate(ref Guid iid, int dwClsCtx, IntPtr pActivationParams, [MarshalAs(UnmanagedType.IUnknown)] out object ppInterface);
        }

        [ComImport]
        [Guid("1CB9AD4C-DBFA-4c32-B178-C2F568A703B2")]
        [InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IAudioClient
        {
            [PreserveSig]
            int Initialize(int shareMode, int streamFlags, long hnsBufferDuration, long hnsPeriodicity, IntPtr pFormat, IntPtr audioSessionGuid);
            [PreserveSig]
            int GetBufferSize(out uint pNumBufferFrames);
            [PreserveSig]
            int GetStreamLatency(out long phnsLatency);
            [PreserveSig]
            int GetCurrentPadding(out uint pNumPaddingFrames);
            int IsFormatSupported();
            [PreserveSig]
            int GetMixFormat(out IntPtr ppDeviceFormat);
            int GetDevicePeriod();
            [PreserveSig]
            int Start();
            [PreserveSig]
            int Stop();
            [PreserveSig]
            int Reset();
            int SetEventHandle();
            [PreserveSig]
            int GetService(ref Guid riid, [MarshalAs(UnmanagedType.IUnknown)] out object ppv);
        }

        [ComImport]
        [Guid("C8ADBD64-E71E-48a0-A4DE-185C395CD317")]
        [InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IAudioCaptureClient
        {
            [PreserveSig]
            int GetBuffer(out IntPtr ppData, out uint pNumFramesToRead, out uint pdwFlags, out ulong pu64DevicePosition, out ulong pu64QPCPosition);
            [PreserveSig]
            int ReleaseBuffer(uint numFramesRead);
            [PreserveSig]
            int GetNextPacketSize(out uint pNumFramesInNextPacket);
        }

        private readonly object dataLock = new object();
        private readonly double[] ring = new double[WINDOW_SIZE];
        private readonly double[] hann = new double[WINDOW_SIZE];
        private int ringPos;
        private double[] bands = new double[8];
        private double bassLevel;
        private double energyLevel;
        private double bassPeak = 0.08;
        private double energyPeak = 0.08;
        private double[] bandPeaks = new double[] { 0.08, 0.08, 0.08, 0.08, 0.08, 0.08, 0.08, 0.08 };
        private volatile bool running;
        private volatile bool active;
        private Thread thread;

        public AudioAnalyzer()
        {
            for (int i = 0; i < WINDOW_SIZE; i++)
                hann[i] = 0.5 * (1.0 - Math.Cos(2.0 * Math.PI * i / (WINDOW_SIZE - 1)));
        }

        public void Start()
        {
            if (running) return;
            running = true;
            thread = new Thread(CaptureLoop);
            thread.IsBackground = true;
            thread.Start();
        }

        public void Stop()
        {
            running = false;
        }

        public string BuildJson()
        {
            double b, e;
            double[] v = new double[8];
            bool ok;
            lock (dataLock)
            {
                ok = active;
                b = bassLevel;
                e = energyLevel;
                for (int i = 0; i < 8; i++) v[i] = bands[i];
            }
            StringBuilder sb = new StringBuilder(128);
            sb.Append("{\"ok\":").Append(ok ? "true" : "false");
            sb.Append(",\"b\":").Append(b.ToString("0.000", System.Globalization.CultureInfo.InvariantCulture));
            sb.Append(",\"e\":").Append(e.ToString("0.000", System.Globalization.CultureInfo.InvariantCulture));
            sb.Append(",\"v\":[");
            for (int i = 0; i < 8; i++)
            {
                if (i > 0) sb.Append(',');
                sb.Append(v[i].ToString("0.000", System.Globalization.CultureInfo.InvariantCulture));
            }
            sb.Append("]}");
            return sb.ToString();
        }

        private void DecayToZero()
        {
            lock (dataLock)
            {
                bassLevel *= 0.78;
                energyLevel *= 0.78;
                if (bassLevel < 0.005) bassLevel = 0;
                if (energyLevel < 0.005) energyLevel = 0;
                for (int i = 0; i < 8; i++)
                {
                    bands[i] *= 0.78;
                    if (bands[i] < 0.005) bands[i] = 0;
                }
            }
        }

        private void CaptureLoop()
        {
            while (running)
            {
                IAudioClient client = null;
                IAudioCaptureClient capture = null;
                IntPtr fmtPtr = IntPtr.Zero;
                try
                {
                    IMMDeviceEnumerator enumerator = (IMMDeviceEnumerator)(new MMDeviceEnumeratorComObject());
                    IMMDevice device;
                    if (enumerator.GetDefaultAudioEndpoint(0, 1, out device) != 0 || device == null)
                    {
                        active = false;
                        Thread.Sleep(1500);
                        continue;
                    }

                    Guid iidClient = typeof(IAudioClient).GUID;
                    object clientObj;
                    if (device.Activate(ref iidClient, 23, IntPtr.Zero, out clientObj) != 0 || clientObj == null)
                    {
                        active = false;
                        Thread.Sleep(1500);
                        continue;
                    }
                    client = (IAudioClient)clientObj;

                    if (client.GetMixFormat(out fmtPtr) != 0 || fmtPtr == IntPtr.Zero)
                    {
                        active = false;
                        Thread.Sleep(1500);
                        continue;
                    }

                    ushort fmtTag = (ushort)Marshal.ReadInt16(fmtPtr, 0);
                    int channels = (ushort)Marshal.ReadInt16(fmtPtr, 2);
                    int sampleRate = Marshal.ReadInt32(fmtPtr, 4);
                    int blockAlign = (ushort)Marshal.ReadInt16(fmtPtr, 12);
                    int bitsPerSample = (ushort)Marshal.ReadInt16(fmtPtr, 14);
                    bool isFloat = (fmtTag == 3 && bitsPerSample == 32);
                    bool isPcm16 = (fmtTag == 1 && bitsPerSample == 16);
                    if (fmtTag == 0xFFFE)
                    {
                        byte[] gBytes = new byte[16];
                        Marshal.Copy(IntPtr.Add(fmtPtr, 24), gBytes, 0, 16);
                        Guid sub = new Guid(gBytes);
                        if (sub == KSDATAFORMAT_SUBTYPE_IEEE_FLOAT && bitsPerSample == 32) isFloat = true;
                        else if (sub == KSDATAFORMAT_SUBTYPE_PCM && bitsPerSample == 16) isPcm16 = true;
                    }

                    if ((!isFloat && !isPcm16) || channels < 1 || sampleRate < 8000 || blockAlign < 2)
                    {
                        active = false;
                        Thread.Sleep(2000);
                        continue;
                    }

                    if (client.Initialize(AUDCLNT_SHAREMODE_SHARED, AUDCLNT_STREAMFLAGS_LOOPBACK, 1000000, 0, fmtPtr, IntPtr.Zero) != 0)
                    {
                        active = false;
                        Thread.Sleep(1500);
                        continue;
                    }

                    Guid iidCap = typeof(IAudioCaptureClient).GUID;
                    object capObj;
                    if (client.GetService(ref iidCap, out capObj) != 0 || capObj == null)
                    {
                        active = false;
                        Thread.Sleep(1500);
                        continue;
                    }
                    capture = (IAudioCaptureClient)capObj;

                    if (client.Start() != 0)
                    {
                        active = false;
                        Thread.Sleep(1500);
                        continue;
                    }

                    active = true;
                    double[] lpBuf = new double[WINDOW_SIZE];
                    int stride = Math.Max(1, sampleRate / 12000);
                    double effRate = (double)sampleRate / stride;
                    int strideCnt = 0;
                    double lpState = 0.0;
                    double lpAlpha = 0.35;
                    long lastAnalysis = Environment.TickCount;

                    byte[] rawBuf = new byte[4096 * 8];
                    while (running)
                    {
                        uint packetSize;
                        int hr = capture.GetNextPacketSize(out packetSize);
                        if (hr != 0) break;

                        bool gotData = false;
                        while (packetSize > 0 && running)
                        {
                            IntPtr dataPtr;
                            uint frames, flags;
                            ulong devPos, qpcPos;
                            hr = capture.GetBuffer(out dataPtr, out frames, out flags, out devPos, out qpcPos);
                            if (hr != 0) break;
                            gotData = true;

                            if ((flags & AUDCLNT_BUFFERFLAGS_SILENT) != 0 || dataPtr == IntPtr.Zero)
                            {
                                for (uint f = 0; f < frames; f++)
                                {
                                    strideCnt++;
                                    if (strideCnt >= stride)
                                    {
                                        strideCnt = 0;
                                        ring[ringPos] = 0;
                                        ringPos = (ringPos + 1) % WINDOW_SIZE;
                                    }
                                }
                            }
                            else
                            {
                                int totalBytes = (int)(frames * (uint)blockAlign);
                                if (totalBytes > rawBuf.Length) rawBuf = new byte[totalBytes];
                                Marshal.Copy(dataPtr, rawBuf, 0, totalBytes);
                                for (uint f = 0; f < frames; f++)
                                {
                                    int off = (int)(f * (uint)blockAlign);
                                    double mono = 0.0;
                                    if (isFloat)
                                    {
                                        for (int c = 0; c < channels; c++)
                                            mono += BitConverter.ToSingle(rawBuf, off + c * 4);
                                    }
                                    else
                                    {
                                        for (int c = 0; c < channels; c++)
                                            mono += BitConverter.ToInt16(rawBuf, off + c * 2) / 32768.0;
                                    }
                                    mono /= channels;
                                    lpState += lpAlpha * (mono - lpState);
                                    strideCnt++;
                                    if (strideCnt >= stride)
                                    {
                                        strideCnt = 0;
                                        ring[ringPos] = lpState;
                                        ringPos = (ringPos + 1) % WINDOW_SIZE;
                                    }
                                }
                            }

                            capture.ReleaseBuffer(frames);
                            hr = capture.GetNextPacketSize(out packetSize);
                            if (hr != 0) break;
                        }

                        long nowTick = Environment.TickCount;
                        if (nowTick - lastAnalysis >= 28)
                        {
                            lastAnalysis = nowTick;
                            if (!gotData)
                            {
                                DecayToZero();
                            }
                            else
                            {
                                double rmsSum = 0.0;
                                int start = ringPos;
                                for (int i = 0; i < WINDOW_SIZE; i++)
                                {
                                    double s = ring[(start + i) % WINDOW_SIZE];
                                    rmsSum += s * s;
                                    lpBuf[i] = s * hann[i];
                                }
                                double rms = Math.Sqrt(rmsSum / WINDOW_SIZE);

                                double[] rawBands = new double[8];
                                for (int b = 0; b < 8; b++)
                                {
                                    double freq = BAND_FREQS[b];
                                    double omega = 2.0 * Math.PI * freq / effRate;
                                    double coeff = 2.0 * Math.Cos(omega);
                                    double q1 = 0.0, q2 = 0.0;
                                    for (int i = 0; i < WINDOW_SIZE; i++)
                                    {
                                        double q0 = coeff * q1 - q2 + lpBuf[i];
                                        q2 = q1;
                                        q1 = q0;
                                    }
                                    double mag = Math.Sqrt(Math.Max(0.0, q1 * q1 + q2 * q2 - q1 * q2 * coeff)) / (WINDOW_SIZE * 0.35);
                                    rawBands[b] = mag;
                                }

                                double rawBass = rawBands[0] * 0.45 + rawBands[1] * 0.38 + rawBands[2] * 0.17;
                                bassPeak = Math.Max(0.04, Math.Max(rawBass, bassPeak * 0.985));
                                energyPeak = Math.Max(0.04, Math.Max(rms, energyPeak * 0.985));
                                double normBass = Math.Min(1.0, rawBass / bassPeak);
                                double normEnergy = Math.Min(1.0, rms / energyPeak);
                                normBass = Math.Pow(normBass, 1.35);

                                lock (dataLock)
                                {
                                    bassLevel = normBass > bassLevel ? (bassLevel + (normBass - bassLevel) * 0.72) : (bassLevel * 0.78);
                                    energyLevel = normEnergy > energyLevel ? (energyLevel + (normEnergy - energyLevel) * 0.65) : (energyLevel * 0.80);
                                    for (int b = 0; b < 8; b++)
                                    {
                                        bandPeaks[b] = Math.Max(0.035, Math.Max(rawBands[b], bandPeaks[b] * 0.985));
                                        double nb = Math.Min(1.0, rawBands[b] / bandPeaks[b]);
                                        nb = Math.Pow(nb, 1.25);
                                        bands[b] = nb > bands[b] ? (bands[b] + (nb - bands[b]) * 0.70) : (bands[b] * 0.76);
                                    }
                                }
                            }
                        }

                        Thread.Sleep(16);
                    }
                }
                catch
                {
                    active = false;
                    Thread.Sleep(1500);
                }
                finally
                {
                    try { if (client != null) client.Stop(); } catch { }
                    if (fmtPtr != IntPtr.Zero) Marshal.FreeCoTaskMem(fmtPtr);
                }
            }
        }
    }

    class LyricLine
    {
        public long t { get; set; }
        public string s { get; set; }
    }

    class LyricsRecord
    {
        public string status { get; set; }
        public List<LyricLine> lines { get; set; }
    }

    class TrackState
    {
        public bool has_track;
        public string title = "";
        public string artist = "";
        public string album = "";
        public long duration_ms;
        public long progress_ms;
        public bool is_playing;
        public string source = "";
        public string track_key = "";
        public string album_key = "";
        public string cover_path = "";
        public string cover_file = "";
        public int cover_version;
        public int[] accent = new int[] { 29, 185, 84 };
        public string lyrics_status = "none";
        public long updated_unix_ms;
    }

    class BridgeService
    {
        private const int CoverSlots = 6;
        private readonly object stateLock = new object();
        private readonly object coverLock = new object();
        private readonly object lyricsLock = new object();
        private readonly int port;
        private string assetsDir;
        private readonly string lyricsCacheDir;
        private readonly string localLyricsDir;
        private readonly bool consoleMode;
        private readonly JavaScriptSerializer json;

        private TrackState current = new TrackState();
        private byte[] currentCoverBytes;
        private string lastAlbumKey = "";
        private int coverSlot;
        private int coverVersion;
        private Dictionary<string, LyricsRecord> lyricsCache = new Dictionary<string, LyricsRecord>();
        private HashSet<string> lyricsInFlight = new HashSet<string>();

        private GlobalSystemMediaTransportControlsSessionManager manager;
        private AudioAnalyzer audio = new AudioAnalyzer();
        private TcpListener listener;
        private volatile bool running = true;
        private Thread pollThread;
        private Thread httpThread;

        public event Action<string> StatusChanged;

        public BridgeService(int port, string assetsDir, string lyricsCacheDir, bool consoleMode)
        {
            this.port = port;
            this.assetsDir = assetsDir ?? "";
            this.lyricsCacheDir = lyricsCacheDir;
            this.localLyricsDir = Path.Combine(Path.GetDirectoryName(lyricsCacheDir) ?? ".", "local_lyrics");
            this.consoleMode = consoleMode;
            this.json = new JavaScriptSerializer();
            this.json.MaxJsonLength = 4 * 1024 * 1024;
            if (!string.IsNullOrEmpty(this.assetsDir))
            {
                try { Directory.CreateDirectory(this.assetsDir); } catch { }
            }
            try { Directory.CreateDirectory(this.lyricsCacheDir); } catch { }
            try { Directory.CreateDirectory(this.localLyricsDir); } catch { }
            ServicePointManager.SecurityProtocol = (SecurityProtocolType)3072 | (SecurityProtocolType)768 | (SecurityProtocolType)192;
        }

        private void Log(string msg)
        {
            if (consoleMode)
            {
                try { Console.WriteLine("[" + DateTime.Now.ToString("HH:mm:ss") + "] " + msg); } catch { }
            }
        }

        public bool SetAssetsDir(string dir)
        {
            if (string.IsNullOrEmpty(dir)) return false;
            try
            {
                string full = Path.GetFullPath(dir).TrimEnd('\\', '/');
                if (!Path.IsPathRooted(full)) return false;
                Directory.CreateDirectory(full);
                bool changed;
                lock (coverLock)
                {
                    changed = !string.Equals(this.assetsDir, full, StringComparison.OrdinalIgnoreCase);
                    this.assetsDir = full;
                }
                if (changed)
                {
                    lastAlbumKey = "";
                    lock (stateLock)
                    {
                        current.cover_path = "";
                        current.cover_file = "";
                    }
                    Log("Assets dir updated: " + full);
                }
                return true;
            }
            catch (Exception ex)
            {
                Log("SetAssetsDir error: " + ex.Message);
                return false;
            }
        }

        private string GetAssetsDir()
        {
            lock (coverLock) { return this.assetsDir; }
        }

        public void Start()
        {
            listener = new TcpListener(IPAddress.Loopback, port);
            listener.Start();
            Log("Listening on http://127.0.0.1:" + port);

            audio.Start();

            pollThread = new Thread(PollLoop);
            pollThread.IsBackground = true;
            pollThread.Start();

            httpThread = new Thread(AcceptLoop);
            httpThread.IsBackground = true;
            httpThread.Start();
        }

        public void Stop()
        {
            running = false;
            audio.Stop();
            try { if (listener != null) listener.Stop(); } catch { }
        }

        public string GetSummaryText()
        {
            lock (stateLock)
            {
                if (!current.has_track || string.IsNullOrEmpty(current.title))
                    return "Dynamic Island: idle";
                string s = (string.IsNullOrEmpty(current.artist) ? "" : current.artist + " - ") + current.title;
                if (s.Length > 60) s = s.Substring(0, 57) + "...";
                return s;
            }
        }

        private static T AwaitOp<T>(IAsyncOperation<T> op)
        {
            if (op.Status == AsyncStatus.Completed)
                return op.GetResults();
            using (ManualResetEventSlim ev = new ManualResetEventSlim(false))
            {
                op.Completed = delegate { ev.Set(); };
                if (op.Status == AsyncStatus.Started)
                    ev.Wait(5000);
            }
            if (op.Status == AsyncStatus.Error)
                throw op.ErrorCode ?? new Exception("WinRT async operation failed");
            if (op.Status != AsyncStatus.Completed)
                throw new TimeoutException("WinRT async operation timed out");
            return op.GetResults();
        }

        private static string ComputeHash(string input)
        {
            using (SHA1 sha = SHA1.Create())
            {
                byte[] hash = sha.ComputeHash(Encoding.UTF8.GetBytes(input ?? ""));
                StringBuilder sb = new StringBuilder(16);
                for (int i = 0; i < 8; i++)
                    sb.Append(hash[i].ToString("x2"));
                return sb.ToString();
            }
        }

        private static string FormatSource(string raw)
        {
            if (string.IsNullOrEmpty(raw)) return "";
            string s = raw;
            int bang = s.IndexOf('!');
            if (bang > 0) s = s.Substring(0, bang);
            int slash = Math.Max(s.LastIndexOf('\\'), s.LastIndexOf('/'));
            if (slash >= 0 && slash + 1 < s.Length) s = s.Substring(slash + 1);
            if (s.EndsWith(".exe", StringComparison.OrdinalIgnoreCase))
                s = s.Substring(0, s.Length - 4);
            if (s.Length > 28) s = s.Substring(0, 28);
            return s;
        }

        private static string CleanTrackText(string input)
        {
            if (string.IsNullOrEmpty(input)) return "";
            string s = input;
            s = Regex.Replace(s, @"\s*\((?:feat|ft|prod)\.?\s*[^\)]*\)", "", RegexOptions.IgnoreCase);
            s = Regex.Replace(s, @"\s*\[(?:feat|ft|prod)\.?\s*[^\]]*\]", "", RegexOptions.IgnoreCase);
            s = Regex.Replace(s, @"\s*\(with\s+[^\)]*\)", "", RegexOptions.IgnoreCase);
            s = Regex.Replace(s, @"\s*\([^\)]*(?:remaster|official|lyric|live|slowed|sped\s*up|speed\s*up|reverb|8d|audio|video|explicit|bonus|remix)[^\)]*\)", "", RegexOptions.IgnoreCase);
            s = Regex.Replace(s, @"\s*\[[^\]]*(?:remaster|official|lyric|live|slowed|sped\s*up|speed\s*up|reverb|8d|audio|video|explicit|bonus|remix)[^\]]*\]", "", RegexOptions.IgnoreCase);
            s = Regex.Replace(s, @"\s*-\s*(?:remaster|single|radio\s*edit|slowed|sped\s*up|reverb).*$", "", RegexOptions.IgnoreCase);
            s = Regex.Replace(s, @"\s+", " ");
            return s.Trim();
        }

        private static string NormalizeForMatch(string input)
        {
            if (string.IsNullOrEmpty(input)) return "";
            string s = input.ToLowerInvariant().Replace('ё', 'е');
            s = Regex.Replace(s, @"[^\p{L}\p{Nd}\s]+", " ");
            s = Regex.Replace(s, @"\s+", " ");
            return s.Trim();
        }

        private static string PrimaryArtist(string artist)
        {
            if (string.IsNullOrEmpty(artist)) return "";
            string[] parts = Regex.Split(artist, @"\s*(?:,|;|/|&|\bx\b|\bfeat\.?\b|\bft\.?\b)\s*", RegexOptions.IgnoreCase);
            if (parts.Length > 0 && !string.IsNullOrEmpty(parts[0].Trim()))
                return parts[0].Trim();
            return artist.Trim();
        }

        private static string SanitizeFileName(string input)
        {
            if (string.IsNullOrEmpty(input)) return "";
            string s = input;
            foreach (char ch in Path.GetInvalidFileNameChars())
                s = s.Replace(ch, '_');
            return s.Trim();
        }

        private static double TokenSimilarity(string a, string b)
        {
            string na = NormalizeForMatch(a);
            string nb = NormalizeForMatch(b);
            if (na.Length == 0 || nb.Length == 0) return 0.0;
            if (na == nb) return 1.0;
            if (na.Contains(nb) || nb.Contains(na)) return 0.86;
            string[] ta = na.Split(new char[] { ' ' }, StringSplitOptions.RemoveEmptyEntries);
            string[] tb = nb.Split(new char[] { ' ' }, StringSplitOptions.RemoveEmptyEntries);
            HashSet<string> setA = new HashSet<string>(ta);
            HashSet<string> setB = new HashSet<string>(tb);
            int hits = 0;
            foreach (string tok in setA)
            {
                if (setB.Contains(tok)) hits++;
            }
            if (hits == 0) return 0.0;
            return (2.0 * hits) / (setA.Count + setB.Count);
        }

        private static void SplitArtistTitle(string rawArtist, string rawTitle, out string artist, out string title)
        {
            artist = (rawArtist ?? "").Trim();
            title = (rawTitle ?? "").Trim();
            bool genericArtist = string.IsNullOrEmpty(artist)
                || string.Equals(artist, "YouTube", StringComparison.OrdinalIgnoreCase)
                || string.Equals(artist, "SoundCloud", StringComparison.OrdinalIgnoreCase)
                || string.Equals(artist, "Chrome", StringComparison.OrdinalIgnoreCase)
                || string.Equals(artist, "Spotify", StringComparison.OrdinalIgnoreCase);
            if (genericArtist)
            {
                Match m = Regex.Match(title, @"^(.+?)\s*[-–—]\s*(.+)$");
                if (m.Success)
                {
                    artist = m.Groups[1].Value.Trim();
                    title = m.Groups[2].Value.Trim();
                }
            }
        }

        private void EnsureManager()
        {
            if (manager == null)
            {
                manager = AwaitOp(GlobalSystemMediaTransportControlsSessionManager.RequestAsync());
                Log("GSMTC manager ready");
            }
        }

        private void PollLoop()
        {
            while (running)
            {
                try
                {
                    PollOnce();
                }
                catch (Exception ex)
                {
                    Log("Poll error: " + ex.Message);
                    manager = null;
                }
                Thread.Sleep(350);
            }
        }

        private void PollOnce()
        {
            EnsureManager();
            GlobalSystemMediaTransportControlsSession session = manager.GetCurrentSession();
            if (session == null)
            {
                string prevTitle;
                lock (stateLock)
                {
                    prevTitle = current.title;
                    current.has_track = false;
                    current.is_playing = false;
                    current.title = "";
                    current.artist = "";
                    current.album = "";
                    current.source = "";
                    current.track_key = "";
                    current.album_key = "";
                    current.lyrics_status = "none";
                    current.updated_unix_ms = UtcNowMs();
                }
                if (!string.IsNullOrEmpty(prevTitle)) RaiseStatus();
                return;
            }

            GlobalSystemMediaTransportControlsSessionMediaProperties props = null;
            try { props = AwaitOp(session.TryGetMediaPropertiesAsync()); } catch { }
            if (props == null) return;

            string title = (props.Title ?? "").Trim();
            string artist = (props.Artist ?? "").Trim();
            string album = (props.AlbumTitle ?? "").Trim();

            if (string.IsNullOrEmpty(title) && string.IsNullOrEmpty(artist))
            {
                lock (stateLock)
                {
                    current.has_track = false;
                    current.is_playing = false;
                    current.updated_unix_ms = UtcNowMs();
                }
                return;
            }

            GlobalSystemMediaTransportControlsSessionPlaybackInfo info = session.GetPlaybackInfo();
            bool isPlaying = info != null && info.PlaybackStatus == GlobalSystemMediaTransportControlsSessionPlaybackStatus.Playing;

            GlobalSystemMediaTransportControlsSessionTimelineProperties tl = session.GetTimelineProperties();
            long durationMs = 0;
            long progressMs = 0;
            if (tl != null)
            {
                durationMs = (long)Math.Max(0, (tl.EndTime - tl.StartTime).TotalMilliseconds);
                double posMs = (tl.Position - tl.StartTime).TotalMilliseconds;
                if (isPlaying && tl.LastUpdatedTime.Year > 2000)
                {
                    double extra = (DateTimeOffset.UtcNow - tl.LastUpdatedTime).TotalMilliseconds;
                    if (extra > 0 && extra < 30000)
                        posMs += extra;
                }
                if (posMs < 0) posMs = 0;
                if (durationMs > 0 && posMs > durationMs) posMs = durationMs;
                progressMs = (long)posMs;
            }

            string source = FormatSource(session.SourceAppUserModelId);
            string trackKey = ComputeHash(artist + "|" + title + "|" + (durationMs / 1000).ToString());
            string albumKey = ComputeHash(artist + "|" + (string.IsNullOrEmpty(album) ? title : album));

            bool trackChanged = false;
            bool albumChanged = albumKey != lastAlbumKey;

            string lyricsStatus;
            lock (lyricsLock)
            {
                LyricsRecord rec;
                if (lyricsCache.TryGetValue(trackKey, out rec))
                    lyricsStatus = rec.status;
                else if (lyricsInFlight.Contains(trackKey))
                    lyricsStatus = "loading";
                else
                    lyricsStatus = "loading";
            }

            lock (stateLock)
            {
                if (current.track_key != trackKey || current.title != title)
                {
                    trackChanged = true;
                    Log("Track: " + artist + " - " + title + " [" + source + "]");
                }
                current.has_track = true;
                current.title = title;
                current.artist = artist;
                current.album = album;
                current.duration_ms = durationMs;
                current.progress_ms = progressMs;
                current.is_playing = isPlaying;
                current.source = source;
                current.track_key = trackKey;
                current.album_key = albumKey;
                current.lyrics_status = lyricsStatus;
                current.updated_unix_ms = UtcNowMs();
            }

            if (albumChanged || trackChanged)
            {
                if (props.Thumbnail != null && (albumChanged || string.IsNullOrEmpty(current.cover_path)))
                {
                    string targetAssets = GetAssetsDir();
                    if (!string.IsNullOrEmpty(targetAssets))
                    {
                        lastAlbumKey = albumKey;
                        UpdateCover(props.Thumbnail, albumKey, targetAssets);
                    }
                }
                else if (props.Thumbnail == null && albumChanged)
                {
                    lastAlbumKey = albumKey;
                    lock (coverLock) { currentCoverBytes = null; }
                    lock (stateLock)
                    {
                        current.cover_path = "";
                        current.cover_file = "";
                        current.accent = new int[] { 29, 185, 84 };
                    }
                }
            }

            if (trackChanged)
            {
                EnsureLyricsAsync(trackKey, artist, title, album, durationMs);
                RaiseStatus();
            }
        }

        private void RaiseStatus()
        {
            Action<string> h = StatusChanged;
            if (h != null) h(GetSummaryText());
        }

        private void UpdateCover(IRandomAccessStreamReference thumbRef, string albumKey, string targetAssetsDir)
        {
            try
            {
                using (IRandomAccessStreamWithContentType stream = AwaitOp(thumbRef.OpenReadAsync()))
                {
                    if (stream == null || stream.Size == 0 || stream.Size > 8 * 1024 * 1024)
                        return;
                    byte[] raw = new byte[stream.Size];
                    using (DataReader reader = new DataReader(stream))
                    {
                        AwaitOp(reader.LoadAsync((uint)raw.Length));
                        reader.ReadBytes(raw);
                    }

                    using (MemoryStream ms = new MemoryStream(raw))
                    using (Image src = Image.FromStream(ms))
                    using (Bitmap resized = new Bitmap(160, 160, PixelFormat.Format32bppArgb))
                    {
                        using (Graphics g = Graphics.FromImage(resized))
                        {
                            g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                            g.SmoothingMode = SmoothingMode.HighQuality;
                            g.Clear(Color.Transparent);
                            int side = Math.Min(src.Width, src.Height);
                            int sx = (src.Width - side) / 2;
                            int sy = (src.Height - side) / 2;
                            g.DrawImage(src, new Rectangle(0, 0, 160, 160), new Rectangle(sx, sy, side, side), GraphicsUnit.Pixel);
                        }

                        int[] accent = ExtractDominantAccent(resized);

                        byte[] pngBytes;
                        using (MemoryStream outMs = new MemoryStream())
                        {
                            resized.Save(outMs, ImageFormat.Png);
                            pngBytes = outMs.ToArray();
                        }

                        coverSlot = (coverSlot % CoverSlots) + 1;
                        coverVersion++;
                        string shortKey = albumKey.Length > 8 ? albumKey.Substring(0, 8) : albumKey;
                        string fileName = "di_cover_" + coverSlot + "_" + shortKey + ".png";
                        try
                        {
                            string[] stale = Directory.GetFiles(targetAssetsDir, "di_cover_" + coverSlot + "_*.png");
                            foreach (string oldFile in stale)
                            {
                                if (!string.Equals(Path.GetFileName(oldFile), fileName, StringComparison.OrdinalIgnoreCase))
                                {
                                    try { File.Delete(oldFile); } catch { }
                                }
                            }
                        }
                        catch { }
                        string targetPath = Path.Combine(targetAssetsDir, fileName);
                        string tmpPath = targetPath + ".tmp";
                        File.WriteAllBytes(tmpPath, pngBytes);
                        if (File.Exists(targetPath)) File.Delete(targetPath);
                        File.Move(tmpPath, targetPath);

                        lock (coverLock)
                        {
                            currentCoverBytes = pngBytes;
                        }
                        lock (stateLock)
                        {
                            if (current.album_key == albumKey)
                            {
                                current.cover_path = targetPath;
                                current.cover_file = fileName;
                                current.cover_version = coverVersion;
                                current.accent = accent;
                            }
                        }
                        Log("Cover saved: " + targetPath + " accent=" + accent[0] + "," + accent[1] + "," + accent[2]);
                    }
                }
            }
            catch (Exception ex)
            {
                Log("Cover error: " + ex.Message);
            }
        }

        private static int[] ExtractDominantAccent(Bitmap bmp)
        {
            double[] binW = new double[24];
            double[] binR = new double[24];
            double[] binG = new double[24];
            double[] binB = new double[24];
            double allR = 0, allG = 0, allB = 0;
            int count = 0;

            using (Bitmap small = new Bitmap(32, 32, PixelFormat.Format32bppArgb))
            {
                using (Graphics g = Graphics.FromImage(small))
                {
                    g.InterpolationMode = InterpolationMode.Bilinear;
                    g.DrawImage(bmp, 0, 0, 32, 32);
                }

                for (int y = 0; y < 32; y++)
                {
                    for (int x = 0; x < 32; x++)
                    {
                        Color c = small.GetPixel(x, y);
                        if (c.A < 128) continue;
                        double r = c.R, gr = c.G, b = c.B;
                        allR += r; allG += gr; allB += b;
                        count++;

                        double max = Math.Max(r, Math.Max(gr, b));
                        double min = Math.Min(r, Math.Min(gr, b));
                        double delta = max - min;
                        double val = max / 255.0;
                        double sat = max > 0 ? delta / max : 0.0;

                        if (sat >= 0.22 && val >= 0.16 && val <= 0.96)
                        {
                            double hue;
                            if (max == r) hue = ((gr - b) / delta) % 6.0;
                            else if (max == gr) hue = (b - r) / delta + 2.0;
                            else hue = (r - gr) / delta + 4.0;
                            if (hue < 0) hue += 6.0;

                            int idx = (int)(hue * 4.0);
                            if (idx < 0) idx = 0;
                            if (idx > 23) idx = 23;
                            double w = sat * sat * (0.4 + 0.6 * (1.0 - Math.Abs(val - 0.62)));
                            binW[idx] += w;
                            binR[idx] += r * w;
                            binG[idx] += gr * w;
                            binB[idx] += b * w;
                        }
                    }
                }
            }

            int bestIdx = -1;
            double bestW = 0.0;
            for (int i = 0; i < 24; i++)
            {
                if (binW[i] > bestW)
                {
                    bestW = binW[i];
                    bestIdx = i;
                }
            }

            double outR, outG, outB;
            if (bestIdx >= 0 && bestW >= 0.8)
            {
                outR = binR[bestIdx] / bestW;
                outG = binG[bestIdx] / bestW;
                outB = binB[bestIdx] / bestW;
            }
            else if (count > 0)
            {
                outR = allR / count;
                outG = allG / count;
                outB = allB / count;
            }
            else
            {
                return new int[] { 29, 185, 84 };
            }

            double lum = 0.2126 * outR + 0.7152 * outG + 0.0722 * outB;
            if (lum < 95.0)
            {
                double boost = 118.0 / Math.Max(lum, 24.0);
                outR *= boost;
                outG *= boost;
                outB *= boost;
            }
            double mx = Math.Max(outR, Math.Max(outG, outB));
            double mn = Math.Min(outR, Math.Min(outG, outB));
            if (mx - mn < 24.0)
            {
                outR = Math.Max(outR, 150.0);
                outG = Math.Max(outG, 150.0);
                outB = Math.Max(outB, 168.0);
            }

            return new int[]
            {
                ClampByte(outR),
                ClampByte(outG),
                ClampByte(outB)
            };
        }

        private static int ClampByte(double v)
        {
            int n = (int)Math.Round(v);
            if (n < 0) return 0;
            if (n > 255) return 255;
            return n;
        }

        private LyricsRecord TryLoadLocalLyrics(string artist, string title, long durationMs)
        {
            try
            {
                if (!Directory.Exists(localLyricsDir)) return null;
                string cleanA = CleanTrackText(artist);
                string cleanT = CleanTrackText(title);
                string primA = PrimaryArtist(cleanA);
                string[] candidates = new string[]
                {
                    SanitizeFileName(artist + " - " + title) + ".lrc",
                    SanitizeFileName(cleanA + " - " + cleanT) + ".lrc",
                    SanitizeFileName(primA + " - " + cleanT) + ".lrc",
                    SanitizeFileName(title) + ".lrc",
                    SanitizeFileName(cleanT) + ".lrc"
                };
                foreach (string name in candidates)
                {
                    if (string.IsNullOrEmpty(name) || name == ".lrc" || name == " - .lrc") continue;
                    string path = Path.Combine(localLyricsDir, name);
                    if (File.Exists(path))
                    {
                        string content = File.ReadAllText(path, Encoding.UTF8);
                        List<LyricLine> synced = ParseLrc(content);
                        if (synced.Count > 0)
                            return new LyricsRecord { status = "synced", lines = synced };
                        List<LyricLine> plain = ParsePlain(content, durationMs);
                        if (plain.Count > 0)
                            return new LyricsRecord { status = "plain", lines = plain };
                    }
                }
            }
            catch { }
            return null;
        }

        private void EnsureLyricsAsync(string trackKey, string artist, string title, string album, long durationMs, bool forceRefresh)
        {
            lock (lyricsLock)
            {
                if (!forceRefresh && (lyricsCache.ContainsKey(trackKey) || lyricsInFlight.Contains(trackKey)))
                    return;

                if (forceRefresh)
                {
                    lyricsCache.Remove(trackKey);
                    string oldDisk = Path.Combine(lyricsCacheDir, trackKey + ".json");
                    if (File.Exists(oldDisk))
                    {
                        try { File.Delete(oldDisk); } catch { }
                    }
                    if (lyricsInFlight.Contains(trackKey)) return;
                }
                else
                {
                    string diskPath = Path.Combine(lyricsCacheDir, trackKey + ".json");
                    if (File.Exists(diskPath))
                    {
                        try
                        {
                            string cachedJson = File.ReadAllText(diskPath, Encoding.UTF8);
                            LyricsRecord cached = json.Deserialize<LyricsRecord>(cachedJson);
                            if (cached != null && cached.lines != null)
                            {
                                lyricsCache[trackKey] = cached;
                                UpdateTrackLyricsStatus(trackKey, cached.status);
                                return;
                            }
                        }
                        catch { }
                    }
                }

                lyricsInFlight.Add(trackKey);
            }
            UpdateTrackLyricsStatus(trackKey, "loading");

            Task.Run(delegate
            {
                string effArtist, effTitle;
                SplitArtistTitle(artist, title, out effArtist, out effTitle);
                LyricsRecord rec = TryLoadLocalLyrics(effArtist, effTitle, durationMs);
                string provider = rec != null ? "local" : "none";

                if (rec == null)
                {
                    LyricsRecord lrcRec = FetchLyricsFromLrcLib(effArtist, effTitle, album, durationMs);
                    if (lrcRec != null && lrcRec.status == "synced")
                    {
                        rec = lrcRec;
                        provider = "lrclib";
                    }
                    else
                    {
                        LyricsRecord neRec = FetchLyricsFromNetEase(effArtist, effTitle, durationMs);
                        if (neRec != null && neRec.status == "synced")
                        {
                            rec = neRec;
                            provider = "netease";
                        }
                        else if (lrcRec != null && lrcRec.status != "none")
                        {
                            rec = lrcRec;
                            provider = "lrclib";
                        }
                        else if (neRec != null && neRec.status != "none")
                        {
                            rec = neRec;
                            provider = "netease";
                        }
                    }
                }

                if (rec == null)
                    rec = new LyricsRecord { status = "none", lines = new List<LyricLine>() };

                lock (lyricsLock)
                {
                    lyricsInFlight.Remove(trackKey);
                    lyricsCache[trackKey] = rec;
                }
                UpdateTrackLyricsStatus(trackKey, rec.status);
                if (rec.status != "none" && provider != "local")
                {
                    try
                    {
                        string diskPath = Path.Combine(lyricsCacheDir, trackKey + ".json");
                        File.WriteAllText(diskPath, json.Serialize(rec), Encoding.UTF8);
                    }
                    catch { }
                }
                Log("Lyrics [" + provider + "/" + rec.status + ", " + rec.lines.Count + " lines] for " + effArtist + " - " + effTitle);
            });
        }

        private void EnsureLyricsAsync(string trackKey, string artist, string title, string album, long durationMs)
        {
            EnsureLyricsAsync(trackKey, artist, title, album, durationMs, false);
        }

        private void UpdateTrackLyricsStatus(string trackKey, string status)
        {
            lock (stateLock)
            {
                if (current.track_key == trackKey)
                    current.lyrics_status = status;
            }
        }

        private LyricsRecord FetchLyricsFromLrcLib(string artist, string title, string album, long durationMs)
        {
            int durSec = (int)Math.Round(durationMs / 1000.0);
            string cleanA = CleanTrackText(artist);
            string cleanT = CleanTrackText(title);
            string primA = PrimaryArtist(cleanA);

            try
            {
                string getUrl = "https://lrclib.net/api/get?artist_name=" + Uri.EscapeDataString(artist ?? "")
                    + "&track_name=" + Uri.EscapeDataString(title ?? "")
                    + "&album_name=" + Uri.EscapeDataString(album ?? "")
                    + "&duration=" + durSec;
                string body = HttpGetText(getUrl, null);
                if (!string.IsNullOrEmpty(body))
                {
                    Dictionary<string, object> obj = json.Deserialize<Dictionary<string, object>>(body);
                    LyricsRecord rec = RecordFromMap(obj, durationMs);
                    if (rec != null && rec.status == "synced") return rec;
                }
            }
            catch { }

            List<string> queries = new List<string>();
            string q1 = ((artist ?? "") + " " + (title ?? "")).Trim();
            string q2 = (primA + " " + cleanT).Trim();
            string q3 = cleanT;
            if (!string.IsNullOrEmpty(q1)) queries.Add(q1);
            if (!string.IsNullOrEmpty(q2) && !queries.Contains(q2)) queries.Add(q2);
            if (!string.IsNullOrEmpty(q3) && !queries.Contains(q3)) queries.Add(q3);

            LyricsRecord bestPlain = null;
            foreach (string q in queries)
            {
                LyricsRecord found = SearchLrcLib(q, artist, title, durSec, durationMs);
                if (found != null)
                {
                    if (found.status == "synced") return found;
                    if (bestPlain == null) bestPlain = found;
                }
            }
            return bestPlain ?? new LyricsRecord { status = "none", lines = new List<LyricLine>() };
        }

        private LyricsRecord SearchLrcLib(string query, string targetArtist, string targetTitle, int targetDurSec, long durationMs)
        {
            if (string.IsNullOrEmpty(query)) return null;
            try
            {
                string url = "https://lrclib.net/api/search?q=" + Uri.EscapeDataString(query);
                string body = HttpGetText(url, null);
                if (string.IsNullOrEmpty(body)) return null;
                object parsed = json.DeserializeObject(body);
                object[] items = parsed as object[];
                if (items == null || items.Length == 0) return null;

                Dictionary<string, object> bestSynced = null;
                double bestSyncedScore = 26.0;
                Dictionary<string, object> bestPlain = null;
                double bestPlainScore = 26.0;
                string primArtist = PrimaryArtist(targetArtist);
                string cleanTitle = CleanTrackText(targetTitle);

                foreach (object itemObj in items)
                {
                    Dictionary<string, object> map = itemObj as Dictionary<string, object>;
                    if (map == null) continue;
                    double dur = targetDurSec;
                    object durVal;
                    if (map.TryGetValue("duration", out durVal) && durVal != null)
                        dur = Convert.ToDouble(durVal);
                    double diff = targetDurSec > 0 ? Math.Abs(dur - targetDurSec) : 0.0;
                    if (targetDurSec > 0 && diff > 18.0) continue;

                    string rTitle = GetString(map, "trackName") ?? "";
                    string rArtist = GetString(map, "artistName") ?? "";
                    double tSim = Math.Max(TokenSimilarity(rTitle, targetTitle), TokenSimilarity(rTitle, cleanTitle));
                    double aSim = string.IsNullOrEmpty(targetArtist) ? 0.5 : Math.Max(TokenSimilarity(rArtist, targetArtist), TokenSimilarity(PrimaryArtist(rArtist), primArtist));
                    if (tSim < 0.35) continue;
                    if (!string.IsNullOrEmpty(targetArtist) && aSim < 0.2 && tSim < 0.85) continue;

                    double score = tSim * 52.0 + aSim * 36.0 - Math.Min(25.0, diff * 1.4);
                    string synced = GetString(map, "syncedLyrics");
                    string plain = GetString(map, "plainLyrics");
                    if (!string.IsNullOrEmpty(synced) && score > bestSyncedScore)
                    {
                        bestSynced = map;
                        bestSyncedScore = score;
                    }
                    else if (!string.IsNullOrEmpty(plain) && score > bestPlainScore)
                    {
                        bestPlain = map;
                        bestPlainScore = score;
                    }
                }

                if (bestSynced != null) return RecordFromMap(bestSynced, durationMs);
                if (bestPlain != null) return RecordFromMap(bestPlain, durationMs);
            }
            catch { }
            return null;
        }

        private LyricsRecord FetchLyricsFromNetEase(string artist, string title, long durationMs)
        {
            try
            {
                string cleanA = PrimaryArtist(CleanTrackText(artist));
                string cleanT = CleanTrackText(title);
                string query = (cleanA + " " + cleanT).Trim();
                if (string.IsNullOrEmpty(query)) return null;

                string searchUrl = "https://music.163.com/api/search/get/web?s=" + Uri.EscapeDataString(query) + "&type=1&limit=8";
                string sBody = HttpGetText(searchUrl, "https://music.163.com/");
                if (string.IsNullOrEmpty(sBody)) return null;

                Dictionary<string, object> root = json.Deserialize<Dictionary<string, object>>(sBody);
                object resultObj;
                if (root == null || !root.TryGetValue("result", out resultObj)) return null;
                Dictionary<string, object> resultMap = resultObj as Dictionary<string, object>;
                object songsObj;
                if (resultMap == null || !resultMap.TryGetValue("songs", out songsObj)) return null;
                object[] songs = songsObj as object[];
                if (songs == null || songs.Length == 0) return null;

                long bestId = -1;
                double bestScore = 30.0;
                double targetSec = durationMs / 1000.0;

                foreach (object sObj in songs)
                {
                    Dictionary<string, object> sMap = sObj as Dictionary<string, object>;
                    if (sMap == null) continue;
                    object idVal;
                    if (!sMap.TryGetValue("id", out idVal) || idVal == null) continue;
                    long id = Convert.ToInt64(idVal);

                    string sName = GetString(sMap, "name") ?? "";
                    string sArtist = "";
                    object artistsObj;
                    if (sMap.TryGetValue("artists", out artistsObj))
                    {
                        object[] aArr = artistsObj as object[];
                        if (aArr != null && aArr.Length > 0)
                        {
                            Dictionary<string, object> a0 = aArr[0] as Dictionary<string, object>;
                            sArtist = GetString(a0, "name") ?? "";
                        }
                    }
                    double sDurSec = targetSec;
                    object dVal;
                    if (sMap.TryGetValue("duration", out dVal) && dVal != null)
                        sDurSec = Convert.ToDouble(dVal) / 1000.0;
                    double diff = targetSec > 0 ? Math.Abs(sDurSec - targetSec) : 0.0;
                    if (targetSec > 0 && diff > 15.0) continue;

                    double tSim = Math.Max(TokenSimilarity(sName, title), TokenSimilarity(sName, cleanT));
                    double aSim = string.IsNullOrEmpty(artist) ? 0.5 : Math.Max(TokenSimilarity(sArtist, artist), TokenSimilarity(sArtist, cleanA));
                    if (tSim < 0.4) continue;
                    if (!string.IsNullOrEmpty(artist) && aSim < 0.2 && tSim < 0.85) continue;

                    double score = tSim * 52.0 + aSim * 36.0 - Math.Min(25.0, diff * 1.5);
                    if (score > bestScore)
                    {
                        bestScore = score;
                        bestId = id;
                    }
                }

                if (bestId <= 0) return null;

                string lyrUrl = "https://music.163.com/api/song/lyric?id=" + bestId + "&lv=1&tv=-1";
                string lBody = HttpGetText(lyrUrl, "https://music.163.com/");
                if (string.IsNullOrEmpty(lBody)) return null;

                Dictionary<string, object> lRoot = json.Deserialize<Dictionary<string, object>>(lBody);
                if (lRoot == null) return null;
                object lrcObj;
                if (!lRoot.TryGetValue("lrc", out lrcObj)) return null;
                Dictionary<string, object> lrcMap = lrcObj as Dictionary<string, object>;
                string lrcText = GetString(lrcMap, "lyric");
                if (string.IsNullOrEmpty(lrcText)) return null;

                string combined = lrcText;
                object tObj;
                if (lRoot.TryGetValue("tlyric", out tObj))
                {
                    Dictionary<string, object> tMap = tObj as Dictionary<string, object>;
                    string tText = GetString(tMap, "lyric");
                    if (!string.IsNullOrEmpty(tText))
                        combined = lrcText + "\n" + tText;
                }

                List<LyricLine> lines = ParseLrc(combined);
                if (lines.Count > 0)
                    return new LyricsRecord { status = "synced", lines = lines };
                List<LyricLine> plain = ParsePlain(lrcText, durationMs);
                if (plain.Count > 0)
                    return new LyricsRecord { status = "plain", lines = plain };
            }
            catch { }
            return null;
        }

        private static string GetString(Dictionary<string, object> map, string key)
        {
            object val;
            if (map != null && map.TryGetValue(key, out val) && val is string)
                return (string)val;
            return null;
        }

        private static LyricsRecord RecordFromMap(Dictionary<string, object> map, long durationMs)
        {
            if (map == null) return null;
            string synced = GetString(map, "syncedLyrics");
            if (!string.IsNullOrEmpty(synced))
            {
                List<LyricLine> lines = ParseLrc(synced);
                if (lines.Count > 0)
                    return new LyricsRecord { status = "synced", lines = lines };
            }
            string plain = GetString(map, "plainLyrics");
            if (!string.IsNullOrEmpty(plain))
            {
                List<LyricLine> lines = ParsePlain(plain, durationMs);
                if (lines.Count > 0)
                    return new LyricsRecord { status = "plain", lines = lines };
            }
            return null;
        }

        private static List<LyricLine> ParseLrc(string lrc)
        {
            List<LyricLine> rawList = new List<LyricLine>();
            Regex rx = new Regex(@"^\[(\d+):(\d+)(?:\.(\d+))?\](.*)$");
            string[] rows = lrc.Split(new char[] { '\r', '\n' }, StringSplitOptions.RemoveEmptyEntries);
            foreach (string raw in rows)
            {
                List<long> stamps = new List<long>();
                string rest = raw.Trim();
                while (true)
                {
                    Match m = rx.Match(rest);
                    if (!m.Success) break;
                    long mm = long.Parse(m.Groups[1].Value);
                    long ss = long.Parse(m.Groups[2].Value);
                    long ms = mm * 60000 + ss * 1000;
                    string frac = m.Groups[3].Value;
                    if (!string.IsNullOrEmpty(frac))
                    {
                        if (frac.Length == 1) ms += long.Parse(frac) * 100;
                        else if (frac.Length == 2) ms += long.Parse(frac) * 10;
                        else ms += long.Parse(frac.Substring(0, 3));
                    }
                    stamps.Add(ms);
                    rest = m.Groups[4].Value;
                }
                string text = rest.Trim();
                foreach (long st in stamps)
                    rawList.Add(new LyricLine { t = st, s = text });
            }
            rawList.Sort(delegate(LyricLine a, LyricLine b) { return a.t.CompareTo(b.t); });

            List<LyricLine> merged = new List<LyricLine>();
            foreach (LyricLine item in rawList)
            {
                if (merged.Count > 0 && Math.Abs(item.t - merged[merged.Count - 1].t) <= 45)
                {
                    LyricLine prev = merged[merged.Count - 1];
                    if (string.IsNullOrEmpty(prev.s))
                        prev.s = item.s;
                    else if (!string.IsNullOrEmpty(item.s) && !string.Equals(prev.s, item.s, StringComparison.OrdinalIgnoreCase) && !prev.s.Contains("\n"))
                        prev.s = prev.s + "\n" + item.s;
                }
                else
                {
                    merged.Add(item);
                }
            }
            return merged;
        }

        private static List<LyricLine> ParsePlain(string plain, long durationMs)
        {
            List<string> rawLines = new List<string>();
            foreach (string row in plain.Split(new char[] { '\r', '\n' }, StringSplitOptions.RemoveEmptyEntries))
            {
                string t = row.Trim();
                if (t.Length > 0) rawLines.Add(t);
            }
            List<LyricLine> list = new List<LyricLine>();
            if (rawLines.Count == 0) return list;
            double dur = Math.Max(10000.0, durationMs > 0 ? durationMs : 180000.0);
            double step = dur / (rawLines.Count + 1);
            for (int i = 0; i < rawLines.Count; i++)
                list.Add(new LyricLine { t = (long)((i + 1) * step), s = rawLines[i] });
            return list;
        }

        private static string HttpGetText(string url, string referer)
        {
            HttpWebRequest req = (HttpWebRequest)WebRequest.Create(url);
            req.Method = "GET";
            req.UserAgent = "DynamicIslandBridge/1.0 (https://github.com/hanagumori-Sakura/scripts)";
            if (!string.IsNullOrEmpty(referer)) req.Referer = referer;
            req.Timeout = 6000;
            req.ReadWriteTimeout = 6000;
            using (HttpWebResponse resp = (HttpWebResponse)req.GetResponse())
            using (Stream st = resp.GetResponseStream())
            using (StreamReader sr = new StreamReader(st, Encoding.UTF8))
            {
                return sr.ReadToEnd();
            }
        }

        private bool HandleControl(string action, long positionMs)
        {
            try
            {
                EnsureManager();
                GlobalSystemMediaTransportControlsSession session = manager.GetCurrentSession();
                bool ok = false;
                if (session != null)
                {
                    if (action == "toggle") ok = AwaitOp(session.TryTogglePlayPauseAsync());
                    else if (action == "play") ok = AwaitOp(session.TryPlayAsync());
                    else if (action == "pause") ok = AwaitOp(session.TryPauseAsync());
                    else if (action == "next") ok = AwaitOp(session.TrySkipNextAsync());
                    else if (action == "prev") ok = AwaitOp(session.TrySkipPreviousAsync());
                    else if (action == "seek")
                    {
                        GlobalSystemMediaTransportControlsSessionTimelineProperties tl = session.GetTimelineProperties();
                        long startTicks = tl != null ? tl.StartTime.Ticks : 0;
                        long targetTicks = startTicks + Math.Max(0, positionMs) * TimeSpan.TicksPerMillisecond;
                        ok = AwaitOp(session.TryChangePlaybackPositionAsync(targetTicks));
                        if (ok)
                        {
                            lock (stateLock)
                            {
                                current.progress_ms = Math.Max(0, positionMs);
                                current.updated_unix_ms = UtcNowMs();
                            }
                        }
                    }
                }

                if (!ok)
                {
                    if (action == "toggle" || action == "play" || action == "pause")
                    {
                        NativeMethods.PressMediaKey(NativeMethods.VK_MEDIA_PLAY_PAUSE);
                        ok = true;
                    }
                    else if (action == "next")
                    {
                        NativeMethods.PressMediaKey(NativeMethods.VK_MEDIA_NEXT_TRACK);
                        ok = true;
                    }
                    else if (action == "prev")
                    {
                        NativeMethods.PressMediaKey(NativeMethods.VK_MEDIA_PREV_TRACK);
                        ok = true;
                    }
                }

                Log("Control " + action + " -> " + ok);
                return ok;
            }
            catch (Exception ex)
            {
                Log("Control error: " + ex.Message);
                return false;
            }
        }

        private static long UtcNowMs()
        {
            return (long)(DateTime.UtcNow - new DateTime(1970, 1, 1, 0, 0, 0, DateTimeKind.Utc)).TotalMilliseconds;
        }

        private void AcceptLoop()
        {
            while (running)
            {
                try
                {
                    TcpClient client = listener.AcceptTcpClient();
                    ThreadPool.QueueUserWorkItem(delegate { HandleClient(client); });
                }
                catch
                {
                    if (!running) return;
                }
            }
        }

        private void HandleClient(TcpClient client)
        {
            using (client)
            {
                client.ReceiveTimeout = 2000;
                client.SendTimeout = 2000;
                try
                {
                    NetworkStream ns = client.GetStream();
                    StringBuilder reqSb = new StringBuilder();
                    byte[] buf = new byte[1024];
                    int headerEnd = -1;
                    while (headerEnd < 0 && reqSb.Length < 8192)
                    {
                        int n = ns.Read(buf, 0, buf.Length);
                        if (n <= 0) return;
                        reqSb.Append(Encoding.ASCII.GetString(buf, 0, n));
                        headerEnd = reqSb.ToString().IndexOf("\r\n\r\n", StringComparison.Ordinal);
                    }
                    if (headerEnd < 0) return;

                    string head = reqSb.ToString(0, headerEnd);
                    int firstLineEnd = head.IndexOf("\r\n", StringComparison.Ordinal);
                    string reqLine = firstLineEnd > 0 ? head.Substring(0, firstLineEnd) : head;
                    string[] parts = reqLine.Split(' ');
                    if (parts.Length < 2) return;
                    string rawTarget = parts[1];

                    string path = rawTarget;
                    Dictionary<string, string> query = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
                    int qIdx = rawTarget.IndexOf('?');
                    if (qIdx >= 0)
                    {
                        path = rawTarget.Substring(0, qIdx);
                        string qs = rawTarget.Substring(qIdx + 1);
                        foreach (string pair in qs.Split('&'))
                        {
                            if (string.IsNullOrEmpty(pair)) continue;
                            int eq = pair.IndexOf('=');
                            if (eq > 0)
                            {
                                string k = Uri.UnescapeDataString(pair.Substring(0, eq).Replace('+', ' '));
                                string v = Uri.UnescapeDataString(pair.Substring(eq + 1).Replace('+', ' '));
                                query[k] = v;
                            }
                        }
                    }

                    if (path == "/health")
                    {
                        WriteJson(ns, 200, "{\"ok\":true}");
                    }
                    else if (path == "/audio")
                    {
                        WriteJson(ns, 200, audio.BuildJson());
                    }
                    else if (path == "/config")
                    {
                        string newAssets;
                        bool ok = false;
                        if (query.TryGetValue("assets", out newAssets) && !string.IsNullOrEmpty(newAssets))
                            ok = SetAssetsDir(newAssets);
                        Dictionary<string, object> cfg = new Dictionary<string, object>();
                        cfg["ok"] = ok;
                        cfg["assets_dir"] = GetAssetsDir();
                        WriteJson(ns, ok ? 200 : 400, json.Serialize(cfg));
                    }
                    else if (path == "/status")
                    {
                        int vol;
                        bool muted;
                        bool hasVol = AudioVolume.TryGet(out vol, out muted);
                        Dictionary<string, object> payload = new Dictionary<string, object>();
                        lock (stateLock)
                        {
                            payload["ok"] = true;
                            payload["has_track"] = current.has_track;
                            payload["title"] = current.title;
                            payload["artist"] = current.artist;
                            payload["album"] = current.album;
                            payload["duration_ms"] = current.duration_ms;
                            payload["progress_ms"] = current.progress_ms;
                            payload["is_playing"] = current.is_playing;
                            payload["source"] = current.source;
                            payload["track_key"] = current.track_key;
                            payload["album_key"] = current.album_key;
                            payload["cover_path"] = current.cover_path;
                            payload["cover_file"] = current.cover_file;
                            payload["cover_rel"] = string.IsNullOrEmpty(current.cover_file) ? "" : ("images/" + current.cover_file);
                            payload["cover_tilde"] = string.IsNullOrEmpty(current.cover_file) ? "" : ("~/images/" + current.cover_file);
                            payload["cover_version"] = current.cover_version;
                            payload["accent"] = current.accent;
                            payload["lyrics_status"] = current.lyrics_status;
                            payload["volume"] = hasVol ? vol : -1;
                            payload["muted"] = hasVol && muted;
                            payload["assets_dir"] = GetAssetsDir();
                        }
                        WriteJson(ns, 200, json.Serialize(payload));
                    }
                    else if (path == "/lyrics")
                    {
                        string key;
                        if (!query.TryGetValue("key", out key) || string.IsNullOrEmpty(key))
                        {
                            lock (stateLock) { key = current.track_key; }
                        }
                        string refreshStr;
                        bool forceRefresh = query.TryGetValue("refresh", out refreshStr) && (refreshStr == "1" || string.Equals(refreshStr, "true", StringComparison.OrdinalIgnoreCase));
                        if (forceRefresh)
                        {
                            string tArtist, tTitle, tAlbum, tKey;
                            long tDur;
                            lock (stateLock)
                            {
                                tKey = current.track_key;
                                tArtist = current.artist;
                                tTitle = current.title;
                                tAlbum = current.album;
                                tDur = current.duration_ms;
                            }
                            if (!string.IsNullOrEmpty(tKey))
                            {
                                key = tKey;
                                EnsureLyricsAsync(tKey, tArtist, tTitle, tAlbum, tDur, true);
                            }
                        }

                        LyricsRecord rec = null;
                        bool loading = false;
                        lock (lyricsLock)
                        {
                            if (!string.IsNullOrEmpty(key))
                            {
                                lyricsCache.TryGetValue(key, out rec);
                                loading = lyricsInFlight.Contains(key);
                            }
                        }
                        if (rec != null)
                        {
                            Dictionary<string, object> payload = new Dictionary<string, object>();
                            payload["ok"] = true;
                            payload["key"] = key;
                            payload["status"] = rec.status;
                            payload["lines"] = rec.lines;
                            WriteJson(ns, 200, json.Serialize(payload));
                        }
                        else
                        {
                            string st = loading ? "loading" : "none";
                            WriteJson(ns, 200, "{\"ok\":true,\"key\":" + json.Serialize(key ?? "") + ",\"status\":\"" + st + "\",\"lines\":[]}");
                        }
                    }
                    else if (path == "/cover")
                    {
                        byte[] bytes;
                        lock (coverLock) { bytes = currentCoverBytes; }
                        if (bytes == null || bytes.Length == 0)
                            WriteResponse(ns, 404, "text/plain", Encoding.UTF8.GetBytes("no cover"));
                        else
                            WriteResponse(ns, 200, "image/png", bytes);
                    }
                    else if (path == "/control")
                    {
                        string action;
                        query.TryGetValue("action", out action);
                        string act = (action ?? "").ToLowerInvariant();
                        if (act == "volume")
                        {
                            int vol;
                            bool muted;
                            bool ok;
                            string valStr, deltaStr;
                            int parsedVal, parsedDelta;
                            if (query.TryGetValue("value", out valStr) && int.TryParse(valStr, out parsedVal))
                                ok = AudioVolume.Set(parsedVal, out vol, out muted);
                            else if (query.TryGetValue("delta", out deltaStr) && int.TryParse(deltaStr, out parsedDelta))
                                ok = AudioVolume.Adjust(parsedDelta, out vol, out muted);
                            else
                                ok = AudioVolume.TryGet(out vol, out muted);
                            WriteJson(ns, ok ? 200 : 400, "{\"ok\":" + (ok ? "true" : "false") + ",\"volume\":" + vol + ",\"muted\":" + (muted ? "true" : "false") + "}");
                        }
                        else if (act == "mute")
                        {
                            int vol;
                            bool muted;
                            bool ok = AudioVolume.ToggleMute(out vol, out muted);
                            WriteJson(ns, ok ? 200 : 400, "{\"ok\":" + (ok ? "true" : "false") + ",\"volume\":" + vol + ",\"muted\":" + (muted ? "true" : "false") + "}");
                        }
                        else
                        {
                            long posMs = 0;
                            string posStr;
                            if (query.TryGetValue("position_ms", out posStr))
                                long.TryParse(posStr, out posMs);
                            bool ok = HandleControl(act, posMs);
                            WriteJson(ns, ok ? 200 : 400, "{\"ok\":" + (ok ? "true" : "false") + "}");
                        }
                    }
                    else
                    {
                        WriteJson(ns, 404, "{\"ok\":false,\"error\":\"not_found\"}");
                    }
                }
                catch { }
            }
        }

        private static void WriteJson(NetworkStream ns, int code, string body)
        {
            WriteResponse(ns, code, "application/json; charset=utf-8", Encoding.UTF8.GetBytes(body));
        }

        private static void WriteResponse(NetworkStream ns, int code, string contentType, byte[] body)
        {
            string reason = code == 200 ? "OK" : (code == 404 ? "Not Found" : "Bad Request");
            string headers = "HTTP/1.1 " + code + " " + reason + "\r\n"
                + "Content-Type: " + contentType + "\r\n"
                + "Content-Length: " + body.Length + "\r\n"
                + "Access-Control-Allow-Origin: *\r\n"
                + "Cache-Control: no-store\r\n"
                + "Connection: close\r\n\r\n";
            byte[] hBytes = Encoding.ASCII.GetBytes(headers);
            ns.Write(hBytes, 0, hBytes.Length);
            if (body.Length > 0)
                ns.Write(body, 0, body.Length);
        }
    }

    static class Program
    {
        private static Icon CreateTrayIcon()
        {
            using (Bitmap bmp = new Bitmap(32, 32, PixelFormat.Format32bppArgb))
            using (Graphics g = Graphics.FromImage(bmp))
            {
                g.SmoothingMode = SmoothingMode.AntiAlias;
                g.Clear(Color.Transparent);
                using (Brush bg = new SolidBrush(Color.FromArgb(255, 16, 16, 20)))
                    g.FillEllipse(bg, 1, 1, 30, 30);
                using (Pen rim = new Pen(Color.FromArgb(90, 255, 255, 255), 1.5f))
                    g.DrawEllipse(rim, 1.5f, 1.5f, 29, 29);
                using (Brush bar = new SolidBrush(Color.FromArgb(255, 29, 185, 84)))
                {
                    g.FillRectangle(bar, 8, 13, 3, 7);
                    g.FillRectangle(bar, 13, 8, 3, 16);
                    g.FillRectangle(bar, 18, 11, 3, 11);
                    g.FillRectangle(bar, 23, 14, 3, 6);
                }
                IntPtr hIcon = bmp.GetHicon();
                try
                {
                    using (Icon tmp = Icon.FromHandle(hIcon))
                        return (Icon)tmp.Clone();
                }
                finally
                {
                    NativeMethods.DestroyIcon(hIcon);
                }
            }
        }

        [STAThread]
        static void Main(string[] args)
        {
            int port = 47321;
            bool consoleMode = false;
            string exeDir = AppDomain.CurrentDomain.BaseDirectory.TrimEnd('\\', '/');
            string umbrellaRoot = Path.GetDirectoryName(exeDir) ?? exeDir;
            string assetsDir = "";
            if (Directory.Exists(Path.Combine(umbrellaRoot, "scripts")) && Directory.Exists(Path.Combine(umbrellaRoot, "images")))
                assetsDir = Path.Combine(umbrellaRoot, "images");
            string lyricsCacheDir = Path.Combine(exeDir, "lyrics_cache");

            for (int i = 0; i < args.Length; i++)
            {
                if (args[i] == "--port" && i + 1 < args.Length)
                {
                    int p;
                    if (int.TryParse(args[++i], out p) && p >= 1024 && p <= 65535) port = p;
                }
                else if (args[i] == "--assets" && i + 1 < args.Length)
                {
                    assetsDir = args[++i];
                }
                else if (args[i] == "--console")
                {
                    consoleMode = true;
                }
            }

            bool createdNew;
            using (Mutex mutex = new Mutex(true, "Global\\UmbrellaDynamicIslandBridge_" + port, out createdNew))
            {
                if (!createdNew) return;

                BridgeService service = new BridgeService(port, assetsDir, lyricsCacheDir, consoleMode);
                service.Start();

                if (consoleMode)
                {
                    Console.WriteLine("Press Enter to exit...");
                    Console.ReadLine();
                    service.Stop();
                    return;
                }

                Application.EnableVisualStyles();
                Application.SetCompatibleTextRenderingDefault(false);

                Icon icon = CreateTrayIcon();
                NotifyIcon tray = new NotifyIcon();
                tray.Icon = icon;
                tray.Text = "Dynamic Island Bridge";
                tray.Visible = true;

                ContextMenuStrip menu = new ContextMenuStrip();
                ToolStripMenuItem infoItem = new ToolStripMenuItem("Dynamic Island: idle");
                infoItem.Enabled = false;
                ToolStripMenuItem openItem = new ToolStripMenuItem("Open bridge folder");
                openItem.Click += delegate
                {
                    try { System.Diagnostics.Process.Start("explorer.exe", exeDir); } catch { }
                };
                ToolStripMenuItem exitItem = new ToolStripMenuItem("Exit");
                exitItem.Click += delegate
                {
                    tray.Visible = false;
                    service.Stop();
                    Application.Exit();
                };
                menu.Items.Add(infoItem);
                menu.Items.Add(new ToolStripSeparator());
                menu.Items.Add(openItem);
                menu.Items.Add(exitItem);
                tray.ContextMenuStrip = menu;

                SynchronizationContext ctx = SynchronizationContext.Current ?? new WindowsFormsSynchronizationContext();
                service.StatusChanged += delegate(string text)
                {
                    ctx.Post(delegate
                    {
                        try
                        {
                            infoItem.Text = text;
                            tray.Text = text.Length > 63 ? text.Substring(0, 60) + "..." : text;
                        }
                        catch { }
                    }, null);
                };

                Application.Run();
                tray.Dispose();
                icon.Dispose();
            }
        }
    }
}
