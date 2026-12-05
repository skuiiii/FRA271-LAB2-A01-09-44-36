function lab21_run(varargin)
%% lab21_run  รันทดลอง Lab 2.1 ด้วยคำสั่งเดียว + สร้างตาราง CSV ใน tables_new/
%  lab21_run            ทำ Z -> A -> E -> B     lab21_run('Z')  ทำเฉพาะรอบ Z  (ใช้ร่วมกันได้ เช่น lab21_run('Z','A'))
% ก่อนเริ่ม: เปิดโมเดล DC_Lab.slx ไว้ ตั้งพอร์ต COM แล้ว และกด Stop ถ้ากำลังรันอยู่
cfg.freqsA  = [500 2000 10000];  cfg.repsA = 3;
cfg.freqsB  = 2000;              cfg.repsB = 3;
cfg.freqsE  = [100 200 400 2000 20000];
cfg.duties  = 10:10:100;         cfg.hold    = 6;
cfg.coolHi  = 20;                cfg.coolLo  = 6;

mdl   = 'DC_Lab';
here  = fileparts(which('lab21_run'));
addpath(here);  cd(here);
phases = varargin;
if isempty(phases), phases = {'Z','A','E','B'}; end
phases = cellfun(@(p) upper(char(p)), phases, 'UniformOutput', false);
assert(all(ismember(phases, {'Z','A','E','B'})), 'ชื่อรอบต้องเป็น Z, A, E หรือ B เท่านั้น');
if ~bdIsLoaded(mdl), open_system(fullfile(here, [mdl '.slx'])); end
sw = [mdl '/Manual_or_Sweep'];

while true
  s = strtrim(input('แรงดันที่วัดได้ที่ VB+/VB- ของไดรเวอร์ (V) [กด Enter = 12]: ', 's'));
  if isempty(s), Vs_meas = 12; break; end
  Vs_meas = str2double(strrep(s, ',', '.'));      % รับ 11,8 เป็น 11.8
  if isfinite(Vs_meas) && Vs_meas > 0, break; end
  disp('  ต้องเป็นตัวเลขมากกว่า 0');
end
if Vs_meas > 15, error('Vs = %.1f V สูงเกินไป หยุดก่อน ให้ถาม TA', Vs_meas); end
ov = struct('Vs', Vs_meas);
if isfile(fullfile(here,'override.mat'))        % ถ้าข้ามรอบ Z ให้ใช้ V_I0 เดิม
  old = load(fullfile(here,'override.mat'));
  if isfield(old,'V_I0'), ov.V_I0 = old.V_I0; end
end
save(fullfile(here,'override.mat'), '-struct', 'ov');
try
  set_param([mdl '/PWM Range'], 'Value', '0');
catch err
  warning('ตั้ง PWM Range = 0 ไม่ได้: %s', err.message);
end
set_param(sw, 'sw', '0');
fprintf('\nเริ่มทดลอง Vs = %.1f V   ลำดับรอบ: %s\n', Vs_meas, strjoin(phases, ' -> '));

for ph = phases
  switch ph{1}
    case 'Z'
      waitEnter('[รอบ Z] ปล่อยเพลามอเตอร์ให้หมุนอิสระ ห้ามแตะ');
      runOne(mdl, 'Z_r1', [0 0], 6, 10, 2000, [], true);
      Zs  = load(fullfile(here, 'data', 'Z_r1.mat'));
      tz = double(Zs.adcI.Time(:));
      az = double(Zs.adcI.Data(:));
      az = az(tz >= tz(1) + 1);                      % ตัดช่วงเริ่มต้น 1 วินาที
      evalin('base', 'dc_params');                   % ใช้ค่า ADC ชุดเดียวกับ makeTables
      ov.V_I0 = mean(az) * evalin('base','Vref') / evalin('base','Nadc');
      save(fullfile(here, 'override.mat'), '-struct', 'ov');
      fprintf('  V_I0 = %.4f V  (บันทึกใน override.mat แล้ว)\n', ov.V_I0);

    case 'A'
      waitEnter('[รอบ A] ปล่อยเพลามอเตอร์ให้หมุนอิสระ (ไม่มีโหลด)');
      d  = cfg.duties;
      dA = [reshape([zeros(1,numel(d)); d], 1, []) 0];
      for f = cfg.freqsA
        for r = 1:cfg.repsA
          tag = sprintf('A_f%d_r%d', f, r);
          fprintf('\n[%s] PWM %d Hz  ประมาณ %d วินาที\n', tag, f, cfg.hold*numel(dA));
          runOne(mdl, tag, dA, cfg.hold, cfg.hold*numel(dA), f, [], false);
          pause(5);
        end
      end

    case 'E'
      waitEnter('[รอบ E] ปล่อยเพลามอเตอร์ให้หมุนอิสระ');
      for f = cfg.freqsE
        tag = sprintf('E_f%d_d60_r1', f);
        fprintf('\n[%s] duty 60%% ที่ PWM %d Hz  (20 วินาที)\n', tag, f);
        runOne(mdl, tag, [60 0], 20, 23, f, [], false);
        pause(5);
      end

    case 'B'
      fprintf('\n[รอบ B] วางแขนกดเครื่องชั่ง (ตั้งฉาก) แล้ว Tare เครื่องชั่ง\n');
      waitEnter('ยึดมอเตอร์ให้แน่น เอามือออกจากแขน');
      for f = cfg.freqsB
        for r = 1:cfg.repsB
          for D = cfg.duties
            tag = sprintf('B_f%d_d%03d_r%d', f, D, r);
            if isfile(fullfile(here, 'data', [tag '.mat']))
              fprintf('[%s] มีข้อมูลแล้ว ข้ามรอบนี้\n', tag);  continue;
            end
            fprintf('\n[%s] duty %d%%  PWM %d Hz  -- ดูเครื่องชั่งตอนมีเสียงบี๊บ (วินาทีที่ 3-5)\n', tag, D, f);
            runOne(mdl, tag, [D 0], cfg.hold, cfg.hold+2, f, [3 5], false);
            while true
              x = str2double(input('  พิมพ์ค่าเครื่องชั่งที่อ่านได้ (กรัม): ', 's'));
              if ~isnan(x) && x >= 0, break; end
              disp('  ต้องเป็นตัวเลข');
            end
            save_run(tag, x);
            if D >= 70, pause(cfg.coolHi); else, pause(cfg.coolLo); end
          end
        end
      end
  end
end

fprintf('\nเก็บข้อมูลครบ กำลังสร้างตาราง...\n');
makeTables(here);
end

%% ---------------------------------------------------------------------
function runOne(mdl, tag, duties, hold, T, freq, cue, isZ)
if isfile(fullfile(fileparts(which('lab21_run')), 'data', [tag '.mat'])) && isempty(cue) && ~isZ
  fprintf('[%s] มีข้อมูลแล้ว ข้ามรอบนี้\n', tag);  return;
end
sw = [mdl '/Manual_or_Sweep'];
assignin('base', 'sweep_duty', duties);
assignin('base', 'sweep_hold', hold);
assignin('base', 'pwm_freq',  freq);
set_param(sw, 'sw', '0');
set_param(mdl, 'StopTime', 'inf');
try
  set_param(mdl, 'EnablePacing', 'on', 'PacingRate', 1);   % เวลาจำลองตรงกับเวลาจริง
catch
  warning('เปิด Simulation Pacing จากสคริปต์ไม่ได้ ให้เช็กในโมเดล');
end
evalin('base', 'clear duty_eff');                 % กันอ่านค่าค้างจากรอบก่อน
cl = onCleanup(@() safeStop(mdl)); %#ok<NASGU>
set_param(mdl, 'SimulationCommand', 'start');
t0 = tic;  started = false;
while toc(t0) < 40
  if strcmp(get_param(mdl,'SimulationStatus'), 'running') && get_param(mdl,'SimulationTime') > 0.3
    started = true; break;
  end
  pause(0.1);
end
if ~started
  error('Simulink ไม่เริ่มเดิน/ไม่ได้เชื่อมต่อบอร์ด เช็กพอร์ต COM และสาย USB แล้วลองใหม่');
end
cued = false(1, numel(cue));
while get_param(mdl, 'SimulationTime') < T
  if ~strcmp(get_param(mdl,'SimulationStatus'), 'running')
    error('การจำลองหยุดกลางคัน');
  end
  if toc(t0) > 3*T + 60, error('หมดเวลารอ'); end
  st = get_param(mdl, 'SimulationTime');
  for q = 1:numel(cue)
    if ~cued(q) && st >= cue(q)
      cued(q) = true;  beep;  fprintf('   >>> อ่านเครื่องชั่งตอนนี้ (t = %.1f s)\n', st);
    end
  end
  pause(0.05);
end
set_param(mdl, 'SimulationCommand', 'stop');
tStop = tic;
while ~strcmp(get_param(mdl,'SimulationStatus'), 'stopped')
  if toc(tStop) > 20, error('สั่ง Stop แล้วแต่โมเดลไม่หยุด ให้ตัดไฟมอเตอร์ก่อน'); end
  pause(0.2);
end
pause(0.5);
if ~isZ
  dE = evalin('base', 'duty_eff');
  if max(double(dE.Data(:))) < 0.5*max(duties)
    warning('sweep ไม่ทำงาน (duty ที่บอร์ดได้สูงสุด %.1f%% แต่สั่ง %g%%) เช็กสวิตช์ Manual_or_Sweep', ...
      max(double(dE.Data(:))), max(duties));
  end
end
if isempty(cue), save_run(tag); end
end

function safeStop(mdl)
try
  if strcmp(get_param(mdl,'SimulationStatus'), 'running')
    set_param([mdl '/PWM Range'], 'Value', '0');
    set_param([mdl '/Manual_or_Sweep'], 'sw', '1');
    pause(0.7);
    set_param(mdl, 'SimulationCommand', 'stop');
  end
catch
end
end

function waitEnter(msg)
fprintf('\n%s\n', msg);
input('กด Enter เมื่อพร้อม ', 's');
end

%% ---------------------------------------------------------------------
function makeTables(here)
% รวมข้อมูลใน data/ เป็น CSV ใน tables_new/
evalin('base', 'dc_params');
Vref = evalin('base','Vref');  Nadc = evalin('base','Nadc');  V_I0 = evalin('base','V_I0');
S_I  = evalin('base','S_I');   Vs   = evalin('base','Vs');    g_acc = evalin('base','g_acc');
r_arm = evalin('base','r_arm'); Ts  = evalin('base','Ts');
ovf = fullfile(here, 'override.mat');
if isfile(ovf)
  O = load(ovf);
  if isfield(O,'Vs'),   Vs   = O.Vs;   end
  if isfield(O,'V_I0'), V_I0 = O.V_I0; end
end
fprintf('ใช้ Vs = %.2f V, V_I0 = %.4f V, S_I = %.4f V/A\n', Vs, V_I0, S_I);
K = 1;                                    % ตัวคูณสเกล Encoder จาก check_encoder
calf = fullfile(here, 'encoder_cal.mat');
if isfile(calf), C = load(calf); K = C.K; end
fprintf('สเกล Encoder: rpm ในตาราง = rpm ดิบ / %.3f\n', K);
dataDir = fullfile(here, 'data');
outDir  = fullfile(here, 'tables_new');
if ~isfolder(outDir), mkdir(outDir); end
skip   = 2;
fcList = [2 5 10 20];

files = dir(fullfile(dataDir, '*.mat'));
assert(~isempty(files), 'ไม่พบไฟล์ใน %s', dataDir);
runRows = {}; zRows = {}; stepRows = {}; fftRows = {}; lpfRows = {};

for k = 1:numel(files)
  tag = erase(files(k).name, '.mat');
  S = load(fullfile(files(k).folder, files(k).name));
  if ~all(isfield(S, {'meta','w_rads','rpm','adcI','duty_eff'}))
    warning('ข้าม %s: ข้อมูลไม่ครบ', files(k).name);  continue;
  end
  m  = S.meta;
  t  = double(S.w_rads.Time(:));
  getv = @(nm) interp1(double(S.(nm).Time(:)), double(squeeze(S.(nm).Data)), t, 'linear', 'extrap');
  rpmv  = getv('rpm') / K;                  % ไฟล์ .mat ยังเก็บค่าดิบ
  adc   = getv('adcI');
  dutyE = getv('duty_eff');
  Vadc  = adc*Vref/Nadc;
  Iv    = (Vadc - V_I0)/S_I;
  Pin   = (dutyE*Vs/100).*Iv;
  typ   = tag(1);
  runRows(end+1,:) = {tag, typ, m.pwm_freq, m.drive_mode, t(end)-t(1), m.when}; %#ok<AGROW>

  if typ == 'Z'
    zRows(end+1,:) = {tag, mean(adc), mean(Vadc), std(Vadc), numel(t)}; %#ok<AGROW>
  elseif any(typ == 'ABL')
    sd = m.sweep_duty(:)'; hs = m.sweep_hold; n = numel(sd);
    sg = nan(1, n);
    if isfield(m,'scale_g') && ~isempty(m.scale_g)
      if numel(m.scale_g) == n, sg = m.scale_g(:)';
      else, sg(sd ~= 0) = m.scale_g(:)'; end
    end
    ncyc = ceil((t(end)-t(1))/(n*hs));
    for c = 1:ncyc
      for j = 1:n
        t0 = t(1) + ((c-1)*n + (j-1))*hs + skip;  t1 = t(1) + ((c-1)*n + j)*hs;
        if t1 > t(end), break; end
        ix = (t >= t0) & (t < t1);
        tau = sg(j)/1000*g_acc*r_arm;
        if m.drive_mode == 2, expd = 2*sd(j) - 100; else, expd = sd(j); end
        dm = mean(dutyE(ix));
        Pin_m  = mean(Pin(ix));
        Pout   = tau * abs(mean(rpmv(ix))) * 2*pi/60;
        eta    = NaN;  if Pin_m > 0, eta = 100*Pout/Pin_m; end
        stepRows(end+1,:) = {tag, typ, m.pwm_freq, m.drive_mode, c, j, sd(j), ...
          dm, abs(dm - expd) < 5, mean(rpmv(ix)), std(rpmv(ix)), mean(Iv(ix)), std(Iv(ix)), ...
          Pin_m, sg(j), tau, Pout, eta}; %#ok<AGROW>
      end
    end
  elseif typ == 'E'
    ix = (t >= t(1) + skip) & (t < t(1) + m.sweep_hold);
    x  = rpmv(ix);  Fs = 1/mean(diff(t));  N = numel(x);
    w  = 0.5 - 0.5*cos(2*pi*(0:N-1)'/(N-1));
    X  = abs(fft((x - mean(x)).*w))/sum(w)*2;
    f  = (0:N-1)'*Fs/N;
    h  = 2:floor(N/2)-1;
    pk = h(X(h) > X(h-1) & X(h) >= X(h+1));
    [~, o] = sort(X(pk), 'descend');  pk = pk(o(1:min(5, numel(o))));
    fal = abs(m.pwm_freq - round(m.pwm_freq/Fs)*Fs);
    for r = 1:numel(pk)
      fftRows(end+1,:) = {tag, m.pwm_freq, r, f(pk(r)), X(pk(r)), fal, Fs}; %#ok<AGROW>
    end
    for fc = fcList
      a = 1 - exp(-2*pi*fc/Fs);                % ใช้อัตราสุ่มจริงของข้อมูล
      y = filter(a, [1 -(1-a)], x, (1-a)*x(1));
      lpfRows(end+1,:) = {tag, m.pwm_freq, fc, a, std(x), std(y), 1e3/(2*pi*fc)}; %#ok<AGROW>
    end
  end
end

if ~isempty(runRows)
  writetable(cell2table(runRows, 'VariableNames', {'tag','type','pwm_freq_Hz','drive_mode','duration_s','saved'}), fullfile(outDir,'runs.csv'));
  writetable(table(K, 'VariableNames', {'encoder_K'}), fullfile(outDir,'encoder_cal.csv'));
end
if ~isempty(zRows)
  writetable(cell2table(zRows, 'VariableNames', {'tag','adc_mean','V_mean','V_std','n'}), fullfile(outDir,'Z_offset.csv'));
end
if ~isempty(stepRows)
  Tst = cell2table(stepRows, 'VariableNames', {'tag','type','pwm_freq_Hz','drive_mode','cycle','step','duty_cmd', ...
    'duty_eff_pct','duty_match','rpm_mean','rpm_std','I_mean_A','I_std_A','Pin_W','scale_g','tau_Nm','Pout_W','eta_pct'});
  writetable(Tst, fullfile(outDir,'steps_all.csv'));
  disp(Tst(1:min(25,height(Tst)),:));
  fprintf('ขั้นที่ duty ตรงกับที่สั่ง: %d จาก %d ขั้น\n', sum(Tst.duty_match), height(Tst));
end
if ~isempty(fftRows)
  writetable(cell2table(fftRows, 'VariableNames', {'tag','pwm_freq_Hz','rank','peak_Hz','amp_rpm','alias_expected_Hz','Fs_Hz'}), fullfile(outDir,'fft_peaks.csv'));
end
if ~isempty(lpfRows)
  writetable(cell2table(lpfRows, 'VariableNames', {'tag','pwm_freq_Hz','fc_Hz','alpha','std_raw_rpm','std_lpf_rpm','delay_ms'}), fullfile(outDir,'lpf_effect.csv'));
end
fb = logspace(-1, log10(0.499/Ts), 120)';
bode = [];
for fc = fcList
  a = 1 - exp(-2*pi*fc*Ts);
  H = a ./ (1 - (1-a)*exp(-1j*2*pi*fb*Ts));
  bode = [bode; repmat(fc, numel(fb), 1), fb, 20*log10(abs(H)), angle(H)*180/pi]; %#ok<AGROW>
end
writetable(array2table(bode, 'VariableNames', {'fc_Hz','f_Hz','mag_dB','phase_deg'}), fullfile(outDir,'lpf_bode.csv'));
fprintf('\nเสร็จแล้ว ไฟล์ CSV อยู่ที่ %s\nส่งไฟล์ .csv ทั้งหมดในโฟลเดอร์นี้มาในแชต\n', outDir);
end