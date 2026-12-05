function stp_run(varargin)
%% stp_run  เก็บข้อมูล Lab 2.2 Stepper อัตโนมัติ (สั่งมอเตอร์ + บันทึก + ทำตาราง/กราฟ)
%
%  stp_run              รันทั้งหมด C -> S -> F -> P -> A ต่อกันอัตโนมัติ (กด Enter ครั้งเดียวตอนเริ่ม)
%  stp_run('NEW')       เหมือนข้างบน แต่ย้ายข้อมูลเก่าไปโฟลเดอร์สำรองก่อน แล้วเก็บใหม่หมด
%  stp_run('C')         รอบปรับเทียบอย่างเดียว      stp_run('F','P') เลือกบางรอบได้
%  stp_run('A','REDO')  เก็บรอบ A ใหม่ (ย้ายไฟล์ A เก่าไปสำรอง)
%  stp_run('T')         ไม่สั่งมอเตอร์ สร้างตาราง/กราฟใหม่จากข้อมูลที่มี
%  stp_run(..., 'label', 'lowI')   เก็บลงชุดข้อมูลแยก (data_stp_lowI) เช่นตอนลด Vref เพื่อดูผลของกระแส
%
%  C  ปรับเทียบ step/รอบ + สเกล encoder + ทิศ      (ทำใหม่ทุกครั้ง)
%  S  การเคลื่อนที่ทีละ step ทุกโหมด
%  F  ความถี่ -> ความเร็ว ทุกโหมด
%  P  Start/Stop (pull-in) frequency ทุกโหมด
%  A  ความเร่ง -> ความถี่ที่เกิด loss step
%
%  รอบ S F P A ที่มีไฟล์ใน data_stp แล้วจะข้าม -> ถ้าไฟดับ/สะดุด สั่ง stp_run ซ้ำ จะทำต่อจากจุดเดิม
%  หยุดฉุกเฉิน: Ctrl+C (สคริปต์สั่ง EN = 1 ปิด driver ให้) หรือถอด Adapter 24V

% ---------- อ่านอาร์กิวเมนต์
args = varargin;  label = '';  fresh = false;
k = find(strcmpi(args, 'label'), 1);
if ~isempty(k), label = args{k+1}; args(k:k+1) = []; end
if any(strcmpi(args, 'NEW')), fresh = true; args(strcmpi(args, 'NEW')) = []; end
redo = any(strcmpi(args, 'REDO'));  args(strcmpi(args, 'REDO')) = [];
setappdata(0, 'stp_label', label);
phases = upper(args);
if isempty(phases), phases = {'C','S','F','P','A'}; end
if isequal(phases, {'T'}), stp_analyze; return; end
if ~isempty(label), phases(strcmp(phases, 'C')) = []; end   % ชุดเสริมใช้ค่าปรับเทียบเดิม

P = stp_params();
cd(P.here);  addpath(P.here);
if fresh && isfolder(P.dataDir)
  bak = [P.dataDir '_old_' datestr(now, 'yyyymmdd_HHMMSS')];
  movefile(P.dataDir, bak);
  fprintf('ย้ายข้อมูลเก่าไป %s แล้ว\n', bak);
end
if redo                                          % เก็บใหม่เฉพาะรอบที่ระบุ ย้ายไฟล์เก่าของรอบนั้นไปสำรอง
  bak = [P.dataDir '_old_' datestr(now, 'yyyymmdd_HHMMSS')];
  for q = 1:numel(phases)
    old = dir(fullfile(P.dataDir, [phases{q} '_*.mat']));
    if ~isempty(old) && ~isfolder(bak), mkdir(bak); end
    for z = 1:numel(old), movefile(fullfile(old(z).folder, old(z).name), bak); end
    fprintf('ย้ายไฟล์รอบ %s เก่า %d ไฟล์ไป %s\n', phases{q}, numel(old), bak);
  end
end
if ~isfolder(P.dataDir), mkdir(P.dataDir); end
logf = fullfile(P.here, ['stp_log_' datestr(now, 'yyyymmdd_HHMMSS') '.txt']);
diary(logf);  cleanDiary = onCleanup(@() diary('off')); %#ok<NASGU>

assert(isfile(fullfile(P.here, [P.mdl '.slx'])), 'ยังไม่มี %s.slx ให้รัน stp_build_model ก่อน', P.mdl);
if ~bdIsLoaded(P.mdl), open_system(fullfile(P.here, [P.mdl '.slx'])); end
stp_base_vars(P);
try, set_param([P.mdl '/PWM Range'], 'Value', '0'); set_param([P.mdl '/Manual_or_Sweep'], 'sw', '1'); catch, end
set_param([P.mdl '/EN'], 'Value', '1');

% ---------- checklist ครั้งเดียว
fprintf('\n=== Lab 2.2 Stepper  ลำดับรอบ: %s   ชุดข้อมูล: %s ===\n', strjoin(phases, ' -> '), P.dataDir);
fprintf('เวลาโดยประมาณ: %s\n', estTime(P, phases));
fprintf(['ตรวจก่อนเริ่ม\n' ...
  '  [ ] 5V_SEL = E5V , Adapter 24V เสียบ , USB เสียบ , ไฟ LD2 กระพริบ 1 Hz\n' ...
  '  [ ] DRV8825: M0 PB15  M1 PB14  M2 PB13  EN PB1  DIR PB2  STEP PC8 , สายเฟส A/B ถูกคู่\n' ...
  '  [ ] Encoder: 5V->3V3  GND->GND  A->PA7  B->PA6\n' ...
  '  [ ] ถอดก้านวัดแรงบิดออก เพลาหมุนอิสระ  ติดเทปที่ coupling (ใช้ในรอบ C)\n' ...
  '  [ ] stp_test หมุนได้แล้ว\n']);
v = str2double(input('Vref ที่ตั้งไว้ (V) เช่น 0.5 (Enter = ไม่ระบุ): ', 's'));
if ~isnan(v), setappdata(0, 'stp_ilim', 2*v); P = stp_params(); end
fprintf('Current limit = %.2f A\n', P.ilim);
input('ทุกข้อพร้อมแล้ว กด Enter เพื่อเริ่ม (จากนี้รันเองจนจบ ยืนดูมอเตอร์ไว้) ', 's');
setappdata(0, 'stp_auto', true);  cleanAuto = onCleanup(@() setappdata(0, 'stp_auto', false)); %#ok<NASGU>
cleanEN = onCleanup(@() safeStop(P.mdl)); %#ok<NASGU>

t0 = tic;
for q = 1:numel(phases)
  ph = phases{q};
  fprintf('\n------ รอบ %s  (%d/%d, ผ่านไป %.0f นาที) ------\n', ph, q, numel(phases), toc(t0)/60);
  switch ph
    case 'C', phaseC(P);
    case 'S', phaseS(P);
    case 'F', phaseF(P);
    case 'P', phaseP(P);
    case 'A', phaseA(P);
    otherwise, warning('ไม่รู้จักรอบ %s', ph);
  end
  if q < numel(phases)
    fprintf('พักให้มอเตอร์เย็น %d s (driver ปิดอยู่)\n', P.coolPause);  pause(P.coolPause);
  end
end
safeStop(P.mdl);
fprintf('\nเก็บข้อมูลเสร็จใน %.0f นาที กำลังสร้างตารางและกราฟ...\n', toc(t0)/60);
stp_analyze;
beep; pause(0.4); beep;
fprintf('\nเสร็จทั้งหมด  ถอด Adapter 24V ได้เลย  (log: %s)\n', logf);
end

%% ======================= รอบต่าง ๆ =======================
function phaseC(P)
waitEnter(sprintf(['[รอบ C] เพลาหมุนอิสระ ติดเทปที่ coupling\n' ...
  '        จะสั่ง FULL step %d Hz นาน %d s (= %d step) ทิศละครั้ง  นับว่าเทปหมุนครบกี่รอบ'], P.C.f, P.C.T, P.C.f*P.C.T));
for dir = 0:1                                    % ปรับเทียบใหม่ทุกครั้ง
  fn = fullfile(P.dataDir, sprintf('C_dir%d.mat', dir));
  if isfile(fn), delete(fn); end
end
cal = struct('nrev', [NaN NaN], 'raw_rev', [NaN NaN], 'steps', [NaN NaN], 'counted', [false false]);
for dir = 0:1
  tag = sprintf('C_dir%d', dir);
  D = runProfile(P, tag, 1, dir, pulse(P.C.f, P.C.T), struct('phase','C'));
  cal.steps(dir+1)   = trapz(D.t, D.fcmd);
  cal.raw_rev(dir+1) = trapz(D.t, D.w) / (2*pi);
  fprintf('  encoder อ่านได้ %.2f รอบ (ถ้า %d step/รอบ ควรได้ %.1f)\n', abs(cal.raw_rev(dir+1)), P.spr, cal.steps(dir+1)/P.spr);
  x = input(sprintf('  [%s] นับเทปได้กี่รอบ (Enter = ไม่ได้นับ ใช้ %d step/รอบ): ', tag, P.spr), 's');
  n = str2double(x);
  if isnan(n), n = cal.steps(dir+1)/P.spr; else, cal.counted(dir+1) = true; end
  cal.nrev(dir+1) = n;
  if dir == 0, pause(2); end
end
cal.spr = mean(cal.steps ./ cal.nrev);
cal.K   = mean(abs(cal.raw_rev) ./ cal.nrev);     % encoder อ่านได้กี่เท่าของจริง
cal.sgn = sign(cal.raw_rev);
cal.when = datestr(now);
save(P.calFile, '-struct', 'cal');
fprintf('\n  step ต่อรอบ = %.1f  (ตั้งไว้ %d)%s\n', cal.spr, P.spr, ifelse(any(cal.counted), '', '  [สมมติ ไม่ได้นับ]'));
fprintf('  สเกล encoder K = %.4f  (1.000 = rad/s จากบอร์ดถูกต้อง)\n', cal.K);
fprintf('  เครื่องหมาย w: DIR0 = %+d , DIR1 = %+d\n', cal.sgn);
if abs(cal.raw_rev(1)) < 0.2
  error(['encoder แทบไม่ขยับ: มอเตอร์ไม่หมุน หรือ encoder ไม่ได้ต่อ\n' ...
         'เช็ก stp_test, สาย encoder (A PA7, B PA6) แล้วรันใหม่']);
end
if abs(cal.spr - P.spr)/P.spr > 0.05
  error('step ต่อรอบที่นับได้ (%.0f) ไม่ตรง %d  แก้ P.spr ใน stp_params.m แล้วรันใหม่', cal.spr, P.spr);
end
if abs(cal.K - 1) > 0.05
  warning(['K ห่างจาก 1: rad/s ที่บอร์ดส่งมาไม่ตรงความเร็วจริง ตารางจะหารด้วย K ให้อัตโนมัติ\n' ...
    'ให้รายงานค่า K นี้ และใช้ตรวจ rpm ของ Lab 2.1 ด้วย']);
end
if cal.sgn(1) == cal.sgn(2), warning('DIR 0 และ 1 หมุนทางเดียวกัน ตรวจสาย DIR (PB2)'); end
end

function phaseS(P)
waitEnter('[รอบ S] ถอดแขน เพลาหมุนอิสระ  ทุกโหมดหมุนช้าเท่ากัน 3.6 องศา/s ดูการขยับทีละ step');
for r = 1:P.S.reps
  for k = 1:numel(P.modes)
    md = P.modes(k);
    tag = sprintf('S_%s_r%d', md.name, r);
    f = P.S.fullsteps_per_s * md.mu;
    runProfile(P, tag, k, 0, pulse(f, P.S.T), struct('phase','S'));
  end
end
end

function phaseF(P)
waitEnter('[รอบ F] ถอดแขน เพลาหมุนอิสระ  ไล่ความเร็ว 15-360 rpm ทุกโหมด (เร่งนุ่ม)');
for r = 1:P.F.reps
  for k = 1:numel(P.modes)
    md = P.modes(k);
    kf = P.spr*md.mu/60;                                  % Hz ต่อ rpm
    [prof, win] = levels(P.F.rpm, P.F.acc, P.F.hold, P.F.skip, kf);
    tag = sprintf('F_%s_r%d', md.name, r);
    runProfile(P, tag, k, 0, prof, struct('phase','F', 'win', win));
    pause(3);
  end
end
end

function phaseP(P)
waitEnter('[รอบ P] ถอดแขน เพลาหมุนอิสระ  สั่งจาก 0 ไปความเร็วทันที เพื่อหา start/stop frequency');
for r = 1:P.P.reps
  for k = 1:numel(P.modes)
    md = P.modes(k);
    kf = P.spr*md.mu/60;
    t = 0.5;  pts = [0 0; t 0];  win = zeros(0,3);
    for v = P.P.rpm
      pts = [pts; t+0.001 v*kf; t+P.P.on v*kf; t+P.P.on+0.001 0]; %#ok<AGROW>
      win = [win; t+P.P.win(1) t+P.P.win(2) v];                  %#ok<AGROW>
      t = t + P.P.on + P.P.off;
      pts = [pts; t 0];                                          %#ok<AGROW>
    end
    pts = [pts; t+0.5 0];
    tag = sprintf('P_%s_r%d', md.name, r);
    runProfile(P, tag, k, 0, pts, struct('phase','P', 'win', win));
    pause(3);
  end
end
end

function phaseA(P)
waitEnter(sprintf(['[รอบ A] ถอดแขน เพลาหมุนอิสระ  เร่งแบบเส้นตรงจาก 0 ถึง %d rpm ที่ความเร่งต่าง ๆ\n' ...
  '        ช่วงท้ายมอเตอร์จะ loss step มีเสียงหอน/สั่น เป็นเรื่องปกติของการทดลองนี้'], P.A.rpmMax));
for r = 1:P.A.reps
  for k = P.A.modes
    md = P.modes(k);
    kf = P.spr*md.mu/60;
    for a = P.A.acc
      Tr = (P.A.rpmMax - P.A.rpmStart) / a;           % กระโดดไป rpmStart แล้วเร่งเป็นเส้นตรง
      prof = [0 0; 0.5 0; 0.501 P.A.rpmStart*kf; 0.5+Tr P.A.rpmMax*kf; 0.501+Tr 0; 1.5+Tr 0];
      tag = sprintf('A_%s_a%d_r%d', md.name, a, r);
      runProfile(P, tag, k, 0, prof, struct('phase','A', 'acc', a, 'ramp', [0.5 0.5+Tr], 'rpmStart', P.A.rpmStart));
      pause(5);
    end
  end
end
end

%% ======================= เครื่องมือ =======================
function prof = pulse(f, T)
prof = [0 0; 0.5 0; 0.501 f; 0.5+T f; 0.501+T 0; 1.5+T 0];
end

function [pts, win] = levels(rpmList, acc, hold, skip, kf)
t = 0.5;  pts = [0 0; t 0];  cur = 0;  win = zeros(0,3);
for v = rpmList
  t = t + abs(v-cur)/acc;  pts = [pts; t v*kf];            %#ok<AGROW>
  win = [win; t+skip t+hold v];                           %#ok<AGROW>
  t = t + hold;            pts = [pts; t v*kf];            %#ok<AGROW>
  cur = v;
end
t = t + cur/acc;  pts = [pts; t 0; t+0.6 0];
end

function D = runProfile(P, tag, k, dir, prof, meta, cue)
if nargin < 7, cue = []; end
fn = fullfile(P.dataDir, [tag '.mat']);
if isfile(fn) && isempty(cue)
  fprintf('[%s] มีข้อมูลแล้ว ข้าม\n', tag);  D = load(fn);  return;
end
m  = P.mdl;  md = P.modes(k);  T = prof(end,1);
set_param([m '/M0'],  'Value', num2str(md.M0));
set_param([m '/M1'],  'Value', num2str(md.M1));
set_param([m '/M2'],  'Value', num2str(md.M2));
set_param([m '/DIR'], 'Value', num2str(dir));
set_param([m '/EN'],  'Value', '0');                      % เปิด driver
assignin('base', 'stp_prof', prof);
fprintf('[%s] %s 1/%d  ความถี่สูงสุด %.0f Hz  ใช้เวลา %.0f s\n', tag, md.name, md.mu, max(prof(:,2)), T);
cl = onCleanup(@() safeStop(m)); %#ok<NASGU>
set_param(m, 'SimulationCommand', 'start');
t0 = tic;  started = false;
while toc(t0) < 40
  if strcmp(get_param(m,'SimulationStatus'), 'running') && get_param(m,'SimulationTime') > 0.2
    started = true; break;
  end
  pause(0.1);
end
if ~started, error('Simulink ไม่เริ่มเดิน เช็กพอร์ต COM และสาย USB'); end
off = false;  cued = false(1, numel(cue));
while true
  st = get_param(m, 'SimulationTime');
  if st >= T, break; end
  if ~strcmp(get_param(m,'SimulationStatus'), 'running'), error('การจำลองหยุดกลางคัน'); end
  if toc(t0) > 3*T + 60, error('หมดเวลารอ'); end
  if ~off && st >= T - 0.4, setEN(m, '1'); off = true; end   % ปิด driver ก่อนหยุด
  for q = 1:numel(cue)
    if ~cued(q) && st >= cue(q), cued(q) = true; beep; fprintf('   >>> อ่านค่าตอนนี้ (t = %.1f s)\n', st); end
  end
  pause(0.05);
end
setEN(m, '1');
set_param(m, 'SimulationCommand', 'stop');
while ~strcmp(get_param(m,'SimulationStatus'), 'stopped'), pause(0.2); end
pause(0.3);

w  = evalin('base', 'w_rads');
t  = double(w.Time(:));
D.t     = t;
D.w     = double(squeeze(w.Data));
D.fcmd  = getTs('stp_fcmd',  t);
D.fecho = getTs('stp_fecho', t);
D.load  = getTs('load_adc',  t);
meta.tag = tag;  meta.mode = md.name;  meta.mu = md.mu;  meta.dir = dir;
meta.spr = P.spr;  meta.prof = prof;  meta.vmot = P.vmot;  meta.ilim = P.ilim;  meta.when = datestr(now);
D.meta = meta;
save(fn, '-struct', 'D');

% ตรวจเร็ว
fe = max(D.fecho);  fc = max(D.fcmd);
msg = '';
if fc > 0 && abs(fe - fc)/fc > 0.02
  msg = sprintf('  !! บอร์ดรับความถี่ได้ %.0f Hz แต่สั่ง %.0f Hz', fe, fc);
end
fprintf('   บันทึก %s (%.1f s, %d จุด)%s\n', [tag '.mat'], t(end)-t(1), numel(t), msg);
end

function y = getTs(name, t)
try
  s = evalin('base', name);
  y = interp1(double(s.Time(:)), double(squeeze(s.Data)), t, 'previous', 'extrap');
catch
  y = nan(size(t));
end
end

function setEN(m, v)
try, set_param([m '/EN'], 'Value', v); catch, end   % ถ้าแก้ระหว่างรันไม่ได้ ไม่ให้ทั้งรอบพัง
end

function safeStop(m)
try
  set_param([m '/EN'], 'Value', '1');
  if strcmp(get_param(m,'SimulationStatus'), 'running')
    pause(0.3);  set_param(m, 'SimulationCommand', 'stop');
  end
catch
end
end

function waitEnter(msg)
fprintf('\n%s\n', msg);
if isappdata(0, 'stp_auto') && getappdata(0, 'stp_auto'), return; end
input('กด Enter เมื่อพร้อม ', 's');
end

function s = ifelse(c, a, b)
if c, s = a; else, s = b; end
end

function s = estTime(P, phases)
ov = 8;                                           % s ต่อการรัน (เริ่ม/หยุด Simulink)
n = numel(P.modes);  T = 0;
for ph = phases
  switch ph{1}
    case 'C', T = T + 2*(P.C.T + 1.5 + ov);
    case 'S', T = T + P.S.reps*n*(P.S.T + 1.5 + ov);
    case 'F', T = T + P.F.reps*n*(numel(P.F.rpm)*P.F.hold + 2*max(P.F.rpm)/P.F.acc + 1.1 + ov + 3);
    case 'P', T = T + P.P.reps*n*(numel(P.P.rpm)*(P.P.on + P.P.off) + 1 + ov + 3);
    case 'A', T = T + P.A.reps*numel(P.A.modes)*sum((P.A.rpmMax-P.A.rpmStart)./P.A.acc + 1.5 + ov + 5);
  end
end
T = T + (numel(phases)-1)*P.coolPause;
s = sprintf('%.0f นาที', T/60);
end
