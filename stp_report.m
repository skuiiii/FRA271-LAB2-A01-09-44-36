%% Lab 2.2 Stepper Motor : สรุปผลการทดลอง
% เปิดไฟล์นี้ใน MATLAB แล้วกด Save As -> เลือกชนิด "MATLAB Live Code File (*.mlx)"
% จะได้ stp_report.mlx ตามที่คู่มือขอ (วัตถุประสงค์ข้อ 4) จากนั้นกด Run ทั้งไฟล์
% ต้องรัน stp_run เก็บข้อมูลเสร็จก่อน

stp_analyze;                       % สร้าง/อัปเดตตารางและกราฟจาก data_stp
P = stp_params();
tb = @(n) readtable(fullfile(P.tabDir, n));
im = @(n) imshow(imread(fullfile(P.figDir, [n '.png'])));

%% 1) ปรับเทียบ (รอบ C)
% step ต่อรอบ ควรได้ 200 (1.8°/step) และ K ควรใกล้ 1
cal = tb('cal.csv')

%% 2) การเคลื่อนที่ทีละ step ในแต่ละโหมด (รอบ S)
% FULL เห็นขั้นบันไดชัด 1.8° ส่วน microstep ขั้นเล็กลงจนเกือบเป็นเส้นเรียบ
figure; im('S_staircase');
stepres = tb('stepres.csv')

%% 3) ความถี่ -> ความเร็ว (รอบ F)
% ทฤษฎี rpm = 60 f / (200 * mu)  ความชันที่วัดควรต่างจากทฤษฎีไม่เกินราว 1-2%
figure; im('F_speed_vs_freq');
figure; im('F_ripple');
slope = tb('slope_per_mode.csv')
fsum  = tb('freq_speed_summary.csv')

%% 4) Start/Stop frequency (รอบ P)
% ความเร็วสูงสุดที่ออกตัวจากหยุดนิ่งได้โดยไม่ loss step
figure; im('P_pullin');
pullin = tb('pullin.csv')

%% 5) ความเร่งกับ Loss Step (รอบ A)
% เร่งเร็วขึ้น -> loss step ที่ความเร็วต่ำลง
figure; im('A_loss_vs_acc');
figure; im('A_example_trace');
loss = tb('lossstep_summary.csv')

%% 6) ชุดเสริม: ผลของกระแส (ถ้าเก็บ stp_run('P','A','label','lowI'))
if isfolder(fullfile(P.here, 'tables_stp_lowI'))
  lowA = readtable(fullfile(P.here, 'tables_stp_lowI', 'lossstep_summary.csv'))
  lowP = readtable(fullfile(P.here, 'tables_stp_lowI', 'pullin.csv'))
end
