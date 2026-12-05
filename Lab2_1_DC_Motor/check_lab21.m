function check_lab21
%% ตรวจข้อมูล Lab 2.1 จาก tables_new/*.csv  (ต้องสร้างตารางล่าสุดก่อน)
here = fileparts(which('lab21_run'));  tdir = fullfile(here,'tables_new');
f = @(n) fullfile(tdir,n);  R = cell(0,3);
ok = @(c) ~isempty(c) && all(c(:));
for n = {'steps_all.csv','Z_offset.csv','fft_peaks.csv','lpf_effect.csv'}
  R = add(R, isfile(f(n{1})), ['มีไฟล์ ' n{1}], '');
end
if ~isfile(f('steps_all.csv')), show(R); return; end
S = readtable(f('steps_all.csv'));  S.type = string(S.type);  S.tag = string(S.tag);
Vs = 12;  ovf = fullfile(here,'override.mat');
if isfile(ovf), O = load(ovf); if isfield(O,'Vs'), Vs = O.Vs; end, end

%% Z : ออฟเซ็ตกระแส
if isfile(f('Z_offset.csv'))
  Z = readtable(f('Z_offset.csv'));  v = Z.V_mean(1);
  R = add(R, v>1.5 && v<1.8, 'V_I0 รอบ Z อยู่ในช่วง 1.5-1.8 V', sprintf('%.4f V',v));
  R = add(R, Z.V_std(1)<0.02, 'สัญญาณ Z นิ่ง (SD < 20 mV)', sprintf('SD %.1f mV',1e3*Z.V_std(1)));
end

%% A : ไม่มีโหลด
freqsA = [500 2000 10000];  rp50 = nan(1,numel(freqsA));
for k = 1:numel(freqsA)
  fq = freqsA(k);  M = nan(10,3);
  for r = 1:3
    tag = sprintf('A_f%d_r%d',fq,r);  a = S(S.tag==string(tag),:);
    R = add(R, height(a)==21, ['มีรอบ ' tag ' (21 ขั้น)'], sprintf('%d ขั้น',height(a)));
    if height(a)~=21, continue; end
    R = add(R, ok(double(a.duty_match)==1), [tag ' duty ตรงที่สั่งทุกขั้น'], '');
    z = a(a.duty_cmd==0,:);
    R = add(R, max(abs(z.I_mean_A))<0.15, [tag ' กระแสตอน duty 0 ใกล้ 0 (<0.15 A)'], sprintf('สูงสุด %.3f A',max(abs(z.I_mean_A))));
    n = sortrows(a(a.duty_cmd>0,:),'duty_cmd');  rp = abs(n.rpm_mean);  M(:,r) = rp;
    mv = n.rpm_mean(rp>20);
    R = add(R, isempty(mv) || all(sign(mv)==sign(mv(1))), [tag ' ทิศหมุนคงที่'], '');
    R = add(R, ~isempty(mv) && all(diff(rp(rp>20))>0), [tag ' |rpm| เพิ่มตาม duty'], '');
    hi = n.duty_cmd>=50;
    R = add(R, ok(n.rpm_std(hi) ./ max(rp(hi),1) < 0.15), [tag ' rpm นิ่ง (SD<15% ที่ duty>=50)'], sprintf('สูงสุด %.1f%%',100*max(n.rpm_std(hi)./max(rp(hi),1))));
    R = add(R, n.I_mean_A(end)<1, [tag ' กระแสไม่มีโหลดที่ 100% < 1 A (เกณฑ์ประมาณ)'], sprintf('%.2f A',n.I_mean_A(end)), 'WARN');
  end
  if all(~isnan(M(:)))
    cv = std(M(5:10,:),0,2) ./ mean(M(5:10,:),2);
    R = add(R, max(cv)<0.05, sprintf('PWM %d Hz: 3 รอบซ้ำกัน (CV<5%% ที่ duty>=50)',fq), sprintf('CV สูงสุด %.1f%%',100*max(cv)));
    rp50(k) = mean(M(5,:));
  end
end
if all(~isnan(rp50))
  R = add(R, (max(rp50)-min(rp50))/mean(rp50)<0.10, 'ความเร็วที่ duty 50% ต่างกันระหว่างความถี่ PWM < 10%', sprintf('%.0f / %.0f / %.0f rpm',rp50));
end
Aall = S(S.type=="A",:);  w0 = max(abs(Aall.rpm_mean));

%% B : stall + ตาชั่ง
Bt = nan(10,3);  Bi = nan(10,3);  Bdc = (10:10:100)';
for r = 1:3
  b = S(S.type=="B" & startsWith(S.tag,"B_f2000") & endsWith(S.tag,sprintf('_r%d',r)) & S.duty_cmd>0,:);
  R = add(R, height(b)==10, sprintf('รอบ B ซ้ำที่ %d ครบ 10 ขั้น',r), sprintf('%d ขั้น',height(b)));
  if height(b)~=10, continue; end
  b = sortrows(b,'duty_cmd');  Bt(:,r) = b.tau_Nm;  Bi(:,r) = b.I_mean_A;
  R = add(R, ok(~isnan(b.scale_g)), sprintf('B r%d กรอกกรัมครบทุกขั้น',r), '');
  R = add(R, ok(double(b.duty_match)==1), sprintf('B r%d duty ตรงที่สั่ง',r), '');
  R = add(R, ok(diff(b.tau_Nm)>-0.01), sprintf('B r%d แรงบิดเพิ่มตาม duty',r), sprintf('ที่ 100%%: %.0f g = %.3f N.m',b.scale_g(end),b.tau_Nm(end)));
  R = add(R, ok(abs(b.rpm_mean) < 0.05*max(w0,1)), sprintf('B r%d มอเตอร์ติด (rpm ~ 0)',r), sprintf('สูงสุด %.1f rpm',max(abs(b.rpm_mean))), 'WARN');
end
if all(~isnan(Bt(:)))
  cv = std(Bt(3:10,:),0,2) ./ mean(Bt(3:10,:),2);
  R = add(R, max(cv)<0.10, 'แรงบิด stall ซ้ำกัน 3 รอบ (CV<10% ที่ duty>=30)', sprintf('CV สูงสุด %.1f%%',100*max(cv)));
  tm = mean(Bt,2);  im = mean(Bi,2);  p = polyfit(im(3:end),tm(3:end),1);
  c = corrcoef(im(3:end),tm(3:end));
  R = add(R, c(1,2)^2>0.95, 'แรงบิดเป็นเส้นตรงกับกระแส (R^2>0.95)', sprintf('Kt = %.4f N.m/A , R^2 = %.3f',p(1),c(1,2)^2));
  Rst = Vs*Bdc(1:6)/100 ./ im(1:6);
  R = add(R, std(Rst)/mean(Rst)<0.10, 'R = V/I ที่ stall (duty 10-60%) สม่ำเสมอ', sprintf('R = %.2f ohm (ขึ้นกับ S_I ที่ยังไม่ปรับเทียบ)',mean(Rst)));
end

%% E : FFT / LPF
fE = [100 200 400 2000 20000];
if isfile(f('fft_peaks.csv')) && isfile(f('lpf_effect.csv'))
  P = readtable(f('fft_peaks.csv'));  L = readtable(f('lpf_effect.csv'));
  for fq = fE
    R = add(R, any(P.pwm_freq_Hz==fq), sprintf('มีผล FFT ของ PWM %d Hz',fq), '');
    R = add(R, any(L.pwm_freq_Hz==fq), sprintf('มีผล LPF ของ PWM %d Hz',fq), '');
  end
  R = add(R, ok(L.std_lpf_rpm < L.std_raw_rpm), 'LPF ลด SD ของ rpm ทุกกรณี', '');
  for fq = [100 200 400]
    pk = P.peak_Hz(P.pwm_freq_Hz==fq);
    if ~isempty(pk)
      R = add(R, min(abs(pk-fq))<3, sprintf('PWM %d Hz: พบยอดใกล้ %d Hz ในสเปกตรัม rpm',fq,fq), sprintf('ใกล้สุดห่าง %.2f Hz',min(abs(pk-fq))), 'WARN');
    end
  end
end

show(R);
fprintf('\nต้องตรวจเองนอกข้อมูล (สคริปต์ตรวจไม่ได้):\n');
fprintf('  - S_I เทียบมัลติมิเตอร์ (ตอนนี้ค่าสมมติ)   - สเกล rpm / อัตราทดเกียร์ (เพลา encoder เทียบกับแขนวัดแรงบิด)\n');
fprintf('  - เครื่องหมาย rpm (ติดลบ ใช้ค่าสัมบูรณ์ได้)   - รอบ L (Locked Anti-Phase) ต้องถาม TA ก่อน\n');
fprintf('  - Vs ที่ใช้ = %.1f V   ความเร็วสูงสุดรอบ A = %.0f rpm (ดิบ)\n', Vs, w0);
end

function R = add(R, cond, name, detail, level)
if nargin<5, level = 'FAIL'; end
if cond, st = 'PASS'; else, st = level; end
R(end+1,:) = {st, name, detail};
end

function show(R)
for i = 1:size(R,1), fprintf('[%s] %s   %s\n', R{i,1}, R{i,2}, R{i,3}); end
np = sum(strcmp(R(:,1),'PASS'));  nf = sum(strcmp(R(:,1),'FAIL'));  nw = sum(strcmp(R(:,1),'WARN'));
fprintf('\nสรุป: ผ่าน %d  เตือน %d  ไม่ผ่าน %d  (จาก %d ข้อ)\n', np, nw, nf, size(R,1));
end