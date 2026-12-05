function stp_base_vars(P)
%% stp_base_vars  ตั้งตัวแปรใน base workspace ที่โมเดล (ที่ copy มาจาก DC_Lab) ต้องใช้ตอนคอมไพล์
if nargin < 1, P = stp_params(); end
if exist('dc_params', 'file') == 2
  evalin('base', 'dc_params');               % Ts, alpha, V_I0 ฯลฯ ของโมเดลเดิม
end
defs = {'Ts', P.Ts; 'sweep_duty', [0 0]; 'sweep_hold', 1; 'pwm_freq', 2000; ...
        'stp_prof', [0 0; 1 0]};
for k = 1:size(defs, 1)
  nm = defs{k,1};
  if strcmp(nm, 'Ts') && evalin('base', 'exist(''Ts'',''var'')'), continue; end
  if strcmp(nm, 'stp_prof') || ~evalin('base', sprintf('exist(''%s'',''var'')', nm))
    assignin('base', nm, defs{k,2});
  end
end
assignin('base', 'sweep_duty', [0 0]);        % DC motor ปิด
end
