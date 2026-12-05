function stp_off()
%% stp_off  ปิด driver ของ stepper (EN = 1, ความถี่ 0) ใช้เมื่อมอเตอร์ยังมีเสียงหรือร้อนหลังหยุดรัน
P = stp_params();
if ~bdIsLoaded(P.mdl), open_system(fullfile(P.here, [P.mdl '.slx'])); end
stp_base_vars(P);
assignin('base', 'stp_prof', [0 0; 1.5 0]);
set_param([P.mdl '/EN'], 'Value', '1');
set_param(P.mdl, 'SimulationCommand', 'start');
t0 = tic;
while toc(t0) < 30 && (~strcmp(get_param(P.mdl,'SimulationStatus'),'running') || get_param(P.mdl,'SimulationTime') < 1.2)
  pause(0.1);
end
set_param(P.mdl, 'SimulationCommand', 'stop');
disp('ส่ง EN = 1 แล้ว (driver ปิด เพลาหมุนด้วยมือได้)');
end
