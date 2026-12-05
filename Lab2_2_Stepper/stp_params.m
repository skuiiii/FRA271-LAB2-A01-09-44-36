function P = stp_params()
%% stp_params  ค่าตั้งทั้งหมดของ Lab 2.2 Stepper (แก้ที่ไฟล์นี้ไฟล์เดียว)
%  ใช้ร่วมกับ stp_build_model / stp_run / stp_analyze

P.mdl_src = 'DC_Lab';        % โมเดลเดิมที่ตั้งพอร์ต COM ไว้แล้ว (ใช้เป็นต้นแบบ ไม่ถูกแก้)
P.mdl     = 'STP_Lab';       % โมเดลใหม่สำหรับ Stepper (สร้างโดย stp_build_model)
P.Ts      = 1e-3;            % คาบสุ่มของโมเดล (s) ต้องตรงกับ Ts ใน dc_params

%% มอเตอร์และไดรเวอร์
P.spr     = 200;             % full step ต่อรอบ (1.8 องศา) -> รอบ C จะยืนยันค่าให้
P.vmot    = 24;              % แรงดันที่ VMOT ของ DRV8825 (V) = Adapter 24V (วัดแล้วแก้ให้ตรง)
P.ilim    = NaN;             % Current limit (A) = 2 x Vref  (stp_run ถาม Vref ตอนเริ่มแล้วใส่ให้)
if isappdata(0, 'stp_ilim'), P.ilim = getappdata(0, 'stp_ilim'); end

%% โหมดของ DRV8825  (M2 M1 M0)  000 full, 001 half, 010 1/4, 011 1/8, 100 1/16, 101 1/32
P.modes = struct( ...
  'name', {'FULL','HALF','Q4','E8','S16','T32'}, ...
  'mu',   {1, 2, 4, 8, 16, 32}, ...
  'M0',   {0, 1, 0, 1, 0, 1}, ...
  'M1',   {0, 0, 1, 1, 0, 0}, ...
  'M2',   {0, 0, 0, 0, 1, 1});

%% รอบ C : ยืนยันจำนวน step ต่อรอบ + สเกล encoder + ทิศ
P.C.f    = 100;              % Hz (full step)
P.C.T    = 20;               % s  -> 100 x 20 = 2000 step = 10 รอบ ถ้า spr = 200

%% รอบ S : การเคลื่อนที่ทีละ step (ทุกโหมด)  ความเร็วเท่ากันทุกโหมด
P.S.fullsteps_per_s = 2;     % 2 full step/s = 3.6 องศา/s
P.S.T    = 6;                % s
P.S.reps = 3;

%% รอบ F : ความถี่ -> ความเร็ว (ทุกโหมด) เร่งแบบนุ่มเพื่อไม่ให้ loss step
P.F.rpm  = [15 30 60 120 240 360];
P.F.acc  = 300;              % rpm/s ระหว่างระดับ
P.F.hold = 4;                % s ต่อระดับ
P.F.skip = 1;                % s ตัดช่วงต้นของแต่ละระดับ
P.F.reps = 3;

%% รอบ P : Start/Stop (pull-in) frequency  กระโดดจาก 0 ไปที่ความถี่ทันที
P.P.rpm  = [30 60 90 120 150 180 210 240 300 360 450 600];
P.P.on   = 1.5;              % s ที่สั่งหมุน
P.P.off  = 1.0;              % s ที่หยุดระหว่างระดับ
P.P.win  = [0.7 1.5];        % ช่วงที่ใช้ตัดสิน (s หลังสั่ง)
P.P.reps = 3;

%% รอบ A : ความเร่ง -> ความถี่ที่เกิด loss step
P.A.modes  = [1 2 5];        % FULL, HALF, S16 (เลขลำดับใน P.modes)
P.A.acc    = [100 300 1000 3000];   % rpm/s
P.A.rpmMax = 800;            % ความเร็วปลายทางของทางลาด
P.A.rpmStart = 15;           % กระโดดจาก 0 ไป 15 rpm ก่อนเร่ง (ทางลาดที่เริ่มจาก 0 Hz ทำให้ FULL/HALF ไม่ออกตัวเลย)
P.A.reps   = 3;

%% พักระหว่างรอบใหญ่ (driver ปิด) ให้มอเตอร์เย็น
P.coolPause = 20;            % s

%% เกณฑ์ตัดสิน
P.okBand   = 0.05;           % ความเร็วจริงต่างจากที่คาดไม่เกิน 5% = ไม่ loss
P.lossSteps = 8;             % ตามไม่ทันเกิน 8 full step (14.4 องศา) = loss step (รอบ A)
P.lossRat  = 0.85;           % อัตราส่วนต่ำกว่านี้ต่อเนื่อง = เกิด loss step
P.lossHold = 0.10;           % s ที่ต้องต่ำกว่าเกณฑ์ต่อเนื่อง
P.lossMinRpm = 30;           % ไม่ตัดสินตอนความเร็วต่ำกว่านี้
P.movAvg   = 0.20;           % s หน้าต่างค่าเฉลี่ยเคลื่อนที่สำหรับตรวจ loss

%% โฟลเดอร์
P.here    = fileparts(mfilename('fullpath'));
sfx = '';                    % ชุดข้อมูลเสริม เช่น stp_run('P','A','label','lowI') -> data_stp_lowI
if isappdata(0, 'stp_label') && ~isempty(getappdata(0, 'stp_label')), sfx = ['_' getappdata(0, 'stp_label')]; end
P.label   = sfx;
P.dataDir = fullfile(P.here, ['data_stp' sfx]);
P.tabDir  = fullfile(P.here, ['tables_stp' sfx]);
P.figDir  = fullfile(P.here, ['figs_stp' sfx]);
P.calFile = fullfile(P.here, 'stp_cal.mat');
end
