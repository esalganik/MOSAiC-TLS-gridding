function A06_export_netcdf(repoDir)

%% A06_export_netcdf.m
% Export publication-ready MOSAiC TLS elevation grids.
%
% Requires:
%   A03 - Final elevation grids
%   A05 - Publication metadata
%
% Published variables:
%   x                  [m]
%   y                  [m]
%   elevation          [m]
%   point_count        [1]
%   scan_count         [1]
%   scan_elevation_std [m]
%
% Original ice-fixed coordinate systems are preserved.
%
% No interpolation.
% No additional registration.
% No physical freeboard correction.
% No lossy numerical compression.
%
% Every NetCDF file is read back and compared
% against its source MAT file after writing.



%% 1. Configuration

processedDir = fullfile(repoDir,'processed');

metadataDir = fullfile( ...
    processedDir,'publication_metadata');

publicationDir = fullfile(repoDir,'publication');

outDir = fullfile(publicationDir,'netcdf');


selectedAreas = ["ROV","SNOW1","RS"];

compressionLevel = 5;

chunkSize = 256;

overwriteExisting = false;

maxSurveys = Inf;

% Include provisional February reference metadata.
% This does not change the stored elevations.

includeFebruaryReference = true;






for folder = {publicationDir,outDir}

    if ~isfolder(folder{1})
        mkdir(folder{1});
    end

end

totalTimer = tic;

fprintf('MOSAiC TLS NetCDF export\n\n');

%% 2. Load publication metadata

load(fullfile(metadataDir, ...
    'TLS_publication_metadata.mat'), ...
    'Tmeta','Tacquisitions','Tpangaea','TpangaeaEvents', ...
    'Tvertical','Tduplicates','metadata');

Tmeta = Tmeta( ...
    ismember(upper(string(Tmeta.Area)), ...
    selectedAreas),:);

Tmeta = sortrows(Tmeta, ...
    {'SurveyDate','Area','ProjectID'});

nSurveys = min(height(Tmeta),maxSurveys);

assert(nSurveys>0, ...
    'No publication products selected.');

assert(numel(unique(Tmeta.NetCDFFile)) ...
    ==height(Tmeta), ...
    'NetCDF filenames are not unique.');

assert(all(string(Tmeta.SourceDOI) ...
    =="10.18739/A26688K9D"), ...
    'Correct the original archive DOI in A05.');

fprintf('Survey products selected: %d\n',nSurveys);

fprintf('Compression level: %d\n',compressionLevel);

fprintf('Chunk dimensions: %d x %d\n', ...
    chunkSize,chunkSize);

fprintf('Elevation estimator: %s\n', ...
    char(metadata.ElevationEstimator));

fprintf('Source DOI: %s\n', ...
    char(metadata.SourceDOI));

fprintf('Include provisional reference: %d\n', ...
    includeFebruaryReference);

%% 3. Export NetCDF files

summaryRows = struct([]);

failureRows = struct([]);

for k = 1:nSurveys

    surveyTimer = tic;

    M = Tmeta(k,:);

    area = upper(string(M.Area));

    fprintf('\n[%2d/%2d] %s | %s\n', ...
        k,nSurveys,char(area), ...
        char(M.ProjectID));

    %% Source and destination filenames

    relativePath = char(M.SourceMATFile);

    % Support metadata generated on Windows
    % or Unix-like systems.

    relativePath = strrep( ...
        relativePath,char(92),filesep);

    relativePath = strrep( ...
        relativePath,'/',filesep);

    matFile = fullfile(repoDir,relativePath);

    ncFile = fullfile(outDir,char(M.NetCDFFile));

    temporaryFile = [ncFile '.tmp.nc'];

    try

        assert(isfile(matFile), ...
            'Missing source MAT file: %s',matFile);

        %% 3.1 Load publication variables

        elevationVariable = ...
            char(M.ElevationSourceVariable);

        G = load(matFile, ...
            'x','y',elevationVariable, ...
            'N','Nscan','Zscan_std');

        x = double(G.x(:));

        y = double(G.y(:));

        Z = single(G.(elevationVariable));

        N = uint32(G.N);

        Nscan = uint16(G.Nscan);

        Zscan = single(G.Zscan_std);

        nx = numel(x);

        ny = numel(y);

        expectedSize = [ny nx];

        %% 3.2 Verify source grid

        assert(isequal(size(Z),expectedSize));

        assert(isequal(size(N),expectedSize));

        assert(isequal(size(Nscan),expectedSize));

        assert(isequal(size(Zscan),expectedSize));

        assert(nx==M.Nx && ny==M.Ny, ...
            'Grid dimensions differ from A05.');

        assert(all(isfinite(x)));

        assert(all(isfinite(y)));

        assert(all(diff(x)>0));

        assert(all(diff(y)>0));

        assert(all(abs(diff(x) ...
            -M.GridResolution_m)<1e-8));

        assert(all(abs(diff(y) ...
            -M.GridResolution_m)<1e-8));

        observed = N>0;

        multipleScans = Nscan>=2;

        assert(isequal(observed,isfinite(Z)), ...
            'Elevation and point count masks differ.');

        assert(isequal(observed,Nscan>0), ...
            'Point and scan count masks differ.');

        assert(all(Nscan(:)<=N(:)), ...
            'Scan count exceeds point count.');

        assert(all(isnan(Zscan(~multipleScans))), ...
            'Scan SD exists without multiple scans.');

        assert(all(isfinite(Zscan(multipleScans))), ...
            'Missing SD in multi-scan cells.');

        assert(all(Zscan(multipleScans)>=0), ...
            'Negative between-scan SD.');

        assert(nnz(observed)==M.N_ObservedCells);

        assert(sum(double(N(:))) ...
            ==M.N_AcceptedPoints);

        %% 3.3 Prepare metadata attributes

        attrs = globalAttributes_local( ...
            M,metadata,includeFebruaryReference);

        idxEvent = Tacquisitions.EventID == M.AcquisitionID;

        assert(nnz(idxEvent)==1,'Missing or ambiguous acquisition event.');

        attrs.campaign = string(Tacquisitions.Campaign(idxEvent));

        %% 3.4 Check existing output

        reuseExisting = false;

        if isfile(ncFile) && ~overwriteExisting

            try

                validateFile_local( ...
                    ncFile,x,y,Z,N,Nscan,Zscan, ...
                    attrs,compressionLevel);

                reuseExisting = true;

                fprintf('Existing valid file reused.\n');

            catch ME

                fprintf(['Existing file requires ', ...
                    'replacement: %s\n'],ME.message);

            end

        end

        %% 3.5 Write new NetCDF file

        if ~reuseExisting

            if isfile(temporaryFile)
                delete(temporaryFile);
            end

            chunks = [
                min(chunkSize,nx)
                min(chunkSize,ny)
            ].';

            % MATLAB uses column-major dimension order.
            %
            % Create dimensions as x,y in MATLAB.
            % The resulting NetCDF file presents
            % two-dimensional fields as y,x to
            % conventional NetCDF/Python readers.

            dimensions = {'x',nx,'y',ny};

            %% Coordinate variables

            nccreate(temporaryFile,'x', ...
                'Dimensions',{'x',nx}, ...
                'Datatype','double', ...
                'Format','netcdf4');

            nccreate(temporaryFile,'y', ...
                'Dimensions',{'y',ny}, ...
                'Datatype','double');

            ncwrite(temporaryFile,'x',x);

            ncwrite(temporaryFile,'y',y);

            ncwriteatt(temporaryFile,'x', ...
                'long_name','Local ice-fixed x coordinate');

            ncwriteatt(temporaryFile,'x', ...
                'units','m');

            ncwriteatt(temporaryFile,'x', ...
                'axis','X');

            ncwriteatt(temporaryFile,'y', ...
                'long_name','Local ice-fixed y coordinate');

            ncwriteatt(temporaryFile,'y', ...
                'units','m');

            ncwriteatt(temporaryFile,'y', ...
                'axis','Y');

            %% Elevation

            nccreate(temporaryFile,'elevation', ...
                'Dimensions',dimensions, ...
                'Datatype','single', ...
                'FillValue',single(NaN), ...
                'ChunkSize',chunks, ...
                'DeflateLevel',compressionLevel, ...
                'Shuffle',true);

            ncwrite(temporaryFile, ...
                'elevation',Z.');

            ncwriteatt(temporaryFile,'elevation', ...
                'long_name', ...
                'TLS surface elevation');

            ncwriteatt(temporaryFile,'elevation', ...
                'units','m');

            ncwriteatt(temporaryFile,'elevation', ...
                'positive','up');

            ncwriteatt(temporaryFile,'elevation', ...
                'ancillary_variables', ...
                'point_count scan_count scan_elevation_std');

            ncwriteatt(temporaryFile,'elevation', ...
                'comment',char( ...
                string(M.ElevationEstimator) + ...
                ". Original registered elevation. " + ...
                "Not absolute freeboard. " + ...
                "Unobserved cells are NaN."));

            %% Point count

            nccreate(temporaryFile,'point_count', ...
                'Dimensions',dimensions, ...
                'Datatype','uint32', ...
                'ChunkSize',chunks, ...
                'DeflateLevel',compressionLevel, ...
                'Shuffle',true);

            ncwrite(temporaryFile,'point_count',N.');

            ncwriteatt(temporaryFile,'point_count', ...
                'long_name', ...
                'Number of contributing TLS points');

            ncwriteatt(temporaryFile,'point_count', ...
                'units','1');

            ncwriteatt(temporaryFile,'point_count', ...
                'comment', ...
                ['Number of accepted points within each ', ...
                 'grid cell. Zero indicates no observations.']);

            %% Scan count

            nccreate(temporaryFile,'scan_count', ...
                'Dimensions',dimensions, ...
                'Datatype','uint16', ...
                'ChunkSize',chunks, ...
                'DeflateLevel',compressionLevel, ...
                'Shuffle',true);

            ncwrite(temporaryFile,'scan_count',Nscan.');

            ncwriteatt(temporaryFile,'scan_count', ...
                'long_name', ...
                'Number of contributing TLS scans');

            ncwriteatt(temporaryFile,'scan_count', ...
                'units','1');

            ncwriteatt(temporaryFile,'scan_count', ...
                'comment', ...
                ['Number of individual scanner acquisitions ', ...
                 'contributing to each grid cell. ', ...
                 'Zero indicates no observations.']);

            %% Between-scan elevation SD

            nccreate(temporaryFile, ...
                'scan_elevation_std', ...
                'Dimensions',dimensions, ...
                'Datatype','single', ...
                'FillValue',single(NaN), ...
                'ChunkSize',chunks, ...
                'DeflateLevel',compressionLevel, ...
                'Shuffle',true);

            ncwrite(temporaryFile, ...
                'scan_elevation_std',Zscan.');

            ncwriteatt(temporaryFile, ...
                'scan_elevation_std', ...
                'long_name', ...
                'Standard deviation of individual scan means');

            ncwriteatt(temporaryFile, ...
                'scan_elevation_std','units','m');

            ncwriteatt(temporaryFile, ...
                'scan_elevation_std','comment', ...
                ['Sample standard deviation of individual ', ...
                 'scan mean elevations within each grid cell. ', ...
                 'Defined only where at least two scans ', ...
                 'contribute. This is a measure of local ', ...
                 'between-scan agreement, not absolute ', ...
                 'elevation uncertainty.']);

            %% Global attributes

            names = fieldnames(attrs);

            for j = 1:numel(names)

                value = attrs.(names{j});

                if isstring(value)
                    value = char(value);
                end

                ncwriteatt(temporaryFile,'/', ...
                    names{j},value);

            end

            %% 3.6 Validate temporary NetCDF

            validateFile_local( ...
                temporaryFile,x,y,Z,N,Nscan,Zscan, ...
                attrs,compressionLevel);

            % Replace the final file only after
            % successful numerical validation.

            [status,message] = movefile( ...
                temporaryFile,ncFile,'f');

            assert(status, ...
                'Cannot finalize NetCDF file: %s',message);

            fprintf('NetCDF written and verified.\n');

        end

        %% 3.7 File size statistics

        dNC = dir(ncFile);

        dMAT = dir(matFile);

        % Uncompressed bytes of the six published
        % numerical arrays, excluding file metadata.

        uncompressedBytes = ...
            8*nx + 8*ny + 14*nx*ny;

        ncSize_MB = dNC.bytes/1e6;

        matSize_MB = dMAT.bytes/1e6;

        compressionRatio = ...
            uncompressedBytes/dNC.bytes;

        %% 3.8 Export summary

        s = struct();

        s.ProductID = string(M.ProductID);

        s.AcquisitionID = string(M.AcquisitionID);

        s.Area = area;

        s.SurveyDate = M.SurveyDate;

        s.NetCDFFile = string(M.NetCDFFile);

        s.Nx = nx;

        s.Ny = ny;

        s.N_GridCells = nx*ny;

        s.N_ObservedCells = nnz(observed);

        s.N_MultiScanCells = nnz(multipleScans);

        s.N_AcceptedPoints = ...
            sum(double(N(:)));

        s.ObservedArea_km2 = ...
            nnz(observed)*M.GridResolution_m^2/1e6;

        s.MATSize_MB = matSize_MB;

        s.NetCDFSize_MB = ncSize_MB;

        s.UncompressedSize_MB = ...
            uncompressedBytes/1e6;

        s.CompressionRatio = compressionRatio;

        s.SizeReductionVsMAT_pct = ...
            100*(1-ncSize_MB/matSize_MB);

        s.ReferenceIncluded = ...
            logical(M.ReferenceAvailable) && ...
            includeFebruaryReference;

        s.TimeZoneVerified = ...
            logical(M.TimeZoneVerified);

        s.CoordinatesExact = true;

        s.ElevationExact = true;

        s.PointCountExact = true;

        s.ScanCountExact = true;

        s.ScanSDExact = true;

        s.MetadataVerified = true;

        s.MissingValuesVerified = true;

        s.ReusedExistingFile = reuseExisting;

        s.ProcessingTime_s = toc(surveyTimer);

        summaryRows = append_local(summaryRows,s);

        fprintf('  Grid: %d x %d\n',nx,ny);

        fprintf('  Observed cells: %d\n', ...
            s.N_ObservedCells);

        fprintf('  Source MAT: %.2f MB\n', ...
            matSize_MB);

        fprintf('  NetCDF: %.2f MB\n',ncSize_MB);

        fprintf('  Compression ratio: %.2f\n', ...
            compressionRatio);

        fprintf('  Numerical agreement: EXACT\n');

    catch ME

        f = struct();

        f.ProductID = string(M.ProductID);

        f.Area = area;

        f.NetCDFFile = string(M.NetCDFFile);

        f.Error = string(ME.message);

        failureRows = append_local(failureRows,f);

        fprintf(2,'  FAILED: %s\n',ME.message);

        if isfile(temporaryFile)
            delete(temporaryFile);
        end

    end

    %% Save incremental summary

    if ~isempty(summaryRows)

        Texport = struct2table(summaryRows);

        writetable(Texport,fullfile(publicationDir, ...
            'TLS_netcdf_export_summary.csv'));

    end

    clear G Z N Nscan Zscan x y ...
        observed multipleScans

end

%% 4. Final export statistics

assert(~isempty(summaryRows), ...
    'No successful NetCDF exports.');

Texport = struct2table(summaryRows);

failureFile = fullfile(publicationDir, ...
    'TLS_netcdf_export_failures.csv');

if isempty(failureRows)

    Tfailed = table();

    if isfile(failureFile)
        delete(failureFile);
    end

else

    Tfailed = struct2table(failureRows);

    writetable(Tfailed,failureFile);

end

areaRows = struct([]);

for a = 1:numel(selectedAreas)

    T = Texport(Texport.Area==selectedAreas(a),:);

    if isempty(T)
        continue
    end

    s = struct();

    s.Area = selectedAreas(a);

    s.N_Files = height(T);

    s.TotalMATSize_MB = sum(T.MATSize_MB);

    s.TotalNetCDFSize_MB = sum(T.NetCDFSize_MB);

    s.MedianNetCDFSize_MB = ...
        median(T.NetCDFSize_MB);

    s.MinimumNetCDFSize_MB = ...
        min(T.NetCDFSize_MB);

    s.MaximumNetCDFSize_MB = ...
        max(T.NetCDFSize_MB);

    s.TotalUncompressedSize_MB = ...
        sum(T.UncompressedSize_MB);

    s.CompressionRatio = ...
        s.TotalUncompressedSize_MB / ...
        s.TotalNetCDFSize_MB;

    s.SizeReductionVsMAT_pct = ...
        100*(1-s.TotalNetCDFSize_MB / ...
        s.TotalMATSize_MB);

    s.N_ObservedCells = ...
        sum(T.N_ObservedCells);

    s.N_AcceptedPoints = ...
        sum(T.N_AcceptedPoints);

    s.AllVariablesExact = ...
        all(T.CoordinatesExact & ...
            T.ElevationExact & ...
            T.PointCountExact & ...
            T.ScanCountExact & ...
            T.ScanSDExact);

    areaRows = append_local(areaRows,s);

end

Tarea = struct2table(areaRows);

%% 5. Prepare publication inventories

% Include only successfully validated NetCDF files.

successful = ismember( ...
    Tmeta.ProductID,Texport.ProductID);

Tpublished = Tmeta(successful,:);

fileMask = ismember( ...
    Tpangaea.ProductID,Texport.ProductID);

Tsubmission = Tpangaea(fileMask,:);

[found,loc] = ismember( ...
    Tsubmission.ProductID,Texport.ProductID);

assert(all(found));

Tsubmission.FileSize_MB = ...
    Texport.NetCDFSize_MB(loc);

Tsubmission.NumericallyVerified = ...
    true(height(Tsubmission),1);

% Retain only references included in the export.

Treference = Tvertical(ismember( ...
    Tvertical.ProductID,Texport.ProductID),:);

if ~includeFebruaryReference

    Treference = Treference([],:);

end

Tshared = Tduplicates(ismember( ...
    Tduplicates.ProductID,Texport.ProductID),:);

Tevents = Tacquisitions(ismember( ...
    Tacquisitions.EventID, ...
    Tpublished.AcquisitionID),:);

TsubmissionEvents = TpangaeaEvents(ismember( ...
    TpangaeaEvents.Event,Tevents.EventID),:);

%% Export configuration

exportConfig = struct();

exportConfig.Format = 'netcdf4';

exportConfig.CompressionLevel = compressionLevel;

exportConfig.Shuffle = true;

exportConfig.ChunkSize = chunkSize;

exportConfig.LossyCompression = false;

exportConfig.IncludeFebruaryReference = ...
    includeFebruaryReference;

exportConfig.ElevationEstimator = ...
    metadata.ElevationEstimator;

exportConfig.N_ExpectedProducts = nSurveys;

exportConfig.N_SuccessfulProducts = ...
    height(Texport);

exportConfig.N_FailedProducts = height(Tfailed);

exportConfig.CompleteExport = ...
    height(Texport)==nSurveys && ...
    isempty(Tfailed);

%% 6. Save numerical results before plotting

save(fullfile(publicationDir, ...
    'TLS_netcdf_export_summary.mat'), ...
    'Texport','Tarea','Tfailed', ...
    'Tpublished','Tsubmission', ...
    'Treference','Tshared','Tevents', ...
    'exportConfig');

writetable(Texport,fullfile(publicationDir, ...
    'TLS_netcdf_export_summary.csv'));

writetable(Tarea,fullfile(publicationDir, ...
    'TLS_netcdf_area_summary.csv'));

writetable(Tsubmission,fullfile(publicationDir, ...
    'PANGAEA_file_inventory_draft.csv'));

writetable(Tsubmission,fullfile(publicationDir, ...
    'PANGAEA_file_inventory_draft.txt'), ...
    'FileType','text','Delimiter','\t');

writetable(TsubmissionEvents,fullfile(publicationDir, ...
    'PANGAEA_events_draft.txt'), ...
    'FileType','text','Delimiter','\t');

writetable(Treference,fullfile(publicationDir, ...
    'TLS_vertical_references.csv'));

writetable(Tshared,fullfile(publicationDir, ...
    'TLS_duplicate_products.csv'));

writetable(Tevents,fullfile(publicationDir, ...
    'TLS_acquisition_inventory.csv'));

fprintf('\nNumerical export results saved.\n');

%% 8. Final report

fprintf('\n========================================\n');
fprintf('NETCDF EXPORT SUMMARY\n');
fprintf('========================================\n\n');

disp(Tarea);

fprintf('Successful exports: %d/%d\n', ...
    height(Texport),nSurveys);

fprintf('Failed exports: %d\n',height(Tfailed));

fprintf('Total NetCDF size: %.3f GB\n', ...
    sum(Texport.NetCDFSize_MB)/1000);

fprintf('Median NetCDF file size: %.2f MB\n', ...
    median(Texport.NetCDFSize_MB));

fprintf('Minimum NetCDF file size: %.2f MB\n', ...
    min(Texport.NetCDFSize_MB));

fprintf('Maximum NetCDF file size: %.2f MB\n', ...
    max(Texport.NetCDFSize_MB));

fprintf('Total source MAT size: %.3f GB\n', ...
    sum(Texport.MATSize_MB)/1000);

fprintf('Size reduction relative to MAT: %.2f %%\n', ...
    100*(1-sum(Texport.NetCDFSize_MB) / ...
    sum(Texport.MATSize_MB)));

fprintf('Overall lossless compression ratio: %.2f\n', ...
    sum(Texport.UncompressedSize_MB) / ...
    sum(Texport.NetCDFSize_MB));

fprintf('All coordinates exact: %d\n', ...
    all(Texport.CoordinatesExact));

fprintf('All elevations exact: %d\n', ...
    all(Texport.ElevationExact));

fprintf('All point counts exact: %d\n', ...
    all(Texport.PointCountExact));

fprintf('All scan counts exact: %d\n', ...
    all(Texport.ScanCountExact));

fprintf('All scan SD values exact: %d\n', ...
    all(Texport.ScanSDExact));

fprintf('All metadata verified: %d\n', ...
    all(Texport.MetadataVerified));

fprintf('Provisional references included: %d\n', ...
    nnz(Texport.ReferenceIncluded));

fprintf('Unverified timestamp time zones: %d\n', ...
    nnz(~Texport.TimeZoneVerified));

fprintf('\nNetCDF directory:\n%s\n',outDir);

fprintf('\nPublication inventory:\n%s\n', ...
    publicationDir);

fprintf('\nTotal processing time: %.2f minutes\n', ...
    toc(totalTimer)/60);

if exportConfig.CompleteExport

    fprintf('\nNetCDF export completed successfully.\n');

else

    error('NetCDF export incomplete. Review failures.');

end


end

%% Local functions

function attrs = globalAttributes_local( ...
    M,metadata,includeReference)
% Construct publication metadata.
% No geographic grid projection or absolute
% vertical datum is implied.

    attrs = struct();

    attrs.title = string(metadata.DatasetTitle);

        %% Bibliographic metadata

    % Dataset authors in publication order.

    attrs.author = ...
        'Evgenii Salganik; David Clemens-Sewall';

    attrs.institution = ...
        ['Alfred Wegener Institute, Helmholtz Centre ', ...
         'for Polar and Marine Research, Bremerhaven, Germany; ', ...
         'Institute of Arctic and Alpine Research (INSTAAR), ', ...
         'University of Colorado Boulder, Boulder, CO, USA'];

    % First author and primary dataset contact.

    attrs.creator_name = 'Evgenii Salganik';

    attrs.creator_email = 'evgenii.salganik@awi.de';

    attrs.creator_institution = ...
        ['Alfred Wegener Institute, Helmholtz Centre ', ...
         'for Polar and Marine Research'];

    attrs.creator_url = ...
        'https://orcid.org/0000-0001-8383-7815';

    attrs.creator_orcid = '0000-0001-8383-7815';

    attrs.creator_type = 'person';

    % Second author.

    attrs.contributor_name = 'David Clemens-Sewall';

    attrs.contributor_email = 'David.Clemens-Sewall@colorado.edu';

    attrs.contributor_institution = ...
        ['Institute of Arctic and Alpine Research (INSTAAR), ', ...
         'University of Colorado Boulder'];

    attrs.contributor_orcid = '0000-0003-2496-5256';

    attrs.contributor_url = ...
        'https://orcid.org/0000-0003-2496-5256';

    % Explicit author order and associated ORCIDs.

attrs.author_orcid = ...
    '0000-0001-8383-7815; 0000-0003-2496-5256';

%% Dataset license

attrs.license = ...
    'Creative Commons Attribution 4.0 International';

attrs.license_url = ...
    'https://creativecommons.org/licenses/by/4.0/';

%% Dataset description

    attrs.summary = ...
        ['This dataset contains 0.5 m gridded surface ', ...
         'elevations derived from terrestrial laser scanning ', ...
         '(TLS) observations of Arctic sea ice acquired ', ...
         'during the MOSAiC expedition between October 2019 ', ...
         'and May 2020. The dataset comprises 47 registered ', ...
         'survey products representing 45 distinct acquisition ', ...
         'sets. Surface elevations are calculated as ', ...
         'equal-weighted means of individual scan mean ', ...
         'elevations within each grid cell. Original local ', ...
         'coordinate systems and scan registrations are ', ...
         'preserved without additional spatial interpolation ', ...
         'or registration corrections. Supplementary variables ', ...
         'describe the number of contributing points, the ', ...
         'number of contributing scans, and the standard ', ...
         'deviation of individual scan mean elevations.'];

    attrs.keywords = ...
        ['Arctic, sea ice, MOSAiC, terrestrial laser scanning, ', ...
         'TLS, LiDAR, surface elevation, topography, ', ...
         'snow, surface roughness, pressure ridges'];

    attrs.project = ...
        ['Multidisciplinary drifting Observatory for ', ...
         'the Study of Arctic Climate (MOSAiC)'];

    attrs.platform = ...
        'Drifting sea ice, MOSAiC expedition, RV Polarstern';

    attrs.instrument = 'Terrestrial laser scanner, Riegl VZ1000';

    attrs.source = ...
        'Original registered MOSAiC TLS point clouds';

    attrs.processing_level = ...
        'Gridded surface elevation';

    attrs.processing_software = 'MATLAB';

    attrs.processing_code = ...
    'https://github.com/esalganik/MOSAiC-TLS-gridding';

    attrs.source_publication = ...
        'https://doi.org/10.1038/s41597-023-02882-w';

    attrs.acknowledgement = ...
        ['We acknowledge the original TLS data contributors ', ...
         'and all participants of the MOSAiC expedition ', ...
         'for their contributions to the collection of ', ...
         'the original observations.'];

    attrs.product_id = string(M.ProductID);

    attrs.acquisition_id = string(M.AcquisitionID);

    attrs.dataset_version = string(M.DatasetVersion);

    attrs.source_doi = string(M.SourceDOI);

    attrs.source_archive = string(M.SourceArchive);

    attrs.references = ...
        "https://doi.org/" + string(M.SourceDOI) + ...
        "; https://doi.org/10.1038/s41597-023-02882-w";

    attrs.original_project = ...
        string(M.OriginalProjectName);

    attrs.original_survey_area = ...
        string(M.OriginalSurveyArea);

    attrs.coordinate_frame = ...
        string(M.CoordinateFrame);

    attrs.archive_area = string(M.Area);

    attrs.survey_date = ...
        string(M.SurveyDate,'yyyy-MM-dd');

    attrs.acquisition_start = string(M.StartTime);

    attrs.acquisition_end = string(M.EndTime);

    attrs.acquisition_time_zone_status = ...
        string(M.TimeZoneStatus);

    attrs.acquisition_time_zone_verified = ...
        int8(M.TimeZoneVerified);

    % Standard temporal coverage attributes are
    % included only if the time zone is verified.

    if M.TimeZoneVerified

        attrs.time_coverage_start = ...
            replace(string(M.StartTime)," ","T")+"Z";

        attrs.time_coverage_end = ...
            replace(string(M.EndTime)," ","T")+"Z";

    end

    attrs.acquisition_duration_hours = ...
        double(M.DurationHours);

    % Approximate survey-level geographic position.
    % Do not use these as geographic grid bounds.

    attrs.survey_latitude = ...
        double(M.Latitude_degN);

    attrs.survey_longitude = ...
        double(M.Longitude_degE);

    attrs.survey_latitude_units = 'degrees_north';

    attrs.survey_longitude_units = 'degrees_east';

    attrs.survey_location_source = ...
        string(M.GeographicCoordinateSource);

    attrs.survey_location_comment = ...
        ['Approximate survey location from the ', ...
         'published inventory. Individual grid ', ...
         'cells are not geographically referenced.'];

    attrs.coordinate_system_comment = ...
        ['Original local registered TLS coordinate ', ...
         'system. Coordinates are ice-fixed and ', ...
         'are not geographic eastings or northings.'];

    attrs.grid_georeferenced = int8(0);

    attrs.grid_resolution_m = ...
        double(M.GridResolution_m);

    attrs.number_of_registered_scans = ...
        int32(M.RegisteredScanCount);

    attrs.number_of_accepted_points = ...
        double(M.N_AcceptedPoints);

    attrs.number_of_observed_cells = ...
        double(M.N_ObservedCells);

    attrs.observed_area_km2 = ...
        double(M.ObservedArea_km2);

    attrs.elevation_estimator = ...
        string(M.ElevationEstimator);

    attrs.point_classification = ...
        int32(M.PointClassification);

    attrs.maximum_scanner_range_m = ...
        double(M.MaximumScannerRange_m);

    attrs.interpolation = 'None';

    attrs.original_registration_preserved = int8(1);

    attrs.vertical_correction_applied = int8(0);

    attrs.absolute_freeboard_provided = int8(0);

    attrs.shared_acquisition = ...
        int8(M.SharedAcquisition);

    attrs.shared_acquisition_comment = ...
        ['Products with identical acquisition IDs ', ...
         'originate from the same raw acquisition set ', ...
         'and may use different registration frames.'];

    attrs.vertical_datum = ...
        'Original registered TLS coordinate datum';

    % Optional fixed February reference.
    % Explicitly separate the reference from the
    % stored elevation and from physical freeboard.

    referenceAvailable = ...
        logical(M.ReferenceAvailable) && ...
        includeReference;

    attrs.february_reference_available = ...
        int8(referenceAvailable);

    if referenceAvailable

        attrs.reference_date = ...
            string(M.ReferenceDate);

        attrs.reference_offset_m = ...
            double(M.ReferenceOffset_m);

        attrs.reference_gradient_x_m_per_m = ...
            double(M.ReferenceGradientX_m_per_m);

        attrs.reference_gradient_y_m_per_m = ...
            double(M.ReferenceGradientY_m_per_m);

        attrs.reference_method = ...
            string(M.ReferenceMethod);

        attrs.reference_status = ...
            'Provisional approximate February datum';

        attrs.reference_independently_validated = ...
            int8(0);

        attrs.reference_conversion = ...
            ['F_reference = elevation - ', ...
             '(reference_offset_m + ', ...
             'reference_gradient_x_m_per_m*x + ', ...
             'reference_gradient_y_m_per_m*y)'];

attrs.reference_comment = ...
    ['Fixed February reference reconstructed from ', ...
     'reflector heights in Table 2 of ', ...
     'Clemens-Sewall et al. (2024). The original ', ...
     'reference is the surface of a recently frozen ', ...
     'lead, approximating the sea surface. ', ...
     'The reference is not independently validated ', ...
     'and does not represent a time-dependent ', ...
     'sea-surface elevation.'];

    else

        attrs.reference_status = ...
            'No February reference provided';

    end

    attrs.processing_comment = ...
        ['Observation-only rasterization of accepted ', ...
         'TLS returns. Surface returns may include ', ...
         'poles, equipment or other installations. ', ...
         'Between-scan SD is not an absolute ', ...
         'elevation uncertainty estimate.'];

    attrs.processing_script = ...
        'A06_export_netcdf.m';

    attrs.history = ...
        ['Generated from A03 final elevation grids ', ...
         'and A05 publication metadata using ', ...
         'lossless NetCDF4 compression.'];

end

function validateFile_local( ...
    file,x,y,Z,N,Nscan,Zscan,attrs,deflateLevel)
% Read all published variables and compare them
% exactly against their original numerical arrays.

    info = ncinfo(file);

    expectedVariables = [
        "x"
        "y"
        "elevation"
        "point_count"
        "scan_count"
        "scan_elevation_std"
    ];

    actualVariables = string({info.Variables.Name});

    assert(numel(actualVariables)==6 && ...
        all(ismember(expectedVariables,actualVariables)), ...
        'Unexpected NetCDF variables.');

    %% Coordinate validation

    xx = ncread(file,'x');

    yy = ncread(file,'y');

    assert(isequal(xx(:),x(:)), ...
        'X coordinate mismatch.');

    assert(isequal(yy(:),y(:)), ...
        'Y coordinate mismatch.');

    %% Elevation validation

    ZZ = ncread(file,'elevation').';

    assert(isequaln(single(ZZ),Z), ...
        'Elevation values or missing mask differ.');

    clear ZZ

    %% Point count validation

    NN = ncread(file,'point_count').';

    assert(isequal(uint32(NN),N), ...
        'Point count mismatch.');

    clear NN

    %% Scan count validation

    NNscan = ncread(file,'scan_count').';

    assert(isequal(uint16(NNscan),Nscan), ...
        'Scan count mismatch.');

    clear NNscan

    %% Between-scan SD validation

    SS = ncread(file,'scan_elevation_std').';

    assert(isequaln(single(SS),Zscan), ...
        'Between-scan SD mismatch.');

    clear SS

    %% Verify actual storage data types

    types = [
        "double"
        "double"
        "single"
        "uint32"
        "uint16"
        "single"
    ];

    for j = 1:numel(expectedVariables)

        V = ncinfo(file,char(expectedVariables(j)));

        assert(strcmp(V.Datatype,types(j)), ...
            'Unexpected stored datatype.');

        if j>=3

            assert(V.DeflateLevel==deflateLevel, ...
                'Unexpected compression level.');

            assert(V.Shuffle, ...
                'Shuffle compression is disabled.');

            assert(isequal(V.Size,[numel(x) numel(y)]), ...
                'Incorrect NetCDF grid dimensions.');

            assert(isequal( ...
                string({V.Dimensions.Name}),["x","y"]), ...
                'Incorrect dimension names or order.');

        end

    end

    %% Verify global metadata

    names = fieldnames(attrs);

    for j = 1:numel(names)

        expected = attrs.(names{j});

        actual = ncreadatt(file,'/',names{j});

        if ischar(expected) || isstring(expected)

            assert(strcmp(string(actual), ...
                string(expected)), ...
                'Metadata mismatch: %s',names{j});

        else

            assert(isequaln(double(actual), ...
                double(expected)), ...
                'Metadata mismatch: %s',names{j});

        end

    end

end

function rows = append_local(rows,s)

    if isempty(rows)

        rows = s;

    else

        rows(end+1) = s;

    end

end

