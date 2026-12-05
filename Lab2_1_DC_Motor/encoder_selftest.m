function encoder_selftest
% encoder_selftest  ตรวจสัญญาณ Encoder อัตโนมัติ (ไม่ต้องหมุนมือ/นับรอบ)
% ลำดับ: หยุดนิ่ง -> 40% -> 70% -> 100% -> 40% ซ้ำ
% ตรวจได้: ค่าตอนนิ่ง, ทิศ, สัญญาณหลุด, แนวโน้มตาม duty, ความซ้ำได้
% ตรวจไม่ได้: ความถูกต้องของสเกล rpm (ต้องมีค่าอ้างอิงภายนอก)
% ใช้กับ DC_Lab โหมด 1 เท่านั้น

mdl = 'DC_Lab';
if ~bdIsLoaded(mdl), open_system(mdl); end
assert(strcmp(get_param(mdl,'SimulationStatus'), 'stopped'), 'กด Stop โมเดลก่อน');
input('ขัน Coupling ถอดแขนออก ให้เพลาหมุนอิสระ กด Enter (หยุดฉุกเฉิน Ctrl+C) ', 's');
cl = onCleanup(@() safeStop(mdl)); %#ok<NASGU>

D = [0 40 70 100 40];
m = zeros(size(D));  sd = m;  same = m;  drop = m;  idleMax = NaN;
for i = 1:numel(D)
    [t, r, dmax] = runModel(mdl, D(i), 8);
    ix = t >= 2 & t < 5.5;
    assert(any(ix), 'ข้อมูลไม่ครบ ลองใหม่');
    x = r(ix);
    m(i) = mean(x);  sd(i) = std(x);
    if D(i) == 0
        idleMax = max(abs(x));
        fprintf('หยุดนิ่ง  : |rpm| สูงสุด = %.3f\n', idleMax);
    else
        assert(dmax >= 0.5*D(i), 'บอร์ดไม่ได้รับคำสั่ง (duty %.1f%%) กด Reset แล้วลองใหม่', dmax);
        same(i) = 100*mean(sign(x) == sign(m(i)) & x ~= 0);
        drop(i) = 100*mean(abs(x) < 0.2*abs(m(i)));
        fprintf('duty %3d%% : %9.2f rpm  SD %5.1f %%  ทิศตรง %5.1f %%  ค่าหลุด %4.1f %%\n', ...
            D(i), m(i), 100*sd(i)/max(abs(m(i)), eps), same(i), drop(i));
    end
    pause(3);
end

a = abs(m);  run = 2:5;
repErr = 100*abs(a(5) - a(2))/max(a(2), eps);
names  = {'ตอนนิ่งอ่านได้ใกล้ 0', 'มีสัญญาณทุก duty', 'ทิศไม่สลับ', ...
          'ไม่มีสัญญาณหลุด', 'เร็วขึ้นตาม duty', '40% ซ้ำได้ใกล้เดิม'};
pass   = [idleMax < 2, all(a(run) > 5), ...
          all(same(run) >= 99) && all(sign(m(run)) == sign(m(2))), ...
          all(drop(run) < 0.5), a(2) < a(3) && a(3) < a(4), repErr <= 5];

fprintf('\n40%% สองรอบต่างกัน %.1f %%\n', repErr);
for k = 1:numel(pass)
    if pass(k), s = 'ผ่าน'; else, s = 'ไม่ผ่าน'; end
    fprintf('  [%s] %s\n', s, names{k});
end
if all(pass)
    disp('สรุป: สัญญาณ Encoder ทำงานสม่ำเสมอ (ยังไม่ได้ยืนยันสเกล rpm)');
else
    disp('สรุป: มีข้อไม่ผ่าน ตรวจสาย A/B, ไฟ, GND และ Coupling');
end

figure; bar(a(run)); grid on
set(gca, 'XTickLabel', {'40%', '70%', '100%', '40% ซ้ำ'}); ylabel('|rpm|');
title('Encoder self-test');
end

function [t, r, dmax] = runModel(mdl, duty, T)
set_param([mdl '/PWM Range'], 'Value', '0');
set_param([mdl '/Manual_or_Sweep'], 'sw', '0');
assignin('base', 'sweep_duty', [duty 0]);
assignin('base', 'sweep_hold', 6);
assignin('base', 'pwm_freq', 2000);
set_param(mdl, 'StopTime', num2str(T), 'EnablePacing', 'on');
evalin('base', 'clear rpm duty_eff out');
set_param(mdl, 'SimulationCommand', 'start');
t0 = tic;
while ~(strcmp(get_param(mdl,'SimulationStatus'), 'running') && get_param(mdl,'SimulationTime') > 0.3)
    assert(toc(t0) < 40, 'โมเดลไม่เริ่มเดิน เช็ก COM Port และสาย USB');
    pause(0.1);
end
t0 = tic;
while ~strcmp(get_param(mdl,'SimulationStatus'), 'stopped')
    assert(toc(t0) < T + 40, 'หมดเวลารอ ให้ตัดไฟมอเตอร์');
    pause(0.2);
end
pause(0.5);
if evalin('base', 'exist(''out'', ''var'')')
    s = evalin('base', 'out.rpm');  d = evalin('base', 'out.duty_eff');
else
    s = evalin('base', 'rpm');      d = evalin('base', 'duty_eff');
end
t = double(s.Time(:));
r = double(squeeze(s.Data));  r = r(:);
dmax = max(double(d.Data(:)));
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
