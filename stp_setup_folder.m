function stp_setup_folder(srcDir)
%% stp_setup_folder  เตรียมโฟลเดอร์ใหม่ของ Lab 2.2 (รันครั้งเดียว)
%  วิธีใช้: แตก zip ทั้งหมดลงโฟลเดอร์ใหม่ เช่น ...\RMX_Temp\Lab2_2_Stepper แล้ว cd เข้าไป
%           stp_setup_folder
%  จะ copy โมเดลและไฟล์ที่โมเดลต้องใช้จากโฟลเดอร์ dc_sim เดิมมาไว้ที่นี่
%  ไม่ copy โฟลเดอร์ย่อย (ข้อมูลเก่า) และไม่ทับไฟล์ stp_*.m ชุดใหม่ ไฟล์ใน dc_sim ไม่ถูกแก้
if nargin < 1
  srcDir = 'C:\Users\sky70\Downloads\RMX_Temp\DC_Lab_v3\DC_Lab_v3\dc_sim';
end
here = fileparts(mfilename('fullpath'));
assert(isfolder(srcDir), 'ไม่พบโฟลเดอร์ต้นทาง %s  ใส่ path เองได้: stp_setup_folder(''path'')', srcDir);
assert(~strcmpi(strtrim(here), strtrim(srcDir)), 'โฟลเดอร์ใหม่ต้องไม่ใช่ dc_sim');
assert(isfile(fullfile(srcDir, 'DC_Lab.slx')), 'ไม่พบ DC_Lab.slx ใน %s', srcDir);

skip = {'stp_cal.mat'};
L = dir(srcDir);  n = 0;
for i = 1:numel(L)
  f = L(i);
  if f.isdir, continue; end                                   % ไม่เอาโฟลเดอร์ย่อย/ข้อมูลเก่า
  if startsWith(f.name, 'stp_') && endsWith(f.name, '.m'), continue; end   % ใช้ชุดใหม่ที่อยู่ที่นี่
  if startsWith(f.name, 'stp_log_') || any(strcmpi(f.name, skip)), continue; end
  if contains(f.name, '_old_'), continue; end
  if endsWith(f.name, {'.slxc', '.asv'}), continue; end
  if isfile(fullfile(here, f.name)), continue; end
  copyfile(fullfile(srcDir, f.name), fullfile(here, f.name));
  n = n + 1;
  fprintf('  copy %s\n', f.name);
end
fprintf('copy แล้ว %d ไฟล์จาก %s\n', n, srcDir);

cd(here);  addpath(here);
% ให้ MATLAB ใช้ไฟล์ในโฟลเดอร์นี้ ไม่ใช่ของ dc_sim
if contains(lower(path), lower(srcDir)), rmpath(srcDir); end
bdclose('all');

if ~isfile(fullfile(here, 'STP_Lab.slx'))
  disp('ไม่มี STP_Lab.slx -> สร้างใหม่');
  stp_build_model;
end
fprintf('\nพร้อมแล้ว: %s\nขั้นต่อไป  stp_test  แล้ว  stp_run\n', here);
end
