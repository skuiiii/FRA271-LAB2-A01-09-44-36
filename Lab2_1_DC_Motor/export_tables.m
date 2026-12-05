%% export_tables.m  รวมข้อมูลทุกรอบใน data/ เป็นตาราง CSV เพื่อส่งให้ AI วิเคราะห์
% วิธีใช้ใน Command Window:   export_tables
% ผลลัพธ์อยู่ในโฟลเดอร์ tables/ :
%   runs.csv        รายชื่อรอบ + พารามิเตอร์ที่ใช้
%   Z_offset.csv    ค่า ADC/แรงดันตอน duty 0 (หา V_I0)
%   steps_all.csv   ค่าเฉลี่ยของทุกขั้น duty ของรอบ A/B/L (ทุกรอบ sweep ในไฟล์ มีคอลัมน์ cycle)
%                   duty_match = 1 แปลว่า duty ที่บอร์ดได้จริงตรงกับที่สั่ง (ใช้กรองข้อมูลที่ sweep ทำงานจริง)
%   fft_peaks.csv   ยอดสเปกตรัม 5 อันดับแรกของรอบ E พร้อมความถี่ alias ที่คำนวณได้
%   lpf_effect.csv  ผลกรอง LPF ที่ fc ต่าง ๆ (SD ก่อน/หลัง, ดีเลย์)
%   lpf_bode.csv    Bode ของ LPF (ขนาด dB และเฟส องศา)
% ก่อนรัน: แก้ Vs, V_I0, S_I ใน dc_params.m ให้เป็นค่าจริงก่อน

dc_params;
here    = fileparts(which('export_tables'));
dataDir = fullfile(here, 'data');
outDir  = fullfile(here, 'tables');
if ~isfolder(outDir), mkdir(outDir); end
skip    = 2;                    % ตัดกี่วินาทีแรกของแต่ละขั้น
fcList  = [2 5 10 20];          % ค่า fc ของ LPF ที่จะลอง (Hz)

files = dir(fullfile(dataDir, '*.mat'));
assert(~isempty(files), 'ไม่พบไฟล์ใน %s (ต้อง save_run ก่อน)', dataDir);

runRows = {}; zRows = {}; stepRows = {}; fftRows = {}; lpfRows = {};

for k = 1:numel(files)
  tag = erase(files(k).name, '.mat');
  S = load(fullfile(files(k).folder, files(k).name));
  if ~isfield(S,'meta') || ~isfield(S,'w_rads'), continue; end
  m  = S.meta;
  t  = double(S.w_rads.Time(:));
  getv = @(nm) interp1(double(S.(nm).Time(:)), double(squeeze(S.(nm).Data)), t, 'linear', 'extrap');
  rpmv  = getv('rpm');
  rpmfv = getv('rpm_f');
  adc   = getv('adcI');
  dutyE = getv('duty_eff');
  Vadc  = adc*Vref/Nadc;                     % แรงดันที่เซนเซอร์กระแส (V)
  Iv    = (Vadc - V_I0)/S_I;                 % กระแส (A) คำนวณใหม่จาก ADC ด้วยค่าล่าสุด
  Pin   = (dutyE*Vs/100).*Iv;                % กำลังเข้า (W)
  typ   = tag(1);
  runRows(end+1,:) = {tag, typ, m.pwm_freq, m.drive_mode, t(end)-t(1), m.when}; %#ok<SAGROW>

  if typ == 'Z'
    zRows(end+1,:) = {tag, mean(adc), mean(Vadc), std(Vadc), numel(t)}; %#ok<SAGROW>

  elseif any(typ == 'ABL')
    sd = m.sweep_duty(:)'; hs = m.sweep_hold; n = numel(sd);
    sg = nan(1, n);
    if isfield(m,'scale_g') && ~isempty(m.scale_g)
      if numel(m.scale_g) == n, sg = m.scale_g(:)';
      else, sg(sd ~= 0) = m.scale_g(:)'; end
    end
    ncyc = ceil((t(end)-t(1))/(n*hs));          % จำนวนรอบ sweep ที่อยู่ในไฟล์ (ลำดับ duty วนซ้ำเอง)
    for c = 1:ncyc
      for j = 1:n
        t0 = t(1) + ((c-1)*n + (j-1))*hs + skip;  t1 = t(1) + ((c-1)*n + j)*hs;
        if t1 > t(end), break; end
        ix = (t >= t0) & (t < t1);
        tau = sg(j)/1000*g_acc*r_arm;
        if m.drive_mode == 2, expd = 2*sd(j) - 100; else, expd = sd(j); end
        dm = mean(dutyE(ix));
        stepRows(end+1,:) = {tag, typ, m.pwm_freq, m.drive_mode, c, j, sd(j), ...
          dm, abs(dm - expd) < 5, mean(rpmv(ix)), std(rpmv(ix)), mean(Iv(ix)), std(Iv(ix)), ...
          mean(Pin(ix)), sg(j), tau}; %#ok<SAGROW>
      end
    end

  elseif typ == 'E'
    ix = t >= t(1) + skip;
    x  = rpmv(ix);  xf = rpmfv(ix);  Fs = 1/mean(diff(t));  N = numel(x);
    w  = 0.5 - 0.5*cos(2*pi*(0:N-1)'/(N-1));            % หน้าต่าง Hann
    X  = abs(fft((x - mean(x)).*w))/sum(w)*2;
    f  = (0:N-1)'*Fs/N;
    h  = 2:floor(N/2)-1;
    pk = h(X(h) > X(h-1) & X(h) >= X(h+1));
    [~, o] = sort(X(pk), 'descend');  pk = pk(o(1:min(5, numel(o))));
    fal = abs(m.pwm_freq - round(m.pwm_freq/Fs)*Fs);      % ความถี่ alias ที่คาดไว้
    for r = 1:numel(pk)
      fftRows(end+1,:) = {tag, m.pwm_freq, r, f(pk(r)), X(pk(r)), fal, Fs}; %#ok<SAGROW>
    end
    for fc = fcList
      a = 1 - exp(-2*pi*fc*Ts);
      y = filter(a, [1 -(1-a)], x, (1-a)*x(1));
      lpfRows(end+1,:) = {tag, m.pwm_freq, fc, a, std(x), std(y), 1e3/(2*pi*fc)}; %#ok<SAGROW>
    end
  end
end

%% เขียนไฟล์
if ~isempty(runRows)
  writetable(cell2table(runRows, 'VariableNames', {'tag','type','pwm_freq_Hz','drive_mode','duration_s','saved'}), fullfile(outDir,'runs.csv'));
end
if ~isempty(zRows)
  writetable(cell2table(zRows, 'VariableNames', {'tag','adc_mean','V_mean','V_std','n'}), fullfile(outDir,'Z_offset.csv'));
end
if ~isempty(stepRows)
  Tst = cell2table(stepRows, 'VariableNames', {'tag','type','pwm_freq_Hz','drive_mode','cycle','step','duty_cmd', ...
    'duty_eff_pct','duty_match','rpm_mean','rpm_std','I_mean_A','I_std_A','Pin_W','scale_g','tau_Nm'});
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
% Bode ของ LPF อันดับ 1 (คำนวณจาก H(z) โดยตรง ไม่ใช้ toolbox)
fb = logspace(-1, log10(0.499/Ts), 120)';
bode = [];
for fc = fcList
  a = 1 - exp(-2*pi*fc*Ts);
  H = a ./ (1 - (1-a)*exp(-1j*2*pi*fb*Ts));
  bode = [bode; repmat(fc, numel(fb), 1), fb, 20*log10(abs(H)), angle(H)*180/pi]; %#ok<AGROW>
end
writetable(array2table(bode, 'VariableNames', {'fc_Hz','f_Hz','mag_dB','phase_deg'}), fullfile(outDir,'lpf_bode.csv'));

fprintf('\nเสร็จแล้ว ไฟล์อยู่ที่ %s\n', outDir);
fprintf('ส่งไฟล์ .csv ทั้งหมดในโฟลเดอร์นี้มาในแชต (แนบทีเดียวหลายไฟล์ได้)\n');
