%% dc_params.m  ค่าตั้งต้นของโมเดล DC_Lab.slx  (v3: ใช้เครื่องชั่งแทน load cell)
% โมเดลรันไฟล์นี้เองทุกครั้งที่กด Run (InitFcn)
% ค่าที่เขียนว่า "แก้" ต้องแก้เป็นค่าจริงหลัง calibrate
%
% ค่าที่เปลี่ยนบ่อยระหว่างการทดลอง (pwm_freq, drive_mode, sweep_*)
% พิมพ์เปลี่ยนใน Command Window ได้เลย เช่น  pwm_freq = 5000;
% ไฟล์นี้จะไม่ทับค่าที่คุณพิมพ์ไว้แล้ว ถ้าอยากกลับค่าเริ่มต้นให้พิมพ์  clear pwm_freq

%% เวลาและ ADC
Ts    = 0.001;      % sample time (s) ตรงกับ Fixed-step 0.001 ของ MotorXploer
Vref  = 3.3;        % แรงดันอ้างอิง ADC (V)
Nadc  = 4095;       % ADC 12 บิต

%% ไฟเลี้ยงมอเตอร์
Vs    = 12;         % แก้: วัดแรงดันขาเข้าไดรเวอร์ (VB+ ถึง VB-) ด้วยมิเตอร์ (V)

%% เซนเซอร์กระแส WCS1700  (ได้จาก analyze_dc ส่วนที่ 1)
V_I0  = 1.65;       % แก้: แรงดันเซนเซอร์ตอนกระแส = 0 (V)
S_I   = 0.033;      % แก้: ความไว (V/A) ค่านี้เป็นค่าสมมติ ต้อง calibrate

%% แรงบิดจากเครื่องชั่ง (ไม่ใช้ load cell)
% tau = (มวลที่เครื่องชั่งอ่าน (g) / 1000) * g_acc * r_arm   อ่านเองตอน stall แล้วใส่ใน save_run
r_arm = 0.125;      % ระยะจากกึ่งกลางเพลาถึงจุดที่ก้านกดเครื่องชั่ง (m) = 12.5 cm
g_acc = 9.81;       % ความเร่งโน้มถ่วง (m/s^2)

%% Low-pass filter อันดับ 1 ของความเร็ว (ใช้ในโมเดล)
fc    = 5;          % ความถี่ตัด (Hz)
alpha = 1 - exp(-2*pi*fc*Ts);

%% ค่าที่เปลี่ยนระหว่างการทดลอง (ไม่ทับค่าที่พิมพ์ไว้ใน Command Window)
if ~exist('pwm_freq', 'var'),   pwm_freq   = 2000; end   % ความถี่ PWM (Hz) 0..20000
if ~exist('drive_mode', 'var'), drive_mode = 1;    end   % 1 = Sign-Magnitude, 2 = Locked Anti-Phase
if ~exist('sweep_duty', 'var'), sweep_duty = [0 10 20 30 40 50 60 70 80 90 100 0]; end  % duty (%) ทีละขั้น
if ~exist('sweep_hold', 'var'), sweep_hold = 5;    end   % ค้างแต่ละขั้นกี่วินาที
if ~exist('sweep_dir', 'var'),  sweep_dir  = 1;    end   % 1 หรือ -1 (ทิศหมุน)

%% แปลง duty ที่บอร์ดรับ -> แรงดันเฉลี่ยที่มอเตอร์ได้
%   Sign-Magnitude:     Veff = D * Vs            (D = 0..1)
%   Locked Anti-Phase:  Veff = (2D - 1) * Vs     (D = 0.5 คือหยุด)
if drive_mode == 2
  kmode = 2;  bmode = -100;     % duty_eff(%) = 2*duty - 100
else
  kmode = 1;  bmode = 0;        % duty_eff(%) = duty
end
