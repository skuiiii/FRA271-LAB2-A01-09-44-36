# FRA271-LAB2-A01-09-44-36

FRA271 Lab 2: Actuators

รายงานและไฟล์ทั้งหมดของ Lab 2 วิชา FRA271 (FIBO, KMUTT) ประกอบด้วย Brushed DC Motor, Stepper Motor และ BLDC Motor ทดลองบนบอร์ด MotorXplorer กับ NUCLEO-G474RE ผ่าน MATLAB/Simulink และ Waijung

**รายงาน:** [`A01.pdf`](A01.pdf)

## สมาชิกกลุ่ม (Sec A กลุ่ม 01)

| ชื่อ-นามสกุล | รหัสนักศึกษา |
| --- | --- |
| นายเกษมสันติ์ ตันรัตนพัฒนกุล | 68340500009 |
| นายภัคศรัณย์ กลิ่นสุวรรณ | 68340500044 |
| นายวราวิชญ์ ศิลายงค์ | 67340500036 |

## โครงสร้าง Repository

```
.
├── A01.pdf                  รายงานฉบับส่ง
├── README.md
├── Lab2_1_DC_Motor/         โมเดล Simulink, สคริปต์, ข้อมูลดิบ และตารางผลของ DC Motor
├── Lab2_2_Stepper/          โมเดล Simulink, สคริปต์, ข้อมูลดิบ, ตาราง และกราฟของ Stepper Motor
└── Lab2_3_BLDC/             ไฟล์ MC Workbench และภาพสัญญาณจาก Oscilloscope
```

## สิ่งที่ต้องใช้

- MATLAB/Simulink R2026a
- Waijung Blockset 18.11a (ติดตั้งด้วย `install_waijung.m` แล้ว restart MATLAB)
- Firmware `motorxplorer.bin` บนบอร์ด NUCLEO-G474RE สำหรับ Lab 2.1 และ 2.2 (ลากไฟล์ใส่ไดรฟ์ของบอร์ด)
- ST MC Workbench และ Firmware `BLDC_Explorer.bin` สำหรับ Lab 2.3
- Host Serial: Baud rate 2,000,000, 8 data bits, ไม่มี parity, 1 stop bit

การคำนวณตารางและกราฟใหม่จากข้อมูลที่มีอยู่ ไม่ต้องต่อบอร์ดและไม่ต้องติดตั้ง Waijung

---

## Lab 2.1 DC Motor

| ไฟล์ | หน้าที่ |
| --- | --- |
| `DC_Lab.slx` | โมเดล Simulink ต่อยอดจาก `MotorXploer.slx` (Fixed-step 1 ms) แปลงค่า ADC เป็นกระแส คำนวณกำลัง กรองความเร็วด้วย LPF และส่งคำสั่ง PWM ตามโหมด H-Bridge |
| `dc_params.m` | ค่าคงที่ของการทดลอง (Ts, Vref, ค่าสอบเทียบเซนเซอร์กระแส, ความยาวก้าน, ค่าสเกลโหมด Sign-Magnitude / Locked Anti-Phase) เรียกอัตโนมัติก่อนรันโมเดล |
| `build_dc_model.m` | สร้าง/ตั้งค่าโมเดลจากไฟล์ต้นแบบ |
| `save_run.m` | บันทึกสัญญาณ Timeseries พร้อม metadata ลง `data/*.mat` |
| `analyze_dc.m` | วิเคราะห์ข้อมูล: Kt, Stall Torque, กราฟ Motor Characteristic, ผลของ PWM, FFT, LPF และ Bode Plot |

ผลหลัก: Kt = 0.0312 N·m/A, Stall Torque = 0.2624 N·m, ประสิทธิภาพสูงสุดที่ 12 V = 25.64% (รายละเอียดในรายงาน)

---

## Lab 2.2 Stepper Motor

ไดรเวอร์ DRV8825, ไฟเลี้ยง 24 V, Vref = 0.38 V (Current limit 0.76 A), เพลาไม่มีโหลด, ทำซ้ำ 3 รอบทุกเงื่อนไข รวม 92 การรัน

### ไฟล์

| ไฟล์ / โฟลเดอร์ | หน้าที่ |
| --- | --- |
| `STP_Lab.slx` | โมเดลที่คัดลอกจาก `DC_Lab.slx` บล็อก Stepper Frequency รับค่าจาก From Workspace (`stp_prof`) และบันทึกความถี่ที่สั่ง ความถี่ที่บอร์ดรับจริง (echo) และ Load Cell |
| `stp_build_model.m` | สร้าง `STP_Lab.slx` จาก `DC_Lab.slx` |
| `stp_params.m` | ค่าตั้งทั้งหมด: โหมด M0–M2, ระดับความเร็ว, ความเร่ง, จำนวนรอบซ้ำ, เกณฑ์ตัดสิน |
| `stp_run.m` | สคริปต์หลัก เก็บข้อมูลรอบ C → S → F → P → A อัตโนมัติ |
| `stp_analyze.m` | สร้างตาราง (`tables_stp/*.csv`) และกราฟ (`figs_stp/*.png`) จากข้อมูลดิบ และตรวจความครบ |
| `stp_test.m`, `stp_off.m` | ทดสอบหมุนสั้น ๆ / ปิดไดรเวอร์ (EN = 1) |
| `stp_setup_folder.m` | เตรียมโฟลเดอร์ทำงานโดยคัดลอกโมเดลจากโฟลเดอร์ Lab 2.1 |
| `stp_report.m` | สรุปผล เปิดแล้ว Save As เป็น Live Script (`.mlx`) |
| `data_stp/` | ข้อมูลดิบทุกการรัน (`.mat`) ชื่อไฟล์ = `รอบ_โหมด_เงื่อนไข_รอบที่` |
| `tables_stp/`, `figs_stp/` | ตารางและกราฟผลลัพธ์ |
| `stp_cal.mat` | ค่าปรับเทียบจากรอบ C |
| `stp_log_*.txt` | บันทึกหน้าจอ MATLAB ระหว่างเก็บข้อมูล |

### รอบการทดลอง

| รอบ | สิ่งที่วัด | โปรไฟล์ความถี่ |
| --- | --- | --- |
| C | step ต่อรอบ, สเกล encoder, ทิศ | Full step 100 Hz 20 s ทิศละครั้ง |
| S | การเคลื่อนที่ทีละ step ของ 6 โหมด | คงที่ 3.6°/s นาน 6 s |
| F | ความถี่ → ความเร็ว | ขั้นบันได 15–360 rpm, ระดับละ 4 s |
| P | Start/Stop speed | กระโดด 0 → 30–600 rpm |
| A | ผลของความเร่งต่อ Loss Step | กระโดด 15 rpm แล้วเร่ง 100–3,000 rpm/s |

### วิธีรัน

```matlab
cd 'path/to/Lab2_2_Stepper'
stp_run('T')          % คำนวณตารางและกราฟใหม่จากข้อมูลเดิม (ไม่ต้องต่อบอร์ด)

% เก็บข้อมูลใหม่ (ต้องต่อบอร์ด, Waijung, firmware และตั้ง Vref แล้ว)
stp_test              % ทดสอบหมุน 100 Hz 5 s
stp_run('NEW')        % เก็บครบทุกรอบ ประมาณ 45 นาที
stp_run('A','REDO')   % เก็บบางรอบใหม่
```

หยุดฉุกเฉิน: กด Ctrl+C (สคริปต์สั่ง EN = 1 ปิดไดรเวอร์ให้) หรือถอด Adapter 24V

### ผลหลัก

| หัวข้อ | ผล |
| --- | --- |
| ปรับเทียบ | 200 step/รอบ (1.8°/step), สเกล encoder K = 0.999 |
| ความถี่ → ความเร็ว | ความชันตรงทฤษฎี n = 60f/(200μ) ภายใน 0.07% ทุกโหมด (R² > 0.99999) |
| ความเร็วสูงสุดที่คงที่ได้ | ประมาณ 120–240 rpm แล้วเกิด Loss Step |
| Start/Stop speed | 60–120 rpm ทุกโหมด |
| ความเร่ง | เร่งช้า (100 rpm/s) หลุดที่ ~110–140 rpm, เร่งปานกลางไปได้สูงสุด (1/16 ที่ 1,000 rpm/s ได้ 284 ± 6 rpm), เร่งเร็ว (3,000 rpm/s) หลุดเกือบทันที |

หมายเหตุ: รอบ A ชุดแรกที่ทางลาดเริ่มจาก 0 Hz ถูกเก็บใหม่ เพราะโหมด Full และ Half ไม่ออกตัว ชุดที่ใช้ในรายงานเริ่มทางลาดจาก 15 rpm

---

## Lab 2.3 BLDC Motor

(ใส่รายละเอียดไฟล์ MC Workbench, ภาพจาก Oscilloscope และผลหลัก)
