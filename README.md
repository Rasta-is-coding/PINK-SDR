<div align="center">
  <img src="Icons/AppIcon.png" alt="PINK//SDR Logo" width="115">

  <h1>🎀 PINK//SDR 📡</h1>

  <p>
    <strong>A Y2K-inspired Software Defined Radio (SDR) spectrum analyzer & real-time FM receiver built in MATLAB.</strong>
  </p>

  <p>
    Real RF signals, three live FM demodulators, and a peachy-pink pixel-art interface—because signal-processing tools don't have to look like a 1998 spreadsheet. ✨💿
  </p>
</div>

---

## 💖 Meet PINK//SDR!

Say hello to **PINK//SDR**—a little pink-themed desktop radio station built in MATLAB (`PinkSDR.m`) that brings **RTL-SDR hardware** and **real-time digital signal processing** together in one nostalgic early-2000s package. 🎀📡

Plug in an inexpensive RTL-SDR USB dongle to select center frequencies from **88.0 to 1200.0 MHz** (defaulting to **107.5 MHz** at **2.4 MSPS**) and inspect the surrounding RF spectrum in real time, or tune into a local FM station and listen live. Don't have an SDR dongle on your desk right now? No worries! **Demo Mode** lets you launch the app, play with the controls, and watch simulated RF peaks dance across the screen right out of the box.

<p align="center">
  📦 <strong><a href="https://github.com/Rasta-is-coding/PINK-SDR/releases/latest">Download PINK//SDR for Windows</a></strong>
</p>

<p align="center">
  <img src="Screenshots/App%20Screenshot.png"
       alt="PINK//SDR main application interface"
       width="850">
</p>
<p align="center">
  <em>Welcome to the main window! Live dark-plum spectrum plot on the left, retro pink radio controls on the right, and quick-action tools along the bottom. 🎀📊</em>
</p>

---

## ✨ What Can It Do?

Here is what's actually packed under that cute pixel-art shell:

- 📊 **Live RF Spectrum Analyzer (`88.0–1200.0 MHz`):** Select center frequencies from `88.0` to `1200.0 MHz` in `0.1 MHz` steps (starting at `107.5 MHz` and `2.4 MSPS` by default) and inspect the surrounding RF spectrum in real time with live peak frequency and power (`dB/Hz`) tracking. The displayed spectrum bandwidth depends on the selected sample rate.
- 🔬 **Two Ways to View the Spectrum:** Flip between **Welch PSD (`pwelch`)** for a smooth, easy-to-read noise floor and **Windowed FFT (`Hann`)** when you want sharper frequency bins—both with automatic DC-offset removal.
- 📻 **Three Real-Time FM Demodulators:** Listen to live FM radio and compare **Phase-Diff (`angle`)**, **IF 300 kHz + Hilbert**, and **IF 300 kHz + Zero-Crossing** without restarting the app.
- 🎧 **Audio-Clarity DSP Chain:** Nobody likes listening to harsh static, so PINK//SDR includes stateful digital AFC (auto-centering), Blackman-windowed channel and anti-aliasing filters, bilinear `50 µs` FM de-emphasis, a `100 Hz` rumble filter, selectable voice noise filters, and smoothed RMS normalization.
- 🔍 **Filtered Baseband View:** Curious what the signal looks like *after* filtering? Toggle **Show Filtered Baseband Spectrum** inside the FM dialog to inspect it live.
- 💾 **One-Click Snapshot Export:** Spotted an interesting signal? Hit the **Folder** icon to save your live IQ samples, frequency axis, PSD trace, and metadata to `.mat` or `.csv`.
- 🎮 **Built-In Demo Mode:** Explore the whole Y2K interface and simulated RF activity even with zero hardware plugged in.

---

## 🎛️ Hardware & DSP Settings

To keep the main screen clean and cozy, all the deeper receiver knobs live inside the **Hardware & DSP Settings** popup (just click the **Settings Gear** icon on the bottom toolbar).

From here, you can switch between live **RTL-SDR** reception and **Demo Mode**, choose between `pwelch` and `Hann FFT`, tweak your sample rate and buffer size, dial in manual gain (`0–60 dB`) or Auto Gain (AGC), and fine-tune PPM frequency correction (`-100` to `+100`).

<p align="center">
  <img src="Screenshots/hardware%20%26%20dsp%20settings%20pop%20up%20window.png"
       alt="PINK//SDR Hardware and DSP Settings window"
       width="480">
</p>
<p align="center">
  <em>The Hardware & DSP Settings window—everything you need to tune your dongle, sample rate, gain, and spectrum mode in one place. 🎛️✨</em>
</p>

---

## 🎧 Real-Time FM Radio Demodulator

Click the **Music Note** icon on the bottom toolbar to open the **FM Radio Demodulator** window. This is where you turn on live audio playback, switch between the three demodulation pipelines, adjust volume or mute, pick a voice noise filter, or peek at the filtered baseband spectrum. Clicking **Use FM Audio Preset** sets the recommended sample rate and buffer for the selected demodulation method (`240 ksps` for Phase-Diff, or `1 MSPS` for the 300 kHz IF methods) and checks the current center frequency—if it falls outside `88.0–110.0 MHz`, the preset resets it to `107.5 MHz`.

<p align="center">
  <img src="Screenshots/fm%20radio%20demodulator%20pop%20up%20window.png"
       alt="PINK//SDR FM Radio Demodulator window"
       width="480">
</p>
<p align="center">
  <em>The FM Radio Demodulator popup—pick a demodulation method, adjust the voice filter, or hit "Use FM Audio Preset" for instant setup. 🎧📻</em>
</p>

### Three Demodulation Modes to Play With

1. **Baseband Phase-Diff (`phase_diff`):** Filters baseband IQ through a 128-tap `95 kHz` Blackman LPF (`Filter2_LPF`) and computes 1-sample delayed complex-conjugate phase differences with seamless inter-frame continuity (`PrevIQSample`). Runs smoothly at `240 ksps` with low CPU load.
2. **IF 300 kHz + Hilbert (`if_hilbert`):** Shifts centered baseband up to a `300 kHz` intermediate frequency (automatically bumping the receiver to `1 MSPS` / `192,000` samples), applies a 64-tap bandpass filter (`Filter1_BPF`), differentiates, and extracts the envelope using a 64-sample overlap-save Hilbert transform (`PrevDiffTail`) with smoothed DC tracking.
3. **IF 300 kHz + Zero-Crossing (`if_zerocross`):** Shifts to a `300 kHz` IF at `1 MSPS`, applies `Filter1_BPF`, counts zero-crossings (`sign` and `abs(diff)`), and removes smoothed DC before audio filtering.

### Keeping the Voice Clean ✨

Once demodulated, the audio runs through a 256-tap `15 kHz` Blackman anti-aliasing filter (`FilterAA_LPF`), decimates down to `48 kHz`, and passes through `50 µs` bilinear FM de-emphasis, a stateful `100 Hz` high-pass filter (no frame-edge clicks!), a selectable **Voice LPF** (`5 kHz (Low Noise)`, `8 kHz (Balanced)`, or `13.5 kHz (Clarity)`), and smoothed RMS normalization (`RunningRMS`) so quiet pauses don't blast static.

---

## 💻 Under the Hood

Curious how the MATLAB code is put together? Feel free to dive straight into `PinkSDR.m`—everything for the GUI and SDR engine lives cleanly inside one `classdef PinkSDR < matlab.apps.AppBase` class built for **MATLAB R2021b** compatibility:

- 🎨 **Dynamic Y2K Asset Loader (`initAssetRegistry`, `measureAsset`, `getAssetPath`):** Automatically loads all 22 UI PNGs and `AppIcon.png` relative to `PinkSDR.m`. It even inspects transparent alpha regions to line up live MATLAB controls inside the decorative pixel-art frames, and falls back gracefully if an image goes missing.
- 🔄 **Dual Acquisition Loops:**
  - **Spectrum & Demo Mode (`SDRTimer`):** A guarded `0.08 s` `fixedRate` timer (`BusyMode = 'drop'`) pulls IQ frames, removes DC offset, computes `pwelch` or Hann-windowed `fft`, and refreshes the plot.
  - **Live FM Streaming (`runLiveLoop`):** Switches to a dedicated continuous streaming loop that feeds `audioDeviceWriter` (with a paced `sound()` fallback) and redraws the spectrum every 4th frame so your audio stays glitch-free.
- 🛡️ **Smart Sample-Rate Guards:** Switching to either `300 kHz IF` demodulator automatically enforces `>= 1 MSPS` (`192,000` samples/frame) across the Settings dialog, FM Audio dialog, and Speaker button so the IF signal never aliases.
- 🧹 **Clean Shutdown (`delete`):** Closing the window cleanly stops and deletes timers, releases `comm.SDRRTLReceiver` and `audioDeviceWriter`, and closes any open popup windows.

---

## 🚀 Getting Started

Whether you want to hack on the MATLAB code or just launch the app on Windows, getting up and running only takes a minute!

### Option 1: Run Directly in MATLAB 💻 *(Recommended for Developers)*

1. Make sure you have **MATLAB R2021b** (or newer).
2. Keep `PinkSDR.m` and the entire `Icons/` folder together in the **same directory** (and don't rename the PNG files inside `Icons/`).
3. Open MATLAB, navigate to the project folder, and run:

```matlab
app = PinkSDR;
```

4. Click **START**! If you don't have an RTL-SDR plugged in yet, open the **Settings Gear** icon and switch to **Demo Mode** to take it for a spin.

## 📦 Download PINK//SDR

Want to try PINK//SDR without opening MATLAB?

Head over to the [latest release](https://github.com/Rasta-is-coding/PINK-SDR/releases/latest) and download the Windows installer, `MyAppInstaller_web.exe`.

The installer also takes care of installing MATLAB Runtime R2021b, so you don't need a full MATLAB installation.

### Option 2: Standalone Windows Installer 📦 *(No MATLAB Required)*

Don't have MATLAB installed? You can run the packaged Windows version using `MyAppInstaller_web.exe`:

1. Launch `MyAppInstaller_web.exe` and follow the setup wizard (it downloads the free **MATLAB Runtime R2021b**, so keep a stable internet connection ready).
2. Open **PINK//SDR** from your Start Menu.
3. **Demo Mode** works right away! If you're plugging in a physical RTL-SDR dongle, just make sure the **WinUSB** driver is installed via **Zadig** (see below).

> 💡 **Quick Tip for Crystal-Clear FM Audio:**
> 1. Tune to a strong local FM station whose peak sits clearly above the flat noise floor.
> 2. Open the **Music Note** dialog and hit **Use FM Audio Preset** (`240 ksps` for Phase-Diff, or `1 MSPS` for the 300 kHz IF methods). If your current center frequency is outside `88.0–110.0 MHz`, the preset automatically resets it to `107.5 MHz`.
> 3. Play around with **Voice LPF Cutoff**—use **`13.5 kHz (Clarity)`** for crisp speech on strong signals, **`8 kHz (Balanced)`** for everyday listening, or **`5 kHz (Low Noise)`** to tame hiss on weaker indoor stations.

---

## 📁 Project Structure

```text
PINK_SDR/
├── PinkSDR.m                   # 💖 Main MATLAB AppBase GUI & SDR/FM DSP engine
├── test_rtlsdr_hardware.m      # 🧪 Standalone 240 ksps RTL-SDR & FM audio diagnostic script
├── Icons/                      # 🎀 22 Y2K pixel-art PNG assets + AppIcon.png (required by PinkSDR.m)
└── Screenshots/                # 🖼️ App screenshots showcased in this README
```

> 📌 **Note:** `test_rtlsdr_hardware.m` is a handy standalone hardware check—you don't need to run it to launch the GUI, but it's great for testing your dongle and antenna before opening `PinkSDR`.

---

## 🔌 Hardware Compatibility & Setup

**PINK//SDR** talks to **RTL-SDR USB dongles** (RTL2832U-based receivers) using MATLAB's `comm.SDRRTLReceiver` (`RadioAddress = '0'`).

- **What You Need for Live Hardware:**
  - **Communications Toolbox**
  - **Communications Toolbox Support Package for RTL-SDR Radio** *(installable via MATLAB Add-On Explorer)*
  - **WinUSB Driver on Windows:** Use **Zadig** to replace the default Windows DVB-T driver with **WinUSB** for `Bulk-In, Interface (Interface 0)`.
- **Nice-to-Have Toolboxes (Built-In Fallbacks Included!):**
  - **Signal Processing Toolbox:** Used for `pwelch` and `hilbert` (automatically falls back to built-in FFT routines if missing).
  - **Audio Toolbox:** Used for smooth `audioDeviceWriter` streaming (falls back to paced `sound()` if missing).

Want to double-check that MATLAB sees your dongle before launching the GUI? Run these two lines in the Command Window:

```matlab
sdrinfo
test_rtlsdr_hardware
```

---

## 🌱 Future Ideas

PINK//SDR is already fun to play with, and there's plenty of room to grow it further:

- 🌈 Add a scrolling **waterfall spectrogram** right beneath the live spectrum plot.
- 📻 Expand demodulation support beyond wideband FM to include **AM** and **NBFM**.
- ⭐ Add saved **station bookmarks** in the Radio Controls panel for one-click tuning.

---

<p align="center">
  <img src="Icons/Ribbon%20Bow.png" alt="PINK//SDR Ribbon Bow" width="48">
</p>
<p align="center">
  <em>Thanks for stopping by PINK//SDR—feel free to explore the code, plug in an antenna, and tune into something fun! 🎀📡✨</em>
</p>