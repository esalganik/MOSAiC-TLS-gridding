function A07_validate_netcdf(repoDir,overviewFigures)

%% A07_validate_netcdf.m
% Independent validation of published MOSAiC TLS NetCDF grids.
%
% Requires:
%   A03 - Final elevation grids
%   A05 - Publication metadata
%   A06 - NetCDF export
%
% Validation includes:
%   - File completeness
%   - NetCDF structure and storage types
%   - Lossless numerical agreement with A03
%   - Spatial coordinates and observation masks
%   - Sampling consistency
%   - Metadata consistency with A05
%   - Duplicate acquisition identifiers
%   - SHA-256 file checksums
%   - Survey overview figures from NetCDF files
%
% This script does not modify any NetCDF or MAT files.
% No original point clouds are required.



%% 1. Configuration

processedDir = fullfile(repoDir,'processed');

publicationDir = fullfile(repoDir,'publication');

ncDir = fullfile(publicationDir,'netcdf');

metadataDir = fullfile( ...
    processedDir,'publication_metadata');

outDir = fullfile( ...
    processedDir,'publication_validation');

figDir = fullfile(repoDir,'figures','A16');

selectedAreas = ["ROV","SNOW1","RS"];

expectedProducts = 47;

expectedAcquisitions = 45;

expectedGridResolution_m = 0.5;

expectedCompressionLevel = 5;

expectedSharedProducts = 4;

expectedRegisteredScans = 304;

expectedDistinctScans = 276;

coordinateTolerance_m = 1e-8;

makeChecksums = true;

if nargin < 2
    overviewFigures = false;
end

makeFigures = overviewFigures;

keepFiguresOpen = false;

exportDPI = 250;

fontSize = 11;

% Relative elevation limits for overview figures.
% Median subtraction is only used for visualization.

elevationLimits_m = [-0.20 1.50];

for folder = {outDir,figDir}

    if ~isfolder(folder{1})
        mkdir(folder{1});
    end

end

totalTimer = tic;

fprintf('MOSAiC TLS final dataset validation\n\n');

%% 2. Load reference metadata

load(fullfile(metadataDir, ...
    'TLS_publication_metadata.mat'), ...
    'Tmeta','Tacquisitions','metadata');

load(fullfile(publicationDir, ...
    'TLS_netcdf_export_summary.mat'), ...
    'Texport','exportConfig');

Tmeta = sortrows(Tmeta, ...
    {'SurveyDate','Area','ProjectID'});

assert(height(Tmeta)==expectedProducts, ...
    'Unexpected number of A05 metadata records.');

assert(height(Tacquisitions)==expectedAcquisitions, ...
    'Unexpected number of acquisition sets.');

assert(height(Texport)==expectedProducts, ...
    'A06 export summary is incomplete.');

assert(exportConfig.CompleteExport, ...
    'A06 did not report complete export.');

assert(numel(unique(Tmeta.ProductID)) ...
    ==expectedProducts);

assert(numel(unique(Tmeta.NetCDFFile)) ...
    ==expectedProducts);

assert(sum(Tmeta.RegisteredScanCount) ...
    ==expectedRegisteredScans);

assert(sum(Tacquisitions.N_Scans) ...
    ==expectedDistinctScans);

includeReference = ...
    exportConfig.IncludeFebruaryReference;

fprintf('Expected products: %d\n',expectedProducts);

fprintf('Expected acquisition sets: %d\n', ...
    expectedAcquisitions);

fprintf('Published estimator: %s\n', ...
    char(metadata.ElevationEstimator));

%% 3. Check file completeness

D = dir(fullfile(ncDir,'*.nc'));

actualFiles = string({D.name}).';

expectedFiles = string(Tmeta.NetCDFFile);

missingFiles = setdiff(expectedFiles,actualFiles);

unexpectedFiles = setdiff(actualFiles,expectedFiles);

fprintf('\nFILE INVENTORY\n');

fprintf('NetCDF files found: %d\n',numel(actualFiles));

fprintf('Missing files: %d\n',numel(missingFiles));

fprintf('Unexpected files: %d\n', ...
    numel(unexpectedFiles));

Tmissing = table(missingFiles, ...
    'VariableNames',{'FileName'});

Tunexpected = table(unexpectedFiles, ...
    'VariableNames',{'FileName'});

writetable(Tmissing,fullfile(outDir, ...
    'TLS_missing_netcdf_files.csv'));

writetable(Tunexpected,fullfile(outDir, ...
    'TLS_unexpected_netcdf_files.csv'));

if ~isempty(missingFiles)

    disp(Tmissing);

end

if ~isempty(unexpectedFiles)

    disp(Tunexpected);

end

inventoryPassed = ...
    isempty(missingFiles) && ...
    isempty(unexpectedFiles) && ...
    numel(actualFiles)==expectedProducts;

%% 4. Validate individual NetCDF files

rows = struct([]);

for k = 1:height(Tmeta)

    surveyTimer = tic;

    M = Tmeta(k,:);

    area = upper(string(M.Area));

    ncFile = fullfile(ncDir,char(M.NetCDFFile));

    relativePath = char(M.SourceMATFile);

    relativePath = strrep( ...
        relativePath,char(92),filesep);

    relativePath = strrep( ...
        relativePath,'/',filesep);

    matFile = fullfile(repoDir,relativePath);

    fprintf('\n[%2d/%2d] %s | %s\n', ...
        k,height(Tmeta),char(area), ...
        char(M.ProjectID));

    %% Initialize validation record

    s = struct();

    s.ProductID = string(M.ProductID);

    s.AcquisitionID = string(M.AcquisitionID);

    s.Area = area;

    s.SurveyDate = M.SurveyDate;

    s.NetCDFFile = string(M.NetCDFFile);

    s.FileExists = isfile(ncFile);

    s.SourceMATExists = isfile(matFile);

    s.StructurePassed = false;

    s.CoordinatesPassed = false;

    s.ElevationExact = false;

    s.PointCountExact = false;

    s.ScanCountExact = false;

    s.ScanSDExact = false;

    s.SamplingPassed = false;

    s.MetadataPassed = false;

    s.CompressionPassed = false;

    s.ChecksumGenerated = false;

    s.AllPassed = false;

    s.Nx = NaN;

    s.Ny = NaN;

    s.N_GridCells = NaN;

    s.N_ObservedCells = NaN;

    s.N_MultiScanCells = NaN;

    s.N_AcceptedPoints = NaN;

    s.Coverage_pct = NaN;

    s.MultiScanCoverage_pct = NaN;

    s.ObservedArea_km2 = NaN;

    s.MinimumElevation_m = NaN;

    s.MaximumElevation_m = NaN;

    s.MedianElevation_m = NaN;

    s.MeanElevation_m = NaN;

    s.MedianPointDensity_m2 = NaN;

    s.MedianScanSD_cm = NaN;

    s.MaximumElevationResidual_m = NaN;

    s.MaximumScanSDResidual_m = NaN;

    s.FileSize_bytes = NaN;

    s.FileSize_MB = NaN;

    s.ReferenceAvailable = false;

    s.TimeZoneVerified = false;

    s.SHA256 = "";

    s.Error = "";

    try

        assert(s.FileExists, ...
            'Missing NetCDF file.');

        assert(s.SourceMATExists, ...
            'Missing reference MAT file.');

        %% 4.1 Inspect actual NetCDF structure

        info = ncinfo(ncFile);

        assert(strcmpi(info.Format,'netcdf4'), ...
            'Unexpected NetCDF format.');

        expectedVariables = [
            "x"
            "y"
            "elevation"
            "point_count"
            "scan_count"
            "scan_elevation_std"
        ];

        expectedTypes = [
            "double"
            "double"
            "single"
            "uint32"
            "uint16"
            "single"
        ];

        actualVariables = ...
            string({info.Variables.Name});

        assert(numel(actualVariables)==6 && ...
            all(ismember(expectedVariables, ...
            actualVariables)), ...
            'Unexpected variable inventory.');

        assert(numel(info.Dimensions)==2, ...
            'Unexpected number of dimensions.');

        assert(isempty(info.Groups), ...
            'Unexpected NetCDF groups.');

        dimensionNames = ...
            string({info.Dimensions.Name});

        assert(all(ismember(["x","y"], ...
            dimensionNames)), ...
            'Incorrect grid dimension names.');

        nx = M.Nx;

        ny = M.Ny;

        for j = 1:numel(expectedVariables)

            V = ncinfo(ncFile, ...
                char(expectedVariables(j)));

            assert(strcmp(V.Datatype, ...
                expectedTypes(j)), ...
                'Incorrect datatype: %s', ...
                char(expectedVariables(j)));

            if j==1

                assert(isequal( ...
                    string({V.Dimensions.Name}),"x"));

                assert(V.Size==nx);

            elseif j==2

                assert(isequal( ...
                    string({V.Dimensions.Name}),"y"));

                assert(V.Size==ny);

            else

                % MATLAB dimension order.
                % External NetCDF readers see y,x.

                assert(isequal(V.Size,[nx ny]), ...
                    'Incorrect grid dimensions.');

                assert(isequal( ...
                    string({V.Dimensions.Name}), ...
                    ["x","y"]), ...
                    'Incorrect grid dimension order.');

                assert(V.DeflateLevel ...
                    ==expectedCompressionLevel, ...
                    'Incorrect compression level.');

                assert(V.Shuffle, ...
                    'Shuffle filter disabled.');

                attributeNames = ...
                    string({V.Attributes.Name});

                % No scale/offset packing was used.

                assert(~any(ismember( ...
                    ["scale_factor","add_offset"], ...
                    attributeNames)), ...
                    'Unexpected numerical packing.');

                if j==3 || j==6

                    fill = ncreadatt(ncFile, ...
                        char(expectedVariables(j)), ...
                        '_FillValue');

                    assert(isscalar(fill) && ...
                        isnan(fill), ...
                        'Incorrect floating-point fill value.');

                end

            end

        end

        s.StructurePassed = true;

        s.CompressionPassed = true;

        %% 4.2 Read all published variables

        x = ncread(ncFile,'x');

        y = ncread(ncFile,'y');

        Z = ncread(ncFile,'elevation').';

        N = ncread(ncFile,'point_count').';

        Nscan = ncread(ncFile,'scan_count').';

        Zscan = ncread(ncFile, ...
            'scan_elevation_std').';

        x = x(:);

        y = y(:);

        assert(isequal(size(Z),[ny nx]));

        assert(isequal(size(N),[ny nx]));

        assert(isequal(size(Nscan),[ny nx]));

        assert(isequal(size(Zscan),[ny nx]));

        %% 4.3 Load A03 reference arrays

        elevationVariable = ...
            char(M.ElevationSourceVariable);

        G = load(matFile, ...
            'x','y',elevationVariable, ...
            'N','Nscan','Zscan_std');

        Zref = G.(elevationVariable);

        assert(isa(Zref,'single'), ...
            'Unexpected source elevation type.');

        assert(isa(G.N,'uint32'));

        assert(isa(G.Nscan,'uint16'));

        assert(isa(G.Zscan_std,'single'));

        %% 4.4 Spatial coordinate validation

        assert(all(isfinite(x)));

        assert(all(isfinite(y)));

        assert(all(diff(x)>0));

        assert(all(diff(y)>0));

        assert(all(abs(diff(x) ...
            -expectedGridResolution_m) ...
            <coordinateTolerance_m));

        assert(all(abs(diff(y) ...
            -expectedGridResolution_m) ...
            <coordinateTolerance_m));

        % Verify alignment to the original
        % 0.5 m coordinate lattice.

        assert(all(abs( ...
            x/expectedGridResolution_m ...
            -round(x/expectedGridResolution_m)) ...
            <coordinateTolerance_m));

        assert(all(abs( ...
            y/expectedGridResolution_m ...
            -round(y/expectedGridResolution_m)) ...
            <coordinateTolerance_m));

        assert(isequal(x,double(G.x(:))), ...
            'X coordinates differ from A03.');

        assert(isequal(y,double(G.y(:))), ...
            'Y coordinates differ from A03.');

        assert(min(x)==M.Xmin_m);

        assert(max(x)==M.Xmax_m);

        assert(min(y)==M.Ymin_m);

        assert(max(y)==M.Ymax_m);

        s.CoordinatesPassed = true;

        %% 4.5 Exact numerical comparison

        % Datatypes were independently checked
        % using ncinfo before comparing values.

        s.ElevationExact = ...
            isequaln(single(Z),Zref);

        s.PointCountExact = ...
            isequal(N,G.N);

        s.ScanCountExact = ...
            isequal(Nscan,G.Nscan);

        s.ScanSDExact = ...
            isequaln(single(Zscan),G.Zscan_std);

        assert(s.ElevationExact, ...
            'Elevation differs from A03.');

        assert(s.PointCountExact, ...
            'Point counts differ from A03.');

        assert(s.ScanCountExact, ...
            'Scan counts differ from A03.');

        assert(s.ScanSDExact, ...
            'Between-scan SD differs from A03.');

        observed = N>0;

        multipleScans = Nscan>=2;

        if any(observed(:))

            s.MaximumElevationResidual_m = ...
                max(abs(double(Z(observed)) ...
                -double(Zref(observed))));

        end

        if any(multipleScans(:))

            s.MaximumScanSDResidual_m = ...
                max(abs(double(Zscan(multipleScans)) ...
                -double(G.Zscan_std(multipleScans))));

        end

        clear G Zref

        %% 4.6 Sampling and missing-value consistency

        assert(isequal(observed,isfinite(Z)), ...
            'Elevation observation mask mismatch.');

        assert(all(isnan(Z(~observed))), ...
            'Unobserved elevations are not NaN.');

        assert(isequal(observed,Nscan>0), ...
            'Point and scan count masks differ.');

        assert(all(double(Nscan(:)) ...
            <=double(N(:))), ...
            'Scan count exceeds point count.');

        assert(all(double(Nscan(:)) ...
            <=M.RegisteredScanCount), ...
            'Scan count exceeds survey scan count.');

        assert(all(isnan(Zscan(~multipleScans))), ...
            'Scan SD exists without multiple scans.');

        assert(all(isfinite(Zscan(multipleScans))), ...
            'Missing between-scan SD.');

        assert(all(Zscan(multipleScans)>=0), ...
            'Negative between-scan SD.');

        nObserved = nnz(observed);

        nMulti = nnz(multipleScans);

        nAccepted = sum(double(N(:)));

        observedArea = ...
            nObserved*expectedGridResolution_m^2/1e6;

        assert(nObserved==M.N_ObservedCells, ...
            'Observed cell count differs from A05.');

        assert(nAccepted==M.N_AcceptedPoints, ...
            'Accepted point count differs from A05.');

        assert(abs(observedArea ...
            -M.ObservedArea_km2)<1e-8, ...
            'Observed area differs from A05.');

        multiCoverage = 100*nMulti/nObserved;

        assert(abs(multiCoverage ...
            -M.MultiScanCoverage_pct)<1e-5, ...
            'Multi-scan coverage differs from A05.');

        s.SamplingPassed = true;

        %% 4.7 Independently verify global metadata

        assertAttribute_local(ncFile, ...
            'product_id',M.ProductID);

        assertAttribute_local(ncFile, ...
            'acquisition_id',M.AcquisitionID);

        assertAttribute_local(ncFile, ...
            'title',metadata.DatasetTitle);

        assertAttribute_local(ncFile, ...
            'dataset_version',M.DatasetVersion);

        assertAttribute_local(ncFile, ...
            'source_doi',M.SourceDOI);

        assertAttribute_local(ncFile, ...
            'source_archive',M.SourceArchive);

        assertAttribute_local(ncFile, ...
            'original_project',M.OriginalProjectName);

        assertAttribute_local(ncFile, ...
            'original_survey_area', ...
            M.OriginalSurveyArea);

        assertAttribute_local(ncFile, ...
            'coordinate_frame',M.CoordinateFrame);

        assertAttribute_local(ncFile, ...
            'archive_area',M.Area);

        assertAttribute_local(ncFile, ...
            'survey_date', ...
            string(M.SurveyDate,'yyyy-MM-dd'));

        assertAttribute_local(ncFile, ...
            'acquisition_start',M.StartTime);

        assertAttribute_local(ncFile, ...
            'acquisition_end',M.EndTime);

        assertAttribute_local(ncFile, ...
            'acquisition_time_zone_status', ...
            M.TimeZoneStatus);

        assertAttribute_local(ncFile, ...
            'acquisition_time_zone_verified', ...
            int8(M.TimeZoneVerified));

        assertAttribute_local(ncFile, ...
            'acquisition_duration_hours', ...
            M.DurationHours);

        assertAttribute_local(ncFile, ...
            'survey_latitude',M.Latitude_degN);

        assertAttribute_local(ncFile, ...
            'survey_longitude',M.Longitude_degE);

        assertAttribute_local(ncFile, ...
            'survey_location_source', ...
            M.GeographicCoordinateSource);

        assertAttribute_local(ncFile, ...
            'grid_resolution_m', ...
            M.GridResolution_m);

        assertAttribute_local(ncFile, ...
            'grid_georeferenced',int8(0));

        assertAttribute_local(ncFile, ...
            'number_of_registered_scans', ...
            M.RegisteredScanCount);

        assertAttribute_local(ncFile, ...
            'number_of_accepted_points', ...
            nAccepted);

        assertAttribute_local(ncFile, ...
            'number_of_observed_cells', ...
            nObserved);

        assertAttribute_local(ncFile, ...
            'observed_area_km2', ...
            M.ObservedArea_km2);

        assertAttribute_local(ncFile, ...
            'elevation_estimator', ...
            M.ElevationEstimator);

        assertAttribute_local(ncFile, ...
            'point_classification', ...
            M.PointClassification);

        assertAttribute_local(ncFile, ...
            'maximum_scanner_range_m', ...
            M.MaximumScannerRange_m);

        assertAttribute_local(ncFile, ...
            'interpolation',"None");

        assertAttribute_local(ncFile, ...
            'original_registration_preserved', ...
            int8(1));

        assertAttribute_local(ncFile, ...
            'vertical_correction_applied', ...
            int8(0));

        assertAttribute_local(ncFile, ...
            'absolute_freeboard_provided', ...
            int8(0));

        assertAttribute_local(ncFile, ...
            'shared_acquisition', ...
            int8(M.SharedAcquisition));

        %% 4.8 Validate temporal metadata limitations

        attributeNames = ...
            string({info.Attributes.Name});

        if M.TimeZoneVerified

            assertAttribute_local(ncFile, ...
                'time_coverage_start', ...
                replace(string(M.StartTime), ...
                " ","T")+"Z");

            assertAttribute_local(ncFile, ...
                'time_coverage_end', ...
                replace(string(M.EndTime), ...
                " ","T")+"Z");

        else

            % Unverified timestamps must not
            % be incorrectly labelled as UTC.

            assert(~any(ismember( ...
                ["time_coverage_start", ...
                 "time_coverage_end"], ...
                attributeNames)), ...
                'Unverified UTC coverage attributes.');

        end

        s.TimeZoneVerified = ...
            logical(M.TimeZoneVerified);

        %% 4.9 Validate February reference metadata

        referenceAvailable = ...
            logical(M.ReferenceAvailable) && ...
            includeReference;

        assertAttribute_local(ncFile, ...
            'february_reference_available', ...
            int8(referenceAvailable));

        referenceAttributes = [
            "reference_offset_m"
            "reference_gradient_x_m_per_m"
            "reference_gradient_y_m_per_m"
        ];

        if referenceAvailable

            assertAttribute_local(ncFile, ...
                'reference_date',M.ReferenceDate);

            assertAttribute_local(ncFile, ...
                'reference_offset_m', ...
                M.ReferenceOffset_m);

            assertAttribute_local(ncFile, ...
                'reference_gradient_x_m_per_m', ...
                M.ReferenceGradientX_m_per_m);

            assertAttribute_local(ncFile, ...
                'reference_gradient_y_m_per_m', ...
                M.ReferenceGradientY_m_per_m);

            assertAttribute_local(ncFile, ...
                'reference_method',M.ReferenceMethod);

            assertAttribute_local(ncFile, ...
                'reference_independently_validated', ...
                int8(0));

            assertAttribute_local(ncFile, ...
                'reference_status', ...
                "Provisional approximate February datum");

        else

            assert(~any(ismember( ...
                referenceAttributes, ...
                attributeNames)), ...
                'Unexpected reference coefficients.');

        end

        s.ReferenceAvailable = referenceAvailable;

        %% 4.10 Verify variable metadata

        units = ["m","m","m","1","1","m"];

        for j = 1:numel(expectedVariables)

            actual = ncreadatt(ncFile, ...
                char(expectedVariables(j)), ...
                'units');

            assert(strcmp(string(actual),units(j)), ...
                'Incorrect variable units.');

        end

        assert(strcmp( ...
            ncreadatt(ncFile,'x','axis'),'X'));

        assert(strcmp( ...
            ncreadatt(ncFile,'y','axis'),'Y'));

        assert(strcmp( ...
            ncreadatt(ncFile,'elevation','positive'), ...
            'up'));

        assert(strcmp( ...
            ncreadatt(ncFile,'elevation', ...
            'ancillary_variables'), ...
            'point_count scan_count scan_elevation_std'));

        s.MetadataPassed = true;

        %% 4.11 Derive dataset statistics

        s.Nx = nx;

        s.Ny = ny;

        s.N_GridCells = nx*ny;

        s.N_ObservedCells = nObserved;

        s.N_MultiScanCells = nMulti;

        s.N_AcceptedPoints = nAccepted;

        s.Coverage_pct = ...
            100*nObserved/(nx*ny);

        s.MultiScanCoverage_pct = multiCoverage;

        s.ObservedArea_km2 = observedArea;

        z = double(Z(observed));

        s.MinimumElevation_m = min(z);

        s.MaximumElevation_m = max(z);

        s.MedianElevation_m = median(z);

        s.MeanElevation_m = mean(z);

        s.MedianPointDensity_m2 = ...
            median(double(N(observed))) / ...
            expectedGridResolution_m^2;

        if nMulti>0

            s.MedianScanSD_cm = ...
                100*median(double( ...
                Zscan(multipleScans)));

        end

        %% 4.12 Verify file size

        d = dir(ncFile);

        s.FileSize_bytes = d.bytes;

        s.FileSize_MB = d.bytes/1e6;

        idxExport = ...
            Texport.ProductID==M.ProductID;

        assert(nnz(idxExport)==1);

        assert(abs(s.FileSize_MB ...
            -Texport.NetCDFSize_MB(idxExport)) ...
            <1e-6, ...
            'File size changed after A06.');

        %% 4.13 Calculate SHA-256 checksum

        if makeChecksums

            s.SHA256 = sha256_local(ncFile);

            assert(strlength(s.SHA256)==64, ...
                'Invalid SHA-256 digest.');

            s.ChecksumGenerated = true;

        end

        %% 4.14 Determine validation status

        s.AllPassed = ...
            s.StructurePassed && ...
            s.CoordinatesPassed && ...
            s.ElevationExact && ...
            s.PointCountExact && ...
            s.ScanCountExact && ...
            s.ScanSDExact && ...
            s.SamplingPassed && ...
            s.MetadataPassed && ...
            s.CompressionPassed && ...
            (~makeChecksums || ...
            s.ChecksumGenerated);

        fprintf('  Grid: %d x %d\n',nx,ny);

        fprintf('  Observed cells: %d\n',nObserved);

        fprintf('  Observed coverage: %.2f %%\n', ...
            s.Coverage_pct);

        fprintf('  File size: %.2f MB\n', ...
            s.FileSize_MB);

        fprintf('  Numerical agreement: EXACT\n');

        fprintf('  Metadata: PASSED\n');

        fprintf('  Sampling consistency: PASSED\n');

        if makeChecksums

            fprintf('  SHA-256: %s\n', ...
                char(s.SHA256));

        end

        fprintf('  VALIDATION PASSED\n');

    catch ME

        s.Error = string(ME.message);

        s.AllPassed = false;

        fprintf(2,'  VALIDATION FAILED: %s\n', ...
            ME.message);

    end

    s.ValidationTime_s = toc(surveyTimer);

    rows = append_local(rows,s);

    clear G Zref Z N Nscan Zscan x y ...
        observed multipleScans z

end

Tvalidation = struct2table(rows);

Tfailed = Tvalidation(~Tvalidation.AllPassed,:);

Tpassed = Tvalidation(Tvalidation.AllPassed,:);

%% 5. Validate acquisition-level organization

eventRows = struct([]);

acquisitionIDs = unique( ...
    Tmeta.AcquisitionID,'stable');

for j = 1:numel(acquisitionIDs)

    idx = Tmeta.AcquisitionID==acquisitionIDs(j);

    M = Tmeta(idx,:);

    V = Tvalidation(ismember( ...
        Tvalidation.ProductID,M.ProductID),:);

    s = struct();

    s.AcquisitionID = acquisitionIDs(j);

    s.SurveyDate = M.SurveyDate(1);

    s.N_Products = height(M);

    s.N_ValidatedProducts = nnz(V.AllPassed);

    s.N_CoordinateFrames = ...
        numel(unique(M.Area));

    s.SharedAcquisition = height(M)>1;

    s.CoordinateFrames = strjoin( ...
        unique(M.Area,'stable'),"; ");

    s.GeographicCoordinatesConsistent = ...
        numel(unique(M.Latitude_degN))==1 && ...
        numel(unique(M.Longitude_degE))==1;

    s.SharedFlagsConsistent = ...
        all(M.SharedAcquisition ...
        ==s.SharedAcquisition);

    s.AllProductsValidated = ...
        height(V)==height(M) && ...
        all(V.AllPassed);

    s.EventPassed = ...
        s.GeographicCoordinatesConsistent && ...
        s.SharedFlagsConsistent && ...
        s.AllProductsValidated && ...
        s.N_CoordinateFrames==s.N_Products;

    eventRows = append_local(eventRows,s);

end

Tevents = struct2table(eventRows);

sharedEvents = Tevents(Tevents.SharedAcquisition,:);

duplicateChecksPassed = ...
    height(Tevents)==expectedAcquisitions && ...
    all(Tevents.EventPassed) && ...
    height(sharedEvents)==2 && ...
    all(sharedEvents.N_Products==2) && ...
    sum(sharedEvents.N_Products)== ...
        expectedSharedProducts;

%% 6. Summary by coordinate frame

areaRows = struct([]);

for a = 1:numel(selectedAreas)

    area = selectedAreas(a);

    T = Tpassed(Tpassed.Area==area,:);

    if isempty(T)
        continue
    end

    s = struct();

    s.Area = area;

    s.N_Products = height(T);

    s.N_Acquisitions = ...
        numel(unique(T.AcquisitionID));

    s.N_GridCells = sum(T.N_GridCells);

    s.N_ObservedCells = sum(T.N_ObservedCells);

    s.N_MultiScanCells = sum(T.N_MultiScanCells);

    s.N_AcceptedPoints = sum(T.N_AcceptedPoints);

    s.TotalObservedArea_km2 = ...
        sum(T.ObservedArea_km2);

    s.PooledCoverage_pct = ...
        100*s.N_ObservedCells/s.N_GridCells;

    s.PooledMultiScanCoverage_pct = ...
        100*s.N_MultiScanCells/s.N_ObservedCells;

    s.TotalFileSize_MB = sum(T.FileSize_MB);

    s.MedianFileSize_MB = median(T.FileSize_MB);

    s.MinimumFileSize_MB = min(T.FileSize_MB);

    s.MaximumFileSize_MB = max(T.FileSize_MB);

    s.MedianSurveyPointDensity_m2 = ...
        median(T.MedianPointDensity_m2);

    s.MedianSurveyScanSD_cm = ...
        median(T.MedianScanSD_cm,'omitnan');

    s.N_ReferencesAvailable = ...
        nnz(T.ReferenceAvailable);

    s.N_TimeZonesVerified = ...
        nnz(T.TimeZoneVerified);

    s.AllPassed = all(T.AllPassed);

    areaRows = append_local(areaRows,s);

end

Tarea = struct2table(areaRows);

%% 7. Validate dataset totals

expectedPoints = sum(Tmeta.N_AcceptedPoints);

expectedCells = sum(Tmeta.N_ObservedCells);

expectedArea = sum(Tmeta.ObservedArea_km2);

actualPoints = sum(Tpassed.N_AcceptedPoints);

actualCells = sum(Tpassed.N_ObservedCells);

actualArea = sum(Tpassed.ObservedArea_km2);

actualBytes = sum(Tpassed.FileSize_bytes);

datasetTotalsPassed = ...
    actualPoints==expectedPoints && ...
    actualCells==expectedCells && ...
    abs(actualArea-expectedArea)<1e-8;

allFilesPassed = ...
    height(Tpassed)==expectedProducts && ...
    isempty(Tfailed);

datasetPassed = ...
    inventoryPassed && ...
    allFilesPassed && ...
    duplicateChecksPassed && ...
    datasetTotalsPassed;

%% 8. Generate checksum inventory

Tchecksums = Tpassed(:,{ ...
    'NetCDFFile', ...
    'FileSize_bytes', ...
    'SHA256'});

Tchecksums = sortrows(Tchecksums,'NetCDFFile');

checksumsComplete = ...
    makeChecksums && ...
    height(Tchecksums)==expectedProducts && ...
    all(strlength(Tchecksums.SHA256)==64);

checksumFile = fullfile( ...
    outDir,'SHA256SUMS.txt');

if makeChecksums && datasetPassed && checksumsComplete

    % Standard checksum manifest format:
    % SHA256 followed by two spaces and filename.
    %
    % Paths are relative to publication/netcdf.

    fid = fopen(checksumFile,'wt');

    assert(fid>=0, ...
        'Cannot create checksum manifest.');

    cleanup = onCleanup(@() fclose(fid));

    for j = 1:height(Tchecksums)

        fprintf(fid,'%s  %s\n', ...
            char(Tchecksums.SHA256(j)), ...
            char(Tchecksums.NetCDFFile(j)));

    end

    clear cleanup

    fprintf('\nSHA-256 manifest generated.\n');

else

    % Do not retain a stale complete manifest
    % following an incomplete validation.

    if isfile(checksumFile)
        delete(checksumFile);
    end

end

%% 9. Save validation results

validationSummary = struct();

validationSummary.N_ExpectedProducts = ...
    expectedProducts;

validationSummary.N_ValidatedProducts = ...
    height(Tpassed);

validationSummary.N_FailedProducts = ...
    height(Tfailed);

validationSummary.N_AcquisitionSets = ...
    height(Tevents);

validationSummary.N_SharedAcquisitionSets = ...
    height(sharedEvents);

validationSummary.N_AcceptedPoints = actualPoints;

validationSummary.N_ObservedCells = actualCells;

validationSummary.TotalObservedArea_km2 = actualArea;

validationSummary.TotalFileSize_bytes = actualBytes;

validationSummary.InventoryPassed = inventoryPassed;

validationSummary.DuplicateChecksPassed = ...
    duplicateChecksPassed;

validationSummary.DatasetTotalsPassed = ...
    datasetTotalsPassed;

validationSummary.AllFilesPassed = allFilesPassed;

validationSummary.ChecksumsComplete = ...
    checksumsComplete;

validationSummary.DatasetPassed = datasetPassed;

validationSummary.TimeZoneReviewRequired = ...
    any(~Tpassed.TimeZoneVerified);

validationSummary.ReferenceReviewRequired = ...
    any(Tpassed.ReferenceAvailable);

validationSummary.AbsoluteFreeboardValidated = false;

validationSummary.ValidationScope = ...
    "Numerical integrity and metadata consistency";

validationSummary.ValidationDate = ...
    datetime('now','TimeZone','UTC');

save(fullfile(outDir, ...
    'TLS_final_validation.mat'), ...
    'Tvalidation','Tpassed','Tfailed', ...
    'Tevents','Tarea','Tchecksums', ...
    'Tmissing','Tunexpected', ...
    'validationSummary');

writetable(Tvalidation,fullfile(outDir, ...
    'TLS_final_validation.csv'));

writetable(Tfailed,fullfile(outDir, ...
    'TLS_failed_validation.csv'));

writetable(Tevents,fullfile(outDir, ...
    'TLS_acquisition_validation.csv'));

writetable(Tarea,fullfile(outDir, ...
    'TLS_validated_area_summary.csv'));

writetable(Tchecksums,fullfile(outDir, ...
    'TLS_file_checksums.csv'));

fprintf('\nNumerical validation results saved.\n');

%% 10. Survey overview figures

if makeFigures && ~isempty(Tpassed)

    cmap = parula(256);

    if exist('crameri','file')==2

        try
            cmap = crameri('batlow',256);
        catch
        end

    end

    for a = 1:numel(selectedAreas)

        area = selectedAreas(a);

        T = Tpassed(Tpassed.Area==area,:);

        T = sortrows(T, ...
            {'SurveyDate','ProductID'});

        if isempty(T)
            continue
        end

        nPanels = height(T);

        if nPanels<=3

            nCols = nPanels;

        else

            nCols = 4;

        end

        nRows = ceil(nPanels/nCols);

        fprintf('\nGenerating %s overview: %d surveys\n', ...
            char(area),nPanels);

        % Common coordinate extent within each
        % archive coordinate-frame category.
        %
        % RS surveys may have independent local
        % registrations, so use individual limits.

        M = Tmeta(ismember( ...
            Tmeta.ProductID,T.ProductID),:);

        commonX = [min(M.Xmin_m),max(M.Xmax_m)];

        commonY = [min(M.Ymin_m),max(M.Ymax_m)];

        fig = figure('Color','w', ...
            'Units','centimeters', ...
            'Position',[1 1 32 max(12,5.5*nRows+3)]);

        left = 0.055;

        right = 0.025;

        bottom = 0.075;

        top = 0.045;

        horizontalGap = 0.025;

        verticalGap = 0.035/nRows;

        panelWidth = ...
            (1-left-right ...
            -(nCols-1)*horizontalGap)/nCols;

        panelHeight = ...
            (1-bottom-top ...
            -(nRows-1)*verticalGap)/nRows;

        for j = 1:nPanels

            ncFile = fullfile(ncDir, ...
                char(T.NetCDFFile(j)));

            % Read the publication file directly.
            % No intermediate MAT file is used.

            x = ncread(ncFile,'x');

            y = ncread(ncFile,'y');

            Z = ncread(ncFile,'elevation').';

            valid = isfinite(Z);

            zMedian = median(double(Z(valid)));

            Zrelative = double(Z)-zMedian;

            rgb = rgb_local( ...
                Zrelative,cmap,elevationLimits_m);

            row = ceil(j/nCols);

            col = mod(j-1,nCols)+1;

            xpos = left+(col-1)* ...
                (panelWidth+horizontalGap);

            ypos = 1-top-row*panelHeight ...
                -(row-1)*verticalGap;

            ax = axes('Parent',fig, ...
                'Position',[xpos ypos ...
                panelWidth panelHeight]);

            image(ax,[x(1) x(end)], ...
                [y(1) y(end)],rgb);

            set(ax,'YDir','normal');

            axis(ax,'image');

            if area~="RS"

                xlim(ax,commonX);

                ylim(ax,commonY);

            end

            dateLabel = string( ...
                T.SurveyDate(j),'dd MMM yyyy');

            % Distinguish separate acquisitions
            % occurring on the same calendar date.

            sameDate = ...
                T.SurveyDate==T.SurveyDate(j);

            if nnz(sameDate)>1

                dateIndices = find(sameDate);

                indexWithinDate = ...
                    find(dateIndices==j,1);

                dateLabel = dateLabel + ...
                    " (" + indexWithinDate + ")";

            end

            title(ax,char(dateLabel), ...
                'FontWeight','normal', ...
                'FontSize',fontSize);

            formatAxis_local(ax,fontSize);

            if col~=1

                ax.YTickLabel = [];

            else

                ylabel(ax,'Y (m)');

            end

            if row~=nRows && j+nCols<=nPanels

                ax.XTickLabel = [];

            else

                xlabel(ax,'X (m)');

            end

            clear Z Zrelative rgb valid

        end

        %% Manual RGB color scale

        scaleAx = axes('Parent',fig, ...
            'Position',[0.36 0.025 0.28 0.012]);

        nColors = size(cmap,1);

        rgbScale = uint8(round( ...
            255*reshape(cmap,[1 nColors 3])));

        rgbScale = repmat(rgbScale,[8 1 1]);

        image(scaleAx,elevationLimits_m, ...
            [0 1],rgbScale);

        set(scaleAx,'YDir','normal', ...
            'YTick',[], ...
            'FontSize',fontSize, ...
            'FontName','Arial', ...
            'Box','on');

        xlim(scaleAx,elevationLimits_m);

        ylim(scaleAx,[0 1]);

        xlabel(scaleAx, ...
            'Elevation relative to survey median (m)');

        saveFigure_local(fig,fullfile(figDir, ...
            ['TLS_NetCDF_overview_' ...
            char(area) '.png']), ...
            exportDPI,keepFiguresOpen);

    end

    %% Figure 4: survey sampling statistics

    colors = [
        0.24 0.44 0.67
        0.78 0.41 0.24
        0.25 0.58 0.42
    ];

    fig = figure('Color','w', ...
        'Units','centimeters', ...
        'Position',[2 2 24 22]);

    ax1 = subplot(3,1,1,'Parent',fig);

    ax2 = subplot(3,1,2,'Parent',fig);

    ax3 = subplot(3,1,3,'Parent',fig);

    hold(ax1,'on');

    hold(ax2,'on');

    hold(ax3,'on');

    for a = 1:numel(selectedAreas)

        T = Tpassed( ...
            Tpassed.Area==selectedAreas(a),:);

        if isempty(T)
            continue
        end

        scatter(ax1,T.SurveyDate, ...
            T.ObservedArea_km2, ...
            35,colors(a,:),'filled', ...
            'DisplayName',char(selectedAreas(a)));

        scatter(ax2,T.SurveyDate, ...
            T.MedianPointDensity_m2, ...
            35,colors(a,:),'filled');

        scatter(ax3,T.SurveyDate, ...
            T.MultiScanCoverage_pct, ...
            35,colors(a,:),'filled');

    end

    ylabel(ax1,'Observed area (km^2)');

    ylabel(ax2,'Median density (points m^{-2})');

    ylabel(ax3,'Multi-scan coverage (%)');

    xlabel(ax3,'Survey date');

    title(ax1,'(a) Survey coverage', ...
        'FontWeight','normal');

    title(ax2,'(b) TLS sampling density', ...
        'FontWeight','normal');

    title(ax3,'(c) Overlapping observations', ...
        'FontWeight','normal');

    legend(ax1,'Location','best','Box','off');

    linkaxes([ax1 ax2 ax3],'x');

    xtickformat(ax1,'dd MMM');

    xtickformat(ax2,'dd MMM');

    xtickformat(ax3,'dd MMM');

    ax1.XTickLabel = [];

    ax2.XTickLabel = [];

    formatAxis_local(ax1,fontSize);

    formatAxis_local(ax2,fontSize);

    formatAxis_local(ax3,fontSize);

    saveFigure_local(fig,fullfile(figDir, ...
        'TLS_NetCDF_sampling_overview.png'), ...
        exportDPI,keepFiguresOpen);

end

%% 11. Final validation report

fprintf('\n========================================\n');
fprintf('FINAL TLS DATASET VALIDATION\n');
fprintf('========================================\n\n');

disp(Tarea);

fprintf('Expected NetCDF files: %d\n', ...
    expectedProducts);

fprintf('Validated NetCDF files: %d\n', ...
    height(Tpassed));

fprintf('Failed files: %d\n',height(Tfailed));

fprintf('Missing files: %d\n',height(Tmissing));

fprintf('Unexpected files: %d\n',height(Tunexpected));

fprintf('Unique acquisition sets: %d\n', ...
    height(Tevents));

fprintf('Shared acquisition sets: %d\n', ...
    height(sharedEvents));

fprintf('Total grid cells: %.3f million\n', ...
    sum(Tpassed.N_GridCells)/1e6);

fprintf('Observed cells: %.3f million\n', ...
    actualCells/1e6);

fprintf('Multi-scan cells: %.3f million\n', ...
    sum(Tpassed.N_MultiScanCells)/1e6);

fprintf('Accepted TLS points: %.6f billion\n', ...
    actualPoints/1e9);

fprintf('Total observed survey area: %.6f km2\n', ...
    actualArea);

fprintf('Total NetCDF size: %.3f MB\n', ...
    actualBytes/1e6);

fprintf('Total NetCDF size: %.0f bytes\n', ...
    actualBytes);

fprintf('\nVALIDATION CHECKS\n\n');

fprintf('File inventory: %d\n',inventoryPassed);

fprintf('All structures valid: %d\n', ...
    all(Tvalidation.StructurePassed));

fprintf('All coordinates exact: %d\n', ...
    all(Tvalidation.CoordinatesPassed));

fprintf('All elevations exact: %d\n', ...
    all(Tvalidation.ElevationExact));

fprintf('All point counts exact: %d\n', ...
    all(Tvalidation.PointCountExact));

fprintf('All scan counts exact: %d\n', ...
    all(Tvalidation.ScanCountExact));

fprintf('All scan SD values exact: %d\n', ...
    all(Tvalidation.ScanSDExact));

fprintf('All sampling checks passed: %d\n', ...
    all(Tvalidation.SamplingPassed));

fprintf('All metadata checks passed: %d\n', ...
    all(Tvalidation.MetadataPassed));

fprintf('All compression checks passed: %d\n', ...
    all(Tvalidation.CompressionPassed));

fprintf('Duplicate acquisition checks: %d\n', ...
    duplicateChecksPassed);

fprintf('Dataset totals: %d\n', ...
    datasetTotalsPassed);

fprintf('SHA-256 checksums generated: %d\n', ...
    nnz(Tvalidation.ChecksumGenerated));

fprintf('Checksum manifest complete: %d\n', ...
    checksumsComplete);

fprintf('\nPUBLICATION LIMITATIONS\n\n');

fprintf('Unverified timestamp time zones: %d\n', ...
    nnz(~Tpassed.TimeZoneVerified));

fprintf('Provisional February references: %d\n', ...
    nnz(Tpassed.ReferenceAvailable));

fprintf('Validated absolute freeboard references: 0\n');

if ~isempty(Tfailed)

    fprintf('\nFAILED PRODUCTS\n\n');

    disp(Tfailed(:,{ ...
        'ProductID','NetCDFFile','Error'}));

end

fprintf('\nValidation directory:\n%s\n',outDir);

fprintf('\nFigure directory:\n%s\n',figDir);

fprintf('\nTotal validation time: %.2f minutes\n', ...
    toc(totalTimer)/60);

if datasetPassed

    fprintf('\n========================================\n');
    fprintf('NUMERICAL DATASET VALIDATION PASSED\n');
    fprintf('========================================\n');

    if checksumsComplete

        fprintf(['Dataset checksum manifest ', ...
            'is ready for preservation.\n']);

    end

    fprintf(['Dataset is ready to serve as the ', ...
        'reference version for repository cleanup.\n']);

else

    error(['Final dataset validation failed. ', ...
        'Review the validation tables.']);

end

fprintf('\nNo published NetCDF files were modified.\n');


end

%% Local functions

function assertAttribute_local(file,name,expected)
% Verify a global NetCDF attribute.

    actual = ncreadatt(file,'/',name);

    if ischar(expected) || isstring(expected)

        assert(strcmp(string(actual), ...
            string(expected)), ...
            'Metadata mismatch: %s',name);

    else

        assert(isequaln(double(actual), ...
            double(expected)), ...
            'Metadata mismatch: %s',name);

    end

end

function hash = sha256_local(file)
% Calculate SHA-256 using Java MessageDigest.
% Read in chunks to avoid loading the entire
% NetCDF file into memory.
%
% No external command-line software required.

    assert(usejava('jvm'), ...
        'SHA-256 calculation requires MATLAB JVM.');

    digest = java.security.MessageDigest ...
        .getInstance('SHA-256');

    fid = fopen(file,'rb');

    assert(fid>=0, ...
        'Cannot open file for checksum calculation.');

    cleanup = onCleanup(@() fclose(fid));

    blockSize = 1024*1024;

    % Read exactly the expected number of bytes.
    % Avoid treating normal end-of-file as an error.

    fileInfo = dir(file);

    expectedBytes = fileInfo.bytes;

    totalBytesRead = 0;

    while totalBytesRead < expectedBytes

        bytesToRead = min(blockSize, ...
            expectedBytes-totalBytesRead);

        [bytes,nRead] = fread( ...
            fid,bytesToRead,'*uint8');

        assert(nRead==bytesToRead, ...
            'Unexpected incomplete file read.');

        digest.update(typecast(bytes(:),'int8'));

        totalBytesRead = totalBytesRead+nRead;

    end

    assert(totalBytesRead==expectedBytes, ...
        'Checksum byte count mismatch.');

    raw = typecast(int8(digest.digest()),'uint8');

    hash = string(lower(reshape( ...
        dec2hex(raw,2).',1,[])));

    clear cleanup

end

function rows = append_local(rows,s)

    if isempty(rows)

        rows = s;

    else

        rows(end+1) = s;

    end

end

function rgb = rgb_local(Z,cmap,limits)
% Convert numerical grid to RGB image.
% The input data remain unchanged.

    nColors = size(cmap,1);

    valid = isfinite(Z);

    index = ones(size(Z),'uint16');

    values = (double(Z(valid))-limits(1)) ...
        /(limits(2)-limits(1));

    values = max(0,min(1,values));

    index(valid) = uint16( ...
        1+round((nColors-1)*values));

    rgb = zeros( ...
        size(Z,1),size(Z,2),3,'uint8');

    for k = 1:3

        channel = reshape( ...
            cmap(double(index(:)),k),size(Z));

        channel(~valid) = 0.94;

        rgb(:,:,k) = uint8(round(255*channel));

    end

end

function formatAxis_local(ax,fontSize)

    set(ax,'FontName','Arial', ...
        'FontSize',fontSize, ...
        'Box','on', ...
        'TickDir','out', ...
        'LineWidth',0.7);

    grid(ax,'off');

    try

        ax.Toolbar.Visible = 'off';

    catch
    end

end

function saveFigure_local(fig,file,dpi,keepOpen)

    ax = findall(fig,'Type','axes');

    for j = 1:numel(ax)

        try

            ax(j).Toolbar.Visible = 'off';

        catch
        end

    end

    exportgraphics(fig,file, ...
        'Resolution',dpi, ...
        'BackgroundColor','white');

    [~,name] = fileparts(file);

    fprintf('Saved figure: %s\n',name);

    if ~keepOpen

        close(fig);

    end

end
