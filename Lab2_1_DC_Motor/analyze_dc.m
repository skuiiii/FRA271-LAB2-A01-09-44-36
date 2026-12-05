%% analyze_dc.m  วิเคราะห์ข้อมูล Lab 2.1 DC Motor  (v3: แรงบิดจากเครื่องชั่ง)
% รันทีละส่วนด้วย Ctrl+Enter (Run Section) ใช้ไฟล์ในโฟลเดอร์ data ที่ save_run สร้างไว้
% สคริปต์คำนวณกระแสใหม่จากค่า ADC ดิบทุกครั้ง เก็บข้อมูลก่อน calibrate ได้ แก้ dc_params.m ทีหลังแล้วรันส่วนนี้ใหม่
% แรงบิดคำนวณจากกรัมที่เครื่องชั่งอ่าน (ใส่ใน save_run) x g x r_arm
%
% ส่วน  ใช้ไฟล์              ได้อะไร (criteria)
%  1    Z_*                 offset ของเซนเซอร์กระแส (Signal Conditioning)
%  1b   B_* + ค่ามิเตอร์     ความไวเซนเซอร์กระแส S_I (Signal Conditioning)
%  2    B_*                 ตรวจตารางค่าเครื่องชั่ง -> แรงบิด
%  3    A_f*                ความเร็ว/กระแส vs duty ที่ความถี่ PWM ต่าง ๆ
%  4    B_f* (+A)           Stall torque, Stall current, Kt, R, Ke
%  5    A + B               กราฟ Motor Characteristic (Speed/Current/Power/Efficiency vs Torque)
%  6    A + B               ประสิทธิภาพ vs duty ที่ความถี่ PWM ต่าง ๆ
%  7    L_f* + A_f*         Sign-Magnitude vs Locked Anti-Phase
%  8    E_f*                FFT ของความเร็วที่ความถี่ PWM ต่าง ๆ
%  9    E_f*                ออกแบบ LPF, ผลการกรอง, Bode plot

%% ส่วนที่ 0: เตรียม (รันก่อนทุกครั้ง)
clear P; dc_params;
P = struct('Vs',Vs,'V_I0',V_I0,'S_I',S_I,'r_arm',r_arm,'g',g_acc, ...
           'Vref',Vref,'Nadc',Nadc,'Ts',Ts);
here    = fileparts(which('analyze_dc'));
dataDir = fullfile(here, 'data');
figDir  = fullfile(here, 'figures');
if ~isfolder(figDir), mkdir(figDir); end
skip = 2;            % ตัดกี่วินาทีแรกของแต่ละขั้น (ช่วงมอเตอร์กำลังเร่ง)
rpm  = @(w) w*60/(2*pi);
fprintf('พบไฟล์ใน data: %d ไฟล์\n', numel(dir(fullfile(dataDir, '*.mat'))));

%% ส่วนที่ 1: offset ของเซนเซอร์กระแส (ไฟล์ Z_*: มอเตอร์หยุด duty 0)
Zf = listRuns(dataDir, 'Z');
VI = [];
for k = 1:numel(Zf)
  R  = loadRun(Zf(k).path, P);
  VI = [VI; R.VI]; %#ok<AGROW>
end
fprintf('V_I0 = %.4f V (SD %.4f V)\n', mean(VI), std(VI));
fprintf('-> ใส่ค่านี้ใน dc_params.m (V_I0) แล้วรันส่วนที่ 0 ใหม่\n');
figure('Name','Offset'); histogram(VI, 50); grid on
xlabel('Current sensor voltage (V)'); ylabel('count'); title('Zero-current noise'); sv(figDir, 'S1_offset');

%% ส่วนที่ 1b: ความไวเซนเซอร์กระแส S_I
% ทำระหว่างรอบ B: ต่อมัลติมิเตอร์ (ช่อง 10A) อนุกรมกับสายมอเตอร์ จดค่าที่มิเตอร์ทุกขั้น duty
% แล้วใส่ชื่อไฟล์ B และค่าที่จดไว้ (เรียงตามขั้นที่ duty > 0)
calFile = 'B_f2000_r1';                     % แก้: ชื่อไฟล์รอบที่จดค่ามิเตอร์
I_meter = [];                               % แก้: เช่น [0.21 0.43 0.66 0.88 1.10] (A)
cf = fullfile(dataDir, [calFile '.mat']);
if ~isfile(cf), error('ไม่พบ %s', cf); end
R = loadRun(cf, P);
T = steps(R, skip, P);
T = T(T.duty_cmd ~= 0, :);
disp(T(:, {'duty_cmd','VI'}))
if numel(I_meter) == height(T)
  p = polyfit(I_meter(:), T.VI, 1);
  fprintf('S_I = %.5f V/A,  V_I0(จาก fit) = %.4f V  -> ใส่ใน dc_params.m\n', abs(p(1)), p(2));
  figure('Name','Current cal'); plot(I_meter, T.VI, 'o', I_meter, polyval(p, I_meter), '-'); grid on
  xlabel('Current from multimeter (A)'); ylabel('Sensor voltage (V)'); title('WCS1700 calibration');
  sv(figDir, 'S1b_current_cal');
else
  fprintf('ยังไม่ได้ใส่ I_meter หรือจำนวนไม่เท่าจำนวนขั้น (%d ขั้น)\n', height(T));
end

%% ส่วนที่ 2: ตรวจค่าเครื่องชั่งที่ใส่ไว้ (ไฟล์ B_*)  กรัม -> N.m
% ใช้เช็กว่าใส่ครบ เรียงถูก และแรงบิดเพิ่มตาม duty (ถ้าไม่เพิ่ม ให้เช็กทิศ/ค่าที่จด)
Bf0 = listRuns(dataDir, 'B');
for k = 1:numel(Bf0)
  R  = loadRun(Bf0(k).path, P);
  assert(~isempty(R.meta.scale_g), '%s ไม่มี scale_g ใส่ใหม่: save_run(''%s'', [..กรัม..])', Bf0(k).name, Bf0(k).name);
  T  = steps(R, skip, P); T = T(T.duty_cmd ~= 0, :);
  T.grams = T.tau/(P.g*P.r_arm)*1000;
  fprintf('\n%s  (r_arm = %.3f m)\n', Bf0(k).name, P.r_arm);
  disp(T(:, {'duty_cmd','grams','tau','I'}))
end

%% ส่วนที่ 3: การทดลอง A  ไม่มีโหลด กวาด duty ที่ความถี่ PWM ต่าง ๆ
Af = listRuns(dataDir, 'A');
fA = unique([Af.freq]);
GA = cell(size(fA));
figure('Name','A: speed & current vs duty');
for i = 1:numel(fA)
  T = table();
  for k = find([Af.freq] == fA(i))
    T = [T; absT(steps(loadRun(Af(k).path, P), skip, P))]; %#ok<AGROW>
  end
  GA{i} = agg(T);
  G = GA{i};
  subplot(2,1,1); errorbar(G.duty_eff, rpm(G.w), rpm(G.w_sd), 'o-', 'DisplayName', sprintf('%g Hz', fA(i))); hold on
  subplot(2,1,2); errorbar(G.duty_eff, G.I, G.I_sd, 'o-', 'DisplayName', sprintf('%g Hz', fA(i))); hold on
  fprintf('\nPWM %g Hz (no load)\n', fA(i)); disp(G(:, {'duty_eff','w','w_sd','I','I_sd','n'}))
end
subplot(2,1,1); grid on; ylabel('Speed (rpm)'); title('No-load speed vs duty'); legend('Location','northwest')
subplot(2,1,2); grid on; ylabel('Current (A)'); xlabel('Duty cycle (%)'); title('No-load current vs duty'); legend('Location','northwest')
sv(figDir, 'S3_A_speed_current_vs_duty');

%% ส่วนที่ 4: การทดลอง B  Stall torque, Stall current, Kt
Bf = listRuns(dataDir, 'B');
fB = unique([Bf.freq]);
GB = cell(size(fB));
figure('Name','B: stall');
for i = 1:numel(fB)
  T = table();
  for k = find([Bf.freq] == fB(i))
    T = [T; absT(steps(loadRun(Bf(k).path, P), skip, P))]; %#ok<AGROW>
  end
  T = T(T.duty_cmd ~= 0, :);                % ขั้น 0% คือช่วงพักให้มอเตอร์เย็น
  assert(any(T.tau > 0), 'ไม่มีค่าแรงบิด: ยังไม่ได้ใส่ scale_g ใน save_run ของรอบ B');
  G = agg(T); GB{i} = G;
  Vm = G.duty_eff/100*P.Vs;
  pK = polyfit(G.I, G.tau, 1);              % tau = Kt*I + c
  Rm = mean(Vm./G.I);                       % ตอน stall: V = I*R
  fprintf('\nPWM %g Hz (stall)\n', fB(i)); disp(G(:, {'duty_eff','tau','tau_sd','I','I_sd','n'}))
  fprintf('Kt = %.4f N.m/A (slope tau-I),  R = %.2f ohm (V/I_stall)\n', pK(1), Rm);
  fprintf('Stall torque ที่ duty สูงสุด (%.0f%% = %.1f V) = %.4f N.m, I_stall = %.3f A\n', ...
    G.duty_eff(end), Vm(end), G.tau(end), G.I(end));
  subplot(1,2,1); errorbar(G.I, G.tau, G.tau_sd, 'o', 'DisplayName', sprintf('%g Hz', fB(i))); hold on
  xx = linspace(0, max(G.I)*1.05, 50); plot(xx, polyval(pK, xx), '-', 'DisplayName', sprintf('fit Kt=%.3f', pK(1)));
  subplot(1,2,2); plot(Vm, G.tau, 'o-', 'DisplayName', sprintf('%g Hz', fB(i))); hold on
end
subplot(1,2,1); grid on; xlabel('Stall current (A)'); ylabel('Stall torque (N.m)'); title('K_t from stall test'); legend('Location','northwest')
subplot(1,2,2); grid on; xlabel('Motor voltage (V)'); ylabel('Stall torque (N.m)'); title('Stall torque vs voltage'); legend('Location','northwest')
sv(figDir, 'S4_B_stall_Kt');

% Ke จากรอบไม่มีโหลด: Ke = (V - R*I0)/w0  (ใช้ R จากความถี่แรกที่มี B)
if ~isempty(GA) && ~isempty(GB)
  G0 = GA{1}; G0 = G0(G0.duty_eff > 0 & G0.w > 0.5, :);
  GBr = GB{1}; Rm = mean(GBr.duty_eff/100*P.Vs ./ GBr.I);
  Ke = (G0.duty_eff/100*P.Vs - Rm*G0.I)./G0.w;
  fprintf('Ke = %.4f V.s/rad (เฉลี่ย, SD %.4f)  เทียบกับ Kt ข้างบน (ควรใกล้กัน)\n', mean(Ke), std(Ke));
end

%% ส่วนที่ 5: กราฟ Motor Characteristic จาก no-load (A) + stall (B)
% เส้นตรงระหว่างจุดไม่มีโหลด (tau=0, w0, I0) กับจุด stall (tau_s, w=0, I_s)
fMain = fB(1);                              % แก้ได้: ความถี่ที่จะใช้วาด
iA = find(fA == fMain, 1); if isempty(iA), iA = 1; end
iB = find(fB == fMain, 1);
CH = charTable(GA{iA}, GB{iB}, P.Vs);
disp(CH)
figure('Name','Motor characteristic');
for k = 1:height(CH)
  c = CH(k,:);
  tau = linspace(0, c.tau_s, 200);
  w   = c.w0*(1 - tau/c.tau_s);
  I   = c.I0 + (c.I_s - c.I0)*tau/c.tau_s;
  Po  = tau.*w;  Pi = c.V*I;  eta = 100*Po./Pi;
  lb  = sprintf('%.0f%% (%.1f V)', c.duty, c.V);
  subplot(2,2,1); plot(tau, rpm(w), 'DisplayName', lb); hold on
  subplot(2,2,2); plot(tau, I,      'DisplayName', lb); hold on
  subplot(2,2,3); plot(tau, Po,     'DisplayName', lb); hold on
  subplot(2,2,4); plot(tau, eta,    'DisplayName', lb); hold on
end
subplot(2,2,1); grid on; xlabel('Torque (N.m)'); ylabel('Speed (rpm)');   title('Speed vs Torque'); legend
subplot(2,2,2); grid on; xlabel('Torque (N.m)'); ylabel('Current (A)');   title('Current vs Torque')
subplot(2,2,3); grid on; xlabel('Torque (N.m)'); ylabel('Output power (W)'); title('Power vs Torque')
subplot(2,2,4); grid on; xlabel('Torque (N.m)'); ylabel('Efficiency (%)'); title('Efficiency vs Torque')
sv(figDir, 'S5_motor_characteristic');
c = CH(end,:);
fprintf('\nที่ %.1f V: ประสิทธิภาพสูงสุด %.1f %% ที่ tau = %.4f N.m, %.1f rpm, I = %.3f A\n', ...
  c.V, c.eta_max, c.tau_at_eta, rpm(c.w_at_eta), c.I_at_eta);
fprintf('            กำลังกลสูงสุด %.3f W ที่ tau = tau_s/2 = %.4f N.m\n', c.Pmax, c.tau_s/2);

%% ส่วนที่ 6: ประสิทธิภาพสูงสุดกับ duty ที่ความถี่ PWM ต่าง ๆ
figure('Name','Efficiency vs duty & frequency');
for i = 1:numel(fA)
  iB = find(fB == fA(i), 1);
  note = '';
  if isempty(iB), [~, iB] = min(abs(fB - fA(i))); note = sprintf(' (stall จาก %g Hz)', fB(iB)); end
  CH = charTable(GA{i}, GB{iB}, P.Vs);
  plot(CH.duty, CH.eta_max, 'o-', 'DisplayName', [sprintf('%g Hz', fA(i)) note]); hold on
  fprintf('PWM %g Hz%s: eta_max = %s %%\n', fA(i), note, mat2str(round(CH.eta_max', 1)));
end
grid on; xlabel('Duty cycle (%)'); ylabel('Maximum efficiency (%)');
title('Maximum efficiency vs duty at each PWM frequency'); legend('Location','southeast')
sv(figDir, 'S6_efficiency_vs_duty_freq');

%% ส่วนที่ 7: Sign-Magnitude (A) vs Locked Anti-Phase (L)
Lf = listRuns(dataDir, 'L');
fL = Lf(1).freq;
T = table();
for k = find([Lf.freq] == fL), T = [T; steps(loadRun(Lf(k).path, P), skip, P)]; end %#ok<AGROW>
GL = agg(T);
iA = find(fA == fL, 1); if isempty(iA), iA = 1; end
GS = GA{iA};
figure('Name','SM vs LAP');
subplot(2,1,1);
plot(GS.duty_cmd, rpm(GS.w), 'o-', 'DisplayName', 'Sign-Magnitude'); hold on
plot(GL.duty_cmd, rpm(GL.w), 's-', 'DisplayName', 'Locked Anti-Phase'); grid on
xlabel('Commanded duty (%)'); ylabel('Speed (rpm)'); title(sprintf('Speed vs duty (%g Hz)', fL)); legend('Location','northwest')
subplot(2,1,2);
plot(GS.duty_cmd, GS.I_rms, 'o-', 'DisplayName', 'SM: current ripple (RMS)'); hold on
plot(GL.duty_cmd, GL.I_rms, 's-', 'DisplayName', 'LAP: current ripple (RMS)'); grid on
xlabel('Commanded duty (%)'); ylabel('Current ripple RMS (A)'); title('Current ripple'); legend
sv(figDir, 'S7_SM_vs_LAP');
[~, k0] = min(abs(GL.duty_cmd - 50));
fprintf('LAP ที่ duty 50%%: %.1f rpm, I เฉลี่ย %.3f A, I ripple RMS %.3f A\n', rpm(GL.w(k0)), GL.I(k0), GL.I_rms(k0));
fprintf('SM  ที่ duty 0%%:  %.1f rpm, I เฉลี่ย %.3f A, I ripple RMS %.3f A\n', rpm(GS.w(1)), GS.I(1), GS.I_rms(1));

%% ส่วนที่ 8: FFT ของความเร็ว (ไฟล์ E_fXXXX_dYY_r*: duty คงที่)
Ef = listRuns(dataDir, 'E');
figure('Name','FFT speed');
for k = 1:numel(Ef)
  R  = loadRun(Ef(k).path, P);
  x  = R.w(R.t > skip);
  Fs = 1/median(diff(R.t));
  [f, A] = spec(x, Fs);
  fr = abs(mean(x))/(2*pi);                % ความถี่การหมุนของเพลา (Hz)
  fa = abs(Ef(k).freq - round(Ef(k).freq/Fs)*Fs);   % ความถี่ PWM ที่ alias ลงมา
  subplot(numel(Ef), 1, k); semilogy(f, A); grid on; hold on
  xline(fr, '--', 'shaft'); xline(fa, ':', 'PWM alias');
  ylabel('|\omega| (rad/s)'); title(sprintf('%s  (Fs = %.0f Hz, shaft %.2f Hz, PWM alias %.0f Hz)', ...
    strrep(Ef(k).name, '_', '\_'), Fs, fr, fa));
  [~, ip] = max(A(f > 0.5)); fp = f(f > 0.5); fprintf('%s: peak ที่ %.2f Hz\n', Ef(k).name, fp(ip));
end
xlabel('Frequency (Hz)'); sv(figDir, 'S8_FFT_speed');

%% ส่วนที่ 9: LPF ของความเร็ว (กรองแบบออฟไลน์ ลองหลาย fc ได้โดยไม่ต้องรันใหม่)
fcList = [2 5 10 20 50];                   % แก้: ความถี่ตัดที่อยากเทียบ (Hz)
R  = loadRun(Ef(1).path, P);               % ใช้ไฟล์ E ไฟล์แรก
x  = R.w; t = R.t;
figure('Name','LPF time'); plot(t, rpm(x), 'Color', [0.7 0.7 0.7], 'DisplayName', 'raw'); hold on
res = zeros(numel(fcList), 3);
for k = 1:numel(fcList)
  a  = 1 - exp(-2*pi*fcList(k)*P.Ts);
  y  = filter(a, [1 -(1-a)], x);
  plot(t, rpm(y), 'LineWidth', 1.2, 'DisplayName', sprintf('fc = %g Hz', fcList(k)));
  ss = t > skip + 5/fcList(k);
  res(k,:) = [fcList(k), std(rpm(y(ss))), 1000*(1-a)/a*P.Ts];
end
grid on; xlabel('Time (s)'); ylabel('Speed (rpm)'); title('Raw vs low-pass filtered speed'); legend
sv(figDir, 'S9a_LPF_time');
fprintf('SD ของความเร็วดิบ = %.3f rpm\n', std(rpm(x(t > skip))));
disp(array2table(res, 'VariableNames', {'fc_Hz','SD_rpm','delay_ms'}))

% Bode ของตัวกรอง (คำนวณตรงจากสมการ ไม่ต้องใช้ Control Toolbox)
fb = logspace(-1, log10(1/(2*P.Ts)), 400);
figure('Name','LPF Bode');
for k = 1:numel(fcList)
  a = 1 - exp(-2*pi*fcList(k)*P.Ts);
  z = exp(1j*2*pi*fb*P.Ts);
  H = a ./ (1 - (1-a)./z);
  subplot(2,1,1); semilogx(fb, 20*log10(abs(H)), 'DisplayName', sprintf('fc = %g Hz', fcList(k))); hold on
  subplot(2,1,2); semilogx(fb, angle(H)*180/pi); hold on
end
subplot(2,1,1); grid on; yline(-3, '--', '-3 dB'); ylabel('Magnitude (dB)'); title('Bode plot of 1st-order discrete LPF'); legend('Location','southwest')
subplot(2,1,2); grid on; ylabel('Phase (deg)'); xlabel('Frequency (Hz)')
sv(figDir, 'S9b_LPF_bode');

% สเปกตรัมก่อนและหลังกรอง (fc ในโมเดล)
Fs = 1/median(diff(t)); y = filter(alpha, [1 -(1-alpha)], x);
[f1, A1] = spec(x(t > skip), Fs); [f2, A2] = spec(y(t > skip), Fs);
figure('Name','FFT before/after'); semilogy(f1, A1, f2, A2); grid on
xlabel('Frequency (Hz)'); ylabel('|\omega| (rad/s)'); legend('raw', sprintf('LPF fc = %g Hz', fc));
title('Spectrum before and after filtering'); sv(figDir, 'S9c_FFT_before_after');

%% ===================== ฟังก์ชันช่วย (ไม่ต้องแก้) =====================
function F = listRuns(d, prefix)
L = dir(fullfile(d, [prefix '_*.mat']));
assert(~isempty(L), 'ไม่พบไฟล์ %s_*.mat ในโฟลเดอร์ data', prefix);
F = struct('name', {}, 'path', {}, 'freq', {});
for k = 1:numel(L)
  [~, nm] = fileparts(L(k).name);
  tok = regexp(nm, '_f(\d+)', 'tokens', 'once');
  fq = NaN; if ~isempty(tok), fq = str2double(tok{1}); end
  F(end+1) = struct('name', nm, 'path', fullfile(d, L(k).name), 'freq', fq); %#ok<AGROW>
end
end

function R = loadRun(f, P)
S = load(f);
g = @(ts) double(squeeze(ts.Data(:)));
R.t    = double(S.w_rads.Time(:)); R.t = R.t - R.t(1);
R.w    = g(S.w_rads);
R.VI   = g(S.adcI)/P.Nadc*P.Vref;
R.I    = (R.VI - P.V_I0)/P.S_I;                 % คำนวณใหม่ด้วยค่า calibrate ล่าสุด
d      = g(S.duty_pct);
R.meta = S.meta;
if ~isfield(R.meta, 'scale_g'), R.meta.scale_g = []; end
if isfield(S.meta, 'drive_mode') && S.meta.drive_mode == 2
  R.deff = 2*d - 100;
else
  R.deff = d;
end
n = min([numel(R.t) numel(R.w) numel(R.I) numel(R.deff)]);
for fn = {'t','w','VI','I','deff'}, R.(fn{1}) = R.(fn{1})(1:n); end
end

function T = steps(R, skip, P)
% แบ่งข้อมูลตามขั้นของ Sweep แล้วเฉลี่ยช่วงนิ่งของแต่ละขั้น
m = R.meta; sd = m.sweep_duty; h = m.sweep_hold; n = numel(sd);
J = floor(R.t(end)/h);
rows = zeros(0, 11);
for j = 1:J
  idx = R.t >= (j-1)*h + skip & R.t < j*h;
  if nnz(idx) < 20, continue; end
  k = mod(j-1, n) + 1;
  I = R.I(idx);
  rows(end+1,:) = [sd(k), mean(R.deff(idx)), mean(R.w(idx)), std(R.w(idx)), ...
    mean(I), std(I), sqrt(mean((I - mean(I)).^2)), tauStep(m, k, P), 0, ...
    mean(R.VI(idx)), j]; %#ok<AGROW>
end
T = array2table(rows, 'VariableNames', {'duty_cmd','duty_eff','w','w_sd','I','I_sd', ...
  'I_rms','tau','tau_sd','VI','step'});
end

function t = tauStep(m, k, P)
% แรงบิดของขั้นที่ k ใน sweep_duty จากกรัมที่เครื่องชั่งอ่าน
t = 0;
if ~isfield(m, 'scale_g') || isempty(m.scale_g), return; end
sd = m.sweep_duty; nz = find(sd ~= 0); gr = m.scale_g(:)';
if numel(gr) == numel(sd)
  gk = gr(k);
elseif numel(gr) == numel(nz)
  j = find(nz == k, 1);
  if isempty(j), gk = 0; else, gk = gr(j); end
else
  error('จำนวน scale_g (%d) ไม่ตรงกับ sweep_duty (%d ขั้น, %d ขั้นที่ไม่ใช่ 0)', numel(gr), numel(sd), numel(nz));
end
t = gk/1000*P.g*P.r_arm;          % ใช้ r_arm ล่าสุดใน dc_params (แก้แล้วรันส่วนที่ 0 ใหม่ได้)
end

function T = absT(T)
% Sign-Magnitude: ใช้ขนาด (ทิศไม่สำคัญ)
for v = {'duty_cmd','duty_eff','w','I','tau'}, T.(v{1}) = abs(T.(v{1})); end
end

function G = agg(T)
% รวมทุกขั้นที่ duty เท่ากัน (ซ้ำหลายรอบ/หลายไฟล์) -> ค่าเฉลี่ย และ SD ระหว่างรอบ
[u, ~, g] = unique(round(T.duty_cmd, 3));
G = table(u, 'VariableNames', {'duty_cmd'});
for v = {'duty_eff','w','I','tau','I_rms'}
  x = T.(v{1});
  G.(v{1}) = accumarray(g, x, [], @mean);
  G.([v{1} '_sd']) = accumarray(g, x, [], @(z) std(z));
end
G.n = accumarray(g, 1);
end

function CH = charTable(GA, GB, Vs)
% จับคู่ duty ที่มีทั้ง no-load และ stall แล้วคำนวณจุดประสิทธิภาพสูงสุด
[dd, ia, ib] = intersect(round(GA.duty_cmd), round(GB.duty_cmd));
keep = dd > 0;
dd = dd(keep); ia = ia(keep); ib = ib(keep);
n = numel(dd); z = zeros(n,1);
CH = table(dd, z, z, z, z, z, z, z, z, z, z, 'VariableNames', ...
  {'duty','V','w0','I0','tau_s','I_s','eta_max','tau_at_eta','w_at_eta','I_at_eta','Pmax'});
for k = 1:n
  V = GB.duty_eff(ib(k))/100*Vs;
  w0 = GA.w(ia(k)); I0 = GA.I(ia(k)); ts = GB.tau(ib(k)); Is = GB.I(ib(k));
  tau = linspace(0, ts, 2000);
  w = w0*(1 - tau/ts); I = I0 + (Is - I0)*tau/ts;
  eta = 100*(tau.*w)./(V*I);
  [em, j] = max(eta);
  CH{k, 2:end} = [V, w0, I0, ts, Is, em, tau(j), w(j), I(j), w0*ts/4];
end
end

function [f, A] = spec(x, Fs)
x = x(:) - mean(x); N = numel(x);
wd = 0.5 - 0.5*cos(2*pi*(0:N-1)'/(N-1));     % Hann window
X = fft(x.*wd);
M = floor(N/2);
A = 2*abs(X(1:M))/sum(wd);
f = (0:M-1)'*Fs/N;
end

function sv(d, name)
f = fullfile(d, [name '.png']);
try, exportgraphics(gcf, f, 'Resolution', 200); catch, saveas(gcf, f); end
fprintf('  บันทึกรูป %s\n', f);
end
