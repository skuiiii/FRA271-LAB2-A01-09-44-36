DC_Lab v3 : โมเดล Simulink + สคริปต์วิเคราะห์ Lab 2.1 DC Motor
ใช้ "เครื่องชั่ง" วัดแรงตอน stall แทน load cell (แรงบิดมาจากกรัมที่คุณอ่านเอง)

ไฟล์
  MotorXploer.slx   ไฟล์เดิมของวิชา (ไม่ถูกแก้)
  build_dc_model.m  สร้าง DC_Lab.slx อัตโนมัติ
  dc_params.m       ค่าตั้งต้น (Vs, V_I0, S_I, r_arm = 0.125 m, ตัวกรอง, pwm_freq, drive_mode)
  save_run.m        เก็บข้อมูลแต่ละรอบ save_run('ชื่อ') หรือ save_run('B_..', [กรัม])
  analyze_dc.m      วิเคราะห์ผลและเซฟรูปลง figures\ (รันทีละส่วน Ctrl+Enter)

เริ่มต้น
  1. แตกซิปก่อน (Extract all)
  2. MATLAB:  cd('...\DC_Lab_v3\dc_sim')   แล้ว  build_dc_model
  3. ดับเบิลคลิก Host Serial Setup ตั้ง COM Port
  4. ทุกรอบ: ตั้งค่า -> Run -> รอ -> Stop -> save_run('ชื่อรอบ')

ชื่อรอบ
  Z_r1              มอเตอร์หยุด หา offset เซนเซอร์กระแส
  A_f2000_r1        ไม่มีโหลด (ถอดก้าน) กวาด duty
  B_f2000_r1        stall (ก้านกดเครื่องชั่ง) ต้องใส่กรัม: save_run('B_f2000_r1',[117 264 411 558 705])
  L_f2000_r1        Locked Anti-Phase
  E_f2000_d60_r1    duty คงที่ 60% สำหรับ FFT/LPF

รอบ B (เครื่องชั่ง)
  sweep_duty = [0 20 0 40 0 60 0 80 0 100 0];  sweep_hold = 6;
  กด Tare เครื่องชั่งตอนก้านวางอยู่ แล้วอ่านกรัมช่วงวินาทีที่ 3-5 ของแต่ละขั้นที่ duty ไม่ใช่ 0
  ใส่ค่าเรียงตามขั้น (5 ค่า) หรือทุกขั้น (11 ค่า โดยขั้น 0% ใส่ 0)

เปลี่ยนค่าระหว่างการทดลองใน Command Window ได้เลย (dc_params จะไม่ทับ)
  pwm_freq = 5000;  drive_mode = 2;  sweep_duty = [...];  sweep_hold = 6;
  ล้างกลับค่าเริ่มต้น:  clear pwm_freq drive_mode sweep_duty sweep_hold sweep_dir
