classdef PinkSDR < matlab.apps.AppBase
    % PINKSDR - Y2K Retro Software Defined Radio (SDR) Spectrum Analyzer & FM Receiver
    % Target Environment: MATLAB R2021b (Windows 10, 64-bit)
    % Phase 1: Real-time RTL-SDR spectrum analyzer (88-1200 MHz, 2.4 MSPS, 16000 samples)
    % Phase 2: Real-time FM demodulation (Phase-Diff, IF 300 kHz + Hilbert, IF 300 kHz + Zero-Cross)
    %
    % Folder Structure:
    %   SDR_Communication_Project/
    %   └── Phase_1_Spectrum_Analyzer/
    %       ├── PinkSDR.m
    %       ├── test_rtlsdr_hardware.m
    %       ├── PINK_SDR_Final_Report.md
    %       └── Icons/
    %           └── [22 PNG visual assets + AppIcon.png]

    properties (Access = public)
        UIFigure                    matlab.ui.Figure
        WindowInnerBackdrop         matlab.ui.container.Panel
        WindowFrameImage            matlab.ui.control.Image

        % Header Bar
        HeaderPanel                 matlab.ui.container.Panel
        HeaderBgImage               matlab.ui.control.Image
        HeaderTitleLabel            matlab.ui.control.Label
        HeaderIconHeart             matlab.ui.control.Image
        HeaderVersionLabel          matlab.ui.control.Label
        HeaderBowIcon               matlab.ui.control.Image

        % Left Panel: Live Frequency Spectrum Analyzer
        SpectrumPanel               matlab.ui.container.Panel
        SpectrumFrameImage          matlab.ui.control.Image
        SpectrumInnerPanel          matlab.ui.container.Panel
        SpectrumInnerGrid           matlab.ui.container.GridLayout
        SpectrumHeaderGrid          matlab.ui.container.GridLayout
        AntennaContainer            matlab.ui.container.Panel
        AntennaIcon                 matlab.ui.control.Image
        SpectrumTitleLabel          matlab.ui.control.Label
        SpectrumSparkleIcon         matlab.ui.control.Image
        SpectrumSignalIcon          matlab.ui.control.Image
        SpectrumAxes                matlab.ui.control.UIAxes
        SpectrumLine
        PeakMarker
        PeakText

        % Right Panel: Radio Controls
        ControlsPanel               matlab.ui.container.Panel
        ControlsFrameImage          matlab.ui.control.Image
        ControlsInnerPanel          matlab.ui.container.Panel
        ControlsContentGrid         matlab.ui.container.GridLayout
        ControlsHeaderGrid          matlab.ui.container.GridLayout
        StarIcon                    matlab.ui.control.Image
        ControlsTitleLabel          matlab.ui.control.Label

        FreqLabel                   matlab.ui.control.Label
        FreqFramePanel              matlab.ui.container.Panel
        FreqFrameImage              matlab.ui.control.Image
        FreqSpinner                 matlab.ui.control.Spinner

        ButtonsGrid                 matlab.ui.container.GridLayout
        StartButton                 matlab.ui.control.Button
        StopButton                  matlab.ui.control.Button

        StatusGrid                  matlab.ui.container.GridLayout
        StatusLamp                  matlab.ui.control.Lamp
        StatusLabel                 matlab.ui.control.Label

        DividerImage1               matlab.ui.control.Image

        InfoPanel                   matlab.ui.container.Panel
        SampleRateLabel             matlab.ui.control.Label
        BufferLabel                 matlab.ui.control.Label
        HardwareLabel               matlab.ui.control.Label

        % Bottom Toolbar
        BottomPanel                 matlab.ui.container.Panel
        BottomBgImage               matlab.ui.control.Image
        FolderButton                matlab.ui.control.Button
        GearButton                  matlab.ui.control.Button
        MusicButton                 matlab.ui.control.Button
        SpeakerButton               matlab.ui.control.Button
        BottomTitleLabel            matlab.ui.control.Label
        BottomSignalIcon            matlab.ui.control.Image
        BottomStarIcon              matlab.ui.control.Image

        % Standalone Mascot (Placed Outside Radio Controls Panel)
        CatMascotImage              matlab.ui.control.Image
    end

    properties (Access = private)
        % SDR Hardware & Acquisition State
        SDRReceiver
        SDRTimer                    timer
        IsRunning                   logical = false
        IsTickBusy                  logical = false
        UseDemoMode                 logical = false   % Real hardware is default
        HardwareDetected            logical = false
        HardwareName                char    = 'Not Connected'
        ConsecutiveEmptyReads       double  = 0

        % Receiver & DSP Parameters
        CenterFreqMHz               double  = 107.5
        SampleRateHz                double  = 2.4e6
        BufferSamples               double  = 16000
        EnableAGC                   logical = false
        TunerGaindB                 double  = 60.0
        FreqCorrectionPPM           double  = 0
        SpectrumMethod              char    = 'pwelch' % 'pwelch' or 'fft'

        % Pre-allocated Spectrum DSP Buffers
        FFTWindow                   double
        WindowPowerNorm             double  = 1.0
        WelchWindow                 double
        WelchNFFT                   double  = 4096
        WelchOverlap                double  = 2048
        RelativeFreqHz              double
        HasPwelch                   logical = false
        HasHilbert                  logical = false

        % Phase 2: FM Demodulation & Audio Playback State
        FMAudioEnabled              logical = false
        ShowFilteredSpectrum        logical = false   % Plot baseband-filtered IQ spectrum
        AudioMuted                  logical = false
        AudioVolume                 double  = 0.80    % 0.0 to 1.0
        FMDemodMethod               char    = 'phase_diff' % 'phase_diff' | 'if_hilbert' | 'if_zerocross'
        VoiceCutoffHz               double  = 5000    % Default to 5 kHz Low Noise (voice_filter)
        AudioSampleRateHz           double  = 48000
        AudioWriter                                   % audioDeviceWriter if available
        HasAudioDeviceWriter        logical = false
        FMPlaybackStartTic                            % Tracks continuous playback duration (>= 50 s)
        LastSoundTic                                  % Pacing timer for sound() fallback
        LastSoundDurSec             double  = 0.0

        % Phase 2: Pre-designed Blackman FIR Filters & Continuity States
        FilterRough_LPF             double            % 95 kHz AFC estimation LPF
        Filter1_BPF                 double            % Bandpass around IF (300 kHz @ 1 MSPS)
        Filter2_LPF                 double            % 95 kHz 128-tap Blackman channel LPF
        FilterAA_LPF                double            % 15 kHz 256-tap Blackman anti-aliasing LPF
        FilterDe_B                  double            % Bilinear 50 us de-emphasis numerator
        FilterDe_A                  double            % Bilinear 50 us de-emphasis denominator
        FilterVoice_LPF             double            % Post-decimation voice_filter LPF
        ZF_Rough                    double  = []
        ZF_BPF                      double  = []
        ZF_LPF                      double  = []
        ZF_AA                       double  = []
        ZF_De                       double  = []
        ZF_HP                       double  = 0.0
        ZF_HP_Y                     double  = 0.0
        ZF_Voice                    double  = []
        PrevIQSample                double  = 1.0 + 0i
        PrevIFSample                double  = 0.0
        PrevIFSign                  double  = 1.0
        PrevDiffTail                double  = []      % 64-sample overlap-save tail for Hilbert
        AFCPhase                    double  = 0.0
        IFPhase                     double  = 0.0
        AFCOffsetHz                 double  = 0.0
        RunningRMS                  double  = 0.15
        DemodDC                     double  = 0.0
        DemoAudioTime               double  = 0.0

        % Latest Captured Frame (for FolderButton export & filtered spectrum)
        LastIQData                  double
        LastFilteredIQ              double
        LastFreqMHz                 double
        LastPSD                     double
        PeakFreq                    double  = 107.5
        PeakPwr                     double  = -100.0

        % Demo Mode Simulation State
        DemoPhase                   double  = 0
        SignalList                  struct

        % Popup Dialog Handles
        SettingsFigure
        FMAudioFigure

        % Palette (Warm Y2K Peachy Baby-Pink & Dark Plum Spectrum)
        ColorOuterBg                = [0.16, 0.04, 0.09]  % #290A17
        ColorBlush                  = [1.00, 0.90, 0.93]  % #FFE5EC
        ColorBabyPink               = [1.00, 0.82, 0.86]  % #FFD1DC
        ColorPeach                  = [1.00, 0.71, 0.65]  % #FFB5A7
        ColorStrawberry             = [1.00, 0.46, 0.56]  % #FF758F
        ColorCream                  = [1.00, 0.97, 0.94]  % #FFF8F0
        ColorCherryDark             = [0.36, 0.07, 0.15]  % #5C1127
        ColorSpecInnerBg            = [0.22, 0.07, 0.14]  % #381224
        ColorPlotBg                 = [0.20, 0.06, 0.13]  % #330F21
        ColorGridRose               = [0.52, 0.24, 0.38]  % #853D61
        ColorTracePink              = [1.00, 0.62, 0.78]  % #FF9EC7

        % Centralized Asset Registry & Cached Native Image Metrics
        Assets                      struct
        AssetMetrics                struct

        % Locked Internal Interface Dimensions (unchanged when outer frame enlarges)
        LockedContentW              double  = 900
        LockedContentH              double  = 500
    end

    methods (Access = private)

        % =================================================================
        % ASSET MANAGEMENT & LAYOUT (PRESERVED IDENTICALLY)
        % =================================================================
        function initAssetRegistry(app)
            app.Assets = struct( ...
                'AppIcon',        'AppIcon.png', ...
                'WindowFrame',    'Main Window Frame.png', ...
                'HeaderBg',       'Header Bar Background.png', ...
                'BottomBg',       'Bottom Toolbar Background.png', ...
                'SpectrumFrame',  'Panel Frames (Transparent Centers for MATLAB Components).png', ...
                'ControlsFrame',  'Radio Controls Panel Frame.png', ...
                'InfoFrame',      'Small Info Panel Frame.png', ...
                'Divider',        'Diamond Horizontal Divider.png', ...
                'BtnStart',       'Functional Button Skins (Zero Text - MATLAB Overlays Text).png', ...
                'BtnStop',        'Stop Button Background.png', ...
                'BtnDisabled',    'Disabled Button Background.png', ...
                'BtnActive',      'Hover  Active Button Background.png', ...
                'IconAntenna',    'Satellite Dish  Radio Antenna.png', ...
                'IconSignal',     'Signal Strength Bars.png', ...
                'IconStar',       'Star Accent.png', ...
                'IconHeart',      'Heart Accent.png', ...
                'DecoBow',        'Ribbon Bow.png', ...
                'DecoSparkle',    'Sparkle Cluster.png', ...
                'IconFolder',     'File Folder.png', ...
                'IconGear',       'Settings Gear.png', ...
                'IconMusic',      'Music Note.png', ...
                'IconSpeaker',    'Audio Speaker.png', ...
                'MascotCat',      'Cute Pixel Cat Mascot.png');
        end

        function imgPath = getAssetPath(app, assetKey)
            filename = app.Assets.(assetKey);
            appDir = fileparts(mfilename('fullpath'));

            candidates = { ...
                fullfile(appDir, 'Icons', filename), ...
                fullfile(pwd, 'Icons', filename), ...
                fullfile(appDir, filename), ...
                fullfile(pwd, filename)};

            for k = 1:numel(candidates)
                if exist(candidates{k}, 'file') == 2
                    imgPath = candidates{k};
                    return;
                end
            end

            imgPath = '';
            fprintf('[PinkSDR] Missing asset: Icons/%s (using fallback styling)\n', filename);
        end

        function applyAppIcon(app, fig)
            if isempty(fig) || ~isvalid(fig)
                return;
            end
            appIconPath = app.getAssetPath('AppIcon');
            if ~isempty(appIconPath)
                try
                    fig.Icon = appIconPath;
                catch
                end
            end
        end

        function initAssetMetrics(app)
            app.AssetMetrics = struct();
            app.AssetMetrics.WindowFrame   = app.measureAsset('WindowFrame',   1000, 620, true,  [0.045, 0.045, 0.075, 0.145]);
            app.AssetMetrics.HeaderBg      = app.measureAsset('HeaderBg',       960,  56, false, [0, 0, 0, 0]);
            app.AssetMetrics.BottomBg      = app.measureAsset('BottomBg',       960,  52, false, [0, 0, 0, 0]);
            app.AssetMetrics.SpectrumFrame = app.measureAsset('SpectrumFrame',  660, 440, true,  [0.050, 0.050, 0.085, 0.195]);
            app.AssetMetrics.ControlsFrame = app.measureAsset('ControlsFrame',  280, 440, true,  [0.105, 0.105, 0.075, 0.160]);
            app.AssetMetrics.InfoFrame     = app.measureAsset('InfoFrame',      240,  72, true,  [0.070, 0.070, 0.180, 0.180]);
            app.AssetMetrics.MascotCat     = app.measureAsset('MascotCat',       96,  80, false, [0, 0, 0, 0]);
            app.AssetMetrics.IconAntenna   = app.measureAsset('IconAntenna',     48,  48, false, [0, 0, 0, 0]);
        end

        function m = measureAsset(app, assetKey, fbW, fbH, hasHole, fbHole)
            m.natW      = fbW;
            m.natH      = fbH;
            m.visW      = fbW;
            m.visH      = fbH;
            m.visAspect = fbH / fbW;
            m.x0        = 0.0;
            m.x1        = 1.0;
            m.y0        = 0.0;
            m.y1        = 1.0;
            m.hole      = fbHole;

            imgPath = app.getAssetPath(assetKey);
            if isempty(imgPath), return; end

            try
                [img, ~, alpha] = imread(imgPath);
                [H, W, ~] = size(img);
                if H <= 0 || W <= 0, return; end

                m.natW = W;
                m.natH = H;

                if ~isempty(alpha) && any(alpha(:) < 250)
                    mask = alpha > 40;
                else
                    mask = any(img < 246, 3);
                end

                rIdx = find(any(mask, 2));
                cIdx = find(any(mask, 1));
                if isempty(rIdx) || isempty(cIdx)
                    m.visW = W;
                    m.visH = H;
                    m.visAspect = H / W;
                    return;
                end

                rMin = rIdx(1); rMax = rIdx(end);
                cMin = cIdx(1); cMax = cIdx(end);

                m.x0 = (cMin - 1) / W;
                m.x1 = cMax / W;
                m.y0 = (rMin - 1) / H;
                m.y1 = rMax / H;

                m.visW = cMax - cMin + 1;
                m.visH = rMax - rMin + 1;
                m.visAspect = m.visH / m.visW;

                if hasHole
                    visMask = mask(rMin:rMax, cMin:cMax);
                    vh = m.visH;
                    vw = m.visW;
                    midR = round(vh * 0.56);
                    midC = round(vw * 0.50);

                    if ~visMask(midR, midC)
                        rowSlice = visMask(midR, :);
                        colSlice = visMask(:, midC);

                        lastLeftOpaque = find(rowSlice(1:midC), 1, 'last');
                        firstRightRel  = find(rowSlice(midC:vw), 1, 'first');
                        if ~isempty(lastLeftOpaque) && ~isempty(firstRightRel)
                            firstRightOpaque = midC - 1 + firstRightRel;
                            pL = lastLeftOpaque / vw;
                            pR = (vw - firstRightOpaque + 1) / vw;
                            if pL > 0.01 && pL < 0.25, m.hole(1) = pL; end
                            if pR > 0.01 && pR < 0.25, m.hole(2) = pR; end
                        end

                        lastTopOpaque = find(colSlice(1:midR), 1, 'last');
                        firstBotRel   = find(colSlice(midR:vh), 1, 'first');
                        if ~isempty(lastTopOpaque) && ~isempty(firstBotRel)
                            firstBotOpaque = midR - 1 + firstBotRel;
                            pT = lastTopOpaque / vh;
                            pB = (vh - firstBotOpaque + 1) / vh;
                            if pB > 0.01 && pB < 0.30, m.hole(3) = pB; end
                            if pT > 0.01 && pT < 0.35, m.hole(4) = pT; end
                        end
                    end
                end
            catch
            end
        end

        function placeImageByVisibleBox(~, imgObj, m, tx, ty, tw, th)
            visWFrac = max(m.x1 - m.x0, 0.05);
            visHFrac = max(m.y1 - m.y0, 0.05);

            imgW = tw / visWFrac;
            imgH = th / visHFrac;
            imgX = tx - m.x0 * imgW;
            imgY = ty - (1 - m.y1) * imgH;

            imgObj.Position = [round(imgX), round(imgY), max(round(imgW), 1), max(round(imgH), 1)];
        end

        function updateAntennaIconLayout(app)
            if isempty(app.AntennaContainer) || ~isvalid(app.AntennaContainer)
                return;
            end
            ap = app.AntennaContainer.Position;
            aw = max(ap(3), 42);
            ah = max(ap(4), 42);

            am = app.AssetMetrics.IconAntenna;
            targetBox = max(min(aw, ah) - 6, 24);
            if 1.0 > am.visAspect
                visW = targetBox;
                visH = round(visW * am.visAspect);
            else
                visH = targetBox;
                visW = round(visH / am.visAspect);
            end
            visX = 1 + round((aw - visW) / 2);
            visY = 1 + round((ah - visH) / 2);

            app.placeImageByVisibleBox(app.AntennaIcon, am, visX, visY, visW, visH);
        end

        function updateLayout(app)
            if isempty(app.UIFigure) || ~isvalid(app.UIFigure)
                return;
            end

            figPos = app.UIFigure.Position;
            W = max(figPos(3), 760);
            H = max(figPos(4), 520);

            wm = app.AssetMetrics.WindowFrame;
            outerPad = 10;
            availW = max(W - 2 * outerPad, 400);
            availH = max(H - 2 * outerPad, 300);

            if availH / availW > wm.visAspect
                winW = availW;
                winH = round(winW * wm.visAspect);
            else
                winH = availH;
                winW = round(winH / wm.visAspect);
            end
            winX = round((W - winW) / 2);
            winY = round((H - winH) / 2);

            rimPadX = round(winW * 0.022);
            rimPadB = round(winH * 0.032);
            rimPadT = round(winH * 0.045);
            app.WindowInnerBackdrop.Position = [ ...
                winX + rimPadX, winY + rimPadB, ...
                max(winW - 2 * rimPadX, 200), ...
                max(winH - rimPadB - rimPadT, 200)];

            app.placeImageByVisibleBox(app.WindowFrameImage, wm, winX, winY, winW, winH);

            wh = wm.hole;
            bgX = winX + round(winW * wh(1)) + 3;
            bgY = winY + round(winH * wh(3)) + 3;
            bgW = max(winW - round(winW * (wh(1) + wh(2))) - 6, 200);
            bgH = max(winH - round(winH * (wh(3) + wh(4))) - 6, 200);

            inPadX = 10;
            inPadY = 8;
            inW = min(app.LockedContentW, max(bgW - 2 * inPadX, 200));
            inH = min(app.LockedContentH, max(bgH - 2 * inPadY, 200));
            inL = bgX + round((bgW - inW) / 2);
            inB = bgY + round((bgH - inH) / 2);

            gapV = 10;
            gapH = 12;

            hm = app.AssetMetrics.HeaderBg;
            maxBarH = 60;
            hdrVisW = inW;
            hdrVisH = round(hdrVisW * hm.visAspect);
            if hdrVisH > maxBarH
                hdrVisH = maxBarH;
                hdrVisW = round(hdrVisH / hm.visAspect);
            end
            headerH = max(hdrVisH + 4, 42);
            headerY = inB + inH - headerH;

            app.HeaderPanel.Position = [inL, headerY, inW, headerH];

            hdrBarX = 1 + round((inW - hdrVisW) / 2);
            hdrBarY = 1 + round((headerH - hdrVisH) / 2);
            app.placeImageByVisibleBox(app.HeaderBgImage, hm, hdrBarX, hdrBarY, hdrVisW, hdrVisH);

            hdrBarL = hdrBarX;
            hdrMidY = round(headerH / 2);

            titleX = hdrBarL + round(hdrVisW * 0.088);
            app.HeaderTitleLabel.Position = [titleX, hdrMidY - 15, 140, 30];
            app.HeaderIconHeart.Position  = [titleX + 140, hdrMidY - 15, 30, 30];

            verX = hdrBarL + round(hdrVisW * 0.56);
            app.HeaderVersionLabel.Position = [verX, hdrMidY - 15, 220, 30];
            app.HeaderBowIcon.Position      = [verX + 220 + 6, hdrMidY - 16, 44, 32];

            bm = app.AssetMetrics.BottomBg;
            btmVisW = inW;
            btmVisH = round(btmVisW * bm.visAspect);
            if btmVisH > maxBarH
                btmVisH = maxBarH;
                btmVisW = round(btmVisH / bm.visAspect);
            end
            bottomH = max(btmVisH + 4, 42);

            app.BottomPanel.Position = [inL, inB, inW, bottomH];

            catReserve = 96;
            centeredBtmX = 1 + round((inW - btmVisW) / 2);
            if (inW - (centeredBtmX - 1 + btmVisW)) < catReserve && (inW - btmVisW) >= catReserve
                btmBarX = max(1 + (inW - btmVisW - catReserve), 1);
            else
                btmBarX = centeredBtmX;
            end
            btmBarY = 1 + round((bottomH - btmVisH) / 2);
            app.placeImageByVisibleBox(app.BottomBgImage, bm, btmBarX, btmBarY, btmVisW, btmVisH);

            btmBarL = btmBarX;
            btmBarR = btmBarX + btmVisW;
            btmMidY = round(bottomH / 2);

            btnSz  = min(max(btmVisH - 12, 28), 36);
            btnY   = btmMidY - round(btnSz / 2);
            btnX0  = btmBarL + round(btmVisW * 0.042);
            btnGap = btnSz + 8;

            app.FolderButton.Position  = [btnX0,              btnY, btnSz, btnSz];
            app.GearButton.Position    = [btnX0 + btnGap,     btnY, btnSz, btnSz];
            app.MusicButton.Position   = [btnX0 + 2 * btnGap, btnY, btnSz, btnSz];
            app.SpeakerButton.Position = [btnX0 + 3 * btnGap, btnY, btnSz, btnSz];

            btmRightEdge = btmBarR - round(btmVisW * 0.042);
            app.BottomStarIcon.Position   = [btmRightEdge - 34, btnY, 34, btnSz];
            app.BottomSignalIcon.Position = [btmRightEdge - 34 - 8 - 46, btnY, 46, btnSz];

            centerX = btnX0 + 4 * btnGap + 8;
            centerW = max((btmRightEdge - 94) - centerX, 100);
            app.BottomTitleLabel.Position = [centerX, btnY, centerW, btnSz];

            midY = inB + bottomH + gapV;
            midH = max(headerY - midY - gapV, 160);

            sm = app.AssetMetrics.SpectrumFrame;
            cm = app.AssetMetrics.ControlsFrame;

            sumInvAspect = (1 / sm.visAspect) + (1 / cm.visAspect);
            rowH = min(midH, floor((inW - gapH) / sumInvAspect));
            rowH = max(rowH, 160);

            specVisW  = round(rowH / sm.visAspect);
            ctrlVisW  = round(rowH / cm.visAspect);
            totalMidW = specVisW + gapH + ctrlVisW;

            startX = inL + round((inW - totalMidW) / 2);
            rowY   = midY + round((midH - rowH) / 2);

            app.SpectrumPanel.Position = [startX, rowY, specVisW, rowH];
            app.placeImageByVisibleBox(app.SpectrumFrameImage, sm, 1, 1, specVisW, rowH);

            sh = sm.hole;
            specPadL = round(specVisW * sh(1)) + 3;
            specPadR = round(specVisW * sh(2)) + 3;
            specPadB = round(rowH * sh(3)) + 3;
            specPadT = round(rowH * sh(4)) + 3;
            app.SpectrumInnerPanel.Position = [ ...
                specPadL, specPadB, ...
                max(specVisW - specPadL - specPadR, 120), ...
                max(rowH - specPadB - specPadT, 120)];

            ctrlX = startX + specVisW + gapH;
            app.ControlsPanel.Position = [ctrlX, rowY, ctrlVisW, rowH];
            app.placeImageByVisibleBox(app.ControlsFrameImage, cm, 1, 1, ctrlVisW, rowH);

            ch = cm.hole;
            ctrlPadL = round(ctrlVisW * ch(1)) + 3;
            ctrlPadR = round(ctrlVisW * ch(2)) + 3;
            ctrlPadB = round(rowH * ch(3)) + 3;
            ctrlPadT = round(rowH * ch(4)) + 3;
            ctrlInnerW = max(ctrlVisW - ctrlPadL - ctrlPadR, 120);
            ctrlInnerH = max(rowH - ctrlPadB - ctrlPadT, 120);
            app.ControlsInnerPanel.Position = [ctrlPadL, ctrlPadB, ctrlInnerW, ctrlInnerH];

            im = app.AssetMetrics.InfoFrame;
            estFreqW = max(ctrlInnerW - 16, 120);
            freqRowH = min(max(round(estFreqW * im.visAspect), 46), 68);
            app.ControlsContentGrid.RowHeight{3} = freqRowH;

            updateFreqFrameLayout(app);
            updateAntennaIconLayout(app);

            catM = app.AssetMetrics.MascotCat;
            btmRightFig = inL + btmBarR - 1;
            openRightL  = btmRightFig + 10;
            openRightR  = inL + inW - 6;
            openRightW  = max(openRightR - openRightL, 48);
            openRightH  = max(rowY - inB - 4, bottomH + 6);

            catMaxH = min(openRightH, 68);
            catMaxW = min(openRightW, 92);
            if catMaxH / catMaxW > catM.visAspect
                catVisW = catMaxW;
                catVisH = round(catVisW * catM.visAspect);
            else
                catVisH = catMaxH;
                catVisW = round(catVisH / catM.visAspect);
            end
            catX = openRightL + round((openRightW - catVisW) / 2);
            catY = inB + round((bottomH - catVisH) / 2) + 2;
            app.placeImageByVisibleBox(app.CatMascotImage, catM, catX, catY, catVisW, catVisH);
        end

        function updateFreqFrameLayout(app)
            if isempty(app.FreqFramePanel) || ~isvalid(app.FreqFramePanel)
                return;
            end
            fp = app.FreqFramePanel.Position;
            fw = max(fp(3), 120);
            fh = max(fp(4), 44);

            im = app.AssetMetrics.InfoFrame;
            if fh / fw > im.visAspect
                visW = fw;
                visH = round(visW * im.visAspect);
            else
                visH = fh;
                visW = round(visH / im.visAspect);
            end
            visX = 1 + round((fw - visW) / 2);
            visY = 1 + round((fh - visH) / 2);

            app.placeImageByVisibleBox(app.FreqFrameImage, im, visX, visY, visW, visH);

            ih = im.hole;
            padL = max(round(visW * ih(1)) + 2, 10);
            padR = max(round(visW * ih(2)) + 2, 10);
            padB = max(round(visH * ih(3)) + 1, 6);
            padT = max(round(visH * ih(4)) + 1, 6);

            spinW = max(visW - padL - padR, 76);
            spinH = max(visH - padB - padT, 24);
            app.FreqSpinner.Position = [visX + padL, visY + padB, spinW, spinH];
        end

        % =================================================================
        % DSP PRE-ALLOCATION, BLACKMAN FIR FILTERS & HARDWARE MANAGEMENT
        % =================================================================
        function y = sincSafe(~, x)
            y = ones(size(x));
            nz = (x ~= 0);
            y(nz) = sin(pi * x(nz)) ./ (pi * x(nz));
        end

        function b = designBlackmanLowpassFIR(app, fc, fs, order)
            fc = min(max(fc, 100), 0.45 * fs);
            n  = (0:order) - order / 2;
            fn = fc / fs;
            h  = 2 * fn * app.sincSafe(2 * fn * n);
            k  = (0:order) / order;
            w  = 0.42 - 0.5 * cos(2 * pi * k) + 0.08 * cos(4 * pi * k);
            b  = h .* w;
            s  = sum(b);
            if s ~= 0, b = b / s; end
        end

        function b = designBandpassFIR(app, f1, f2, fs, order)
            f1 = max(f1, 1000);
            f2 = min(f2, 0.46 * fs);
            if f2 <= f1 + 2000
                b = app.designBlackmanLowpassFIR(0.40 * fs, fs, order);
                return;
            end
            bLP2 = app.designBlackmanLowpassFIR(f2, fs, order);
            bLP1 = app.designBlackmanLowpassFIR(f1, fs, order);
            b    = bLP2 - bLP1;
            f0   = 0.5 * (f1 + f2);
            resp = abs(sum(b .* exp(-1j * 2 * pi * (f0 / fs) * (0:order))));
            if resp > 1e-6, b = b / resp; end
        end

        function updateDSPBuffers(app)
            N  = app.BufferSamples;
            Fs = app.SampleRateHz;

            % Pre-compute Hann window for FFT
            app.FFTWindow       = 0.5 * (1 - cos(2 * pi * (0:N-1)' / (N - 1)));
            app.WindowPowerNorm = Fs * sum(app.FFTWindow.^2);
            app.RelativeFreqHz  = (-N/2 : N/2 - 1) * (Fs / N);

            % Pre-compute Welch PSD parameters (pwelch)
            app.WelchNFFT    = min(4096, 2^floor(log2(N)));
            app.WelchOverlap = round(app.WelchNFFT / 2);
            app.WelchWindow  = 0.5 * (1 - cos(2 * pi * (0:app.WelchNFFT-1)' / (app.WelchNFFT - 1)));

            % Phase 2: Blackman FIR filters (300 kHz IF at 1 MSPS, 95 kHz WBFM channel LPF)
            fIF  = min(300e3, 0.30 * Fs);
            bwIF = min(90e3, 0.14 * Fs);
            app.FilterRough_LPF = app.designBlackmanLowpassFIR(min(95e3, 0.40 * Fs), Fs, 64);
            app.Filter1_BPF     = app.designBandpassFIR(fIF - bwIF, fIF + bwIF, Fs, 64);
            app.Filter2_LPF     = app.designBlackmanLowpassFIR(min(95e3, 0.40 * Fs), Fs, 128);
            app.FilterAA_LPF    = app.designBlackmanLowpassFIR(min(15e3, 0.42 * Fs), Fs, 256);

            % Bilinear 50 us FM de-emphasis at AudioSampleRateHz
            tau = 50e-6;
            kDe = 2 * app.AudioSampleRateHz * tau;
            app.FilterDe_B = [1, 1] / (1 + kDe);
            app.FilterDe_A = [1, (1 - kDe) / (1 + kDe)];

            % Post-decimation voice_filter LPF at AudioSampleRateHz (48 kHz)
            app.FilterVoice_LPF = app.designBlackmanLowpassFIR(min(app.VoiceCutoffHz, 0.42 * app.AudioSampleRateHz), app.AudioSampleRateHz, 64);

            % Reset filter continuity states on parameter change
            app.ZF_Rough       = [];
            app.ZF_BPF         = [];
            app.ZF_LPF         = [];
            app.ZF_AA          = [];
            app.ZF_De          = [];
            app.ZF_HP          = 0.0;
            app.ZF_HP_Y        = 0.0;
            app.AFCOffsetHz    = 0.0;
            app.RunningRMS     = 0.15;
            app.DemodDC        = 0.0;
            app.ZF_Voice       = [];
            app.PrevIQSample   = 1.0 + 0i;
            app.PrevIFSample   = 0.0;
            app.PrevIFSign     = 1.0;
            app.PrevDiffTail   = [];
            app.AFCPhase       = 0.0;
            app.IFPhase        = 0.0;
            app.LastFilteredIQ = [];

            % Refresh InfoPanel readouts
            app.SampleRateLabel.Text = sprintf('SAMPLE RATE: %.3g MSPS', Fs / 1e6);
            app.BufferLabel.Text     = sprintf('BUFFER: %d SAMPLES', N);
        end

        function initSDREngine(app)
            app.HasPwelch            = (exist('pwelch', 'file') == 2);
            app.HasHilbert           = (exist('hilbert', 'file') == 2);
            app.HasAudioDeviceWriter = (exist('audioDeviceWriter', 'class') == 8) || (exist('audioDeviceWriter', 'file') == 2);

            if ~app.HasPwelch
                app.SpectrumMethod = 'fft';
            end

            app.SignalList = struct( ...
                'Freq',      {95.0e6, 98.1e6, 100.3e6, 101.1e6, 103.5e6, 107.5e6, 118.3e6, 145.2e6, 433.92e6, 700.0e6, 915.0e6}, ...
                'Power',     {-36,    -38,    -39,     -42,     -46,     -34,     -54,     -56,     -50,      -40,     -38}, ...
                'Bandwidth', {180e3,  180e3,  180e3,   180e3,   180e3,   180e3,   25e3,    15e3,    50e3,     200e3,   250e3}, ...
                'Type',      {'WBFM', 'WBFM', 'WBFM',  'WBFM',  'WBFM',  'WBFM',  'AM-AIR','NFM',   'TELEM',  'WBFM',  'ISM'});

            updateDSPBuffers(app);
            probeHardware(app);
            updateAudioButtonsUI(app);
            resetPlotToIdle(app);
        end

        function [ok, msg] = probeHardware(app)
            ok = false;
            app.HardwareDetected = false;
            app.HardwareName     = 'Not Connected';

            if exist('comm.SDRRTLReceiver', 'class') ~= 8
                msg = 'RTL-SDR Support Package not installed.';
                updateModeUI(app);
                return;
            end

            try
                hwInfo = sdrinfo;
                if ~isempty(hwInfo)
                    ok = true;
                    app.HardwareDetected = true;
                    if isstruct(hwInfo) && isfield(hwInfo(1), 'RadioName') && ~isempty(hwInfo(1).RadioName)
                        app.HardwareName = char(hwInfo(1).RadioName);
                    else
                        app.HardwareName = 'RTL-SDR';
                    end
                    msg = sprintf('Detected: %s', app.HardwareName);
                else
                    msg = 'No RTL-SDR dongle detected on USB.';
                end
            catch ME
                msg = sprintf('Hardware probe error: %s', ME.message);
            end

            updateModeUI(app);
        end

        function releaseReceiver(app)
            if ~isempty(app.SDRReceiver)
                try
                    release(app.SDRReceiver);
                catch
                end
                try
                    delete(app.SDRReceiver);
                catch
                end
                app.SDRReceiver = [];
                pause(0.1);
            end
        end

        function releaseAudioWriter(app)
            if ~isempty(app.AudioWriter)
                try
                    release(app.AudioWriter);
                catch
                end
                app.AudioWriter = [];
            end
        end

        function [ok, errMsg] = createAndConfigureReceiver(app)
            ok     = false;
            errMsg = '';

            if exist('comm.SDRRTLReceiver', 'class') ~= 8
                errMsg = ['Communications Toolbox Support Package for RTL-SDR Radio ' ...
                          'is not installed. Install it from Add-On Explorer or switch to Demo Mode in Settings.'];
                return;
            end

            releaseReceiver(app);

            try
                if app.EnableAGC
                    app.SDRReceiver = comm.SDRRTLReceiver( ...
                        'RadioAddress',        '0', ...
                        'CenterFrequency',     app.CenterFreqMHz * 1e6, ...
                        'SampleRate',          app.SampleRateHz, ...
                        'SamplesPerFrame',     app.BufferSamples, ...
                        'EnableTunerAGC',      true, ...
                        'FrequencyCorrection', app.FreqCorrectionPPM, ...
                        'OutputDataType',      'double');
                else
                    app.SDRReceiver = comm.SDRRTLReceiver( ...
                        'RadioAddress',        '0', ...
                        'CenterFrequency',     app.CenterFreqMHz * 1e6, ...
                        'SampleRate',          app.SampleRateHz, ...
                        'SamplesPerFrame',     app.BufferSamples, ...
                        'EnableTunerAGC',      false, ...
                        'TunerGain',           app.TunerGaindB, ...
                        'FrequencyCorrection', app.FreqCorrectionPPM, ...
                        'OutputDataType',      'double');
                end

                [iqTest, lenTest, ~] = app.SDRReceiver();
                if isempty(iqTest) && lenTest == 0
                    [iqTest, lenTest, ~] = app.SDRReceiver();
                end
                if isempty(iqTest) || lenTest == 0
                    releaseReceiver(app);
                    errMsg = 'RTL-SDR initialized but returned 0 IQ samples. Check USB connection and Zadig WinUSB driver.';
                    return;
                end

                app.HardwareDetected = true;
                ok = true;
            catch ME
                releaseReceiver(app);
                app.HardwareDetected = false;
                errMsg = ME.message;
            end
        end

        function updateModeUI(app)
            if app.UseDemoMode
                app.HardwareLabel.Text = 'MODE: DEMO (SIMULATED)';
                if ~app.IsRunning
                    app.StatusLamp.Color = [0.95, 0.72, 0.25];
                    app.StatusLabel.Text = 'DEMO READY';
                end
            elseif app.HardwareDetected
                app.HardwareLabel.Text = sprintf('MODE: %s (%s)', upper(app.HardwareName), upper(app.SpectrumMethod));
                if ~app.IsRunning
                    app.StatusLamp.Color = [0.45, 0.88, 0.35];
                    app.StatusLabel.Text = 'READY TO CONNECT';
                end
            else
                app.HardwareLabel.Text = 'MODE: NO SDR DETECTED';
                if ~app.IsRunning
                    app.StatusLamp.Color = [0.92, 0.42, 0.48];
                    app.StatusLabel.Text = 'NO HARDWARE';
                end
            end
        end

        function updateAudioButtonsUI(app)
            if app.FMAudioEnabled
                app.MusicButton.BackgroundColor = app.ColorStrawberry;
                app.MusicButton.Tooltip = sprintf('FM Demodulator: ON (%s) — Click to configure', app.getDemodMethodShortName());
                if app.AudioMuted
                    app.SpeakerButton.BackgroundColor = app.ColorPeach;
                    app.SpeakerButton.Tooltip = 'Audio: MUTED — Click to unmute';
                else
                    app.SpeakerButton.BackgroundColor = app.ColorStrawberry;
                    app.SpeakerButton.Tooltip = sprintf('Audio: ON (%d%%) — Click to mute', round(app.AudioVolume * 100));
                end
            else
                app.MusicButton.BackgroundColor   = app.ColorBabyPink;
                app.MusicButton.Tooltip           = 'FM Audio Demodulator — Click to open';
                app.SpeakerButton.BackgroundColor = app.ColorBabyPink;
                app.SpeakerButton.Tooltip         = 'Audio Output: OFF — Click to start FM audio / mute';
            end

            if ~isempty(app.SpectrumTitleLabel) && isvalid(app.SpectrumTitleLabel)
                if app.ShowFilteredSpectrum
                    app.SpectrumTitleLabel.Text = 'FILTERED BASEBAND SPECTRUM';
                else
                    app.SpectrumTitleLabel.Text = 'LIVE FREQUENCY SPECTRUM';
                end
            end
        end

        function name = getDemodMethodShortName(app)
            switch app.FMDemodMethod
                case 'phase_diff',   name = 'Phase-Diff';
                case 'if_hilbert',   name = 'IF+Hilbert';
                case 'if_zerocross', name = 'Zero-Cross';
                otherwise,           name = 'Phase-Diff';
            end
        end

        function resetPlotToIdle(app)
            fc = app.CenterFreqMHz * 1e6;
            freqMHz = (fc + app.RelativeFreqHz) / 1e6;
            app.SpectrumAxes.XLim = [min(freqMHz), max(freqMHz)];
            app.SpectrumLine.XData = [min(freqMHz), max(freqMHz)];
            app.SpectrumLine.YData = [NaN, NaN];
            app.PeakMarker.XData   = NaN;
            app.PeakMarker.YData   = NaN;
            app.PeakText.Position  = [app.CenterFreqMHz, -40];
            if app.UseDemoMode
                app.PeakText.String = 'DEMO MODE: Press START';
            elseif app.HardwareDetected
                app.PeakText.String = 'RTL-SDR READY: Press START';
            else
                app.PeakText.String = 'NO RTL-SDR DETECTED';
            end
        end

        % =================================================================
        % PHASE 1: SPECTRUM PROCESSING PIPELINE
        % =================================================================
        function [freqMHz, psd] = computeRealSpectrum(app, iqData, Fs, fc)
            iqData = double(iqData(:));
            iqData = iqData - mean(iqData);

            nPts = numel(iqData);
            if strcmpi(app.SpectrumMethod, 'pwelch') && app.HasPwelch && nPts >= app.WelchNFFT
                [pxx, fRel] = pwelch(iqData, app.WelchWindow, app.WelchOverlap, app.WelchNFFT, Fs, 'centered');
                psd     = 10 * log10(max(pxx(:).', realmin));
                freqMHz = (fc + fRel(:).') / 1e6;
            else
                if nPts == numel(app.FFTWindow)
                    w = app.FFTWindow;
                    normVal = app.WindowPowerNorm;
                    fRel = app.RelativeFreqHz;
                else
                    w = 0.5 * (1 - cos(2 * pi * (0:nPts-1)' / max(nPts - 1, 1)));
                    normVal = Fs * sum(w.^2);
                    fRel = (-nPts/2 : nPts/2 - 1) * (Fs / nPts);
                end
                X       = fftshift(fft(iqData .* w, nPts));
                psd     = 10 * log10(max((abs(X(:).').^2) / normVal, realmin));
                freqMHz = (fc + fRel) / 1e6;
            end
        end

        % =================================================================
        % PHASE 2: FM DEMODULATION & AUDIO PLAYBACK
        % =================================================================
        function z = computeAnalyticSignal(app, x)
            if app.HasHilbert
                z = hilbert(x);
                return;
            end
            n = numel(x);
            X = fft(x);
            h = zeros(n, 1);
            if mod(n, 2) == 0
                h([1, n/2 + 1]) = 1;
                h(2:n/2) = 2;
            else
                h(1) = 1;
                h(2:(n+1)/2) = 2;
            end
            z = ifft(X .* h);
        end

        function demodulateAndPlayAudio(app, iqData, Fs)
            if ~app.FMAudioEnabled || isempty(iqData)
                return;
            end

            iq = double(iqData(:));
            iq = iq - mean(iq);
            N  = numel(iq);
            if N < 64, return; end

            % Automatic fine frequency centering (AFC) with phase continuity
            [iqRough, app.ZF_Rough] = filter(app.FilterRough_LPF, 1, iq, app.ZF_Rough);
            dfRaw = mean(angle(iqRough(2:end) .* conj(iqRough(1:end-1)))) * (Fs / (2 * pi));
            dfRaw = max(min(dfRaw, 40e3), -40e3);
            app.AFCOffsetHz = 0.85 * app.AFCOffsetHz + 0.15 * dfRaw;
            dfEst = app.AFCOffsetHz;
            tVec  = (0:N-1)' / Fs;
            phAFC = app.AFCPhase + 2 * pi * dfEst * tVec;
            app.AFCPhase = mod(app.AFCPhase + 2 * pi * dfEst * (N / Fs), 2 * pi);
            iqCenter = iq .* exp(-1j * phAFC);

            switch app.FMDemodMethod
                case 'phase_diff'
                    % Channel filter (95 kHz, 128-tap Blackman) -> Phase-Diff
                    [iqFilt, app.ZF_LPF] = filter(app.Filter2_LPF, 1, iqCenter, app.ZF_LPF);
                    if app.ShowFilteredSpectrum
                        app.LastFilteredIQ = iqFilt;
                    end
                    xExt  = [app.PrevIQSample; iqFilt];
                    demod = angle(xExt(2:end) .* conj(xExt(1:end-1)));
                    app.PrevIQSample = iqFilt(end);

                case 'if_hilbert'
                    % Shift to 300 kHz IF (at >= 1 MSPS) -> BPF -> diff -> overlap-save Hilbert envelope
                    fIF = min(300e3, 0.30 * Fs);
                    ph  = app.IFPhase + 2 * pi * fIF * tVec;
                    app.IFPhase = mod(app.IFPhase + 2 * pi * fIF * (N / Fs), 2 * pi);
                    xIF = real(iqCenter .* exp(1j * ph));
                    [xBPF, app.ZF_BPF] = filter(app.Filter1_BPF, 1, xIF, app.ZF_BPF);
                    if app.ShowFilteredSpectrum
                        app.LastFilteredIQ = xBPF;
                    end
                    xDiff = diff([app.PrevIFSample; xBPF]);
                    app.PrevIFSample = xBPF(end);

                    ovLen = min(64, numel(xDiff));
                    if numel(app.PrevDiffTail) == ovLen
                        xExtDiff = [app.PrevDiffTail; xDiff];
                        envFull  = abs(app.computeAnalyticSignal(xExtDiff));
                        env      = envFull(ovLen + 1 : end);
                    else
                        env = abs(app.computeAnalyticSignal(xDiff));
                    end
                    app.PrevDiffTail = xDiff(end - ovLen + 1 : end);

                    app.DemodDC = 0.90 * app.DemodDC + 0.10 * mean(env);
                    demod = env - app.DemodDC;

                case 'if_zerocross'
                    % Shift to 300 kHz IF (at >= 1 MSPS) -> BPF -> sign/abs zero-crossings
                    fIF = min(300e3, 0.30 * Fs);
                    ph  = app.IFPhase + 2 * pi * fIF * tVec;
                    app.IFPhase = mod(app.IFPhase + 2 * pi * fIF * (N / Fs), 2 * pi);
                    xIF = real(iqCenter .* exp(1j * ph));
                    [xBPF, app.ZF_BPF] = filter(app.Filter1_BPF, 1, xIF, app.ZF_BPF);
                    if app.ShowFilteredSpectrum
                        app.LastFilteredIQ = xBPF;
                    end
                    s = sign(xBPF);
                    s(s == 0) = 1;
                    zc = double(abs(diff([app.PrevIFSign; s])) > 0);
                    app.PrevIFSign = s(end);
                    app.DemodDC = 0.90 * app.DemodDC + 0.10 * mean(zc);
                    demod = zc - app.DemodDC;

                otherwise
                    [iqFilt, app.ZF_LPF] = filter(app.Filter2_LPF, 1, iqCenter, app.ZF_LPF);
                    if app.ShowFilteredSpectrum
                        app.LastFilteredIQ = iqFilt;
                    end
                    xExt  = [app.PrevIQSample; iqFilt];
                    demod = angle(xExt(2:end) .* conj(xExt(1:end-1)));
                    app.PrevIQSample = iqFilt(end);
            end

            % Sharp Blackman anti-aliasing LPF (15 kHz) + decimation to AudioSampleRateHz (48 kHz)
            [yAA, app.ZF_AA] = filter(app.FilterAA_LPF, 1, demod, app.ZF_AA);
            ratio = Fs / app.AudioSampleRateHz;
            if abs(ratio - round(ratio)) < 1e-6 && round(ratio) >= 1
                D = round(ratio);
                yAudio = yAA(1:D:end);
            else
                nIn    = numel(yAA);
                nOut   = max(floor(nIn / ratio), 2);
                idx    = min(1 + (0:nOut-1)' * ratio, nIn);
                yAudio = interp1((1:nIn)', yAA(:), idx, 'linear');
            end

            % Bilinear 50 us FM de-emphasis
            [yDe, app.ZF_De] = filter(app.FilterDe_B, app.FilterDe_A, yAudio(:), app.ZF_De);

            % Fully stateful 100 Hz high-pass filter (no frame-edge clicks)
            yHP = zeros(size(yDe));
            prevX = app.ZF_HP;
            prevY = app.ZF_HP_Y;
            for k = 1:numel(yDe)
                yk = yDe(k) - prevX + 0.987 * prevY;
                yHP(k) = yk;
                prevX = yDe(k);
                prevY = yk;
            end
            app.ZF_HP   = prevX;
            app.ZF_HP_Y = prevY;

            % Post-decimation voice_filter LPF (5 kHz / 8 kHz / 13.5 kHz)
            [yOut, app.ZF_Voice] = filter(app.FilterVoice_LPF, 1, yHP, app.ZF_Voice);

            % Smoothed RMS normalization with noise-floor clamp
            frameRMS = std(yOut);
            app.RunningRMS = 0.85 * app.RunningRMS + 0.15 * max(frameRMS, 1e-4);
            normAudio = yOut / (3.8 * app.RunningRMS);
            normAudio = max(min(normAudio, 0.95), -0.95);

            if app.AudioMuted || app.AudioVolume <= 0
                return;
            end

            outAudio = normAudio * app.AudioVolume;

            try
                if app.HasAudioDeviceWriter
                    if isempty(app.AudioWriter)
                        app.AudioWriter = audioDeviceWriter('SampleRate', app.AudioSampleRateHz);
                    end
                    app.AudioWriter(outAudio);
                else
                    % Paced sound() fallback prevents overlapping frames when Audio Toolbox is absent
                    if ~isempty(app.LastSoundTic) && app.LastSoundDurSec > 0
                        remSec = app.LastSoundDurSec - toc(app.LastSoundTic);
                        if remSec > 0.005 && remSec < 1.0
                            pause(remSec);
                        end
                    end
                    sound(outAudio, app.AudioSampleRateHz);
                    app.LastSoundTic    = tic;
                    app.LastSoundDurSec = numel(outAudio) / app.AudioSampleRateHz;
                end
            catch
                releaseAudioWriter(app);
                try
                    sound(outAudio, app.AudioSampleRateHz);
                catch
                end
            end
        end

        function iqDemo = generateDemoFMIQ(app, N, Fs)
            t = app.DemoAudioTime + (0:N-1)' / Fs;
            app.DemoAudioTime = app.DemoAudioTime + N / Fs;

            notes = [523.25, 587.33, 659.25, 783.99, 880.00, 783.99, 659.25, 587.33];
            idx   = mod(floor(app.DemoAudioTime * 2), numel(notes)) + 1;
            fNote = notes(idx);
            m_t   = 0.65 * sin(2 * pi * fNote * t) + 0.25 * sin(2 * pi * (fNote * 0.5) * t);

            kf     = 75e3;
            phi    = 2 * pi * kf * cumsum(m_t) / Fs;
            noise  = 0.04 * (randn(N, 1) + 1j * randn(N, 1));
            iqDemo = 0.6 * exp(1j * phi) + noise;
        end

        % =================================================================
        % MAIN TIMER & CONTINUOUS AUDIO LOOP
        % =================================================================
        function onTimerTick(app, ~, ~)
            if ~app.IsRunning || app.IsTickBusy || isempty(app.UIFigure) || ~isvalid(app.UIFigure)
                return;
            end

            app.IsTickBusy = true;
            guard = onCleanup(@() app.clearTickBusy());

            Fs = app.SampleRateHz;
            fc = app.CenterFreqMHz * 1e6;

            if ~app.UseDemoMode
                if isempty(app.SDRReceiver)
                    stopAcquisition(app);
                    return;
                end

                try
                    [iqRaw, dataLen, lostSamples] = app.SDRReceiver();
                catch ME
                    stopAcquisition(app);
                    app.HardwareDetected = false;
                    app.StatusLamp.Color = [0.92, 0.30, 0.35];
                    app.StatusLabel.Text = 'HARDWARE ERROR';
                    app.HardwareLabel.Text = 'MODE: DISCONNECTED';
                    uialert(app.UIFigure, ...
                        sprintf('SDR acquisition error (receiver stopped):\n%s', ME.message), ...
                        'Hardware Error', 'Icon', 'error');
                    return;
                end

                if isempty(iqRaw) || dataLen < 64
                    app.ConsecutiveEmptyReads = app.ConsecutiveEmptyReads + 1;
                    if app.ConsecutiveEmptyReads >= 10
                        stopAcquisition(app);
                        app.StatusLamp.Color = [0.92, 0.30, 0.35];
                        app.StatusLabel.Text = 'NO IQ DATA';
                        uialert(app.UIFigure, ...
                            'RTL-SDR stopped delivering IQ samples. Check the USB cable and antenna.', ...
                            'Acquisition Timeout', 'Icon', 'warning');
                    end
                    return;
                end

                app.ConsecutiveEmptyReads = 0;
                iqValid = iqRaw(1:min(dataLen, numel(iqRaw)));
                if ~all(isfinite(iqValid))
                    return;
                end

                if lostSamples > 0
                    app.StatusLabel.Text = sprintf('LIVE (DROP:%d)', lostSamples);
                elseif app.FMAudioEnabled && ~app.AudioMuted
                    elapsedSec = 0.0;
                    if ~isempty(app.FMPlaybackStartTic), elapsedSec = toc(app.FMPlaybackStartTic); end
                    app.StatusLabel.Text = sprintf('LIVE + FM (%.0fs)', elapsedSec);
                else
                    app.StatusLabel.Text = 'RECEIVING LIVE';
                end

                if app.FMAudioEnabled
                    demodulateAndPlayAudio(app, iqValid, Fs);
                elseif app.ShowFilteredSpectrum
                    [app.LastFilteredIQ, app.ZF_LPF] = filter(app.Filter2_LPF, 1, double(iqValid(:)) - mean(double(iqValid(:))), app.ZF_LPF);
                end

                if app.ShowFilteredSpectrum && ~isempty(app.LastFilteredIQ)
                    [freqMHz, psd] = computeRealSpectrum(app, app.LastFilteredIQ, Fs, fc);
                else
                    [freqMHz, psd] = computeRealSpectrum(app, iqValid, Fs, fc);
                end

                app.LastIQData  = iqValid;
                app.LastFreqMHz = freqMHz;
                app.LastPSD     = psd;

                updatePlotData(app, freqMHz, psd);
            else
                app.DemoPhase = app.DemoPhase + 0.12;
                if app.FMAudioEnabled
                    iqDemo = generateDemoFMIQ(app, app.BufferSamples, Fs);
                    demodulateAndPlayAudio(app, iqDemo, Fs);
                    if app.ShowFilteredSpectrum && ~isempty(app.LastFilteredIQ)
                        [freqMHz, psd] = computeRealSpectrum(app, app.LastFilteredIQ, Fs, fc);
                    else
                        [freqMHz, psd] = computeRealSpectrum(app, iqDemo, Fs, fc);
                    end
                    app.LastIQData  = iqDemo;
                    app.LastFreqMHz = freqMHz;
                    app.LastPSD     = psd;
                    if ~app.AudioMuted
                        elapsedSec = 0.0;
                        if ~isempty(app.FMPlaybackStartTic), elapsedSec = toc(app.FMPlaybackStartTic); end
                        app.StatusLabel.Text = sprintf('DEMO + FM (%.0fs)', elapsedSec);
                    else
                        app.StatusLabel.Text = 'DEMO (MUTED)';
                    end
                else
                    freq = fc + app.RelativeFreqHz;
                    psd  = generateSimulatedSpectrum(app, freq, app.BufferSamples, Fs, fc);
                    freqMHz = freq / 1e6;
                    app.LastIQData  = [];
                    app.LastFreqMHz = freqMHz;
                    app.LastPSD     = psd;
                    app.StatusLabel.Text = 'DEMO RUNNING';
                end

                updatePlotData(app, freqMHz, psd);
            end

            drawnow limitrate;
            clear guard;
        end

        function runLiveLoop(app)
            frameCount = 0;
            while app.IsRunning && ~isempty(app.UIFigure) && isvalid(app.UIFigure)
                if isempty(app.SDRReceiver)
                    break;
                end

                try
                    [iqRaw, dataLen, lostSamples] = app.SDRReceiver();
                catch ME
                    stopAcquisition(app);
                    app.HardwareDetected = false;
                    app.StatusLamp.Color = [0.92, 0.30, 0.35];
                    app.StatusLabel.Text = 'HARDWARE ERROR';
                    uialert(app.UIFigure, sprintf('SDR error:\n%s', ME.message), 'Hardware Error', 'Icon', 'error');
                    return;
                end

                if isempty(iqRaw) || dataLen < 64
                    drawnow limitrate;
                    continue;
                end

                iqValid = iqRaw(1:min(dataLen, numel(iqRaw)));
                if ~all(isfinite(iqValid))
                    continue;
                end

                Fs = app.SampleRateHz;
                fc = app.CenterFreqMHz * 1e6;

                if app.FMAudioEnabled
                    demodulateAndPlayAudio(app, iqValid, Fs);
                end

                frameCount = frameCount + 1;
                if mod(frameCount, 4) == 0
                    if app.FMAudioEnabled && app.ShowFilteredSpectrum && ~isempty(app.LastFilteredIQ)
                        [freqMHz, psd] = computeRealSpectrum(app, app.LastFilteredIQ, Fs, fc);
                    else
                        [freqMHz, psd] = computeRealSpectrum(app, iqValid, Fs, fc);
                    end
                    app.LastIQData  = iqValid;
                    app.LastFreqMHz = freqMHz;
                    app.LastPSD     = psd;

                    if lostSamples > 0
                        app.StatusLabel.Text = sprintf('LIVE (DROP:%d)', lostSamples);
                    elseif app.FMAudioEnabled && ~app.AudioMuted
                        elapsedSec = 0.0;
                        if ~isempty(app.FMPlaybackStartTic), elapsedSec = toc(app.FMPlaybackStartTic); end
                        app.StatusLabel.Text = sprintf('LIVE + FM (%.0fs)', elapsedSec);
                    else
                        app.StatusLabel.Text = 'RECEIVING LIVE';
                    end

                    updatePlotData(app, freqMHz, psd);
                    drawnow limitrate;
                elseif mod(frameCount, 2) == 0
                    drawnow limitrate;
                end
            end
        end

        function clearTickBusy(app)
            if isvalid(app)
                app.IsTickBusy = false;
            end
        end

        function updatePlotData(app, freqMHz, psd)
            app.SpectrumLine.XData = freqMHz;
            app.SpectrumLine.YData = psd;

            [maxVal, maxIdx] = max(psd);
            app.PeakFreq = freqMHz(maxIdx);
            app.PeakPwr  = maxVal;

            app.PeakMarker.XData = app.PeakFreq;
            app.PeakMarker.YData = app.PeakPwr;

            yMin = app.SpectrumAxes.YLim(1);
            yMax = app.SpectrumAxes.YLim(2);
            if app.PeakPwr > yMax - 6 || min(psd) < yMin + 2
                newMin = min(-115, floor(min(psd) / 10) * 10 - 10);
                newMax = max(-15,  ceil(app.PeakPwr / 10) * 10 + 15);
                if newMax > newMin + 20
                    app.SpectrumAxes.YLim = [newMin, newMax];
                end
            end

            xSpan  = max(freqMHz) - min(freqMHz);
            labelX = min(max(app.PeakFreq, min(freqMHz) + 0.24 * xSpan), max(freqMHz) - 0.24 * xSpan);
            labelY = min(app.PeakPwr + 6, app.SpectrumAxes.YLim(2) - 5);

            app.PeakText.Position = [labelX, labelY];
            app.PeakText.String = sprintf('PEAK: %.3f MHz (%.1f dB/Hz)', app.PeakFreq, app.PeakPwr);

            app.SpectrumAxes.XLim = [min(freqMHz), max(freqMHz)];
        end

        function psd = generateSimulatedSpectrum(app, freq, N, Fs, fc)
            noiseBase  = -84;
            noiseFloor = noiseBase + 2.2 * randn(1, N);
            passbandShape = -2.0 * ((freq - fc) / (Fs/2)).^4;
            psd = noiseFloor + passbandShape;

            spanMin = fc - Fs/2;
            spanMax = fc + Fs/2;

            localStations = app.SignalList;
            localStations(end+1) = struct( ...
                'Freq',      fc + 160e3 * sin(app.DemoPhase * 0.08), ...
                'Power',     -38 + 2.5 * cos(app.DemoPhase * 0.35), ...
                'Bandwidth', 140e3, ...
                'Type',      'TUNED-SDR');

            for i = 1:numel(localStations)
                sigFreq  = localStations(i).Freq;
                sigPower = localStations(i).Power;
                sigBW    = localStations(i).Bandwidth;

                if (sigFreq + sigBW > spanMin) && (sigFreq - sigBW < spanMax)
                    dev = sigBW / 3;
                    dist = (freq - sigFreq) / dev;
                    modEnv = 2.5 * sin(app.DemoPhase * 1.4 + i);

                    height = max((sigPower + modEnv) - noiseBase, 0);
                    peakShape = noiseBase + height * exp(-0.5 * (dist.^2));

                    if strcmpi(localStations(i).Type, 'WBFM') || strcmpi(localStations(i).Type, 'TUNED-SDR')
                        sbHeight = max(height - 14, 0) * (0.6 + 0.4 * sin(app.DemoPhase * 3.5)^2);
                        sidebands = noiseBase + sbHeight * exp(-0.5 * ((abs(freq - sigFreq) - sigBW * 0.42) / (dev * 0.35)).^2);
                        peakShape = max(peakShape, sidebands);
                    elseif strcmpi(localStations(i).Type, 'TELEM')
                        if mod(floor(app.DemoPhase * 2), 3) ~= 0
                            peakShape = noiseBase * ones(size(freq));
                        end
                    end

                    psd = max(psd, peakShape);
                end
            end

            psd = movmean(psd, 9);
        end

        % =================================================================
        % INTERACTIVE CALLBACKS (PHASE 1 + PHASE 2)
        % =================================================================
        function startAcquisition(app)
            if app.IsRunning, return; end

            if ~isempty(app.SDRTimer) && isvalid(app.SDRTimer) && strcmpi(app.SDRTimer.Running, 'on')
                stop(app.SDRTimer);
            end

            app.ConsecutiveEmptyReads = 0;
            app.LastSoundTic          = [];
            app.LastSoundDurSec       = 0.0;

            if ~app.UseDemoMode
                app.StatusLamp.Color = [0.95, 0.72, 0.25];
                app.StatusLabel.Text = 'CONNECTING...';
                drawnow;

                [ok, errMsg] = createAndConfigureReceiver(app);
                if ~ok
                    app.StatusLamp.Color = [0.92, 0.30, 0.35];
                    app.StatusLabel.Text = 'INIT FAILED';
                    updateModeUI(app);
                    uialert(app.UIFigure, ...
                        sprintf('Could not start RTL-SDR hardware:\n\n%s\n\nConnect your RTL-SDR dongle and verify the driver, or open Settings (Gear icon) to test in Demo Mode.', errMsg), ...
                        'RTL-SDR Connection Error', 'Icon', 'error');
                    return;
                end

                app.StatusLamp.Color = [0.40, 0.90, 0.35];
                app.StatusLabel.Text = 'RECEIVING LIVE';
                app.HardwareLabel.Text = sprintf('MODE: %s (%s)', upper(app.HardwareName), upper(app.SpectrumMethod));
            else
                app.StatusLamp.Color = [0.95, 0.72, 0.25];
                app.StatusLabel.Text = 'DEMO RUNNING';
                app.HardwareLabel.Text = 'MODE: DEMO (SIMULATED)';
            end

            app.IsRunning = true;
            if app.FMAudioEnabled
                app.FMPlaybackStartTic = tic;
            else
                app.FMPlaybackStartTic = [];
            end

            activeIcon = app.getAssetPath('BtnActive');
            if ~isempty(activeIcon), app.StartButton.Icon = activeIcon; end
            app.StartButton.Enable = 'off';

            stopIcon = app.getAssetPath('BtnStop');
            if ~isempty(stopIcon), app.StopButton.Icon = stopIcon; end
            app.StopButton.Enable = 'on';

            if app.FMAudioEnabled && ~app.UseDemoMode
                app.runLiveLoop();
            else
                start(app.SDRTimer);
            end
        end

        function stopAcquisition(app)
            app.IsRunning          = false;
            app.FMPlaybackStartTic = [];
            app.LastSoundTic       = [];

            if ~isempty(app.SDRTimer) && isvalid(app.SDRTimer)
                try
                    stop(app.SDRTimer);
                catch
                end
            end

            releaseReceiver(app);
            releaseAudioWriter(app);

            app.StatusLamp.Color = [0.92, 0.42, 0.48];
            app.StatusLabel.Text = 'STOPPED';

            startIcon = app.getAssetPath('BtnStart');
            if ~isempty(startIcon), app.StartButton.Icon = startIcon; end
            app.StartButton.Enable = 'on';

            disabledIcon = app.getAssetPath('BtnDisabled');
            if ~isempty(disabledIcon), app.StopButton.Icon = disabledIcon; end
            app.StopButton.Enable = 'off';
        end

        function changeFrequency(app, value)
            if ~isfinite(value) || value < 88.0 || value > 1200.0
                app.FreqSpinner.Value = app.CenterFreqMHz;
                return;
            end

            prevFreq = app.CenterFreqMHz;
            app.CenterFreqMHz = value;
            app.AFCOffsetHz   = 0.0;
            app.DemodDC       = 0.0;

            if ~app.UseDemoMode && ~isempty(app.SDRReceiver)
                try
                    app.SDRReceiver.CenterFrequency = value * 1e6;
                catch ME
                    app.CenterFreqMHz = prevFreq;
                    app.FreqSpinner.Value = prevFreq;
                    uialert(app.UIFigure, ...
                        sprintf('Failed to tune RTL-SDR to %.2f MHz:\n%s', value, ME.message), ...
                        'Tuning Error', 'Icon', 'warning');
                    return;
                end
            end

            fc = app.CenterFreqMHz * 1e6;
            freqMHz = (fc + app.RelativeFreqHz) / 1e6;
            app.SpectrumAxes.XLim = [min(freqMHz), max(freqMHz)];

            if ~app.IsRunning
                resetPlotToIdle(app);
            end
        end

        function onOpenFMAudio(app)
            if ~isempty(app.FMAudioFigure) && isvalid(app.FMAudioFigure)
                figure(app.FMAudioFigure);
                return;
            end

            dlg = uifigure( ...
                'Name', 'PINK//SDR — FM Audio Demodulator', ...
                'Position', [240, 200, 440, 375], ...
                'Color', app.ColorBlush, ...
                'Resize', 'off');
            app.FMAudioFigure = dlg;
            app.applyAppIcon(dlg);

            g = uigridlayout(dlg, [8, 2]);
            g.BackgroundColor = app.ColorBlush;
            g.ColumnWidth = {165, '1x'};
            g.RowHeight   = {30, 32, 30, 40, 28, 28, 26, 38};
            g.Padding     = [16, 14, 16, 14];
            g.RowSpacing  = 8;

            lblEn = uilabel(g, 'Text', 'FM Audio Playback:', 'FontName', 'Courier New', 'FontWeight', 'bold', 'FontColor', app.ColorCherryDark);
            lblEn.Layout.Row = 1; lblEn.Layout.Column = 1;
            cbEnable = uicheckbox(g, ...
                'Text', 'Enable Live FM Demodulation', ...
                'Value', app.FMAudioEnabled, ...
                'FontName', 'Courier New', ...
                'FontColor', app.ColorCherryDark);
            cbEnable.Layout.Row = 1; cbEnable.Layout.Column = 2;

            lblMethod = uilabel(g, 'Text', 'Demod Method:', 'FontName', 'Courier New', 'FontWeight', 'bold', 'FontColor', app.ColorCherryDark);
            lblMethod.Layout.Row = 2; lblMethod.Layout.Column = 1;
            methodLabels = { ...
                '1: Baseband Phase-Diff (angle)', ...
                '2: IF 300kHz + diff + Hilbert', ...
                '3: IF 300kHz + Zero-Crossing'};
            switch app.FMDemodMethod
                case 'phase_diff',   curLabel = methodLabels{1};
                case 'if_hilbert',   curLabel = methodLabels{2};
                case 'if_zerocross', curLabel = methodLabels{3};
                otherwise,           curLabel = methodLabels{1};
            end
            ddMethod = uidropdown(g, ...
                'Items', methodLabels, ...
                'Value', curLabel, ...
                'FontName', 'Courier New');
            ddMethod.Layout.Row = 2; ddMethod.Layout.Column = 2;

            lblVoice = uilabel(g, 'Text', 'Voice LPF Cutoff:', 'FontName', 'Courier New', 'FontWeight', 'bold', 'FontColor', app.ColorCherryDark);
            lblVoice.Layout.Row = 3; lblVoice.Layout.Column = 1;
            ddVoice = uidropdown(g, ...
                'Items', {'13.5 kHz (Clarity)', '8 kHz (Balanced)', '5 kHz (Low Noise)'}, ...
                'Value', app.ternaryStr(app.VoiceCutoffHz <= 6000, '5 kHz (Low Noise)', ...
                         app.ternaryStr(app.VoiceCutoffHz <= 9000, '8 kHz (Balanced)', '13.5 kHz (Clarity)')), ...
                'FontName', 'Courier New');
            ddVoice.Layout.Row = 3; ddVoice.Layout.Column = 2;

            lblVol = uilabel(g, 'Text', sprintf('Volume (%d%%):', round(app.AudioVolume * 100)), ...
                'FontName', 'Courier New', 'FontWeight', 'bold', 'FontColor', app.ColorCherryDark);
            lblVol.Layout.Row = 4; lblVol.Layout.Column = 1;
            slVol = uislider(g, ...
                'Limits', [0, 100], ...
                'Value', round(app.AudioVolume * 100), ...
                'FontName', 'Courier New', ...
                'ValueChangingFcn', @(~, ev) set(lblVol, 'Text', sprintf('Volume (%d%%):', round(ev.Value))));
            slVol.Layout.Row = 4; slVol.Layout.Column = 2;

            lblMute = uilabel(g, 'Text', 'Speaker Output:', 'FontName', 'Courier New', 'FontWeight', 'bold', 'FontColor', app.ColorCherryDark);
            lblMute.Layout.Row = 5; lblMute.Layout.Column = 1;
            cbMute = uicheckbox(g, ...
                'Text', 'Mute Audio', ...
                'Value', app.AudioMuted, ...
                'FontName', 'Courier New', ...
                'FontColor', app.ColorCherryDark);
            cbMute.Layout.Row = 5; cbMute.Layout.Column = 2;

            lblSpec = uilabel(g, 'Text', 'Spectrum View:', 'FontName', 'Courier New', 'FontWeight', 'bold', 'FontColor', app.ColorCherryDark);
            lblSpec.Layout.Row = 6; lblSpec.Layout.Column = 1;
            cbFiltSpec = uicheckbox(g, ...
                'Text', 'Show Filtered Baseband Spectrum', ...
                'Value', app.ShowFilteredSpectrum, ...
                'FontName', 'Courier New', ...
                'FontColor', app.ColorCherryDark);
            cbFiltSpec.Layout.Row = 6; cbFiltSpec.Layout.Column = 2;

            lblHint = uilabel(g, ...
                'Text', 'Preset: 240 ksps (Method 1) or 1 MSPS (IF 300 kHz Methods 2 & 3).', ...
                'FontName', 'Courier New', 'FontSize', 9, 'FontColor', app.ColorCherryDark);
            lblHint.Layout.Row = 7; lblHint.Layout.Column = [1, 2];

            btnPreset = uibutton(g, ...
                'Text', 'Use FM Audio Preset', ...
                'FontName', 'Courier New', 'FontWeight', 'bold', ...
                'BackgroundColor', app.ColorBabyPink, 'FontColor', app.ColorCherryDark, ...
                'Tooltip', 'Sets optimal sample rate & buffer for the selected FM demodulation method', ...
                'ButtonPushedFcn', @(~, ~) app.applyFMPreset(cbEnable, ddMethod, ddVoice, slVol, cbMute, cbFiltSpec, dlg));
            btnPreset.Layout.Row = 8; btnPreset.Layout.Column = 1;

            btnApply = uibutton(g, ...
                'Text', 'Apply & Close', ...
                'FontName', 'Courier New', 'FontWeight', 'bold', ...
                'BackgroundColor', app.ColorStrawberry, 'FontColor', app.ColorCream, ...
                'ButtonPushedFcn', @(~, ~) app.applyFMSettings(cbEnable.Value, ddMethod.Value, ddVoice.Value, slVol.Value / 100, cbMute.Value, cbFiltSpec.Value, false, dlg));
            btnApply.Layout.Row = 8; btnApply.Layout.Column = 2;
        end

        function applyFMPreset(app, cbEnable, ddMethod, ddVoice, slVol, cbMute, cbFiltSpec, dlg)
            cbEnable.Value = true;
            cbMute.Value   = false;
            app.applyFMSettings(true, ddMethod.Value, ddVoice.Value, slVol.Value / 100, false, cbFiltSpec.Value, true, dlg);
        end

        function applyFMSettings(app, enableAudio, methodStr, voiceStr, volVal, mutedVal, showFiltSpec, useFMPreset, dlg)
            if contains(methodStr, 'Phase-Diff')
                app.FMDemodMethod = 'phase_diff';
            elseif contains(methodStr, 'Hilbert')
                app.FMDemodMethod = 'if_hilbert';
            else
                app.FMDemodMethod = 'if_zerocross';
            end

            if useFMPreset
                if strcmp(app.FMDemodMethod, 'phase_diff')
                    app.SampleRateHz  = 240e3;
                    app.BufferSamples = 48000;
                else
                    app.SampleRateHz  = 1e6;
                    app.BufferSamples = 192000;
                end
                if app.CenterFreqMHz < 88.0 || app.CenterFreqMHz > 110.0
                    app.CenterFreqMHz = 107.5;
                    app.FreqSpinner.Value = 107.5;
                end
            elseif logical(enableAudio) && ~strcmp(app.FMDemodMethod, 'phase_diff') && app.SampleRateHz < 1e6
                % Enforce >= 1 MSPS so 300 kHz IF methods never alias
                app.SampleRateHz  = 1e6;
                app.BufferSamples = 192000;
            end

            app.FMAudioEnabled       = logical(enableAudio);
            app.AudioVolume          = max(min(volVal, 1.0), 0.0);
            app.AudioMuted           = logical(mutedVal);
            app.ShowFilteredSpectrum = logical(showFiltSpec);

            if contains(voiceStr, '13.5 kHz')
                app.VoiceCutoffHz = 13500;
            elseif contains(voiceStr, '8 kHz')
                app.VoiceCutoffHz = 8000;
            else
                app.VoiceCutoffHz = 5000;
            end

            if ~app.FMAudioEnabled
                releaseAudioWriter(app);
            end

            wasRunning = app.IsRunning;
            if wasRunning
                stopAcquisition(app);
                pause(0.05);
                drawnow;
            end

            updateDSPBuffers(app);
            updateAudioButtonsUI(app);

            if ~isempty(dlg) && isvalid(dlg)
                delete(dlg);
            end

            if wasRunning
                startAcquisition(app);
            elseif app.FMAudioEnabled && useFMPreset
                startAcquisition(app);
            end
        end

        function onToggleSpeaker(app)
            if ~app.FMAudioEnabled
                app.FMAudioEnabled = true;
                app.AudioMuted     = false;

                if ~strcmp(app.FMDemodMethod, 'phase_diff') && app.SampleRateHz < 1e6
                    app.SampleRateHz  = 1e6;
                    app.BufferSamples = 192000;
                    updateDSPBuffers(app);
                    uialert(app.UIFigure, ...
                        'IF 300 kHz FM demodulation requires Sample Rate >= 1 MSPS. Sample rate adjusted to 1 MSPS (192000 samples).', ...
                        'Sample Rate Adjusted', 'Icon', 'info');
                end

                updateAudioButtonsUI(app);

                if app.IsRunning
                    if ~app.UseDemoMode
                        stopAcquisition(app);
                        pause(0.05);
                        drawnow;
                        startAcquisition(app);
                    else
                        app.FMPlaybackStartTic = tic;
                    end
                else
                    app.StatusLabel.Text = 'FM AUDIO ARMED';
                end
            else
                app.AudioMuted = ~app.AudioMuted;
                updateAudioButtonsUI(app);
                if app.AudioMuted
                    releaseAudioWriter(app);
                elseif app.IsRunning && isempty(app.FMPlaybackStartTic)
                    app.FMPlaybackStartTic = tic;
                end
            end
        end

        function onSaveCapture(app)
            if isempty(app.LastFreqMHz) || isempty(app.LastPSD)
                uialert(app.UIFigure, ...
                    'No spectrum data captured yet. Press START to acquire a signal first.', ...
                    'Nothing to Save', 'Icon', 'info');
                return;
            end

            defaultName = sprintf('PinkSDR_%.1fMHz_%s.mat', app.CenterFreqMHz, datestr(now, 'yyyymmdd_HHMMSS'));
            [file, path, filterIdx] = uiputfile( ...
                {'*.mat', 'MATLAB Capture (*.mat)'; '*.csv', 'Spectrum CSV (*.csv)'}, ...
                'Save PINK//SDR Capture', defaultName);

            if isequal(file, 0) || isequal(path, 0)
                return;
            end

            fullPath = fullfile(path, file);
            try
                if filterIdx == 1
                    capture.Timestamp          = datestr(now);
                    capture.Mode               = app.HardwareLabel.Text;
                    capture.CenterFreqMHz      = app.CenterFreqMHz;
                    capture.SampleRateHz       = app.SampleRateHz;
                    capture.BufferSamples      = app.BufferSamples;
                    capture.SpectrumMethod     = app.SpectrumMethod;
                    capture.IsFilteredSpectrum = app.ShowFilteredSpectrum;
                    capture.FMDemodMethod      = app.FMDemodMethod;
                    capture.FreqMHz            = app.LastFreqMHz;
                    capture.PSD_dBFS_Hz        = app.LastPSD;
                    capture.PeakFreqMHz        = app.PeakFreq;
                    capture.PeakPower_dB       = app.PeakPwr;
                    capture.IQData             = app.LastIQData; %#ok<STRNU>
                    save(fullPath, 'capture');
                else
                    T = table(app.LastFreqMHz(:), app.LastPSD(:), ...
                        'VariableNames', {'Frequency_MHz', 'PSD_dBFS_per_Hz'});
                    writetable(T, fullPath);
                end
                uialert(app.UIFigure, sprintf('Capture saved to:\n%s', fullPath), 'Capture Saved', 'Icon', 'success');
            catch ME
                uialert(app.UIFigure, sprintf('Could not save capture:\n%s', ME.message), 'Save Error', 'Icon', 'error');
            end
        end

        function onOpenSettings(app)
            if ~isempty(app.SettingsFigure) && isvalid(app.SettingsFigure)
                figure(app.SettingsFigure);
                return;
            end

            dlg = uifigure( ...
                'Name', 'PINK//SDR — Hardware & DSP Settings', ...
                'Position', [200, 200, 420, 390], ...
                'Color', app.ColorBlush, ...
                'Resize', 'off');
            app.SettingsFigure = dlg;
            app.applyAppIcon(dlg);

            g = uigridlayout(dlg, [9, 2]);
            g.BackgroundColor = app.ColorBlush;
            g.ColumnWidth = {165, '1x'};
            g.RowHeight   = {28, 30, 30, 30, 30, 30, 30, 30, 38};
            g.Padding     = [16, 14, 16, 14];
            g.RowSpacing  = 8;

            lblMode = uilabel(g, 'Text', 'Operating Mode:', 'FontName', 'Courier New', 'FontWeight', 'bold', 'FontColor', app.ColorCherryDark);
            lblMode.Layout.Row = 1; lblMode.Layout.Column = 1;
            ddMode = uidropdown(g, ...
                'Items', {'Hardware (RTL-SDR)', 'Demo (Simulated)'}, ...
                'Value', app.ternaryStr(app.UseDemoMode, 'Demo (Simulated)', 'Hardware (RTL-SDR)'), ...
                'FontName', 'Courier New');
            ddMode.Layout.Row = 1; ddMode.Layout.Column = 2;

            lblMethod = uilabel(g, 'Text', 'PSD Method:', 'FontName', 'Courier New', 'FontWeight', 'bold', 'FontColor', app.ColorCherryDark);
            lblMethod.Layout.Row = 2; lblMethod.Layout.Column = 1;
            if app.HasPwelch
                methodItems = {'Welch PSD (pwelch)', 'Windowed FFT (Hann)'};
            else
                methodItems = {'Windowed FFT (Hann)'};
            end
            ddMethod = uidropdown(g, ...
                'Items', methodItems, ...
                'Value', app.ternaryStr(strcmpi(app.SpectrumMethod, 'pwelch') && app.HasPwelch, 'Welch PSD (pwelch)', 'Windowed FFT (Hann)'), ...
                'FontName', 'Courier New');
            ddMethod.Layout.Row = 2; ddMethod.Layout.Column = 2;

            lblFs = uilabel(g, 'Text', 'Sample Rate (MSPS):', 'FontName', 'Courier New', 'FontWeight', 'bold', 'FontColor', app.ColorCherryDark);
            lblFs.Layout.Row = 3; lblFs.Layout.Column = 1;
            fsItems = {'2.4', '2.048', '1.8', '1.024', '1', '0.3', '0.24'};
            curFsStr = num2str(app.SampleRateHz / 1e6);
            if ~ismember(curFsStr, fsItems), fsItems{end+1} = curFsStr; end
            ddFs = uidropdown(g, ...
                'Items', fsItems, ...
                'Value', curFsStr, ...
                'FontName', 'Courier New');
            ddFs.Layout.Row = 3; ddFs.Layout.Column = 2;

            lblBuf = uilabel(g, 'Text', 'Buffer (Samples):', 'FontName', 'Courier New', 'FontWeight', 'bold', 'FontColor', app.ColorCherryDark);
            lblBuf.Layout.Row = 4; lblBuf.Layout.Column = 1;
            bufItems = {'16000', '16384', '32768', '48000', '80000', '192000', '262144'};
            curBufStr = num2str(app.BufferSamples);
            if ~ismember(curBufStr, bufItems), bufItems{end+1} = curBufStr; end
            ddBuf = uidropdown(g, ...
                'Items', bufItems, ...
                'Value', curBufStr, ...
                'FontName', 'Courier New');
            ddBuf.Layout.Row = 4; ddBuf.Layout.Column = 2;

            lblAGC = uilabel(g, 'Text', 'Tuner AGC:', 'FontName', 'Courier New', 'FontWeight', 'bold', 'FontColor', app.ColorCherryDark);
            lblAGC.Layout.Row = 5; lblAGC.Layout.Column = 1;
            cbAGC = uicheckbox(g, ...
                'Text', 'Enable Auto Gain', ...
                'Value', app.EnableAGC, ...
                'FontName', 'Courier New', ...
                'FontColor', app.ColorCherryDark);
            cbAGC.Layout.Row = 5; cbAGC.Layout.Column = 2;

            lblGain = uilabel(g, 'Text', 'Manual Gain (dB):', 'FontName', 'Courier New', 'FontWeight', 'bold', 'FontColor', app.ColorCherryDark);
            lblGain.Layout.Row = 6; lblGain.Layout.Column = 1;
            spGain = uispinner(g, ...
                'Value', app.TunerGaindB, ...
                'Limits', [0, 60], ...
                'Step', 1.0, ...
                'Enable', app.ternaryStr(app.EnableAGC, 'off', 'on'), ...
                'FontName', 'Courier New');
            spGain.Layout.Row = 6; spGain.Layout.Column = 2;

            cbAGC.ValueChangedFcn = @(src, ~) set(spGain, 'Enable', app.ternaryStr(src.Value, 'off', 'on'));

            lblPPM = uilabel(g, 'Text', 'Freq Offset (ppm):', 'FontName', 'Courier New', 'FontWeight', 'bold', 'FontColor', app.ColorCherryDark);
            lblPPM.Layout.Row = 7; lblPPM.Layout.Column = 1;
            spPPM = uispinner(g, ...
                'Value', app.FreqCorrectionPPM, ...
                'Limits', [-100, 100], ...
                'Step', 1, ...
                'FontName', 'Courier New');
            spPPM.Layout.Row = 7; spPPM.Layout.Column = 2;

            lblHw = uilabel(g, 'Text', 'Detected Dongle:', 'FontName', 'Courier New', 'FontWeight', 'bold', 'FontColor', app.ColorCherryDark);
            lblHw.Layout.Row = 8; lblHw.Layout.Column = 1;
            lblHwVal = uilabel(g, ...
                'Text', app.HardwareName, ...
                'FontName', 'Courier New', ...
                'FontColor', app.ColorCherryDark);
            lblHwVal.Layout.Row = 8; lblHwVal.Layout.Column = 2;

            btnScan = uibutton(g, ...
                'Text', 'Re-scan USB', ...
                'FontName', 'Courier New', ...
                'FontWeight', 'bold', ...
                'BackgroundColor', app.ColorBabyPink, ...
                'FontColor', app.ColorCherryDark, ...
                'ButtonPushedFcn', @(~, ~) app.onRescanFromDialog(lblHwVal));
            btnScan.Layout.Row = 9; btnScan.Layout.Column = 1;

            btnApply = uibutton(g, ...
                'Text', 'Apply & Close', ...
                'FontName', 'Courier New', 'FontWeight', 'bold', ...
                'BackgroundColor', app.ColorStrawberry, ...
                'FontColor', app.ColorCream, ...
                'ButtonPushedFcn', @(~, ~) app.applySettings(ddMode.Value, ddMethod.Value, str2double(ddFs.Value)*1e6, str2double(ddBuf.Value), cbAGC.Value, spGain.Value, spPPM.Value, dlg));
            btnApply.Layout.Row = 9; btnApply.Layout.Column = 2;
        end

        function onRescanFromDialog(app, lblHwVal)
            [~, msg] = probeHardware(app);
            if isvalid(lblHwVal)
                lblHwVal.Text = msg;
            end
        end

        function applySettings(app, modeStr, methodStr, newFs, newBuf, newAGC, newGain, newPPM, dlg)
            wasRunning = app.IsRunning;
            if wasRunning
                stopAcquisition(app);
                pause(0.05);
                drawnow;
            end

            if app.FMAudioEnabled && ~strcmp(app.FMDemodMethod, 'phase_diff') && newFs < 1e6
                newFs  = 1e6;
                newBuf = 192000;
                uialert(app.UIFigure, ...
                    'IF 300 kHz FM demodulation requires Sample Rate >= 1 MSPS. Sample rate kept at 1 MSPS (192000 samples).', ...
                    'Sample Rate Adjusted', 'Icon', 'info');
            end

            app.UseDemoMode       = strcmp(modeStr, 'Demo (Simulated)');
            app.SpectrumMethod    = app.ternaryStr(contains(methodStr, 'pwelch'), 'pwelch', 'fft');
            app.SampleRateHz      = newFs;
            app.BufferSamples     = newBuf;
            app.EnableAGC         = logical(newAGC);
            app.TunerGaindB       = newGain;
            app.FreqCorrectionPPM = newPPM;

            updateDSPBuffers(app);
            updateModeUI(app);

            if ~isempty(dlg) && isvalid(dlg)
                delete(dlg);
            end

            if wasRunning
                startAcquisition(app);
            else
                resetPlotToIdle(app);
            end
        end

        function out = ternaryStr(~, cond, valTrue, valFalse)
            if cond
                out = valTrue;
            else
                out = valFalse;
            end
        end
    end

    methods (Access = protected)

        function createComponents(app)
            screenSize = get(0, 'ScreenSize');
            wm = app.AssetMetrics.WindowFrame;
            outerPad = 10;

            baseMaxW = round(screenSize(3) * 0.90);
            baseMaxH = round(screenSize(4) * 0.85);
            baseScale = min([1.0, (baseMaxW - 2 * outerPad) / wm.visW, (baseMaxH - 2 * outerPad) / wm.visH]);

            baseFigW = max(round(wm.visW * baseScale) + 2 * outerPad, 820);
            baseFigH = max(round(wm.visH * baseScale) + 2 * outerPad, 540);
            baseAvailW = max(baseFigW - 2 * outerPad, 400);
            baseAvailH = max(baseFigH - 2 * outerPad, 300);

            if baseAvailH / baseAvailW > wm.visAspect
                baseWinW = baseAvailW;
                baseWinH = round(baseWinW * wm.visAspect);
            else
                baseWinH = baseAvailH;
                baseWinW = round(baseWinH / wm.visAspect);
            end

            wh = wm.hole;
            baseBgW = max(baseWinW - round(baseWinW * (wh(1) + wh(2))) - 6, 200);
            baseBgH = max(baseWinH - round(baseWinH * (wh(3) + wh(4))) - 6, 200);
            app.LockedContentW = max(baseBgW - 20, 200);
            app.LockedContentH = max(baseBgH - 16, 200);

            frameExpand = 1.14;
            enlargedWinW = round(baseWinW * frameExpand);
            enlargedWinH = round(enlargedWinW * wm.visAspect);

            maxEnlargedW = round(screenSize(3) * 0.96) - 2 * outerPad;
            maxEnlargedH = round(screenSize(4) * 0.92) - 2 * outerPad;
            clampScale   = min([1.0, maxEnlargedW / enlargedWinW, maxEnlargedH / enlargedWinH]);

            enlargedWinW = round(enlargedWinW * clampScale);
            enlargedWinH = round(enlargedWinW * wm.visAspect);

            figWidth  = enlargedWinW + 2 * outerPad;
            figHeight = enlargedWinH + 2 * outerPad;
            figX = max(10, round((screenSize(3) - figWidth) / 2));
            figY = max(20, round((screenSize(4) - figHeight) / 2));

            app.UIFigure = uifigure( ...
                'Position', [figX, figY, figWidth, figHeight], ...
                'Name', 'PINK//SDR — Spectrum Analyzer v1.0', ...
                'Color', app.ColorOuterBg, ...
                'Resize', 'off', ...
                'SizeChangedFcn', @(src, event) app.updateLayout(), ...
                'CloseRequestFcn', @(src, event) delete(app));
            app.applyAppIcon(app.UIFigure);

            app.WindowInnerBackdrop = uipanel(app.UIFigure, ...
                'BorderType', 'none', ...
                'BackgroundColor', app.ColorBlush);

            app.WindowFrameImage = uiimage(app.UIFigure, ...
                'ImageSource', app.getAssetPath('WindowFrame'), ...
                'ScaleMethod', 'fit');

            % =============================================================
            % 2. HEADER BAR
            % =============================================================
            app.HeaderPanel = uipanel(app.UIFigure, ...
                'BorderType', 'none', ...
                'BackgroundColor', app.ColorBlush);

            app.HeaderBgImage = uiimage(app.HeaderPanel, ...
                'ImageSource', app.getAssetPath('HeaderBg'), ...
                'ScaleMethod', 'fit');

            app.HeaderTitleLabel = uilabel(app.HeaderPanel, ...
                'Text', 'PINK//SDR', ...
                'FontName', 'Courier New', ...
                'FontSize', 22, ...
                'FontWeight', 'bold', ...
                'FontColor', app.ColorCherryDark, ...
                'BackgroundColor', 'none', ...
                'VerticalAlignment', 'center');

            app.HeaderIconHeart = uiimage(app.HeaderPanel, ...
                'ImageSource', app.getAssetPath('IconHeart'), ...
                'ScaleMethod', 'fit');

            app.HeaderVersionLabel = uilabel(app.HeaderPanel, ...
                'Text', 'SPECTRUM ANALYZER · v1.0', ...
                'FontName', 'Courier New', ...
                'FontSize', 12, ...
                'FontWeight', 'bold', ...
                'FontColor', app.ColorCherryDark, ...
                'BackgroundColor', 'none', ...
                'HorizontalAlignment', 'center', ...
                'VerticalAlignment', 'center');

            app.HeaderBowIcon = uiimage(app.HeaderPanel, ...
                'ImageSource', app.getAssetPath('DecoBow'), ...
                'ScaleMethod', 'fit');

            % =============================================================
            % 3. LEFT PANEL: SPECTRUM ANALYZER
            % =============================================================
            app.SpectrumPanel = uipanel(app.UIFigure, ...
                'BorderType', 'none', ...
                'BackgroundColor', app.ColorBlush);

            app.SpectrumFrameImage = uiimage(app.SpectrumPanel, ...
                'ImageSource', app.getAssetPath('SpectrumFrame'), ...
                'ScaleMethod', 'fit');

            app.SpectrumInnerPanel = uipanel(app.SpectrumPanel, ...
                'BorderType', 'none', ...
                'BackgroundColor', app.ColorSpecInnerBg);

            app.SpectrumInnerGrid = uigridlayout(app.SpectrumInnerPanel, [2, 1]);
            app.SpectrumInnerGrid.BackgroundColor = app.ColorSpecInnerBg;
            app.SpectrumInnerGrid.RowHeight = {42, '1x'};
            app.SpectrumInnerGrid.ColumnWidth = {'1x'};
            app.SpectrumInnerGrid.Padding = [12, 10, 14, 10];
            app.SpectrumInnerGrid.RowSpacing = 6;

            app.SpectrumHeaderGrid = uigridlayout(app.SpectrumInnerGrid, [1, 4]);
            app.SpectrumHeaderGrid.BackgroundColor = app.ColorSpecInnerBg;
            app.SpectrumHeaderGrid.Layout.Row = 1;
            app.SpectrumHeaderGrid.Layout.Column = 1;
            app.SpectrumHeaderGrid.ColumnWidth = {42, '1x', 32, 48};
            app.SpectrumHeaderGrid.RowHeight = {'1x'};
            app.SpectrumHeaderGrid.Padding = [2, 0, 2, 0];
            app.SpectrumHeaderGrid.ColumnSpacing = 10;

            app.AntennaContainer = uipanel(app.SpectrumHeaderGrid, ...
                'BorderType', 'none', ...
                'BackgroundColor', app.ColorSpecInnerBg, ...
                'SizeChangedFcn', @(src, event) app.updateAntennaIconLayout());
            app.AntennaContainer.Layout.Row = 1;
            app.AntennaContainer.Layout.Column = 1;

            app.AntennaIcon = uiimage(app.AntennaContainer, ...
                'ImageSource', app.getAssetPath('IconAntenna'), ...
                'ScaleMethod', 'fit');

            app.SpectrumTitleLabel = uilabel(app.SpectrumHeaderGrid, ...
                'Text', 'LIVE FREQUENCY SPECTRUM', ...
                'FontName', 'Courier New', ...
                'FontSize', 15, ...
                'FontWeight', 'bold', ...
                'FontColor', app.ColorBlush, ...
                'BackgroundColor', 'none', ...
                'VerticalAlignment', 'center');
            app.SpectrumTitleLabel.Layout.Row = 1;
            app.SpectrumTitleLabel.Layout.Column = 2;

            app.SpectrumSparkleIcon = uiimage(app.SpectrumHeaderGrid, ...
                'ImageSource', app.getAssetPath('DecoSparkle'), ...
                'ScaleMethod', 'fit');
            app.SpectrumSparkleIcon.Layout.Row = 1;
            app.SpectrumSparkleIcon.Layout.Column = 3;

            app.SpectrumSignalIcon = uiimage(app.SpectrumHeaderGrid, ...
                'ImageSource', app.getAssetPath('IconSignal'), ...
                'ScaleMethod', 'fit');
            app.SpectrumSignalIcon.Layout.Row = 1;
            app.SpectrumSignalIcon.Layout.Column = 4;

            app.SpectrumAxes = uiaxes(app.SpectrumInnerGrid, ...
                'Color', app.ColorPlotBg, ...
                'BackgroundColor', app.ColorSpecInnerBg, ...
                'XColor', app.ColorBlush, ...
                'YColor', app.ColorBlush, ...
                'GridColor', app.ColorGridRose, ...
                'MinorGridColor', app.ColorGridRose, ...
                'GridAlpha', 0.65, ...
                'GridLineStyle', '-', ...
                'XGrid', 'on', ...
                'YGrid', 'on', ...
                'FontName', 'Courier New', ...
                'FontSize', 10, ...
                'Box', 'on');
            app.SpectrumAxes.Layout.Row = 2;
            app.SpectrumAxes.Layout.Column = 1;

            title(app.SpectrumAxes, '');
            xlabel(app.SpectrumAxes, 'Frequency (MHz)', ...
                'FontName', 'Courier New', 'FontSize', 11, 'FontWeight', 'bold', 'Color', app.ColorBlush);
            ylabel(app.SpectrumAxes, 'Power Spectral Density (dB/Hz)', ...
                'FontName', 'Courier New', 'FontSize', 11, 'FontWeight', 'bold', 'Color', app.ColorBlush);
            app.SpectrumAxes.YLim = [-120, -15];
            app.SpectrumAxes.XLim = [106.3, 108.7];

            app.SpectrumLine = line(app.SpectrumAxes, [106.3, 108.7], [NaN, NaN], ...
                'Color', app.ColorTracePink, ...
                'LineWidth', 1.8);

            app.PeakMarker = line(app.SpectrumAxes, NaN, NaN, ...
                'Color', app.ColorCream, ...
                'Marker', 'd', ...
                'MarkerSize', 7, ...
                'MarkerFaceColor', app.ColorStrawberry, ...
                'LineWidth', 1.0);

            app.PeakText = text(app.SpectrumAxes, 107.5, -40.0, 'PEAK: Ready', ...
                'Color', app.ColorBlush, ...
                'FontName', 'Courier New', ...
                'FontSize', 9, ...
                'FontWeight', 'bold', ...
                'HorizontalAlignment', 'center', ...
                'BackgroundColor', app.ColorSpecInnerBg);

            % =============================================================
            % 4. RIGHT PANEL: RADIO CONTROLS
            % =============================================================
            app.ControlsPanel = uipanel(app.UIFigure, ...
                'BorderType', 'none', ...
                'BackgroundColor', app.ColorBlush);

            app.ControlsFrameImage = uiimage(app.ControlsPanel, ...
                'ImageSource', app.getAssetPath('ControlsFrame'), ...
                'ScaleMethod', 'fit');

            app.ControlsInnerPanel = uipanel(app.ControlsPanel, ...
                'BorderType', 'none', ...
                'BackgroundColor', app.ColorBlush);

            app.ControlsContentGrid = uigridlayout(app.ControlsInnerPanel, [7, 1]);
            app.ControlsContentGrid.BackgroundColor = app.ColorBlush;
            app.ControlsContentGrid.RowHeight = {34, 20, 56, 44, 28, 22, '1x'};
            app.ControlsContentGrid.ColumnWidth = {'1x'};
            app.ControlsContentGrid.Padding = [8, 8, 8, 8];
            app.ControlsContentGrid.RowSpacing = 8;

            lblHdr = uigridlayout(app.ControlsContentGrid, [1, 2]);
            app.ControlsHeaderGrid = lblHdr;
            app.ControlsHeaderGrid.BackgroundColor = app.ColorBlush;
            app.ControlsHeaderGrid.Layout.Row = 1;
            app.ControlsHeaderGrid.Layout.Column = 1;
            app.ControlsHeaderGrid.ColumnWidth = {34, '1x'};
            app.ControlsHeaderGrid.RowHeight = {'1x'};
            app.ControlsHeaderGrid.Padding = [2, 0, 2, 0];
            app.ControlsHeaderGrid.ColumnSpacing = 8;

            app.StarIcon = uiimage(app.ControlsHeaderGrid, ...
                'ImageSource', app.getAssetPath('IconStar'), ...
                'ScaleMethod', 'fit');
            app.StarIcon.Layout.Row = 1;
            app.StarIcon.Layout.Column = 1;

            app.ControlsTitleLabel = uilabel(app.ControlsHeaderGrid, ...
                'Text', 'RADIO CONTROLS', ...
                'FontName', 'Courier New', ...
                'FontSize', 13, ...
                'FontWeight', 'bold', ...
                'FontColor', app.ColorCherryDark, ...
                'BackgroundColor', 'none', ...
                'VerticalAlignment', 'center');
            app.ControlsTitleLabel.Layout.Row = 1;
            app.ControlsTitleLabel.Layout.Column = 2;

            app.FreqLabel = uilabel(app.ControlsContentGrid, ...
                'Text', 'CENTER FREQUENCY (MHz)', ...
                'FontName', 'Courier New', ...
                'FontSize', 10, ...
                'FontWeight', 'bold', ...
                'FontColor', app.ColorCherryDark, ...
                'BackgroundColor', 'none', ...
                'HorizontalAlignment', 'center', ...
                'VerticalAlignment', 'bottom');
            app.FreqLabel.Layout.Row = 2;
            app.FreqLabel.Layout.Column = 1;

            app.FreqFramePanel = uipanel(app.ControlsContentGrid, ...
                'BorderType', 'none', ...
                'BackgroundColor', app.ColorBlush, ...
                'SizeChangedFcn', @(src, event) app.updateFreqFrameLayout());
            app.FreqFramePanel.Layout.Row = 3;
            app.FreqFramePanel.Layout.Column = 1;

            app.FreqFrameImage = uiimage(app.FreqFramePanel, ...
                'ImageSource', app.getAssetPath('InfoFrame'), ...
                'ScaleMethod', 'fit');

            app.FreqSpinner = uispinner(app.FreqFramePanel, ...
                'Value', app.CenterFreqMHz, ...
                'Limits', [88.0, 1200.0], ...
                'Step', 0.1, ...
                'ValueDisplayFormat', '%.1f', ...
                'FontName', 'Courier New', ...
                'FontSize', 15, ...
                'FontWeight', 'bold', ...
                'FontColor', app.ColorCherryDark, ...
                'BackgroundColor', app.ColorCream, ...
                'HorizontalAlignment', 'center', ...
                'ValueChangedFcn', @(src, event) app.changeFrequency(src.Value));

            app.ButtonsGrid = uigridlayout(app.ControlsContentGrid, [1, 2]);
            app.ButtonsGrid.BackgroundColor = app.ColorBlush;
            app.ButtonsGrid.Layout.Row = 4;
            app.ButtonsGrid.Layout.Column = 1;
            app.ButtonsGrid.ColumnWidth = {'1x', '1x'};
            app.ButtonsGrid.RowHeight = {44};
            app.ButtonsGrid.Padding = [0, 0, 0, 0];
            app.ButtonsGrid.ColumnSpacing = 8;

            app.StartButton = uibutton(app.ButtonsGrid, ...
                'Text', 'START', ...
                'FontName', 'Courier New', ...
                'FontSize', 12, ...
                'FontWeight', 'bold', ...
                'FontColor', app.ColorCherryDark, ...
                'BackgroundColor', app.ColorBlush, ...
                'Icon', app.getAssetPath('BtnStart'), ...
                'IconAlignment', 'center', ...
                'ButtonPushedFcn', @(src, event) app.startAcquisition());
            app.StartButton.Layout.Row = 1;
            app.StartButton.Layout.Column = 1;

            app.StopButton = uibutton(app.ButtonsGrid, ...
                'Text', 'STOP', ...
                'FontName', 'Courier New', ...
                'FontSize', 12, ...
                'FontWeight', 'bold', ...
                'FontColor', app.ColorCherryDark, ...
                'BackgroundColor', app.ColorBlush, ...
                'Icon', app.getAssetPath('BtnDisabled'), ...
                'IconAlignment', 'center', ...
                'Enable', 'off', ...
                'ButtonPushedFcn', @(src, event) app.stopAcquisition());
            app.StopButton.Layout.Row = 1;
            app.StopButton.Layout.Column = 2;

            app.StatusGrid = uigridlayout(app.ControlsContentGrid, [1, 2]);
            app.StatusGrid.BackgroundColor = app.ColorBlush;
            app.StatusGrid.Layout.Row = 5;
            app.StatusGrid.Layout.Column = 1;
            app.StatusGrid.ColumnWidth = {22, '1x'};
            app.StatusGrid.RowHeight = {'1x'};
            app.StatusGrid.Padding = [6, 0, 6, 0];
            app.StatusGrid.ColumnSpacing = 8;

            app.StatusLamp = uilamp(app.StatusGrid, ...
                'Color', [0.92, 0.42, 0.48]);
            app.StatusLamp.Layout.Row = 1;
            app.StatusLamp.Layout.Column = 1;

            app.StatusLabel = uilabel(app.StatusGrid, ...
                'Text', 'CHECKING SDR...', ...
                'FontName', 'Courier New', ...
                'FontSize', 11, ...
                'FontWeight', 'bold', ...
                'FontColor', app.ColorCherryDark, ...
                'BackgroundColor', 'none', ...
                'VerticalAlignment', 'center');
            app.StatusLabel.Layout.Row = 1;
            app.StatusLabel.Layout.Column = 2;

            app.DividerImage1 = uiimage(app.ControlsContentGrid, ...
                'ImageSource', app.getAssetPath('Divider'), ...
                'ScaleMethod', 'fit');
            app.DividerImage1.Layout.Row = 6;
            app.DividerImage1.Layout.Column = 1;

            app.InfoPanel = uipanel(app.ControlsContentGrid, ...
                'BorderType', 'none', ...
                'BackgroundColor', app.ColorBlush);
            app.InfoPanel.Layout.Row = 7;
            app.InfoPanel.Layout.Column = 1;

            infoGrid = uigridlayout(app.InfoPanel, [3, 1]);
            infoGrid.BackgroundColor = app.ColorBlush;
            infoGrid.RowHeight = {'1x', '1x', '1x'};
            infoGrid.Padding = [4, 6, 4, 6];
            infoGrid.RowSpacing = 4;

            app.SampleRateLabel = uilabel(infoGrid, ...
                'Text', 'SAMPLE RATE: 2.4 MSPS', ...
                'FontName', 'Courier New', ...
                'FontSize', 10, ...
                'FontWeight', 'bold', ...
                'FontColor', app.ColorCherryDark, ...
                'BackgroundColor', 'none', ...
                'HorizontalAlignment', 'center', ...
                'VerticalAlignment', 'center');
            app.SampleRateLabel.Layout.Row = 1;
            app.SampleRateLabel.Layout.Column = 1;

            app.BufferLabel = uilabel(infoGrid, ...
                'Text', 'BUFFER: 16000 SAMPLES', ...
                'FontName', 'Courier New', ...
                'FontSize', 10, ...
                'FontWeight', 'bold', ...
                'FontColor', app.ColorCherryDark, ...
                'BackgroundColor', 'none', ...
                'HorizontalAlignment', 'center', ...
                'VerticalAlignment', 'center');
            app.BufferLabel.Layout.Row = 2;
            app.BufferLabel.Layout.Column = 1;

            app.HardwareLabel = uilabel(infoGrid, ...
                'Text', 'MODE: CHECKING...', ...
                'FontName', 'Courier New', ...
                'FontSize', 9, ...
                'FontWeight', 'bold', ...
                'FontColor', app.ColorCherryDark, ...
                'BackgroundColor', 'none', ...
                'HorizontalAlignment', 'center', ...
                'VerticalAlignment', 'center');
            app.HardwareLabel.Layout.Row = 3;
            app.HardwareLabel.Layout.Column = 1;

            % =============================================================
            % 6. BOTTOM TOOLBAR
            % =============================================================
            app.BottomPanel = uipanel(app.UIFigure, ...
                'BorderType', 'none', ...
                'BackgroundColor', app.ColorBlush);

            app.BottomBgImage = uiimage(app.BottomPanel, ...
                'ImageSource', app.getAssetPath('BottomBg'), ...
                'ScaleMethod', 'fit');

            app.FolderButton = uibutton(app.BottomPanel, ...
                'Text', '', ...
                'Icon', app.getAssetPath('IconFolder'), ...
                'BackgroundColor', app.ColorBabyPink, ...
                'Tooltip', 'Save IQ / Spectrum Capture (.mat or .csv)', ...
                'ButtonPushedFcn', @(~, ~) app.onSaveCapture());

            app.GearButton = uibutton(app.BottomPanel, ...
                'Text', '', ...
                'Icon', app.getAssetPath('IconGear'), ...
                'BackgroundColor', app.ColorBabyPink, ...
                'Tooltip', 'SDR Hardware & DSP Settings (Gain, Sample Rate, pwelch/FFT, Mode)', ...
                'ButtonPushedFcn', @(~, ~) app.onOpenSettings());

            app.MusicButton = uibutton(app.BottomPanel, ...
                'Text', '', ...
                'Icon', app.getAssetPath('IconMusic'), ...
                'BackgroundColor', app.ColorBabyPink, ...
                'Tooltip', 'FM Audio Demodulator — Click to configure', ...
                'ButtonPushedFcn', @(~, ~) app.onOpenFMAudio());

            app.SpeakerButton = uibutton(app.BottomPanel, ...
                'Text', '', ...
                'Icon', app.getAssetPath('IconSpeaker'), ...
                'BackgroundColor', app.ColorBabyPink, ...
                'Tooltip', 'Audio Output: OFF — Click to start FM audio / mute', ...
                'ButtonPushedFcn', @(~, ~) app.onToggleSpeaker());

            app.BottomTitleLabel = uilabel(app.BottomPanel, ...
                'Text', 'FM • SDR • REAL-TIME', ...
                'FontName', 'Courier New', ...
                'FontSize', 14, ...
                'FontWeight', 'bold', ...
                'FontColor', app.ColorCherryDark, ...
                'BackgroundColor', 'none', ...
                'HorizontalAlignment', 'center', ...
                'VerticalAlignment', 'center');

            app.BottomSignalIcon = uiimage(app.BottomPanel, ...
                'ImageSource', app.getAssetPath('IconSignal'), ...
                'ScaleMethod', 'fit');

            app.BottomStarIcon = uiimage(app.BottomPanel, ...
                'ImageSource', app.getAssetPath('IconStar'), ...
                'ScaleMethod', 'fit');

            % =============================================================
            % 7. STANDALONE CAT MASCOT
            % =============================================================
            app.CatMascotImage = uiimage(app.UIFigure, ...
                'ImageSource', app.getAssetPath('MascotCat'), ...
                'ScaleMethod', 'fit');

            updateLayout(app);
            drawnow;
            updateFreqFrameLayout(app);
            updateAntennaIconLayout(app);

            app.SDRTimer = timer( ...
                'ExecutionMode', 'fixedRate', ...
                'BusyMode', 'drop', ...
                'Period', 0.08, ...
                'TimerFcn', @app.onTimerTick, ...
                'Name', 'PinkSDR_ProcessingTimer');
        end
    end

    methods (Access = public)

        function app = PinkSDR()
            app@matlab.apps.AppBase();
            initAssetRegistry(app);
            initAssetMetrics(app);
            createComponents(app);
            initSDREngine(app);
            registerApp(app, app.UIFigure);
        end

        function delete(app)
            app.IsRunning = false;
            try
                if ~isempty(app.SDRTimer) && isvalid(app.SDRTimer)
                    stop(app.SDRTimer);
                    delete(app.SDRTimer);
                end
            catch
            end
            releaseReceiver(app);
            releaseAudioWriter(app);
            try
                if ~isempty(app.SettingsFigure) && isvalid(app.SettingsFigure)
                    delete(app.SettingsFigure);
                end
            catch
            end
            try
                if ~isempty(app.FMAudioFigure) && isvalid(app.FMAudioFigure)
                    delete(app.FMAudioFigure);
                end
            catch
            end
            if ~isempty(app.UIFigure) && isvalid(app.UIFigure)
                delete(app.UIFigure);
            end
        end
    end
end