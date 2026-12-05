function check_encoder(mode)
% check_encoder           ขั้น 1: หมุนเพลา Encoder ด้วยมือ 10 รอบ x 3 ครั้ง หาตัวคูณสเกล K
%                         (ตัดไฟแล้วคลาย Coupling ก่อน)  ผ่านแล้วบันทึก encoder_cal.mat
% check_encoder('motor')  ขั้น 2: ขัน Coupling กลับ ให้มอเตอร์หมุน 40/70/100% ตรวจความสมเหตุสมผล
% ใช้กับ DC_Lab โหมด 1 เท่านั้น

if nargin < 1, mode = 'hand'; end
mdl  = 'DC_Lab';
here = fileparts(which('check_encoder'));
calf = fullfile(here, 'encoder_cal.mat');
if ~bdIsLoaded(mdl), open_system(mdl); end
assert(strcmp(get_param(mdl,'SimulationStatus'), 'stopped'), 'กด Stop โมเดลก่อน');
cl = onCleanup(@() safeStop(mdl)); %#ok<NASGU>

switch lower(mode)
case 'hand'
    Nrev = 10;  K = nan(1,3);
    for i = 1:3
        fprintf('\nครั้งที่ %d/3: เมื่อกด Enter ให้รอ 3 วินาที หมุนทางเดียว %d รอบพอดี แล้วหยุดนิ่ง\n', i, Nrev);
        input('กด Enter เมื่อพร้อม ', 's');
        [t, r] = runModel(mdl, 'manual', 0, 30);
        K(i) = abs(trapz(t, r)/60) / Nrev;
        idle = max(abs(r(t < 2)));
        fprintf('  ตัวคูณ K = %.3f   rpm ตอนอยู่นิ่งสูงสุด = %.3f\n', K(i), idle);
        assert(K(i) > 0.05, 'แทบไม่มีค่าจาก Encoder เช็กสายและกด Reset');
        assert(t(end) > 29, 'ข้อมูลไม่ครบ 30 วินาที ลองใหม่');
    end
    spread = 100*(max(K) - min(K))/mean(K);
    fprintf('\nK เฉลี่ย = %.3f   ต่างกันสูงสุด = %.1f %%\n', mean(K), spread);
    if spread <= 3
        K_trials = K;  K = mean(K);
        save(calf, 'K', 'K_trials');
        fprintf('[ผ่าน] สเกลคงที่ บันทึก K = %.3f ใน encoder_cal.mat\n', K);
        disp('ต่อไป: ตัดไฟ ขัน Coupling กลับ แล้วรัน check_encoder(''motor'')');
    else
        disp('[ไม่ผ่าน] สามครั้งไม่ตรงกัน ตรวจจำนวนรอบ สาย A/B และการยึด Encoder แล้วทำใหม่');
    end

case 'motor'
    assert(isfile(calf), 'ยังไม่มี encoder_cal.mat ให้รัน check_encoder ก่อน');
    C = load(calf);
    input('ขัน Coupling แล้ว เพลาหมุนอิสระ ถอดแขนออก กด Enter (หยุดฉุกเฉิน Ctrl+C) ', 's');
    D = [40 70 100];  m = zeros(1,3);  s = zeros(1,3);
    for i = 1:3
        [t, r] = runModel(mdl, 'sweep', D(i), 8);
        x = r(t >= 2 & t < 5.5) / C.K;
        m(i) = mean(x);  s(i) = std(x);
        fprintf('duty %3d%% : %7.2f rpm (SD %.2f)\n', D(i), m(i), s(i));
        assert(abs(m(i)) > 1, 'มอเตอร์ไม่หมุนหรือไม่มีค่า หยุดและตรวจสอบ');
        pause(2);
    end
    a = abs(m);
    sameDir = all(sign(m) == sign(m(1)));
    rising  = all(diff(a) > 0);
    inRange = a(3) >= 50 && a(3) <= 90;       % เทียบพิกัด 70 rpm แบบคร่าว ๆ
    fprintf('\nทิศเดียวกัน: %d   เร็วขึ้นตาม duty: %d   ที่ 100%% อยู่ในช่วง 50-90 rpm: %d\n', ...
        sameDir, rising, inRange);
    if sameDir && rising && inRange
        disp('[ผ่าน] ค่าสมเหตุสมผล รัน lab21_run(''Z'',''A'') ได้');
    else
        disp('[ไม่ผ่าน] ส่งผลทั้งหมดมาตรวจก่อนรันรอบ A');
    end

otherwise
    error('ใช้ check_encoder หรือ check_encoder(''motor'')');
end
end

function [t, r] = runModel(mdl, how, duty, T)
set_param([mdl '/PWM Range'], 'Value', '0');
if strcmp(how, 'manual')
    set_param([mdl '/Manual_or_Sweep'], 'sw', '1');
else
    set_param([mdl '/Manual_or_Sweep'], 'sw', '0');
end
assignin('base', 'sweep_duty', [duty 0]);
assignin('base', 'sweep_hold', 6);
assignin('base', 'pwm_freq', 2000);
set_param(mdl, 'StopTime', num2str(T), 'EnablePacing', 'on');
evalin('base', 'clear rpm out');
set_param(mdl, 'SimulationCommand', 'start');
t0 = tic;
while ~(strcmp(get_param(mdl,'SimulationStatus'), 'running') && get_param(mdl,'SimulationTime') > 0.3)
    assert(toc(t0) < 40, 'โมเดลไม่เริ่มเดิน เช็ก COM Port และสาย USB');
    pause(0.1);
end
disp('  เริ่มแล้ว...');
t0 = tic;
while ~strcmp(get_param(mdl,'SimulationStatus'), 'stopped')
    assert(toc(t0) < T + 40, 'หมดเวลารอ ให้ตัดไฟมอเตอร์');
    pause(0.2);
end
pause(0.5);
if evalin('base', 'exist(''out'', ''var'')')
    s = evalin('base', 'out.rpm');
else
    s = evalin('base', 'rpm');
end
t = double(s.Time(:));
r = double(squeeze(s.Data));  r = r(:);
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
