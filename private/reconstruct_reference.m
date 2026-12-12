function reconstruct_reference(repoDir,dataDir)

%% A11_reconstruct_waterline_freeboard.m
% Reproduce the approximate sea-surface reference from
% Clemens-Sewall et al. (2024), Figure 2 and Table 2.
%
% DOI: 10.1038/s41597-023-02882-w
%
% Reference acquisition:
%   mosaic_01_060220.RiSCAN
%
% The same acquisition is available in both ROV and
% Snow1 archived coordinate frames.
%
% The published reference is a recently frozen lead,
% not a contemporaneous measured waterline for every
% survey.
%
% All resulting freeboards are therefore approximate
% and referenced to the early-February lead surface.
%
% Original registered elevations are preserved.
%
% No new point-cloud registration or interpolation.
% No empirical correction of observed snow elevations.



%% 1. Configuration




inventoryFile = fullfile(repoDir, ...
    'processed','inventory','TLS_inventory.mat');

diagnosticFile = fullfile(repoDir, ...
    'processed','diagnostics','TLS_diagnostics.mat');


outDir = fullfile(repoDir, ...
    'processed','freeboard_reference');




referenceSurvey = "mosaic_01_060220.RiSCAN";

selectedAreas = ["ROV","SNOW1"];






directories = {
    outDir
};

for k = 1:numel(directories)

    if ~isfolder(directories{k})
        mkdir(directories{k});
    end

end

load(inventoryFile,'Tsurvey');

load(diagnosticFile,'Tdiag');



totalTimer = tic;

fprintf('MOSAiC TLS waterline reference reconstruction\n');
fprintf('Clemens-Sewall et al. (2024), Table 2\n\n');

%% 2. Published reflector heights

% Transcribed from Table 2, page 6.
%
% PoleHeight_m:
%   Height above the approximate sea surface.
%
% TerrainRelativeHeight_m:
%   Height above local snow surface.

reflectorIDs = [
     1
     3
     5
     9
    10
    11
    12
    13
    14
    15
    16
    17
    18
    19
    20
    21
    23
    24
    28
    29
    30
    31
    32
    33
    34
    35
    36
];

poleHeight = [
    2.10
    2.03
    2.01
    1.72
    1.71
    1.81
    1.79
    2.89
    2.06
    2.47
    1.96
    1.96
    1.93
    2.06
    1.90
    1.73
    1.99
    1.85
    1.80
    1.77
    1.63
    2.36
    1.98
    2.86
    2.84
    2.09
    2.30
];

terrainHeight = [
    1.38
    0.99
    1.10
    1.05
    1.13
    1.51
    1.26
    1.67
    1.60
    1.73
    1.57
    1.54
    1.16
    1.56
    1.44
    1.38
    1.46
    1.55
    1.24
    1.30
    1.21
    1.48
    1.53
    1.49
    1.44
    1.53
    1.47
];

reflectorNames = compose("r%02d",reflectorIDs);

Tpublished = table( ...
    reflectorNames, ...
    poleHeight, ...
    terrainHeight, ...
    poleHeight-terrainHeight, ...
    'VariableNames',{ ...
        'Reflector', ...
        'PoleHeight_m', ...
        'TerrainRelativeHeight_m', ...
        'PublishedTerrainFreeboard_m'});

writetable(Tpublished,fullfile(outDir, ...
    'ClemensSewall2024_Table2.csv'));

%% 3. Reconstruct the original project reference

mask = ...
    upper(string(Tsurvey.Area))=="ROV" & ...
    string(Tsurvey.SurveyName)==referenceSurvey;

assert(nnz(mask)==1, ...
    'Reference survey not uniquely identified.');

referencePath = fullfile(dataDir, ...
    char(Tsurvey.SurveyPath(mask)));

Ttie = readTiepoints_local( ...
    fullfile(referencePath,'tiepoints.csv'));

[matched,idx] = ismember( ...
    Ttie.Reflector,Tpublished.Reflector);

Tref = Ttie(matched,:);

idx = idx(matched);

assert(height(Tref)>=3, ...
    'Insufficient published reflector matches.');

Tref.PoleHeight_m = ...
    Tpublished.PoleHeight_m(idx);

Tref.TerrainRelativeHeight_m = ...
    Tpublished.TerrainRelativeHeight_m(idx);

Tref.PublishedTerrainFreeboard_m = ...
    Tpublished.PublishedTerrainFreeboard_m(idx);

% David's Figure 2 reference in the original
% 6 February Project coordinate frame.

Tref.ReferenceZ_m = ...
    Tref.Z_m-Tref.PoleHeight_m;

zReference = mean(Tref.ReferenceZ_m);

Tref.Residual_mm = ...
    1000*(Tref.ReferenceZ_m-zReference);

referenceSD_m = std(Tref.ReferenceZ_m);

referenceRMSE_m = sqrt(mean( ...
    (Tref.ReferenceZ_m-zReference).^2));

referenceRange_m = ...
    max(Tref.ReferenceZ_m)- ...
    min(Tref.ReferenceZ_m);

fprintf('ORIGINAL PROJECT REFERENCE\n\n');

fprintf('Matched reflectors: %d\n',height(Tref));

fprintf('Mean reference elevation: %.6f m\n', ...
    zReference);

fprintf('Median reference elevation: %.6f m\n', ...
    median(Tref.ReferenceZ_m));

fprintf('Reflector reference SD: %.3f mm\n', ...
    1000*referenceSD_m);

fprintf('Reference residual RMSE: %.3f mm\n', ...
    1000*referenceRMSE_m);

fprintf('Full reference range: %.3f mm\n', ...
    1000*referenceRange_m);

disp(Tref);

% Reproduction check for the supplied archive.
assert(abs(zReference-(-4.294411765))<0.002, ...
    'Published reference reproduction differs.');

writetable(Tref,fullfile(outDir, ...
    'TLS_original_reference_reflectors.csv'));

%% 4. Original reference plane

% Plane equation in original Project coordinates:
%
%   n' * p + d = 0
%
%   z - zReference = 0
%
% Under homogeneous transformation:
%
%   p_aligned = T * p_project
%
% the transformed plane is:
%
%   plane_aligned = inv(T)' * plane_project

planeOriginal = [0;0;1;-zReference];

scanRows = struct([]);
areaRows = struct([]);
reflectorRows = struct([]);

referencePlanes = struct();

%% 5. Transfer reference into both aligned frames

for a = 1:numel(selectedAreas)

    area = selectedAreas(a);

    fprintf('\n========================================\n');
    fprintf('%s reference transformation\n',char(area));
    fprintf('========================================\n');

    mask = ...
        upper(string(Tsurvey.Area))==area & ...
        string(Tsurvey.SurveyName)==referenceSurvey;

    assert(nnz(mask)==1, ...
        'Reference survey not uniquely identified.');

    projectPath = fullfile(dataDir, ...
        char(Tsurvey.SurveyPath(mask)));

    TtieArea = readTiepoints_local( ...
        fullfile(projectPath,'tiepoints.csv'));

% Identify published reflectors independently
% in each archived project reference frame.

[found,loc] = ismember( ...
    TtieArea.Reflector,Tpublished.Reflector);

TrefArea = TtieArea(found,:);
loc = loc(found);

assert(height(TrefArea)>=3, ...
    'Insufficient published reflector matches.');

TrefArea.PoleHeight_m = ...
    Tpublished.PoleHeight_m(loc);

TrefArea.ReferenceZ_m = ...
    TrefArea.Z_m-TrefArea.PoleHeight_m;

xyzOriginal = [
    TrefArea.X_m, ...
    TrefArea.Y_m, ...
    TrefArea.Z_m
];

fprintf('Matched reflectors: %d\n',height(TrefArea));

disp(TrefArea);

fprintf('Reference mean: %.6f m\n', ...
    mean(TrefArea.ReferenceZ_m));

fprintf('Reference SD: %.3f cm\n', ...
    100*std(TrefArea.ReferenceZ_m));

    mask = ...
        upper(string(Tdiag.Area))==area & ...
        string(Tdiag.SurveyName)==referenceSurvey & ...
        isfinite(Tdiag.ScannerX) & ...
        isfinite(Tdiag.ScannerY) & ...
        isfinite(Tdiag.ScannerZ);

    Td = Tdiag(mask,:);

    assert(~isempty(Td), ...
        'No registered reference scans.');

    nScans = height(Td);

    nReflectors = height(TrefArea);

    % Store each scan's estimate of the reference
    % plane and transformed reflector positions.

    planeCoefficients = nan(nScans,3);

    xyzAligned = nan(nReflectors,3,nScans);

    transforms = nan(4,4,nScans);

    P = [xyzOriginal,ones(nReflectors,1)].';

    for j = 1:nScans

        scanID = string(Td.ScanID(j));

        sopFile = fullfile(projectPath, ...
            char(scanID+".DAT"));

        assert(isfile(sopFile), ...
            'Missing SOP matrix: %s',sopFile);

        SOP = readmatrix(sopFile, ...
            'FileType','text');

        assert(isequal(size(SOP),[4 4]), ...
            'Invalid SOP matrix dimensions.');

        assert(all(isfinite(SOP(:))), ...
            'Invalid SOP matrix values.');

        assert(norm(SOP(4,:)-[0 0 0 1])<1e-8, ...
            'Invalid homogeneous SOP matrix.');

        %% 5.1 Reconstruct David's final transform

        % pydar.py:
        % SingleScan.read_transform
        % R = Rz @ Rx @ Ry

        u = deg2rad(Td.RotationX_deg(j));

        v = deg2rad(Td.RotationY_deg(j));

        w = deg2rad(Td.RotationZ_deg(j));

        Rx = [
            1  0       0
            0  cos(u) -sin(u)
            0  sin(u)  cos(u)
        ];

        Ry = [
             cos(v)  0  sin(v)
             0       1  0
            -sin(v)  0  cos(v)
        ];

        Rz = [
            cos(w) -sin(w)  0
            sin(w)  cos(w)  0
            0       0       1
        ];

        R = Rz*Rx*Ry;

        translation = [
            Td.ScannerX(j)
            Td.ScannerY(j)
            Td.ScannerZ(j)
        ];

        Tcurrent = [
            R translation
            0 0 0 1
        ];

        % Original Project -> final archived frame.

        Tproject = Tcurrent/SOP;

        transforms(:,:,j) = Tproject;

        %% 5.2 Transform reference plane

        plane = Tproject.'\planeOriginal;

        plane = plane/norm(plane(1:3));

        if plane(3)<0
            plane = -plane;
        end

        assert(abs(plane(3))>0.95, ...
            'Unexpected reference plane orientation.');

        % Convert to:
        %
        % z_waterline = a + b*x + c*y

        coefficients = [
            -plane(4)/plane(3)
            -plane(1)/plane(3)
            -plane(2)/plane(3)
        ];

        planeCoefficients(j,:) = ...
            coefficients.';

        %% 5.3 Transform reflector coordinates

        Q = Tproject*P;

        xyzAligned(:,:,j) = Q(1:3,:).';

        %% 5.4 Record scan-level results

        s = struct();

        s.Area = area;

        s.ScanID = scanID;

        s.ReferenceSurvey = referenceSurvey;

        s.Offset_m = coefficients(1);

        s.GradientX_m_per_m = coefficients(2);

        s.GradientY_m_per_m = coefficients(3);

        s.Gradient_cm_per100m = ...
            10000*hypot( ...
            coefficients(2),coefficients(3));

        s.Tilt_deg = atand(hypot( ...
            coefficients(2),coefficients(3)));

        s.ScannerX_m = Td.ScannerX(j);

        s.ScannerY_m = Td.ScannerY(j);

        s.ReferenceAtScanner_m = ...
            coefficients(1)+ ...
            coefficients(2)*Td.ScannerX(j)+ ...
            coefficients(3)*Td.ScannerY(j);

        scanRows = append_local(scanRows,s);

        fprintf(['%s | offset %.4f m | ', ...
            'gradient %.3f cm/100 m\n'], ...
            char(scanID), ...
            coefficients(1), ...
            s.Gradient_cm_per100m);

    end

    %% 6. Construct a common reference plane

    % Fine registration can introduce scan-specific
    % corrections, so the transformed planes need not
    % be identical.
    %
    % Use their equal-scan mean as a reproducible
    % common reference. This is our implementation
    % choice, not a documented step in David's paper.
    %
    % Quantify the spread separately.

    xyzMean = mean(xyzAligned,3);

    xCenter = mean(xyzMean(:,1));

    yCenter = mean(xyzMean(:,2));

    referenceAtCenter = ...
        planeCoefficients(:,1)+ ...
        planeCoefficients(:,2)*xCenter+ ...
        planeCoefficients(:,3)*yCenter;

    beta = mean(planeCoefficients,1);

    betaMedian = median(planeCoefficients,1);

    %% 6.1 Reference variation at reflector locations

    referenceValues = ...
        nan(nReflectors,nScans);

    for j = 1:nScans

        referenceValues(:,j) = ...
            planeCoefficients(j,1)+ ...
            planeCoefficients(j,2)*xyzMean(:,1)+ ...
            planeCoefficients(j,3)*xyzMean(:,2);

    end

    referenceSpread = std( ...
        referenceValues,0,2);

    meanReference = ...
        beta(1)+ ...
        beta(2)*xyzMean(:,1)+ ...
        beta(3)*xyzMean(:,2);

    reflectorHeight = ...
        xyzMean(:,3)-meanReference;

    for j = 1:nReflectors

        s = struct();

        s.Area = area;

        s.Reflector = TrefArea.Reflector(j);

        s.X_m = xyzMean(j,1);
        s.Y_m = xyzMean(j,2);
        s.Z_m = xyzMean(j,3);

        s.ReferenceZ_m = meanReference(j);

s.PublishedPoleHeight_m = ...
    TrefArea.PoleHeight_m(j);

        s.ReconstructedPoleHeight_m = ...
            reflectorHeight(j);

s.PoleHeightResidual_cm = ...
    100*(reflectorHeight(j)- ...
         TrefArea.PoleHeight_m(j));

        s.ReferenceSpread_cm = ...
            100*referenceSpread(j);

        s.ReflectorZSpread_cm = ...
            100*std(squeeze( ...
            xyzAligned(j,3,:)));

        reflectorRows = ...
            append_local(reflectorRows,s);

    end

    %% 6.2 Save area reference

    Ref = struct();

    Ref.Area = area;

    Ref.ReferenceSurvey = referenceSurvey;

    Ref.ReferenceDate = datetime(2020,2,6);

    Ref.OriginalReferenceZ_m = zReference;

    Ref.OriginalReferenceSD_m = referenceSD_m;

    Ref.Coefficients = beta;

    Ref.MedianCoefficients = betaMedian;

    Ref.ScanCoefficients = planeCoefficients;

    Ref.ScanIDs = string(Td.ScanID);

    Ref.Transforms = transforms;

    Ref.CenterX_m = xCenter;
    Ref.CenterY_m = yCenter;

    Ref.ReferenceAtCenter_m = ...
        beta(1)+beta(2)*xCenter+beta(3)*yCenter;

    Ref.ReferenceCenterSD_m = ...
        std(referenceAtCenter);

    Ref.ReferenceCenterRange_m = ...
        max(referenceAtCenter)- ...
        min(referenceAtCenter);

    Ref.MeanReflectorReferenceSpread_m = ...
        mean(referenceSpread);

    Ref.MaxReflectorReferenceSpread_m = ...
        max(referenceSpread);

Ref.ReflectorHeightRMSE_m = sqrt(mean( ...
    (reflectorHeight-TrefArea.PoleHeight_m).^2));

    Ref.NScans = nScans;

    Ref.Method = ...
        'Equal-scan mean of transformed February reference planes';

    Ref.DatumDescription = ...
        'Recently frozen lead surface from Figure 2';

    Ref.ContemporaneousWaterline = false;

    referencePlanes.(char(area)) = Ref;

    s = struct();

    s.Area = area;

    s.NScans = nScans;

    s.Offset_m = beta(1);

    s.GradientX_m_per_m = beta(2);

    s.GradientY_m_per_m = beta(3);

    s.Gradient_cm_per100m = ...
        10000*hypot(beta(2),beta(3));

    s.ReferenceAtCenter_m = ...
        Ref.ReferenceAtCenter_m;

    s.ReferenceCenterSD_cm = ...
        100*Ref.ReferenceCenterSD_m;

    s.ReferenceCenterRange_cm = ...
        100*Ref.ReferenceCenterRange_m;

    s.MeanReferenceSpread_cm = ...
        100*mean(referenceSpread);

    s.MaxReferenceSpread_cm = ...
        100*max(referenceSpread);

    s.ReflectorHeightRMSE_cm = ...
        100*Ref.ReflectorHeightRMSE_m;

    areaRows = append_local(areaRows,s);

    fprintf('\nCOMMON REFERENCE PLANE\n');

    fprintf('Reference at origin: %.6f m\n',beta(1));

    fprintf('X slope: %.8f m/m\n',beta(2));

    fprintf('Y slope: %.8f m/m\n',beta(3));

    fprintf('Reference at reflector center: %.4f m\n', ...
        Ref.ReferenceAtCenter_m);

    fprintf('Scan reference SD at center: %.3f cm\n', ...
        100*Ref.ReferenceCenterSD_m);

    fprintf('Mean reflector reference spread: %.3f cm\n', ...
        100*mean(referenceSpread));

    fprintf('Maximum reflector reference spread: %.3f cm\n', ...
        100*max(referenceSpread));

end

TscanReference = struct2table(scanRows);

TareaReference = struct2table(areaRows);

Treflectors = struct2table(reflectorRows);

fprintf('\nREFERENCE FRAME SUMMARY\n\n');

disp(TareaReference);

save(fullfile(outDir, ...
    'TLS_waterline_reference.mat'), ...
    'Tpublished','Tref', ...
    'TscanReference','TareaReference', ...
    'Treflectors','referencePlanes', ...
    'zReference','referenceSurvey', ...
    'referenceSD_m','planeOriginal');

writetable(TscanReference,fullfile(outDir, ...
    'TLS_scan_reference_planes.csv'));

writetable(TareaReference,fullfile(outDir, ...
    'TLS_area_reference_planes.csv'));

writetable(Treflectors,fullfile(outDir, ...
    'TLS_transformed_reference_reflectors.csv'));

%% 7. Check the independent Figure 2 ROV project

% Figure 2 also uses mosaic_rov_040220.RiSCAN.
%
% Test whether the published pole heights agree with
% the reference transferred from 6 February.
%
% This checks the coordinate-frame consistency, not
% independent absolute waterline accuracy.

checkSurvey = "mosaic_rov_040220.RiSCAN";

mask = ...
    upper(string(Tsurvey.Area))=="ROV" & ...
    string(Tsurvey.SurveyName)==checkSurvey;

Tcheck = table();

if nnz(mask)==1

    projectPath = fullfile(dataDir, ...
        char(Tsurvey.SurveyPath(mask)));

    Ttie = readTiepoints_local( ...
        fullfile(projectPath,'tiepoints.csv'));

    [found,loc] = ismember( ...
        Ttie.Reflector,Tpublished.Reflector);

    Ttie = Ttie(found,:);

    loc = loc(found);

    P = [ ...
        Ttie.X_m,Ttie.Y_m,Ttie.Z_m, ...
        ones(height(Ttie),1)].';

    mask = ...
        upper(string(Tdiag.Area))=="ROV" & ...
        string(Tdiag.SurveyName)==checkSurvey & ...
        isfinite(Tdiag.ScannerX) & ...
        isfinite(Tdiag.ScannerY) & ...
        isfinite(Tdiag.ScannerZ);

    Td = Tdiag(mask,:);

    if ~isempty(Td) && ~isempty(Ttie)

        Qall = nan(height(Ttie),3,height(Td));

        for j = 1:height(Td)

            SOP = readmatrix(fullfile( ...
                projectPath, ...
                char(string(Td.ScanID(j))+".DAT")), ...
                'FileType','text');

            Tcurrent = transform_local(Td(j,:));

            Q = (Tcurrent/SOP)*P;

            Qall(:,:,j) = Q(1:3,:).';

        end

        Q = mean(Qall,3);

        beta = referencePlanes.ROV.Coefficients;

        zWaterline = ...
            beta(1)+beta(2)*Q(:,1)+beta(3)*Q(:,2);

        reconstructedHeight = Q(:,3)-zWaterline;

        publishedHeight = Tpublished.PoleHeight_m(loc);

        residual = reconstructedHeight-publishedHeight;

        Tcheck = table( ...
            Ttie.Reflector, ...
            publishedHeight, ...
            reconstructedHeight, ...
            100*residual, ...
            'VariableNames',{ ...
                'Reflector','PublishedHeight_m', ...
                'ReconstructedHeight_m','Residual_cm'});

        fprintf('\nFIGURE 2 CHECK: 4 FEBRUARY ROV\n\n');

        disp(Tcheck);

        fprintf('Mean difference: %.3f cm\n', ...
            100*mean(residual));

        fprintf('RMSE: %.3f cm\n', ...
            100*sqrt(mean(residual.^2)));

        writetable(Tcheck,fullfile(outDir, ...
            'TLS_Figure2_ROV_reference_check.csv'));

    end

end

save(fullfile(outDir, ...
    'TLS_Figure2_reference_check.mat'),'Tcheck');



end

%% Local functions
function T = readTiepoints_local(filename)

    A = readtable(filename, ...
        'Delimiter',',', ...
        'VariableNamingRule','preserve', ...
        'TextType','string');

    T = table( ...
        strip(string(A.('Name'))), ...
        double(A.('X[m]')), ...
        double(A.('Y[m]')), ...
        double(A.('Z[m]')), ...
        'VariableNames',{ ...
            'Reflector','X_m','Y_m','Z_m'});

end

function T = transform_local(row)
% Reproduce SingleScan.read_transform in pydar.

    u = deg2rad(row.RotationX_deg);

    v = deg2rad(row.RotationY_deg);

    w = deg2rad(row.RotationZ_deg);

    Rx = [
        1  0       0
        0  cos(u) -sin(u)
        0  sin(u)  cos(u)
    ];

    Ry = [
         cos(v)  0  sin(v)
         0       1  0
        -sin(v)  0  cos(v)
    ];

    Rz = [
        cos(w) -sin(w)  0
        sin(w)  cos(w)  0
        0       0       1
    ];

    R = Rz*Rx*Ry;

    translation = [
        row.ScannerX
        row.ScannerY
        row.ScannerZ
    ];

    T = [
        R translation
        0 0 0 1
    ];

end

function rows = append_local(rows,s)

    if isempty(rows)

        rows = s;

    else

        rows(end+1) = s;

    end

end

function p = percentiles_local(v,q)

    v = sort(double(v(isfinite(v))));

    p = nan(size(q));

    if isempty(v)
        return
    end

    for k = 1:numel(q)

        idx = ceil(q(k)/100*numel(v));

        idx = max(1,min(numel(v),idx));

        p(k) = v(idx);

    end

end

