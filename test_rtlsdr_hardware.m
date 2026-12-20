%% test_rtlsdr_hardware.m — High-Clarity 240 ksps FM Receiver (MATLAB R2021b)
clc; clear; close all;

fc        = 107.5e6;  % Your FM station (Hz)
fs        = 240e3;    % 240 ksps (exact 5:1 multiple of 48 kHz)
N         = 48000;    % 0.2 s per frame
nFrames   = 25;       % 5.0 seconds total (25 * 0.2 s)
tunerGain = 60;       % Adjust so Max |IQ| stays in 0.30 - 0.70

rx = comm.SDRRTLReceiver( ...
    'RadioAddress',    '0', ...
    'CenterFrequency', fc, ...
    'SampleRate',      fs, ...
    'SamplesPerFrame', N, ...
    'EnableTunerAGC',  false, ...
    'TunerGain',       tunerGain, ...
    'OutputDataType',  'double');

iqAll = complex(zeros(N * nFrames, 1));
lostTotal = 0;

fprintf('Recording 5.0 seconds at %.2f MHz (Gain = %d dB)...\n', fc/1e6, tunerGain);
for k = 1:nFrames
    [frame, len, lost] = rx();
    lostTotal = lostTotal + double(lost);
    if len > 0
        idx = (k-1)*N + (1:min(len, N));
        iqAll(idx) = frame(1:min(len, N));
    end
end
release(rx); delete(rx); clear rx;

% 1. Remove DC offset
iqAll = iqAll - mean(iqAll);

% 2. Automatic Fine Frequency Centering (Digital AFC)
bRough   = makeLPF(95e3, fs, 64);
iqRough  = filter(bRough, 1, iqAll);
dfEst    = mean(angle(iqRough(2:end) .* conj(iqRough(1:end-1)))) * (fs / (2*pi));
dfEst    = max(min(dfEst, 40e3), -40e3); % Clamp to safe range
t        = (0:numel(iqAll)-1)' / fs;
iqCenter = iqAll .* exp(-1j * 2 * pi * dfEst * t);

fprintf('Dropped: %d | Max |IQ|: %.4f | Auto-centered offset: %+.2f kHz\n', ...
    lostTotal, max(abs(iqAll)), dfEst/1e3);

% 3. Wideband FM Channel Filter (95 kHz, 128-tap Blackman -> prevents peak distortion)
bChan  = makeLPF(95e3, fs, 128);
iqFilt = filter(bChan, 1, iqCenter);

% 4. Baseband FM Demodulation (Phase-Diff)
demod = angle(iqFilt(2:end) .* conj(iqFilt(1:end-1)));

% 5. Sharp 256-tap Blackman LPF (13.5 kHz) -> kills 19 kHz pilot & 38 kHz noise, keeps crisp speech
bAA = makeLPF(13.5e3, fs, 256);
yAA = filter(bAA, 1, demod);
y48 = yAA(1:5:end);

% 6. Exact Bilinear 50 us FM De-emphasis (use 75e-6 if in North America)
tau = 50e-6;
kDe = 2 * 48000 * tau;
bDe = [1, 1] / (1 + kDe);
aDe = [1, (1 - kDe) / (1 + kDe)];
yDe = filter(bDe, aDe, y48);

% 7. Gentle 100 Hz High-Pass Filter (removes rumble while keeping vocal warmth)
yOut = filter([1, -1], [1, -0.987], yDe);

% 8. Trim startup transient & normalize by RMS
yOut = yOut(9600:end);
yOut = yOut / (3.8 * std(yOut) + eps);
yOut = max(min(yOut, 0.95), -0.95);

fprintf('Playing 4.8 seconds of high-clarity audio...\n');
sound(yOut, 48000);

%% Local helper function (Blackman-windowed FIR, ~74 dB stopband rejection)
function b = makeLPF(fcut, fsamp, ord)
    n  = (0:ord) - ord / 2;
    fn = fcut / fsamp;
    x  = 2 * fn * n;
    s  = ones(size(x));
    nz = (x ~= 0);
    s(nz) = sin(pi * x(nz)) ./ (pi * x(nz));
    h  = 2 * fn * s;
    k  = (0:ord) / ord;
    w  = 0.42 - 0.5 * cos(2 * pi * k) + 0.08 * cos(4 * pi * k);
    b  = h .* w;
    b  = b / sum(b);
end