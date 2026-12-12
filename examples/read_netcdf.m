% Set filename to one published survey file.
repoDir = fileparts(fileparts(mfilename('fullpath')));
file = fullfile(repoDir,'publication','netcdf', ...
    'mosaic-tls-rov-0p50m-20200204-mosaic_rov_040220-v1p0.nc');
x = ncread(file,'x'); y = ncread(file,'y'); Z = ncread(file,'elevation').';
figure; imagesc(x,y,Z); axis xy equal tight; colorbar;
xlabel('X (m)'); ylabel('Y (m)'); title('Registered surface elevation (m)');
