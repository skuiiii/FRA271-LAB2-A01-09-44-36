function stp_build_model()
%% stp_build_model  สร้าง STP_Lab.slx จาก DC_Lab.slx (ไฟล์เดิมไม่ถูกแก้)
%  สิ่งที่เปลี่ยน:
%   1) Stepper Frequency  -> มาจากบล็อก From Workspace 'stp_profile' (ตัวแปร stp_prof = [เวลา ความถี่Hz])
%   2) เก็บค่าเพิ่ม: stp_fcmd (ความถี่ที่สั่ง), stp_fecho (ความถี่ที่บอร์ดรับจริง), load_adc (Load Cell)
%   3) ปิด DC motor (PWM = 0) และ EN = 1 (ปิด stepper) เป็นค่าเริ่มต้น
%  ความเร็ว (rad/s) ใช้ตัวแปร w_rads ที่โมเดลเดิมเก็บอยู่แล้ว
P = stp_params();
cd(P.here);  addpath(P.here);
src = fullfile(P.here, [P.mdl_src '.slx']);
dst = fullfile(P.here, [P.mdl '.slx']);
assert(isfile(src), 'ไม่พบ %s (ต้องอยู่ในโฟลเดอร์เดียวกับไฟล์นี้)', src);
if bdIsLoaded(P.mdl), close_system(P.mdl, 0); end
if isfile(dst)
  movefile(dst, fullfile(P.here, [P.mdl '_old_' datestr(now,'yyyymmdd_HHMMSS') '.slx']));
end
copyfile(src, dst);
load_system(dst);
m = P.mdl;

% ค่าที่โมเดลเดิมต้องใช้ตอนคอมไพล์
stp_base_vars(P);

% --- 1) ความถี่ stepper จาก From Workspace
fs = [m '/Stepper Frequency'];  dtc = [m '/Data Type Conversion8'];
assert(getSimulinkBlockHandle(fs) > 0 && getSimulinkBlockHandle(dtc) > 0, ...
  'หาบล็อก Stepper Frequency / Data Type Conversion8 ไม่เจอ (ชื่อบล็อกในโมเดลถูกเปลี่ยน?)');
ph = get_param(dtc, 'PortHandles');  ln = get_param(ph.Inport(1), 'Line');
if ln > 0, delete_line(ln); end
set_param(fs, 'Value', '0');
pos = get_param(fs, 'Position');
add_block('simulink/Sources/From Workspace', [m '/stp_profile'], ...
  'VariableName', 'stp_prof', 'Interpolate', 'on', 'OutputAfterFinalValue', 'Setting to zero', ...
  'SampleTime', num2str(P.Ts), 'Position', pos + [-40 40 -40 40]);
add_line(m, 'stp_profile/1', 'Data Type Conversion8/1', 'autorouting', 'on');

% --- 2) บันทึกค่า
addLog(m, 'stp_profile/1',     'log_stp_fcmd',  'stp_fcmd',  pos + [200 60 220 60]);
rx = [m '/Host Serial Rx1'];
assert(getSimulinkBlockHandle(rx) > 0, 'หาบล็อก Host Serial Rx1 ไม่เจอ');
rp = get_param(rx, 'Position');
addLog(m, 'Host Serial Rx1/6', 'log_stp_fecho', 'stp_fecho', [rp(3)+700 rp(4)-20 rp(3)+780 rp(4)+5]);
addLog(m, 'Host Serial Rx1/3', 'log_load_adc',  'load_adc',  [rp(3)+700 rp(4)+30 rp(3)+780 rp(4)+55]);

% --- 3) ค่าเริ่มต้นที่ปลอดภัย
set_param([m '/EN'], 'Value', '1');                 % 1 = ปิด driver
for b = {'M0','M1','M2','DIR'}, set_param([m '/' b{1}], 'Value', '0'); end
set_param([m '/PWM Range'], 'Value', '0');
try, set_param([m '/Manual_or_Sweep'], 'sw', '1'); catch, end   % ใช้ค่าคงที่ PWM Range (= 0)
set_param(m, 'StopTime', 'inf');

save_system(m);
fprintf('สร้าง %s แล้ว\n', dst);
fprintf('ตรวจในหน้าต่างโมเดล: บล็อก stp_profile ต่อเข้า Data Type Conversion8 และมี log_stp_fcmd / log_stp_fecho / log_load_adc\n');
open_system(m);
end

function addLog(m, srcPort, name, var, pos)
blk = [m '/' name];
if getSimulinkBlockHandle(blk) > 0, delete_block(blk); end
add_block('simulink/Sinks/To Workspace', blk, 'VariableName', var, ...
  'SaveFormat', 'Timeseries', 'MaxDataPoints', 'inf', 'Position', pos);
add_line(m, srcPort, [name '/1'], 'autorouting', 'on');
end
