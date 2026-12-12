function cfg = config()
% The only required user setting is the downloaded raw archive directory.
cfg.dataDir = 'D:\TLS'; % Set to the local archive root.
% Optional: original validated NetCDF directory for exact comparison.
cfg.referenceNetCDFDir = '';
% Example: 'C:\Users\evsalg001\Documents\MATLAB\TLS_full\publication\netcdf';
cfg.overviewFigures = false;
end
