function test_encoder(duty)
% test_encoder  สั่งมอเตอร์หมุน 10 วินาที แล้วเทียบ Encoder กับจำนวนรอบที่นับจริง
%   test_encoder        ใช้ duty 40%
%   test_encoder(70)    ใช้ duty 70%
% ก่อนรัน: เปิด DC_Lab ตั้งพอร์ต COM ต่อ 24V ยึด Coupling ให้แน่น เพลาหมุนอิสระ
% ใช้กับโหมด 1 เท่านั้น (duty 0 = หยุด)

if nargin < 1, duty = 40; end
assert(isscalar(duty) && duty > 0 && duty <= 100, 'duty ต้องอยู่ระหว่าง 0-100');

mdl = 'DC_Lab';
if ~bdIsLoaded(mdl), open_system(mdl); end
assert(strcmp(get_param(mdl,'SimulationStatus'), 'stopped'), 'กด Stop โมเดลก่อน');

set_param([mdl '/PWM Range'], 'Value', '0');
set_param([mdl '/Manual_or_Sweep'], 'sw', '0');
set_param(mdl, 'StopTime', '12', 'EnablePacing', 'on');
assignin('base', 'sweep_duty', [duty 0]);
assignin('base', 'sweep_hold', 10);
assignin('base', 'pwm_freq', 2000);
evalin('base', 'clear rpm duty_eff out');

fprintf('\nติดเทปบนเพลา และเริ่มถ่ายวิดีโอ  (duty %g%% นาน 10 วินาที)\n', duty);
input('กด Enter เพื่อเริ่ม (หยุดฉุกเฉิน: Ctrl+C) ', 's');

cl = onCleanup(@() safeStop(mdl)); %#ok<NASGU>
set_param(mdl, 'SimulationCommand', 'start');
t0 = tic;
while ~(strcmp(get_param(mdl,'SimulationStatus'), 'running') && get_param(mdl,'SimulationTime') > 0.3)
    assert(toc(t0) < 40, 'โมเดลไม่เริ่มเดิน เช็ก COM Port และสาย USB');
    pause(0.1);
end
t0 = tic;
while ~strcmp(get_param(mdl,'SimulationStatus'), 'stopped')
    assert(toc(t0) < 60, 'หมดเวลารอ ให้ตัดไฟมอเตอร์');
    pause(0.2);
end
pause(0.5);

if evalin('base', 'exist(''out'', ''var'')')
    rpm = evalin('base', 'out.rpm');  de = evalin('base', 'out.duty_eff');
else
    rpm = evalin('base', 'rpm');      de = evalin('base', 'duty_eff');
end
t = double(rpm.Time(:));
r = double(squeeze(rpm.Data));  r = r(:);

dmax = max(double(de.Data(:)));
if dmax < 0.5*duty
    error('บอร์ดไม่ได้รับคำสั่ง (duty สูงสุด %.1f%%) กด Reset บน Nucleo แล้วลองใหม่', dmax);
end

steady = r(t >= 2 & t < 9.5);
N_enc  = trapz(t, r)/60;
m  = mean(steady);
sd = std(steady);
same = 100*mean(sign(steady) == sign(m) & steady ~= 0);

figure; plot(t, r); grid on
xlabel('t (s)'); ylabel('rpm'); title(sprintf('Encoder test, duty %g%%', duty));

fprintf('\nความเร็วเฉลี่ยช่วงคงที่ : %.2f rpm (SD %.2f)\n', m, sd);
fprintf('ข้อมูลที่ทิศตรงกับค่าเฉลี่ย : %.1f %%\n', same);
fprintf('Encoder อ่านรวม        : %.2f รอบ\n', N_enc);

N_true = str2double(strrep(input('นับจากวิดีโอได้กี่รอบ (รวมเศษ): ', 's'), ',', '.'));
if ~(isfinite(N_true) && N_true > 0)
    disp('ไม่ได้ใส่จำนวนรอบที่ถูกต้อง จึงสรุปความถูกต้องไม่ได้');  return;
end
ratio = abs(N_enc)/N_true;
fprintf('อัตราส่วน Encoder/จริง : %.3f\n', ratio);

ok = true;
if abs(ratio - 1) > 0.05
    ok = false;
    fprintf('[ไม่ผ่าน] จำนวนรอบคลาดเกิน 5%%  ถ้าอัตราส่วนคงที่ทุกครั้ง ให้ตั้ง PPR ประมาณ PPR_ปัจจุบัน / %.3f\n', ratio);
end
if same < 99
    ok = false;
    disp('[ไม่ผ่าน] ค่าเป็นศูนย์หรือสลับทิศบางช่วง เช็กสาย A/B, ไฟ, GND และ Coupling');
end
if abs(m) > 0 && sd/abs(m) > 0.1
    ok = false;
    fprintf('[ไม่ผ่าน] ความเร็วแกว่ง SD = %.1f %% ของค่าเฉลี่ย\n', 100*sd/abs(m));
end
if ok
    disp('[ผ่าน] Encoder สอดคล้องกับจำนวนรอบจริง');
    if m < 0, disp('ค่าติดลบ = ทิศกลับกับที่กำหนด (ไม่ใช่ความเสียหาย)'); end
end
end

function safeStop(mdl)
try
    if ~strcmp(get_param(mdl,'SimulationStatus'), 'stopped')
        set_param([mdl '/PWM Range'], 'Value', '0');
        set_param([mdl '/Manual_or_Sweep'], 'sw', '1');
        pause(0.7);
        set_param(mdl, 'SimulationCommand', 'stop');
    end
catch err
    warning('หยุดอัตโนมัติไม่สำเร็จ ให้ตัดไฟ 24V: %s', err.message);
end
end
