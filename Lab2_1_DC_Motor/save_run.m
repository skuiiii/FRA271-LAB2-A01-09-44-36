function save_run(tag, scale_g)
%% save_run('ชื่อรอบ')  หรือ  save_run('B_f2000_r1', [..กรัม..])
% เก็บข้อมูลรอบที่เพิ่งรันลงไฟล์ data/ชื่อรอบ.mat
% รอบ B (stall): ใส่ค่าที่เครื่องชั่งอ่าน (กรัม) ของแต่ละขั้น duty ที่ไม่ใช่ 0 เรียงตามลำดับ
%   เช่น sweep_duty = [0 20 0 40 0 60 0 80 0 100 0] -> save_run('B_f2000_r1', [150 310 480 640 800])
%   (ใส่ครบทุกขั้น 11 ค่า โดยขั้น 0% เป็น 0 ก็ได้)
% เรียกหลังกด Stop ทุกครั้ง ตั้งชื่อตามแบบนี้เพื่อให้ analyze_dc หาไฟล์เจอ
%   Z_r1            รอบหาค่า offset ของเซนเซอร์กระแส (มอเตอร์หยุด duty 0)
%   A_f2000_r1      ไม่มีโหลด กวาด duty ที่ PWM 2000 Hz รอบที่ 1   (Sign-Magnitude)
%   B_f2000_r1      stall (ก้านกดเครื่องชั่ง) กวาด duty ที่ PWM 2000 Hz  ต้องใส่ scale_g
%   L_f2000_r1      ไม่มีโหลด กวาด duty โหมด Locked Anti-Phase
%   E_f2000_d50_r1  duty คงที่ 50% สำหรับ FFT
names = {'w_rads','w_f','rpm','rpm_f','adcI','I_A', ...
         'duty_pct','duty_eff','V_motor','Pin_W'};
S = struct();
hasOut = evalin('base', 'exist(''out'',''var'')');
for k = 1:numel(names)
  n = names{k};
  if evalin('base', sprintf('exist(''%s'',''var'')', n))
    S.(n) = evalin('base', n);
  elseif hasOut
    try, S.(n) = evalin('base', ['out.' n]); catch, end
  end
end
assert(isfield(S, 'w_rads'), 'ไม่พบข้อมูล ให้รันโมเดลแล้วกด Stop ก่อน');

meta = struct();
pv = {'pwm_freq','drive_mode','sweep_duty','sweep_hold','sweep_dir','Vs', ...
      'V_I0','S_I','r_arm','g_acc','fc','Ts','Vref','Nadc'};
for k = 1:numel(pv)
  if evalin('base', sprintf('exist(''%s'',''var'')', pv{k}))
    meta.(pv{k}) = evalin('base', pv{k});
  end
end
% ถ้าตอนรันใช้สไลเดอร์ (Manual) ให้ระบุว่าไม่ใช่ Sweep
try
  meta.sweep_used = strcmp(get_param('DC_Lab/Manual_or_Sweep', 'sw'), '0');
catch
  meta.sweep_used = true;
end
meta.scale_g = [];
if nargin > 1 && ~isempty(scale_g)
  scale_g = scale_g(:)';
  sd = meta.sweep_duty;
  assert(numel(scale_g) == numel(sd) || numel(scale_g) == nnz(sd), ...
    'scale_g ต้องมี %d ค่า (เฉพาะขั้น duty ไม่ใช่ 0) หรือ %d ค่า (ทุกขั้น) แต่ใส่มา %d ค่า', nnz(sd), numel(sd), numel(scale_g));
  meta.scale_g = scale_g;
elseif strncmp(tag, 'B_', 2)
  warning('รอบ B ยังไม่ได้ใส่ค่าเครื่องชั่ง analyze_dc จะคำนวณแรงบิดไม่ได้ ใส่ใหม่ด้วย save_run(''%s'', [..กรัม..])', tag);
end
meta.tag  = tag;
meta.when = datestr(now);

here = fileparts(mfilename('fullpath'));
d = fullfile(here, 'data');
if ~isfolder(d), mkdir(d); end
f = fullfile(d, [tag '.mat']);
if isfile(f)
  warning('มีไฟล์ %s อยู่แล้ว จะเขียนทับ', f);
end
save(f, '-struct', 'S');
save(f, 'meta', '-append');
t = S.w_rads.Time;
fprintf('บันทึก %s  (%.1f วินาที, %d จุด, PWM %g Hz, โหมด %d)\n', f, t(end)-t(1), numel(t), ...
  meta.pwm_freq, meta.drive_mode);
end
