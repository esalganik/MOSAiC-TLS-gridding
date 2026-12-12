%% Reproduce the MOSAiC TLS NetCDF dataset from the downloaded archive.
% Edit config.m once, then run this script in MATLAB.
repoDir = fileparts(mfilename('fullpath'));
addpath(repoDir);
cfg = config();
assert(isfolder(cfg.dataDir),'Set dataDir in config.m to the downloaded archive root.');
assert(usejava('jvm'),'MATLAB JVM is required for SHA-256.');
A01_inventory(repoDir,cfg.dataDir);
A02_duplicate_acquisitions(repoDir,cfg.dataDir);
A03_grid_elevations(repoDir,cfg.dataDir);
A04_vertical_reference(repoDir,cfg.dataDir);
A05_publication_metadata(repoDir);
A06_export_netcdf(repoDir);
A07_validate_netcdf(repoDir,cfg.overviewFigures);
if strlength(string(cfg.referenceNetCDFDir))>0
    compare_reference(repoDir,cfg.referenceNetCDFDir);
end
fprintf('Workflow complete. NetCDF files: %s\n',fullfile(repoDir,'publication','netcdf'));
