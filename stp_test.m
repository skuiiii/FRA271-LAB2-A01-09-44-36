function stp_test(f, T, dir)
%% stp_test  ทดสอบว่า Stepper หมุนไหม (ไม่บันทึกข้อมูล ไม่ยุ่งกับไฟล์ใน data_stp)
%  stp_test            FULL step 100 Hz นาน 5 s ทิศ 0
%  stp_test(200, 3, 1) 200 Hz นาน 3 s ทิศ 1
if nargin < 1, f = 100; end
if nargin < 2, T = 5;   end
if nargin < 3, dir = 0; end

P = stp_params();
m = P.mdl;
if ~bdIsLoaded(m), open_system(fullfile(P.here, [m '.slx'])); end
stp_base_vars(P);
try, set_param([m '/PWM Range'], 'Value', '0'); set_param([m '/Manual_or_Sweep'], 'sw', '1'); catch, end

% FULL step, ทิศที่เลือก, driver ยังปิดอยู่
set_param([m '/M0'],  'Value', '0');
set_param([m '/M1'],  'Value', '0');
set_param([m '/M2'],  'Value', '0');
set_param([m '/DIR'], 'Value', num2str(dir));
set_param([m '/EN'],  'Value', '0');          % 0 = เปิด driver

% 0 Hz 0.5 s -> f Hz นาน T s -> 0 Hz
t1 = 0.5;  t2 = t1 + T;
assignin('base', 'stp_prof', [0 0; t1 0; t1+0.01 f; t2 f; t2+0.01 0; t2+0.5 0]);
fprintf('ทดสอบ: FULL step %d Hz นาน %.1f s ทิศ %d  (ประมาณ %.1f รอบ ถ้า %d step/รอบ)\n', ...
        f, T, dir, f*T/P.spr, P.spr);

cl = onCleanup(@() local_off(m)); %#ok<NASGU>   % ปิด driver เสมอ แม้กด Ctrl+C
set_param(m, 'SimulationCommand', 'start');
t0 = tic;
while toc(t0) < 40 && ~(strcmp(get_param(m,'SimulationStatus'),'running') && get_param(m,'SimulationTime') > 0.2)
  pause(0.1);
end
if ~strcmp(get_param(m,'SimulationStatus'), 'running')
  error('Simulink ไม่เริ่มเดิน เช็กพอร์ต COM สาย USB และ firmware');
end
disp('กำลังสั่งหมุน ...');
while get_param(m, 'SimulationTime') < t2 + 0.5
  if ~strcmp(get_param(m,'SimulationStatus'), 'running'), error('การจำลองหยุดกลางคัน'); end
  if toc(t0) > 3*(t2+0.5) + 60, error('หมดเวลารอ'); end
  pause(0.05);
end
disp('เสร็จ ปิด driver แล้ว');
end

function local_off(m)
try, set_param([m '/EN'], 'Value', '1'); catch, end
try
  if ~strcmp(get_param(m,'SimulationStatus'), 'stopped')
    set_param(m, 'SimulationCommand', 'stop');
  end
catch
end
end
