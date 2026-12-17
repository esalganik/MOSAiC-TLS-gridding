function A05_publication_metadata(repoDir)

%% A05_publication_metadata.m
% Prepare publication metadata for gridded MOSAiC TLS data.
%
% Requires:
%   A01 - Inventory and registration
%   A02 - Duplicate acquisition analysis
%   A04 - February vertical reference
%   A03 - Final elevation grids
%
% Geographic coordinates:
%   Clemens-Sewall, PhD thesis, Table B.1, p. 175.
%
% Vertical reference:
%   Clemens-Sewall et al. (2024), Scientific Data,
%   Figure 2 and Table 2.
%
% This script does not modify elevation grids,
% perform registration or calculate absolute freeboard.



%% 1. Configuration

processedDir = fullfile(repoDir,'processed');

finalDir = fullfile(processedDir,'final_grids_0p5m');

refDir = fullfile(processedDir,'freeboard_reference');

outDir = fullfile(processedDir,'publication_metadata');


selectedAreas = ["ROV","SNOW1","RS"];

datasetVersion = "1.0";

gridResolution_m = 0.5;

expectedProducts = 47;

expectedAcquisitions = 45;

publishedElevationVariable = "Z";
publishedElevationMethod = "Equal-scan-weighted arithmetic mean";

sourceDOI = "10.18739/A26688K9D";

sourceArchive = ...
    "https://arcticdata.io/data/" + ...
    "10.18739/A26688K9D/mosaic_lidar_archive/";

% A provisional, fixed February datum.
% This is not a contemporaneous waterline.
%
% Set false to exclude the provisional conversion
% from the publication metadata.

includeFebruaryReference = true;





for folder = {outDir}

    if ~isfolder(folder{1})
        mkdir(folder{1});
    end

end

totalTimer = tic;

fprintf('MOSAiC TLS publication metadata\n\n');

%% 2. Load processing results

load(fullfile(processedDir, ...
    'inventory','TLS_inventory.mat'), ...
    'Tsurvey');

load(fullfile(processedDir, ...
    'duplicate_analysis','TLS_duplicate_analysis.mat'), ...
    'TsharedSurveys');

load(fullfile(finalDir, ...
    'TLS_final_grid_summary.mat'), ...
    'Tfinal');

load(fullfile(refDir, ...
    'TLS_waterline_reference.mat'), ...
    'referencePlanes','zReference');

load(fullfile(refDir, ...
    'TLS_refined_reference_diagnostics.mat'), ...
    'Tmodels');

Tfinal = Tfinal( ...
    ismember(upper(string(Tfinal.Area)), ...
    selectedAreas),:);

Tfinal = sortrows(Tfinal, ...
    {'SurveyDate','Area','SurveyName'});

assert(height(Tfinal)==expectedProducts, ...
    'Expected %d final grids; found %d.', ...
    expectedProducts,height(Tfinal));







fprintf('Final elevation products: %d\n', ...
    height(Tfinal));

%% 3. Published survey coordinates

% Transcribed from:
%
% Clemens-Sewall, PhD thesis,
% Table B.1, page 175.
%
% Fields:
%   Original project identifier without RiSCAN suffix
%   Original geographical survey area
%   Published latitude in degrees north
%   Published longitude in degrees east
%   Published number of individual scans
%
% These coordinates describe survey locations.
% They are not scanner-specific GPS coordinates
% and do not georeference individual grid cells.

D = {
    'mosaic_01_101819',     'Snow1',       84.79, 133.09,  2
    'mosaic_01_102019',     'Snow1',       84.97, 132.76,  5
    'mosaic_01_102519',     'Snow1',       85.44, 128.15,  5
    'mosaic_01_110119',     'Snow1',       85.80, 122.97,  7
    'mosaic_02_110619',     'Snow2',       85.93, 117.74,  7
    'mosaic_01_110819',     'Snow1',       85.92, 116.53,  3
    'mosaic_02_111319',     'Snow2',       86.10, 117.84,  8
    'mosaic_01_111519',     'Snow1',       86.16, 118.20,  8
    'mosaic_01b_061219',    'Snow1, Snow2',86.14, 122.25, 12
    'mosaic_01_122719',     'Snow1',       86.68, 115.95,  5
    'mosaic_rov_040120',    'ROV',         86.99, 115.44,  6
    'mosaic_01_040120',     'Snow1',       87.01, 115.35,  7
    'mosaic_rov_110120',    'ROV',         87.21, 111.40,  5
    'mosaic_01_180120',     'Snow1',       87.41,  98.27,  8
    'mosaic_rov_190120',    'ROV',         87.40,  98.36,  8
    'mosaic_rov_250120',    'ROV',         87.41,  92.79, 11
    'mosaic_01_290120',     'Snow1',       87.47,  95.18,  8
    'mosaic_rov_040220',    'ROV',         87.48,  95.30,  9
    'mosaic_01_060220',     'Snow1, Snow2',87.60,  94.04, 16
    'mosaic_01_150220',     'Snow1',       88.07,  79.87,  8
    'mosaic_rov_220220',    'ROV',         88.58,  64.54,  9
    'mosaic_01_280220',     'Snow1',       88.34,  33.99,  7
    'mosaic_rov_110320',    'ROV',         88.27,  31.95,  1
    'mosaic_rov_140320',    'ROV',         87.67,  24.59,  4
    'mosaic_rov_180320',    'ROV',         87.14,  17.28,  4
    'mosaic_01_220320',     'Snow1',       86.23,  15.70,  6
    'mosaic_02_260320',     'Snow2',       86.00,  13.09,  5
    'mosaic_02_300320',     'Snow2',       85.38,  13.20,  5
    'mosaic_02_040420',     'Snow2, ROV',  84.67,  12.89, 11
    'mosaic_01_080420',     'Snow1',       84.48,  14.64,  4
    'mosaic_01_080420b',    'Snow1',       84.48,  14.64,  3
    'mosaic_02_110420_rov', 'ROV',         84.33,  14.75,  6
    'mosaic_02_130420_2',   'Snow2',       84.29,  14.96,  6
    'mosaic_rov_170420',    'ROV',         84.41,  13.67,  6
    'mosaic_rs_170420',     'RS',          84.41,  13.67,  1
    'mosaic_rov_220420',    'ROV',         84.13,  15.89,  6
    'mosaic_rs_220420',     'RS',          84.13,  15.89,  1
    'mosaic_02_230420',     'Snow2',       84.08,  16.05,  6
    'mosaic_01_250420',     'Snow1',       84.00,  15.59,  4
    'mosaic_01_260420',     'Snow1',       83.93,  15.51,  3
    'mosaic_rov_290420',    'ROV',         84.02,  17.24,  7
    'mosaic_02_300420',     'Snow2',       83.94,  17.42,  6
    'mosaic_rs_300420',     'RS',          83.94,  17.42,  1
    'mosaic_01_030520',     'Snow1',       83.89,  17.96,  4
    'mosaic_met_040520',    'MET',         83.91,  18.35,  2
    'mosaic_rov_02_090520', 'Snow2, ROV',  83.79,  14.09, 12
};

Tpublished = table( ...
    string(D(:,1)), ...
    string(D(:,2)), ...
    cell2mat(D(:,3)), ...
    cell2mat(D(:,4)), ...
    cell2mat(D(:,5)), ...
    'VariableNames',{ ...
        'ProjectID', ...
        'OriginalSurveyArea', ...
        'Latitude_degN', ...
        'Longitude_degE', ...
        'PublishedScanCount'});

assert(numel(unique(Tpublished.ProjectID)) ...
    ==height(Tpublished), ...
    'Published project identifiers are not unique.');

fprintf('Published acquisition events: %d\n', ...
    height(Tpublished));

%% 4. Prepare vertical reference coefficients

% z_reference(x,y) = a + b*x + c*y
%
% February-referenced elevation:
%
% F_reference = elevation - z_reference(x,y)
%
% No time-dependent physical waterline is implied.

idx = string(Tmodels.Model)=="Plane - 4 February";

assert(nnz(idx)==1, ...
    'Cannot uniquely identify 4 February plane.');

betaROV = [
    Tmodels.OffsetAtOrigin_m(idx)
    Tmodels.GradientX_m_per_m(idx)
    Tmodels.GradientY_m_per_m(idx)
].';

betaSnow1 = ...
    referencePlanes.SNOW1.Coefficients(:).';

assert(numel(betaSnow1)==3);

fprintf('\nProvisional vertical references:\n');

fprintf('ROV:   %.8f %+.8g*x %+.8g*y\n', ...
    betaROV);

fprintf('Snow1: %.8f %+.8g*x %+.8g*y\n', ...
    betaSnow1);

fprintf('Original February project datum: %.6f m\n', ...
    zReference);

referenceDescription = ...
    "Approximate elevation reference derived from " + ...
    "the recently frozen lead used in the original " + ...
    "February TLS overview. The reference is fixed " + ...
    "in the registered coordinate frame and does " + ...
    "not represent a measured contemporaneous " + ...
    "waterline for every acquisition.";

%% 5. Verify duplicate acquisition information

% A02 identified projects consisting entirely of
% shared raw point-cloud acquisitions in different
% registration frames.

shared = TsharedSurveys( ...
    TsharedSurveys.AllScansShared,:);

TduplicatePairs = shared;

fprintf('\nFully shared acquisition pairs: %d\n', ...
    height(shared));

assert(height(shared)==2, ...
    'Unexpected number of fully shared acquisitions.');

sharedProjectIDs = strings(0,1);

for j = 1:height(shared)

    pA = projectID_local(shared.SurveyA(j));

    pB = projectID_local(shared.SurveyB(j));

    assert(pA==pB, ...
        'Shared project identifiers differ.');

    sharedProjectIDs(end+1,1) = pA;

end

sharedProjectIDs = unique(sharedProjectIDs);

disp(shared);

%% 6. Construct publication metadata

rows = struct([]);

for k = 1:height(Tfinal)

    area = upper(string(Tfinal.Area(k)));

    project = string(Tfinal.SurveyName(k));

    projectID = projectID_local(project);

    surveyDate = Tfinal.SurveyDate(k);

    fprintf('\n[%2d/%2d] %s | %s\n', ...
        k,height(Tfinal),char(area),char(projectID));

    %% 6.1 Match published geographical metadata

    idxPub = Tpublished.ProjectID==projectID;

    assert(nnz(idxPub)==1, ...
        'No unique geographical match for %s.', ...
        char(project));

    P = Tpublished(idxPub,:);

    %% 6.2 Match original acquisition inventory

    idxInv = ...
        upper(string(Tsurvey.Area))==area & ...
        string(Tsurvey.SurveyName)==project;

    assert(nnz(idxInv)==1, ...
        'No unique inventory match for %s.', ...
        char(project));

    I = Tsurvey(idxInv,:);

    startTime = I.StartTime;

    endTime = I.EndTime;

    assert(~isnat(startTime) && ~isnat(endTime), ...
        'Missing acquisition timestamp.');

    assert(endTime>=startTime, ...
        'Invalid acquisition time interval.');

    % Preserve original inventory timestamps.
    % If timestamps have no explicit time zone,
    % do not silently claim that UTC was verified.

    if isempty(startTime.TimeZone)

        timeZoneStatus = ...
            "Archive timestamp; UTC not independently verified";

        timeZoneVerified = false;

    else

        startTime.TimeZone = 'UTC';

        endTime.TimeZone = 'UTC';

        timeZoneStatus = ...
            "Time-zone-aware timestamp converted to UTC";

        timeZoneVerified = true;

    end

    durationHours = hours(endTime-startTime);

    %% 6.3 Verify final grid

    matFile = fullfile(finalDir, ...
        char(area),char(Tfinal.FileName(k)));

    assert(isfile(matFile), ...
        'Missing final grid: %s',matFile);

    W = whos('-file',matFile);

    requiredVariables = [
        "x"
        "y"
        publishedElevationVariable
        "N"
        "Nscan"
        "Zscan_std"
    ];

    assert(all(ismember( ...
        requiredVariables,string({W.name}))), ...
        'Required publication variables are missing.');

    G = load(matFile,'x','y','dx','dy');

    x = double(G.x(:));

    y = double(G.y(:));

    assert(all(diff(x)>0), ...
        'X coordinates are not increasing.');

    assert(all(diff(y)>0), ...
        'Y coordinates are not increasing.');

    assert(abs(G.dx-gridResolution_m)<1e-8);

    assert(abs(G.dy-gridResolution_m)<1e-8);

    %% 6.4 Unique acquisition and product identifiers

    dateString = string(surveyDate,'yyyyMMdd');

    % Acquisition identity is based on the original
    % project, not the date alone.
    %
    % This preserves multiple acquisitions on 8 April
    % and links duplicate ROV/Snow1 products.

    acquisitionID = "MOSAiC_TLS_" + projectID;

    productID = acquisitionID + "_" + area;

    isSharedAcquisition = ...
        ismember(projectID,sharedProjectIDs);

    %% 6.5 NetCDF filename

    % Including the project ID guarantees unique
    % filenames without relying on timestamp rounding.

    ncFileName = ...
        "mosaic-tls-" + lower(area) + ...
        "-0p50m-" + dateString + "-" + ...
        lower(projectID) + "-v" + ...
        replace(datasetVersion,".","p") + ".nc";

    %% 6.6 Assign provisional vertical reference

    beta = [NaN NaN NaN];

    refDate = NaT;

    refMethod = "Not available";

    refStatus = "Undefined";

    if includeFebruaryReference

        switch area

            case "ROV"

                beta = betaROV;

                refDate = datetime(2020,2,4);

                refMethod = ...
                    "4 February reflector-derived plane";

                refStatus = ...
                    "Provisional fixed February datum";

            case "SNOW1"

                beta = betaSnow1;

                refDate = datetime(2020,2,6);

                refMethod = ...
                    "Transformed February lead reference";

                refStatus = ...
                    "Provisional fixed February datum";

            case "RS"

                % No demonstrated connection to the
                % reconstructed February datum.

        end

    end

    refAvailable = all(isfinite(beta));

    %% Reference elevation across grid extent

    if refAvailable

        xc = mean([min(x),max(x)]);

        yc = mean([min(y),max(y)]);

        refAtCenter = ...
            beta(1)+beta(2)*xc+beta(3)*yc;

        cornersX = [
            min(x)
            min(x)
            max(x)
            max(x)
        ];

        cornersY = [
            min(y)
            max(y)
            min(y)
            max(y)
        ];

        cornerReference = beta(1)+ ...
            beta(2)*cornersX+ ...
            beta(3)*cornersY;

        referenceRange_cm = 100*( ...
            max(cornerReference)- ...
            min(cornerReference));

        gradient_cm_per100m = ...
            10000*hypot(beta(2),beta(3));

    else

        refAtCenter = NaN;

        referenceRange_cm = NaN;

        gradient_cm_per100m = NaN;

    end

    %% 6.7 Assemble metadata record

    s = struct();

    % Product identity.

    s.ProductID = productID;

    s.AcquisitionID = acquisitionID;

    s.Area = area;

    s.OriginalSurveyArea = ...
        P.OriginalSurveyArea;

    s.OriginalProjectName = project;

    s.ProjectID = projectID;

    s.SurveyDate = surveyDate;

    % Acquisition times.

    s.StartTime = string( ...
        startTime,'yyyy-MM-dd HH:mm:ss');

    s.EndTime = string( ...
        endTime,'yyyy-MM-dd HH:mm:ss');

    s.TimeZoneStatus = timeZoneStatus;

    s.TimeZoneVerified = timeZoneVerified;

    s.DurationHours = durationHours;

    % Geographical coordinates.

    s.Latitude_degN = P.Latitude_degN;

    s.Longitude_degE = P.Longitude_degE;

    s.GeographicCoordinateSource = ...
        "Clemens-Sewall thesis, Table B.1";

    s.GeographicCoordinateRole = ...
        "Approximate survey location";

    s.CoordinateDecimalPlaces = 2;

    s.GridGeoreferenced = false;

    % Coordinate frame.

    switch area

        case "ROV"
            s.CoordinateFrame = ...
                "Original ROV/Snow2 registered frame";

        case "SNOW1"
            s.CoordinateFrame = ...
                "Original Snow1 registered frame";

        case "RS"
            s.CoordinateFrame = ...
                "Original RS project registration";

    end

    % Sampling.

    s.PublishedScanCount = ...
        P.PublishedScanCount;

    s.RegisteredScanCount = ...
        Tfinal.N_Scans(k);

    s.ScanCountMatchesPublished = ...
        s.PublishedScanCount== ...
        s.RegisteredScanCount;

    s.N_RawPoints = ...
        Tfinal.N_RawPoints(k);

    s.N_AcceptedPoints = ...
        Tfinal.N_AcceptedPoints(k);

    s.N_ObservedCells = ...
        Tfinal.N_ObservedCells(k);

    s.ObservedArea_km2 = ...
        Tfinal.ObservedArea_km2(k);

    s.MultiScanCoverage_pct = ...
        Tfinal.MultiScanCoverage_pct(k);

    % Grid geometry.

    s.GridResolution_m = gridResolution_m;

    s.Nx = numel(x);

    s.Ny = numel(y);

    s.Xmin_m = min(x);

    s.Xmax_m = max(x);

    s.Ymin_m = min(y);

    s.Ymax_m = max(y);

    % Elevation estimator and processing.

    s.ElevationSourceVariable = ...
        publishedElevationVariable;

    s.ElevationEstimator = ...
        publishedElevationMethod;

    s.PointClassification = 0;

    s.MaximumScannerRange_m = 200;

    s.Interpolation = "None";

    s.RegistrationModified = false;

    s.VerticalCorrectionApplied = false;

    % Duplicate acquisition metadata.

    s.SharedAcquisition = ...
        isSharedAcquisition;

    % Vertical reference metadata.

    s.ReferenceAvailable = refAvailable;

    if isnat(refDate)

        s.ReferenceDate = "";

    else

        s.ReferenceDate = ...
            string(refDate,'yyyy-MM-dd');

    end

    s.ReferenceOffset_m = beta(1);

    s.ReferenceGradientX_m_per_m = beta(2);

    s.ReferenceGradientY_m_per_m = beta(3);

    s.ReferenceAtGridCenter_m = ...
        refAtCenter;

    s.ReferenceVariationAcrossGrid_cm = ...
        referenceRange_cm;

    s.ReferenceGradient_cm_per100m = ...
        gradient_cm_per100m;

    s.ReferenceMethod = refMethod;

    s.ReferenceStatus = refStatus;

    s.ReferenceIndependentlyValidated = false;

    s.ContemporaneousWaterline = false;

    if refAvailable

        s.ReferenceDescription = ...
            referenceDescription;

    else

        s.ReferenceDescription = ...
            "No supported February reference assigned";

    end

    % Provenance and filenames.

    s.SourceDOI = sourceDOI;

    s.SourceArchive = sourceArchive;

    s.DatasetVersion = datasetVersion;

    s.SourceMATFile = ...
        string(fullfile( ...
        'processed','final_grids_0p5m', ...
        char(area),char(Tfinal.FileName(k))));

    s.NetCDFFile = ncFileName;

    rows = append_local(rows,s);

    %% 6.8 Console diagnostics

    fprintf('  Geographic location: %.2f N, %.2f E\n', ...
        s.Latitude_degN,s.Longitude_degE);

    fprintf('  Acquisition: %s\n',char(acquisitionID));

    fprintf('  Registered scans: %d\n', ...
        s.RegisteredScanCount);

    fprintf('  Grid dimensions: %d x %d\n', ...
        s.Nx,s.Ny);

    fprintf('  Shared acquisition: %d\n', ...
        s.SharedAcquisition);

    fprintf('  February reference available: %d\n', ...
        refAvailable);

    if refAvailable

        fprintf('  Reference at grid center: %.3f m\n', ...
            refAtCenter);

        fprintf('  Reference variation: %.2f cm\n', ...
            referenceRange_cm);

    end

end

Tmeta = struct2table(rows);

%% 7. Validate acquisition and product identifiers

assert(height(Tmeta)==expectedProducts);

assert(numel(unique(Tmeta.ProductID)) ...
    ==height(Tmeta), ...
    'Duplicate product identifiers.');

assert(numel(unique(Tmeta.NetCDFFile)) ...
    ==height(Tmeta), ...
    'Duplicate NetCDF filenames.');

acquisitions = unique( ...
    Tmeta.AcquisitionID,'stable');

assert(numel(acquisitions)==expectedAcquisitions, ...
    'Unexpected number of unique acquisitions.');

assert(all(isfinite(Tmeta.Latitude_degN)));

assert(all(isfinite(Tmeta.Longitude_degE)));

assert(all(abs(Tmeta.Latitude_degN)<=90));

assert(all(abs(Tmeta.Longitude_degE)<=180));

%% 8. Build acquisition-level inventory

% One row per distinct raw acquisition set.
% Shared acquisitions retain links to both products.

eventRows = struct([]);

for j = 1:numel(acquisitions)

    idx = Tmeta.AcquisitionID==acquisitions(j);

    T = Tmeta(idx,:);

    assert(numel(unique(T.Latitude_degN))==1);

    assert(numel(unique(T.Longitude_degE))==1);

    assert(numel(unique(T.ProjectID))==1);

    s = struct();

    s.EventID = acquisitions(j);

    s.ProjectID = T.ProjectID(1);

    s.SurveyDate = T.SurveyDate(1);

    s.StartTime = min_string_time_local(T.StartTime);

    s.EndTime = max_string_time_local(T.EndTime);

    s.TimeZoneVerified = ...
        all(T.TimeZoneVerified);

    s.Latitude_degN = T.Latitude_degN(1);

    s.Longitude_degE = T.Longitude_degE(1);

    s.OriginalSurveyArea = ...
        T.OriginalSurveyArea(1);

    s.N_Products = height(T);

    s.N_Scans = T.PublishedScanCount(1);

    s.CoordinateFrames = strjoin( ...
        unique(T.Area,'stable'),"; ");

    s.NetCDFFiles = strjoin( ...
        T.NetCDFFile,"; ");

    s.SharedAcquisition = height(T)>1;

    eventRows = append_local(eventRows,s);

end

Tacquisitions = struct2table(eventRows);

Tacquisitions = sortrows(Tacquisitions, ...
    {'SurveyDate','StartTime'});

% MOSAiC campaign legs.
Tacquisitions.Campaign = repmat( ...
    "PS122/1",height(Tacquisitions),1);

Tacquisitions.Campaign( ...
    Tacquisitions.SurveyDate >= datetime(2019,12,13)) = ...
    "PS122/2";

Tacquisitions.Campaign( ...
    Tacquisitions.SurveyDate >= datetime(2020,2,24)) = ...
    "PS122/3";

Tacquisitions.Basis = repmat( ...
    "Polarstern",height(Tacquisitions),1);

Tacquisitions.Method = repmat( ...
    "Terrestrial laser scanning, Riegl VZ1000", ...
    height(Tacquisitions),1);

Tacquisitions.Comment = repmat( ...
    "Approximate survey location from published survey inventory.", ...
    height(Tacquisitions),1);

%% 9. Prepare PANGAEA file inventory

% Draft metadata table for editorial review.
%
% Each row describes one binary object.
% The EventID links multiple products derived
% from the same raw acquisition set.
%
% UTC status is retained explicitly until verified.

Tpangaea = table( ...
    Tmeta.AcquisitionID, ...
    Tmeta.ProductID, ...
    Tmeta.StartTime, ...
    Tmeta.EndTime, ...
    Tmeta.TimeZoneVerified, ...
    Tmeta.Latitude_degN, ...
    Tmeta.Longitude_degE, ...
    Tmeta.NetCDFFile, ...
    Tmeta.OriginalSurveyArea, ...
    Tmeta.Area, ...
    Tmeta.OriginalProjectName, ...
    Tmeta.ObservedArea_km2, ...
    Tmeta.GridResolution_m, ...
    'VariableNames',{ ...
        'Event', ...
        'ProductID', ...
        'DateTimeStart', ...
        'DateTimeEnd', ...
        'UTCVerified', ...
        'Latitude', ...
        'Longitude', ...
        'FileName', ...
        'SurveyArea', ...
        'CoordinateFrame', ...
        'OriginalProject', ...
        'ObservedArea_km2', ...
        'GridResolution_m'});

% PANGAEA-compatible ISO date/time format.
Tpangaea.DateTimeStart = replace( ...
    Tpangaea.DateTimeStart," ","T");

Tpangaea.DateTimeEnd = replace( ...
    Tpangaea.DateTimeEnd," ","T");

% Link products to acquisition-level metadata.
[found,loc] = ismember( ...
    Tpangaea.Event,Tacquisitions.EventID);

assert(all(found),'Missing acquisition metadata.');

Tpangaea.Campaign = Tacquisitions.Campaign(loc);

Tpangaea.FileDescription = ...
    "0.5 m gridded TLS surface elevation; " + ...
    "coordinate frame: " + Tpangaea.CoordinateFrame + ...
    "; includes point count, scan count and scan elevation SD.";

assert(all(strlength(Tpangaea.FileDescription)<=255));

% PANGAEA acquisition event table.
TpangaeaEvents = table( ...
    Tacquisitions.EventID, ...
    Tacquisitions.Campaign, ...
    Tacquisitions.Basis, ...
    Tacquisitions.Method, ...
    replace(Tacquisitions.StartTime," ","T"), ...
    replace(Tacquisitions.EndTime," ","T"), ...
    Tacquisitions.Latitude_degN, ...
    Tacquisitions.Longitude_degE, ...
    Tacquisitions.TimeZoneVerified, ...
    Tacquisitions.Comment, ...
    'VariableNames',{ ...
        'Event','Campaign','Basis','Method', ...
        'DateTimeStart','DateTimeEnd', ...
        'Latitude','Longitude','UTCVerified','Comment'});

%% 10. Prepare vertical reference inventory

Tvertical = Tmeta(:,{ ...
    'ProductID', ...
    'AcquisitionID', ...
    'Area', ...
    'SurveyDate', ...
    'ReferenceAvailable', ...
    'ReferenceDate', ...
    'ReferenceOffset_m', ...
    'ReferenceGradientX_m_per_m', ...
    'ReferenceGradientY_m_per_m', ...
    'ReferenceAtGridCenter_m', ...
    'ReferenceVariationAcrossGrid_cm', ...
    'ReferenceGradient_cm_per100m', ...
    'ReferenceMethod', ...
    'ReferenceStatus', ...
    'ReferenceIndependentlyValidated', ...
    'ContemporaneousWaterline'});

%% 11. Duplicate product inventory

Tduplicates = Tmeta( ...
    Tmeta.SharedAcquisition,{ ...
        'AcquisitionID', ...
        'ProductID', ...
        'Area', ...
        'OriginalProjectName', ...
        'SurveyDate', ...
        'RegisteredScanCount', ...
        'NetCDFFile'});

%% 12. Identify unpublished acquisitions

% This should identify the MET project, which
% was not registered in the source archive.

Texcluded = Tpublished( ...
    ~ismember(Tpublished.ProjectID, ...
    Tmeta.ProjectID),:);

Texcluded.Reason = repmat( ...
    "No final registered elevation product", ...
    height(Texcluded),1);

%% 13. Metadata quality checks

checkRows = struct([]);

for k = 1:height(Tmeta)

    s = struct();

    s.ProductID = Tmeta.ProductID(k);

    s.GeographicCoordinatesAvailable = ...
        isfinite(Tmeta.Latitude_degN(k)) && ...
        isfinite(Tmeta.Longitude_degE(k));

    s.AcquisitionTimesAvailable = ...
        strlength(Tmeta.StartTime(k))>0 && ...
        strlength(Tmeta.EndTime(k))>0;

    s.TimeZoneVerified = ...
        Tmeta.TimeZoneVerified(k);

    s.ScanCountMatchesPublished = ...
        Tmeta.ScanCountMatchesPublished(k);

    s.ReferenceAvailable = ...
        Tmeta.ReferenceAvailable(k);

    s.ReferenceIndependentlyValidated = false;

    s.GridGeoreferenced = false;

    % Distinguish structural metadata completeness
    % from scientific validation and editorial review.

    s.StructuralMetadataComplete = ...
        s.GeographicCoordinatesAvailable && ...
        s.AcquisitionTimesAvailable;

    s.NeedsTimeZoneReview = ...
        ~s.TimeZoneVerified;

    s.NeedsScanCountReview = ...
        ~s.ScanCountMatchesPublished;

    s.NeedsReferenceReview = ...
        s.ReferenceAvailable;

    checkRows = append_local(checkRows,s);

end

Tchecks = struct2table(checkRows);

%% 14. Summary by coordinate frame

areaRows = struct([]);

for a = 1:numel(selectedAreas)

    idx = Tmeta.Area==selectedAreas(a);

    T = Tmeta(idx,:);

    if isempty(T)
        continue
    end

    s = struct();

    s.Area = selectedAreas(a);

    s.N_Products = height(T);

    s.N_Acquisitions = ...
        numel(unique(T.AcquisitionID));

    s.N_Scans = sum(T.RegisteredScanCount);

    s.N_AcceptedPoints = ...
        sum(T.N_AcceptedPoints);

    s.FirstSurvey = min(T.SurveyDate);

    s.LastSurvey = max(T.SurveyDate);

    s.TotalObservedArea_km2 = ...
        sum(T.ObservedArea_km2);

    s.N_ProvisionalReferences = ...
        nnz(T.ReferenceAvailable);

    s.N_ValidatedAbsoluteReferences = 0;

    s.N_SharedProducts = ...
        nnz(T.SharedAcquisition);

    s.N_ScanCountMismatches = ...
        nnz(~T.ScanCountMatchesPublished);

    s.N_UnverifiedTimeZones = ...
        nnz(~T.TimeZoneVerified);

    areaRows = append_local(areaRows,s);

end

Tarea = struct2table(areaRows);

%% 15. Publication metadata configuration

metadata = struct();

metadata.DatasetTitle = ...
    "Gridded surface elevations of Arctic sea ice " + ...
    "from terrestrial laser scanning during MOSAiC, 2019-2020";

metadata.DatasetVersion = datasetVersion;

metadata.SourceDOI = sourceDOI;

metadata.SourceArchive = sourceArchive;

metadata.GeographicCoordinateSource = ...
    "Clemens-Sewall thesis, Table B.1, page 175";

metadata.GeographicCoordinateInterpretation = ...
    "Approximate survey locations, not grid-cell coordinates";

metadata.GridResolution_m = gridResolution_m;

metadata.ElevationSourceVariable = ...
    publishedElevationVariable;

metadata.ElevationEstimator = ...
    publishedElevationMethod;

metadata.ValidPointClassification = uint8(0);

metadata.MaximumScannerRange_m = 200;

metadata.Interpolation = "None";

metadata.RegistrationModified = false;

metadata.VerticalCorrectionApplied = false;

metadata.AbsoluteFreeboardProvided = false;

metadata.VerticalReferenceIncluded = ...
    includeFebruaryReference;

metadata.VerticalReferenceDescription = ...
    referenceDescription;

metadata.VerticalReferenceFormula = ...
    "F_reference = elevation - (a + b*x + c*y)";

metadata.VerticalReferenceReviewRequired = ...
    includeFebruaryReference;

metadata.TimeZoneReviewRequired = ...
    any(~Tmeta.TimeZoneVerified);

metadata.DuplicateAcquisitionPolicy = ...
    "Preserve different registered products of " + ...
    "identical raw acquisition sets";

metadata.PublishedVariables = [
    "x"
    "y"
    "elevation"
    "point_count"
    "scan_count"
    "scan_elevation_std"
];

metadata.N_Products = height(Tmeta);

metadata.N_Acquisitions = ...
    height(Tacquisitions);

%% 16. Save numerical results before plotting

save(fullfile(outDir, ...
    'TLS_publication_metadata.mat'), ...
    'Tmeta','Tacquisitions','Tpangaea','TpangaeaEvents', ...
    'Tvertical','Tduplicates','TduplicatePairs', ...
    'Tpublished','Texcluded','Tchecks','Tarea', ...
    'metadata','betaROV','betaSnow1', ...
    'zReference');

writetable(Tmeta,fullfile(outDir, ...
    'TLS_product_metadata.csv'));

writetable(Tacquisitions,fullfile(outDir, ...
    'TLS_acquisition_inventory.csv'));

writetable(Tpangaea,fullfile(outDir, ...
    'PANGAEA_file_inventory_draft.csv'));

writetable(Tpangaea,fullfile(outDir, ...
    'PANGAEA_file_inventory_draft.txt'), ...
    'FileType','text','Delimiter','\t');

writetable(TpangaeaEvents,fullfile(outDir, ...
    'PANGAEA_events_draft.txt'), ...
    'FileType','text','Delimiter','\t');

writetable(Tvertical,fullfile(outDir, ...
    'TLS_vertical_references.csv'));

writetable(Tduplicates,fullfile(outDir, ...
    'TLS_duplicate_products.csv'));

writetable(Tpublished,fullfile(outDir, ...
    'TLS_published_survey_coordinates.csv'));

writetable(Texcluded,fullfile(outDir, ...
    'TLS_excluded_acquisitions.csv'));

writetable(Tchecks,fullfile(outDir, ...
    'TLS_metadata_quality_checks.csv'));

writetable(Tarea,fullfile(outDir, ...
    'TLS_publication_area_summary.csv'));

fprintf('\nNumerical metadata saved.\n');

%% 18. Final report

fprintf('\n========================================\n');
fprintf('TLS PUBLICATION METADATA SUMMARY\n');
fprintf('========================================\n\n');

disp(Tarea);

fprintf('Registered products: %d\n', ...
    height(Tmeta));

fprintf('Unique acquisition sets: %d\n', ...
    height(Tacquisitions));

fprintf('Products from shared acquisitions: %d\n', ...
    nnz(Tmeta.SharedAcquisition));

fprintf('Published geographical coordinates: %d/%d\n', ...
    nnz(isfinite(Tmeta.Latitude_degN)), ...
    height(Tmeta));

fprintf('Products with provisional references: %d\n', ...
    nnz(Tmeta.ReferenceAvailable));

fprintf('Validated absolute freeboard references: 0\n');

fprintf('Registered scans: %d\n', ...
    sum(Tmeta.RegisteredScanCount));

fprintf('Distinct acquisition scans: %d\n', ...
    sum(Tacquisitions.N_Scans));

fprintf('Scan count mismatches: %d\n', ...
    nnz(~Tmeta.ScanCountMatchesPublished));

fprintf('Unverified timestamp time zones: %d\n', ...
    nnz(~Tmeta.TimeZoneVerified));

fprintf('\nElevation estimator: %s\n', ...
    char(publishedElevationMethod));

if ~isempty(Tduplicates)

    fprintf('\nShared acquisition products:\n\n');

    disp(Tduplicates);

end

if ~isempty(Texcluded)

    fprintf('\nExcluded acquisitions:\n\n');

    disp(Texcluded);

end

if any(~Tmeta.ScanCountMatchesPublished)

    fprintf('\nScan count mismatches:\n\n');

    disp(Tmeta(~Tmeta.ScanCountMatchesPublished,{ ...
        'ProductID','PublishedScanCount', ...
        'RegisteredScanCount'}));

end

if any(~Tmeta.TimeZoneVerified)

    fprintf(['\nNOTE: Archive timestamp time zone ', ...
        'must be verified before submission.\n']);

end

fprintf(['\nNOTE: February references remain ', ...
    'provisional and are not absolute freeboard.\n']);

fprintf('\nMetadata directory:\n%s\n',outDir);



fprintf('\nTotal processing time: %.2f minutes\n', ...
    toc(totalTimer)/60);

fprintf('\nNo elevation grids were modified.\n');

fprintf('Publication metadata preparation completed.\n');


end

%% Local functions

function id = projectID_local(name)
% Normalize repeated RiSCAN directory suffixes
% while retaining the original project identity.

    id = lower(string(name));

    id = regexprep(id,'(\.riscan)+$','');

    id = strtrim(id);

end

function rows = append_local(rows,s)

    if isempty(rows)

        rows = s;

    else

        rows(end+1) = s;

    end

end

function result = min_string_time_local(values)

    d = datetime(values, ...
        'InputFormat','yyyy-MM-dd HH:mm:ss');

    result = string(min(d), ...
        'yyyy-MM-dd HH:mm:ss');

end

function result = max_string_time_local(values)

    d = datetime(values, ...
        'InputFormat','yyyy-MM-dd HH:mm:ss');

    result = string(max(d), ...
        'yyyy-MM-dd HH:mm:ss');

end

