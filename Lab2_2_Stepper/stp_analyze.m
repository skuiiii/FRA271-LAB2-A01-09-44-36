function stp_analyze(label)
%% stp_analyze  อ่าน data_stp/*.mat -> ตาราง tables_stp/*.csv + กราฟ figs_stp/*.png + ตรวจความครบ
%  รันได้ทุกเมื่อ ไม่สั่งมอเตอร์

if nargin >= 1, setappdata(0, 'stp_label', label); end
P = stp_params();
if ~isfolder(P.tabDir), mkdir(P.tabDir); end
if ~isfolder(P.figDir), mkdir(P.figDir); end
files = dir(fullfile(P.dataDir, '*.mat'));
assert(~isempty(files), 'ยังไม่มีข้อมูลใน %s', P.dataDir);

% ---- ค่าปรับเทียบจากรอบ C
cal = struct('spr', P.spr, 'K', 1, 'sgn', [NaN NaN], 'nrev', [NaN NaN]);
if isfile(P.calFile), c = load(P.calFile); for f = fieldnames(c)', cal.(f{1}) = c.(f{1}); end, end
spr = cal.spr;  if isnan(spr), spr = P.spr; end
fprintf('ใช้ step ต่อรอบ = %.1f , สเกล encoder K = %.4f\n', spr, cal.K);

S = {}; F = {}; Pl = {}; A = {}; echoBad = {};
ex = struct();                                   % ข้อมูลตัวอย่างสำหรับกราฟ
for i = 1:numel(files)
  D = load(fullfile(files(i).folder, files(i).name));
  if ~isfield(D, 'meta') || ~isfield(D.meta, 'phase'), continue; end
  m = D.meta;  [t, rpmM, rpmE, errFS] = prep(D, cal, spr);
  rep = sscanf(regexp(m.tag, 'r(\d+)$', 'match', 'once'), 'r%d');
  if max(D.fcmd) > 0 && abs(max(D.fecho) - max(D.fcmd))/max(D.fcmd) > 0.02
    echoBad(end+1,:) = {m.tag, max(D.fcmd), max(D.fecho)}; %#ok<AGROW>
  end
  switch m.phase
    case 'S'
      on = D.fcmd > 0;  ix = on & t > t(find(on,1)) + 0.5;
      thM = cumtrapz(t, rpmM)*6;  thC = cumtrapz(t, rpmE)*6;  % องศา
      dev = thM(ix) - thC(ix);  dev = dev - mean(dev);
      S(end+1,:) = {m.tag, m.mode, m.mu, rep, 360/spr/m.mu, thC(end), thM(end), ...
                    sqrt(mean(dev.^2)), max(abs(dev))}; %#ok<AGROW>
      if rep == 1, ex.S.(m.mode) = struct('t', t, 'thM', thM, 'thC', thC, 'step', 360/spr/m.mu); end
    case 'F'
      for j = 1:size(m.win, 1)
        ix = t >= m.win(j,1) & t < m.win(j,2);
        e = mean(rpmE(ix));  v = mean(rpmM(ix));  sd = std(rpmM(ix));
        F(end+1,:) = {m.tag, m.mode, m.mu, rep, m.win(j,3), mean(D.fcmd(ix)), mean(D.fecho(ix)), ...
                      e, v, sd, v/e, 100*sd/max(abs(v),eps), abs(v/e - 1) < P.okBand}; %#ok<AGROW>
      end
    case 'P'
      pass = false(size(m.win,1),1);
      for j = 1:size(m.win, 1)
        ix = t >= m.win(j,1) & t < m.win(j,2);
        r = mean(rpmM(ix)) / mean(rpmE(ix));  pass(j) = abs(r - 1) < P.okBand;
        Pl(end+1,:) = {m.tag, m.mode, m.mu, rep, m.win(j,3), m.win(j,3)*spr*m.mu/60, r, pass(j)}; %#ok<AGROW>
      end
    case 'A'
      % เทียบกับความถี่ที่บอร์ดรับจริง (echo) ไม่ใช่ที่ Simulink สั่ง เพราะ echo ช้ากว่าคำสั่ง ~20-30 ms
      fe = D.fecho(:);  fe(isnan(fe)) = 0;
      rpmEc = fe * 60 / (spr * m.mu);
      errE = cumtrapz(t, rpmEc - rpmM) / 60 * spr;           % จำนวน full step ที่เพลาตามไม่ทัน
      ix = t >= m.ramp(1) & t <= m.ramp(2) + 0.05;
      k0 = find(ix & errE > P.lossSteps, 1);
      if isempty(k0), rl = NaN; fl = NaN; else, rl = rpmEc(k0); fl = fe(k0); end
      n = max(1, round(0.1 / P.Ts));  mm = movmean(rpmM, n);
      [~, kend] = min(abs(t - m.ramp(2)));
      A(end+1,:) = {m.tag, m.mode, m.mu, m.acc, rep, rl, fl, max(mm(ix)), errE(kend)}; %#ok<AGROW>
      if rep == 1 && strcmp(m.mode,'FULL') && (~isfield(ex,'A') || m.acc == 300)
        ex.A = struct('t',t,'e',rpmEc,'m',rpmM,'err',-errE,'k0',k0,'acc',m.acc);
      end
  end
end

%% ---- เขียนตาราง
wt(P, 'cal.csv', {cal.spr, cal.K, cal.sgn(1), cal.sgn(end), cal.nrev(1), cal.nrev(end)}, ...
   {'steps_per_rev','K_encoder','sign_dir0','sign_dir1','rev_counted_dir0','rev_counted_dir1'});
Ts = wt(P, 'stepres.csv', S, {'tag','mode','mu','rep','step_deg','angle_cmd_deg','angle_meas_deg','rms_dev_deg','peak_dev_deg'});
Tf = wt(P, 'freq_speed.csv', F, {'tag','mode','mu','rep','rpm_target','f_cmd_Hz','f_echo_Hz', ...
   'rpm_exp','rpm_meas','rpm_sd','ratio','ripple_pct','ok'});
Tp = wt(P, 'pullin_levels.csv', Pl, {'tag','mode','mu','rep','rpm','f_Hz','ratio','pass'});
Ta = wt(P, 'lossstep.csv', A, {'tag','mode','mu','acc_rpm_s','rep','rpm_loss','f_loss_Hz','rpm_max_followed','lag_fullsteps_end'});
wt(P, 'echo_mismatch.csv', echoBad, {'tag','f_cmd_max','f_echo_max'});

names = {P.modes.name};  mus = [P.modes.mu];
%% ---- สรุปต่อโหมด
if ~isempty(Tf)
  rows = {};
  for k = 1:numel(names)
    q = Tf(strcmp(Tf.mode, names{k}) & Tf.ok, :);
    if height(q) < 2, continue; end
    p = polyfit(q.f_cmd_Hz, q.rpm_meas, 1);  c = corrcoef(q.f_cmd_Hz, q.rpm_meas);
    rows(end+1,:) = {names{k}, mus(k), p(1), 60/(spr*mus(k)), 100*(p(1)/(60/(spr*mus(k)))-1), c(1,2)^2, ...
      mean(Tf.ok(strcmp(Tf.mode, names{k})))}; %#ok<AGROW>
  end
  wt(P, 'slope_per_mode.csv', rows, {'mode','mu','slope_rpm_per_Hz','slope_theory','error_pct','R2','fraction_ok'});
  rows = {};
  for k = 1:numel(names)
    for v = P.F.rpm
      q = Tf(strcmp(Tf.mode, names{k}) & Tf.rpm_target == v, :);
      if isempty(q), continue; end
      rows(end+1,:) = {names{k}, mus(k), v, mean(q.f_cmd_Hz), mean(q.rpm_meas), std(q.rpm_meas), ...
        mean(q.ripple_pct), height(q), all(q.ok)}; %#ok<AGROW>
    end
  end
  wt(P, 'freq_speed_summary.csv', rows, {'mode','mu','rpm_target','f_cmd_Hz','rpm_mean','rpm_sd_between_reps','ripple_pct','n_reps','all_ok'});
end
Tpi = table();
if ~isempty(Tp)
  rows = {};
  for tg = unique(Tp.tag)'
    q = Tp(strcmp(Tp.tag, tg{1}), :);  q = sortrows(q, 'rpm');
    kf = find(~q.pass, 1);
    if isempty(kf), v = q.rpm(end); note = 'ไม่พบขีดจำกัด (เพิ่ม rpm ใน P.P.rpm)';
    elseif kf == 1, v = NaN; note = 'ล้มเหลวตั้งแต่ระดับแรก';
    else, v = q.rpm(kf-1); note = ''; end
    rows(end+1,:) = {tg{1}, q.mode{1}, q.mu(1), q.rep(1), v, v*spr*q.mu(1)/60, note}; %#ok<AGROW>
  end
  Tpi = wt(P, 'pullin.csv', rows, {'tag','mode','mu','rep','rpm_pullin','f_pullin_Hz','note'});
end
if ~isempty(Ta)
  rows = {};
  for k = 1:numel(names)
    for a = P.A.acc
      q = Ta(strcmp(Ta.mode, names{k}) & Ta.acc_rpm_s == a, :);
      if isempty(q), continue; end
      rows(end+1,:) = {names{k}, mus(k), a, mean(q.rpm_max_followed), std(q.rpm_max_followed), ...
        mean(q.rpm_max_followed)*spr*mus(k)/60, mean(q.rpm_loss,'omitnan'), sum(~isnan(q.rpm_loss)), height(q)}; %#ok<AGROW>
    end
  end
  wt(P, 'lossstep_summary.csv', rows, {'mode','mu','acc_rpm_s','rpm_followed_mean','rpm_followed_sd','f_followed_Hz','rpm_cmd_at_8step_lag','n_found','n_runs'});
end

%% ---- กราฟ
col = lines(numel(names));
if isfield(ex, 'S')
  fg = figure('Visible','off','Position',[100 100 1100 650]);
  mm = fieldnames(ex.S);
  for k = 1:numel(mm)
    s = ex.S.(mm{k});  subplot(2, 3, k);
    stairs(s.t, floor(s.thC/s.step + 1e-9)*s.step, 'k--'); hold on
    plot(s.t, s.thM, 'LineWidth', 1.2); grid on
    title(sprintf('%s (%.3f°/step)', mm{k}, s.step)); xlabel('t (s)'); ylabel('มุม (องศา)');
  end
  legend('มุมที่สั่ง (ทีละ step)', 'มุมจริงจาก encoder', 'Location', 'northwest');
  saveFig(fg, P, 'S_staircase');
end
if ~isempty(Tf)
  fg = figure('Visible','off','Position',[100 100 1000 420]);
  subplot(1,2,1); hold on
  for k = 1:numel(names)
    q = Tf(strcmp(Tf.mode, names{k}), :);  if isempty(q), continue; end
    plot(q.f_cmd_Hz, q.rpm_meas, 'o', 'Color', col(k,:), 'DisplayName', names{k});
    ff = logspace(log10(min(q.f_cmd_Hz)), log10(max(q.f_cmd_Hz)), 20);
    plot(ff, ff*60/(spr*mus(k)), '-', 'Color', col(k,:), 'HandleVisibility', 'off');
  end
  set(gca, 'XScale', 'log'); grid on; xlabel('ความถี่ STEP (Hz)'); ylabel('ความเร็ว (rpm)');
  title('ความเร็วเทียบความถี่ (เส้น = ทฤษฎี 60f/(N\mu))'); legend('Location','northwest');
  subplot(1,2,2); hold on
  for k = 1:numel(names)
    q = Tf(strcmp(Tf.mode, names{k}), :);  if isempty(q), continue; end
    plot(q.rpm_exp, q.rpm_meas, 'o', 'Color', col(k,:), 'DisplayName', names{k});
  end
  mx = max(Tf.rpm_exp)*1.05;  plot([0 mx], [0 mx], 'k--', 'DisplayName', 'วัด = คาด');
  grid on; xlabel('ความเร็วที่คาด (rpm)'); ylabel('ความเร็วที่วัด (rpm)'); legend('Location','northwest');
  saveFig(fg, P, 'F_speed_vs_freq');

  fg = figure('Visible','off','Position',[100 100 600 420]); hold on
  for k = 1:numel(names)
    q = Tf(strcmp(Tf.mode, names{k}), :);  if isempty(q), continue; end
    g = arrayfun(@(v) mean(q.ripple_pct(q.rpm_target==v)), P.F.rpm);
    plot(P.F.rpm, g, 'o-', 'Color', col(k,:), 'DisplayName', names{k});
  end
  grid on; xlabel('ความเร็ว (rpm)'); ylabel('การกระเพื่อมของความเร็ว SD/mean (%)');
  title('ความเรียบของการหมุนในแต่ละโหมด'); legend; saveFig(fg, P, 'F_ripple');
end
if ~isempty(Tpi)
  fg = figure('Visible','off','Position',[100 100 900 380]);
  mv = nan(1,numel(names)); sv = mv; fv = mv;
  for k = 1:numel(names)
    q = Tpi(strcmp(Tpi.mode, names{k}), :);
    if ~isempty(q), mv(k) = mean(q.rpm_pullin,'omitnan'); sv(k) = std(q.rpm_pullin,'omitnan'); fv(k) = mean(q.f_pullin_Hz,'omitnan'); end
  end
  subplot(1,2,1); bar(mv); hold on; errorbar(1:numel(names), mv, sv, 'k.');
  set(gca,'XTickLabel',names); ylabel('rpm'); title('Start/Stop speed (เฉลี่ย ± SD)'); grid on
  subplot(1,2,2); bar(fv); set(gca,'XTickLabel',names,'YScale','log'); ylabel('Hz'); title('Start/Stop frequency'); grid on
  saveFig(fg, P, 'P_pullin');
end
if ~isempty(Ta)
  fg = figure('Visible','off','Position',[100 100 600 420]); hold on
  for k = P.A.modes
    q = Ta(strcmp(Ta.mode, names{k}), :);  if isempty(q), continue; end
    mv = arrayfun(@(a) mean(q.rpm_max_followed(q.acc_rpm_s==a)), P.A.acc);
    sv = arrayfun(@(a) std(q.rpm_max_followed(q.acc_rpm_s==a)), P.A.acc);
    errorbar(P.A.acc, mv, sv, 'o-', 'Color', col(k,:), 'DisplayName', names{k});
  end
  set(gca,'XScale','log'); grid on; xlabel('ความเร่ง (rpm/s)'); ylabel('ความเร็วสูงสุดที่ตามได้ก่อน loss step (rpm)');
  title('ผลของความเร่งต่อจุดที่เกิด loss step'); legend; saveFig(fg, P, 'A_loss_vs_acc');
end
if isfield(ex, 'A')
  e = ex.A;  fg = figure('Visible','off','Position',[100 100 800 520]);
  subplot(2,1,1); plot(e.t, e.e, 'k--', e.t, e.m); grid on; ylabel('rpm');
  legend('ความเร็วที่สั่ง (echo)','ความเร็วจริง','Location','northwest'); title(sprintf('ตัวอย่าง FULL step เร่ง %d rpm/s', e.acc));
  if ~isempty(e.k0), xline(e.t(e.k0), 'r', 'loss step'); end
  subplot(2,1,2); plot(e.t, e.err); grid on; xlabel('t (s)'); ylabel('ตำแหน่งคลาด (full step)');
  saveFig(fg, P, 'A_example_trace');
end

%% ---- ตรวจความครบ
fprintf('\n===== ตรวจความครบของข้อมูล Lab 2.2 =====\n');
chk(isfile(P.calFile), 'รอบ C (ปรับเทียบ) มีแล้ว', '');
chk(abs(spr - P.spr)/P.spr < 0.05, 'step ต่อรอบตรงกับที่ตั้ง', sprintf('%.1f', spr));
chk(abs(cal.K - 1) < 0.05, 'สเกล encoder ใกล้ 1 (ถ้าไม่ ตารางหาร K ให้แล้ว แต่ต้องรายงาน)', sprintf('K = %.3f', cal.K), 'WARN');
chk(size(S,1) >= numel(names)*P.S.reps, 'รอบ S ครบทุกโหมด x ทุกรอบซ้ำ', sprintf('%d/%d', size(S,1), numel(names)*P.S.reps));
nF = numel(names)*P.F.reps*numel(P.F.rpm);
chk(size(F,1) >= nF, 'รอบ F ครบ', sprintf('%d/%d ระดับ', size(F,1), nF));
if ~isempty(Tf), chk(mean(Tf.ok) > 0.8, 'รอบ F ความเร็วตรงทฤษฎี (±5%) ส่วนใหญ่', sprintf('%.0f%% ของจุด', 100*mean(Tf.ok))); end
chk(height(Tpi) >= numel(names)*P.P.reps, 'รอบ P ครบทุกโหมด x ทุกรอบซ้ำ', sprintf('%d/%d', height(Tpi), numel(names)*P.P.reps));
nA = numel(P.A.modes)*numel(P.A.acc)*P.A.reps;
chk(size(A,1) >= nA, 'รอบ A ครบ', sprintf('%d/%d', size(A,1), nA));
if ~isempty(Ta), chk(mean(~isnan(Ta.rpm_loss)) > 0.8, 'รอบ A พบจุด loss step ส่วนใหญ่ (ถ้าไม่ เพิ่ม P.A.rpmMax)', sprintf('%.0f%%', 100*mean(~isnan(Ta.rpm_loss)))); end
chk(isempty(echoBad), 'บอร์ดรับความถี่ได้ตรงที่สั่งทุกรอบ', sprintf('%d รอบไม่ตรง ดู echo_mismatch.csv', size(echoBad,1)), 'WARN');
fprintf('\nตาราง: %s\nกราฟ : %s\n', P.tabDir, P.figDir);
end

%% ======================= ฟังก์ชันย่อย =======================
function [t, rpmM, rpmE, errFS] = prep(D, cal, spr)
t = D.t(:);  w = D.w(:);  f = D.fcmd(:);  f(isnan(f)) = 0;
sg = NaN;  if numel(cal.sgn) >= D.meta.dir+1, sg = cal.sgn(D.meta.dir+1); end
if isnan(sg) || sg == 0, sg = sign(sum(w)); if sg == 0, sg = 1; end, end
rpmM = sg * w / cal.K * 60/(2*pi);                     % ความเร็วจริง (rpm)
rpmE = f * 60 / (spr * D.meta.mu);                     % ความเร็วที่สั่ง (rpm)
errFS = cumtrapz(t, rpmM - rpmE) / 60 * spr;           % ตำแหน่งคลาด (หน่วย full step)
end

function k0 = firstRun(b, n)
k0 = [];  c = 0;
for i = 1:numel(b)
  if b(i), c = c + 1; else, c = 0; end
  if c >= max(n,1), k0 = i - c + 1; return; end
end
end

function T = wt(P, name, rows, vars)
T = table();
if isempty(rows), return; end
T = cell2table(rows, 'VariableNames', vars);
writetable(T, fullfile(P.tabDir, name));
end

function saveFig(fg, P, name)
try
  exportgraphics(fg, fullfile(P.figDir, [name '.png']), 'Resolution', 200);
catch
  print(fg, fullfile(P.figDir, [name '.png']), '-dpng', '-r200');
end
close(fg);
end

function chk(c, name, detail, level)
if nargin < 4, level = 'FAIL'; end
if c, st = 'PASS'; else, st = level; end
fprintf('[%s] %s   %s\n', st, name, detail);
end
