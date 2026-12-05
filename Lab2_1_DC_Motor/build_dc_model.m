function build_dc_model()
%% build_dc_model.m  สร้าง DC_Lab.slx จาก MotorXploer.slx ของวิชา  (v2)
% วิธีใช้: cd เข้าโฟลเดอร์ที่มีไฟล์นี้ + dc_params.m + MotorXploer.slx แล้วพิมพ์  build_dc_model
% MotorXploer.slx เดิมไม่ถูกแก้ ได้ไฟล์ใหม่ชื่อ DC_Lab.slx
%
% ส่วนที่ไม่แตะเลย: Host Serial Setup / Rx / Tx, ลำดับพอร์ต, ชนิดข้อมูล, Saturation เดิม
% ส่วนที่เพิ่ม:
%   1) Manual Switch เลือก สไลเดอร์ (Manual) หรือ กวาด duty อัตโนมัติ (Sweep)
%   2) ความถี่ PWM อ่านจากตัวแปร pwm_freq (เปลี่ยนใน Command Window ได้)
%   3) แปลงหน่วย ADC -> A, rad/s -> rpm + LPF (v3 ไม่ใช้ load cell แรงบิดมาจากเครื่องชั่ง ใส่ตอน save_run)
%   4) duty ที่มอเตอร์ได้จริง (รองรับ Sign-Magnitude และ Locked Anti-Phase) และกำลังไฟเข้า
%   5) To Workspace ทุกสัญญาณ (ส่งออกเป็นตัวแปรตรง ๆ ไม่ใช่ out.xxx) + Scope 3 ช่อง

src = 'MotorXploer';
mdl = 'DC_Lab';
here = fileparts(mfilename('fullpath'));
cd(here);
assert(isfile([src '.slx']), 'ไม่พบ MotorXploer.slx ในโฟลเดอร์เดียวกับสคริปต์');
if bdIsLoaded(mdl), close_system(mdl, 0); end
if bdIsLoaded(src), close_system(src, 0); end
if isfile([mdl '.slx']), delete([mdl '.slx']); end

evalin('base', 'dc_params');
load_system(src);
save_system(src, mdl);                 % จากนี้โมเดลในหน่วยความจำชื่อ DC_Lab

RX = 'Host Serial Rx1';                % พอร์ต 2=ความเร็ว(rad/s) 3=Load cell 4=Current 5=PWM echo

%% ---------- 1) คำสั่ง duty: Manual หรือ Sweep ----------
delete_line(mdl, 'PWM Range/1', 'Data Type Conversion6/1');
B(mdl, 'simulink/Signal Routing/Manual Switch', 'Manual_or_Sweep', [430 655 460 695]);
B(mdl, 'simulink/Sources/Repeating Sequence Stair', 'Sweep_duty_pct', [120 1330 220 1370], ...
  'OutValues', 'sweep_duty', 'tsamp', 'sweep_hold');
B(mdl, 'simulink/Math Operations/Gain', 'pct_to_PWMRange', [280 1335 360 1365], ...
  'Gain', '65535/100*sweep_dir');
L(mdl, 'Sweep_duty_pct/1', 'pct_to_PWMRange/1');
L(mdl, 'PWM Range/1', 'Manual_or_Sweep/1');
L(mdl, 'pct_to_PWMRange/1', 'Manual_or_Sweep/2');
L(mdl, 'Manual_or_Sweep/1', 'Data Type Conversion6/1', 'PWM_cmd');

%% ---------- 2) ความถี่ PWM จากตัวแปร ----------
set_param([mdl '/Motor Frequency'], 'Value', 'pwm_freq');

%% ---------- 3) แปลงหน่วย ----------
x = 1100;
% ความเร็ว
B(mdl, 'simulink/Math Operations/Gain', 'rads_to_rpm', [x 280 x+80 310], 'Gain', '60/(2*pi)');
B(mdl, 'simulink/Discrete/Discrete Transfer Fcn', 'LPF_speed', [x 340 x+110 380], ...
  'Numerator', '[alpha]', 'Denominator', '[1 -(1-alpha)]', 'SampleTime', 'Ts');
B(mdl, 'simulink/Math Operations/Gain', 'rads_to_rpm_f', [x+150 345 x+230 375], 'Gain', '60/(2*pi)');
L(mdl, [RX '/2'], 'rads_to_rpm/1');
L(mdl, [RX '/2'], 'LPF_speed/1');
L(mdl, 'LPF_speed/1', 'rads_to_rpm_f/1', 'w_filtered');

% กระแส:  I = (ADC/Nadc*Vref - V_I0) / S_I
B(mdl, 'simulink/Math Operations/Gain', 'adcI_to_V', [x 430 x+80 460], 'Gain', 'Vref/Nadc');
B(mdl, 'simulink/Sources/Constant', 'V_I0', [x 480 x+60 500], 'Value', 'V_I0');
B(mdl, 'simulink/Math Operations/Sum', 'I_minus_offset', [x+120 435 x+150 465], 'Inputs', '+-');
B(mdl, 'simulink/Math Operations/Gain', 'V_to_A', [x+190 435 x+270 465], 'Gain', '1/S_I');
L(mdl, [RX '/4'], 'adcI_to_V/1');
L(mdl, 'adcI_to_V/1', 'I_minus_offset/1');
L(mdl, 'V_I0/1', 'I_minus_offset/2');
L(mdl, 'I_minus_offset/1', 'V_to_A/1');

% duty ที่บอร์ดรับจริง (echo) และ duty ที่มอเตอร์ได้จริงตามโหมด
B(mdl, 'simulink/Math Operations/Gain', 'echo_to_pct', [x 690 x+80 720], 'Gain', '100/65535');
B(mdl, 'simulink/Math Operations/Gain', 'mode_gain', [x+120 690 x+180 720], 'Gain', 'kmode');
B(mdl, 'simulink/Math Operations/Bias', 'mode_bias', [x+210 690 x+270 720], 'Bias', 'bmode');
L(mdl, [RX '/5'], 'echo_to_pct/1');
L(mdl, 'echo_to_pct/1', 'mode_gain/1');
L(mdl, 'mode_gain/1', 'mode_bias/1');

%% ---------- 4) แรงดันมอเตอร์และกำลังไฟเข้า ----------
y = 800;
B(mdl, 'simulink/Math Operations/Gain', 'Vmotor', [x y x+80 y+30], 'Gain', 'Vs/100');
B(mdl, 'simulink/Math Operations/Product', 'Pin_W', [x+190 y+10 x+220 y+70]);
L(mdl, 'mode_bias/1', 'Vmotor/1');
L(mdl, 'Vmotor/1', 'Pin_W/1');
L(mdl, 'V_to_A/1', 'Pin_W/2');
% Pin = Vmotor * I  (เครื่องหมายบวกเมื่อมอเตอร์กินไฟ ทั้งสองทิศ)
% ประสิทธิภาพคำนวณใน analyze_dc จากกราฟลักษณะ เพราะก้านวัดแรงบิดวัดได้เฉพาะตอน stall

%% ---------- 5) บันทึกลง Workspace ----------
logs = { ...
  [RX '/2'],          'w_rads';     % rad/s ดิบ
  'LPF_speed/1',      'w_f';        % rad/s หลังกรอง
  'rads_to_rpm/1',    'rpm';
  'rads_to_rpm_f/1',  'rpm_f';
  [RX '/4'],          'adcI';       % ADC ดิบ (ใช้ calibrate)
  'V_to_A/1',         'I_A';
  'echo_to_pct/1',    'duty_pct';   % duty ที่บอร์ดรับ (-100..100)
  'mode_bias/1',      'duty_eff';   % duty ที่มอเตอร์ได้จริง
  'Vmotor/1',         'V_motor';
  'Pin_W/1',          'Pin_W'};
x2 = 1750;
for k = 1:size(logs, 1)
  nm = ['log_' logs{k, 2}];
  yy = 260 + (k-1)*55;
  B(mdl, 'simulink/Sinks/To Workspace', nm, [x2 yy x2+110 yy+30], ...
    'VariableName', logs{k, 2}, 'SaveFormat', 'Timeseries', 'SampleTime', '-1');
  L(mdl, logs{k, 1}, [nm '/1']);
end

%% ---------- 6) Scope ดูสด 3 ช่อง ----------
B(mdl, 'simulink/Signal Routing/Mux', 'mux_rpm', [1500 1050 1505 1090], 'Inputs', '2');
B(mdl, 'simulink/Sinks/Scope', 'Scope_DC', [1560 1040 1610 1160], 'NumInputPorts', '3');
L(mdl, 'rads_to_rpm/1', 'mux_rpm/1');
L(mdl, 'rads_to_rpm_f/1', 'mux_rpm/2');
L(mdl, 'mux_rpm/1', 'Scope_DC/1');
L(mdl, 'V_to_A/1', 'Scope_DC/2');
L(mdl, 'mode_bias/1', 'Scope_DC/3');
try
  sc = get_param([mdl '/Scope_DC'], 'ScopeConfiguration');
  sc.LayoutDimensions = [3 1];
  sc.ShowLegend = true;
  sc.TimeSpan = '10';
  ttl = {'ความเร็ว (rpm) ดิบ / LPF', 'กระแส (A)', 'duty ที่มอเตอร์ได้ (%)'};
  for k = 1:3
    sc.ActiveDisplay = k;
    sc.Title = ttl{k};
  end
catch
  % MATLAB บางรุ่นตั้งค่านี้ไม่ได้ ไม่เป็นไร ไปตั้งเองในหน้าต่าง Scope: View > Layout > 3x1
end

%% ---------- ตั้งชื่อเส้น (ชื่อนี้โชว์ใน legend ของ Scope) ----------
L0name(mdl, 'rads_to_rpm/1', 'rpm (raw)');
L0name(mdl, 'rads_to_rpm_f/1', 'rpm (LPF)');
L0name(mdl, 'V_to_A/1', 'I (A)');
L0name(mdl, 'mode_bias/1', 'duty_eff (%)');

%% ---------- ตั้งค่าโมเดลและบันทึก ----------
set_param(mdl, 'InitFcn', 'dc_params;');
set_param(mdl, 'StopTime', 'inf');
set_param(mdl, 'ReturnWorkspaceOutputs', 'off');   % ตัวแปรไปที่ Workspace ตรง ๆ (ไม่ใช่ out.xxx)
save_system(mdl);
open_system(mdl);
fprintf('\nสร้าง %s.slx แล้ว\n', mdl);
fprintf('1) ดับเบิลคลิก Host Serial Setup ตั้ง COM Port ให้ตรงกับ Device Manager (Rx/Tx ใช้ตามบล็อก Setup)\n');
fprintf('2) แก้ค่าใน dc_params.m หลัง calibrate\n');
fprintf('3) ดับเบิลคลิก Manual_or_Sweep เพื่อสลับ สไลเดอร์ <-> กวาด duty อัตโนมัติ\n');
fprintf('4) หลังกด Stop ทุกครั้ง พิมพ์ save_run(''ชื่อรอบ'') (รอบ B ใส่ค่าเครื่องชั่งด้วย) เพื่อเก็บข้อมูลลงโฟลเดอร์ data\n');
end

%% ---------- ตัวช่วย ----------
function B(mdl, lib, name, pos, varargin)
add_block(lib, [mdl '/' name], 'Position', pos, varargin{:});
end

function h = L(mdl, a, b, sigName)
h = add_line(mdl, a, b, 'autorouting', 'on');
if nargin > 3
  try, set_param(h, 'Name', sigName); catch, end
end
end

function L0name(mdl, port, sigName)
% ตั้งชื่อสัญญาณที่ออกจากพอร์ตนี้ (ใช้เป็นชื่อเส้นใน legend ของ Scope)
try
  ph = get_param([mdl '/' strtok(port, '/')], 'PortHandles');
  n  = str2double(port(find(port == '/', 1, 'last')+1:end));
  ln = get_param(ph.Outport(n), 'Line');
  if ln > 0, set_param(ln, 'Name', sigName); end
catch
end
end
