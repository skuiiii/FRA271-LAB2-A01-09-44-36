function auto_run(varargin)
%% auto_run  รันทดลอง Lab 2.1 ทั้งชุดด้วยคำสั่งเดียว (สั่งมอเตอร์หมุน + เก็บข้อมูล + ทำตาราง)
%
%  auto_run                 ทำทั้งหมดตามลำดับ Z -> A -> E -> B  (มีจุดหยุดให้คุณเปลี่ยนอุปกรณ์)
%  auto_run('Z')            ทำเฉพาะรอบ Z (ออฟเซ็ตกระแส)
%  auto_run('A')            ทำเฉพาะรอบ A (ไม่มีโหลด)    ใช้ร่วมกันได้ เช่น auto_run('Z','A')
%  auto_run('B')            ทำเฉพาะรอบ B (stall กดเครื่องชั่ง)
%  auto_run('E')            ทำเฉพาะรอบ E (FFT/LPF)
%
% ก่อนเริ่ม: เปิดโมเดล DC_Lab.slx ไว้ ตั้งพอร์ต COM ถูกแล้ว และกดปุ่ม Run เองหนึ่งครั้งเพื่อทดสอบว่าเวลาเดินได้
%            (ถ้ายังไม่เคยเชื่อมต่อได้ ให้แก้ก่อน) แล้วกด Stop ก่อนเรียก auto_run
% ความปลอดภัย: ทุกรอบจบด้วย duty 0 ก่อนหยุดจำลอง ถ้ากด Ctrl+C ฉุกเฉินจะสลับไปสไลเดอร์ (ค่า 0) แล้วหยุดให้
%
% ปรับจำนวนรอบ/ความถี่ที่นี่:
cfg.freqsA  = [500 2000 10000];  cfg.repsA = 3;      % รอบ A: ความถี่ PWM และจำนวนครั้งที่ทำซ้ำ
cfg.freqsB  = 2000;              cfg.repsB = 3;      % รอบ B (stall): ความถี่ PWM และจำนวนครั้งที่ทำซ้ำ
cfg.freqsE  = [100 200 400 2000 20000];              % รอบ E: ความถี่ PWM ที่จะทำ FFT
cfg.duties  = 10:10:100;         cfg.hold    = 6;    % ขั้น duty (%) และเวลาค้างต่อขั้น (วินาที)
cfg.coolHi  = 20;                cfg.coolLo  = 6;    % พักมอเตอร์หลัง stall duty>=70% / ต่ำกว่า (วินาที)

mdl   = 'DC_Lab';
here  = fileparts(which('auto_run'));
addpath(here);  cd(here);                      % กัน MATLAB หาไฟล์ใน dc_sim ไม่เจอ
phases = varargin;
if isempty(phases), phases = {'Z','A','E','B'}; end
if ~bdIsLoaded(mdl), open_system(fullfile(here, [mdl '.slx'])); end
sw = [mdl '/Manual_or_Sweep'];

%% ตรวจก่อนเริ่ม
s = input('แรงดันที่วัดได้ที่ VB+/VB- ของไดรเวอร์ (V) [กด Enter = 12]: ', 's');
Vs_meas = str2double(s);  if isnan(Vs_meas), Vs_meas = 12; end
if Vs_meas > 15, error('Vs = %.1f V สูงเกินไป หยุดก่อน ให้ถาม TA', Vs_meas); end
ov = struct('Vs', Vs_meas);
try, set_param([mdl '/PWM Range'], 'Value', '0'); catch, end   % สไลเดอร์ = 0
set_param(sw, 'sw', '0');                                      % 0 = ต่อกับ Sweep
fprintf('\nเริ่มทดลอง Vs = %.1f V   ลำดับรอบ: %s\n', Vs_meas, strjoin(phases, ' -> '));

for ph = phases
  switch upper(ph{1})
    case 'Z'
      waitEnter('[รอบ Z] ปล่อยเพลามอเตอร์ให้หมุนอิสระ ห้ามแตะ');
      runOne(mdl, 'Z_r1', [0 0], 6, 10, 2000, [], [], true);
      Zs  = load(fullfile(here, 'data', 'Z_r1.mat'));      % อ่านจากไฟล์ที่บันทึก (ถูกต้องแม้ข้ามรอบ)
      ov.V_I0 = mean(double(Zs.adcI.Data(:))) * 3.3/4095;
      save(fullfile(here, 'override.mat'), '-struct', 'ov');
      fprintf('  V_I0 = %.4f V  (บันทึกใน override.mat แล้ว ใช้ในตารางอัตโนมัติ)\n', ov.V_I0);

    case 'A'
      waitEnter('[รอบ A] ปล่อยเพลามอเตอร์ให้หมุนอิสระ (ไม่มีโหลด)');
      d  = cfg.duties;
      dA = [reshape([zeros(1,numel(d)); d], 1, []) 0];     % [0 10 0 20 ... 0 100 0]
      for f = cfg.freqsA
        for r = 1:cfg.repsA
          tag = sprintf('A_f%d_r%d', f, r);
          fprintf('\n[%s] PWM %d Hz  ใช้เวลาประมาณ %d วินาที\n', tag, f, cfg.hold*numel(dA));
          runOne(mdl, tag, dA, cfg.hold, cfg.hold*numel(dA), f, [], [], false);
          pause(5);
        end
      end

    case 'E'
      waitEnter('[รอบ E] ปล่อยเพลามอเตอร์ให้หมุนอิสระ');
      for f = cfg.freqsE
        tag = sprintf('E_f%d_d60_r1', f);
        fprintf('\n[%s] duty 60%% ที่ PWM %d Hz  (20 วินาที)\n', tag, f);
        runOne(mdl, tag, [60 0], 20, 23, f, [], [], false);
        pause(5);
      end

    case 'B'
      fprintf('\n[รอบ B] วางแขนกดเครื่องชั่ง (ตั้งฉาก) แล้ว Tare เครื่องชั่ง\n');
      waitEnter('ยึดมอเตอร์ให้แน่น เอามือออกจากแขน');
      for f = cfg.freqsB
        for r = 1:cfg.repsB
          for D = cfg.duties
            tag = sprintf('B_f%d_d%03d_r%d', f, D, r);
            fprintf('\n[%s] duty %d%%  PWM %d Hz  -- ดูเครื่องชั่งตอนมีเสียงบี๊บ (วินาทีที่ 3-5)\n', tag, D, f);
            g = runOne(mdl, tag, [D 0], cfg.hold, cfg.hold+2, f, [3 5], [], false);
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
export_tables;
end

%% ---------------------------------------------------------------------
function ok = runOne(mdl, tag, duties, hold, T, freq, cue, ~, isZ)
% ตั้งค่า -> สั่ง Run -> รอเวลา T -> Stop -> save_run
if isfile(fullfile(fileparts(which('auto_run')), 'data', [tag '.mat'])) && isempty(cue)
  fprintf('[%s] มีข้อมูลแล้ว ข้ามรอบนี้\n', tag);  ok = true;  return;
end
sw = [mdl '/Manual_or_Sweep'];
assignin('base', 'sweep_duty', duties);
assignin('base', 'sweep_hold', hold);
assignin('base', 'pwm_freq',  freq);
set_param(sw, 'sw', '0');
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
while ~strcmp(get_param(mdl,'SimulationStatus'), 'stopped'), pause(0.2); end
pause(0.5);
ok = true;
if ~isZ
  dE = evalin('base', 'duty_eff');
  if max(double(dE.Data(:))) < 0.5*max(duties)
    warning('sweep ไม่ทำงาน (duty ที่บอร์ดได้สูงสุด %.1f%% แต่สั่ง %g%%) เช็กสวิตช์ Manual_or_Sweep', ...
      max(double(dE.Data(:))), max(duties));
    ok = false;
  end
end
if isempty(cue), save_run(tag); end      % รอบ B เรียก save_run เองหลังได้ค่ากรัม
end

function safeStop(mdl)
% ฉุกเฉิน/จบ: ถ้ายังเดินอยู่ ให้สลับไปสไลเดอร์ (ค่า 0) ให้มอเตอร์หยุดก่อน แล้วหยุดจำลอง
try
  if strcmp(get_param(mdl,'SimulationStatus'), 'running')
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
