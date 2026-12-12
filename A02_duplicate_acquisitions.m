function A02_duplicate_acquisitions(repoDir,dataDir)

%% A02_duplicate_acquisitions.m
% Identify duplicated TLS acquisitions and alternative registrations
% in the original MOSAiC TLS archive.
%
% Exact point-cloud duplicates are identified using SHA-256 checksums.
% Acquisition timestamps, classification arrays and registration
% parameters are compared independently.
%
% For duplicated scans, calculate the relative rigid transformation
% between their registered coordinate systems:
%
%   pB = R_AB * pA + t_AB
%
% For duplicated survey projects, test whether the individual
% relative transformations can be represented by one common
% rigid transformation.
%
% No original files or existing elevation grids are modified.
%
% Requires A01 inventory and registration outputs.
% No additional MATLAB toolboxes are required.



%% 1. Configuration



inventoryFile = fullfile(repoDir, ...
    'processed','inventory','TLS_inventory.mat');

diagnosticsFile = fullfile(repoDir, ...
    'processed','diagnostics','TLS_diagnostics.mat');

outDir = fullfile(repoDir, ...
    'processed','duplicate_analysis');



% Maximum time difference for timestamp-based candidates [s].
timeTolerance = 2;

% Compare classification arrays for confirmed duplicates.
compareClassification = true;

% Binary reading block size for SHA-256 calculation.
hashBlockBytes = 16*1024*1024;

% Binary reading block size for classification comparison.
classBlockBytes = 4*1024*1024;

% Reuse previously calculated checksums when file metadata agree.
reuseChecksums = false;

% Figure settings.
fontName = 'Arial';
fontSize = 12;
exportDPI = 250;

%% 2. Load inventories

assert(isfile(inventoryFile),'Run A01_inventory first.');

assert(isfile(diagnosticsFile), ...
    'Run A01_inventory first.');

assert(isfolder(dataDir), ...
    'Original TLS data directory not found.');

load(inventoryFile,'Tscan','Tsurvey');
load(diagnosticsFile,'Tdiag');

if ~isfolder(outDir)
    mkdir(outDir);
end



% Sort to obtain consistent comparison directions.
Tscan = sortrows(Tscan, ...
    {'Area','SurveyName','ScanID'});

nScans = height(Tscan);

fprintf('MOSAiC TLS duplicate acquisition analysis\n');
fprintf('Archive scan entries: %d\n\n',nScans);

%% 3. Construct scan inventory

T = Tscan(:,{ ...
    'Area','SurveyName','ScanID','AcquisitionTime'});

T.PointsFile = strings(nScans,1);
T.ClassFile = strings(nScans,1);

T.PointsBytes = nan(nScans,1);
T.PointsModified = nan(nScans,1);

T.Nraw = nan(nScans,1);

T.PointsHash = strings(nScans,1);

T.HasRegistration = false(nScans,1);

T.ScannerX = nan(nScans,1);
T.ScannerY = nan(nScans,1);
T.ScannerZ = nan(nScans,1);

T.RotationX_deg = nan(nScans,1);
T.RotationY_deg = nan(nScans,1);
T.RotationZ_deg = nan(nScans,1);

for i = 1:nScans

    surveyMask = ...
        Tsurvey.Area == T.Area(i) & ...
        Tsurvey.SurveyName == T.SurveyName(i);

    if nnz(surveyMask) ~= 1
        error('Cannot uniquely identify survey %s.', ...
            char(T.SurveyName(i)));
    end

    surveyPath = fullfile(dataDir, ...
        char(Tsurvey.SurveyPath(surveyMask)));

    scanPath = fullfile(surveyPath, ...
        'npyfiles_archive',char(T.ScanID(i)));

    T.PointsFile(i) = string(fullfile( ...
        scanPath,'Points.npy'));

    T.ClassFile(i) = string(fullfile( ...
        scanPath,'Classification.npy'));

    if ~isfile(T.PointsFile(i))
        error('Missing point file: %s', ...
            char(T.PointsFile(i)));
    end

    info = dir(T.PointsFile(i));

    T.PointsBytes(i) = info.bytes;
    T.PointsModified(i) = info.datenum;

    % Read the number of points directly from the NPY header.
    % This also includes unregistered MET scans.
    H = readNPYHeader_local(T.PointsFile(i));

    if numel(H.shape) ~= 2 || H.shape(2) ~= 3
        error('Unexpected point-array dimensions.');
    end

    T.Nraw(i) = H.shape(1);

    %% Match A01 registration entry

    mask = ...
        Tdiag.Area == T.Area(i) & ...
        Tdiag.SurveyName == T.SurveyName(i) & ...
        Tdiag.ScanID == T.ScanID(i);

    if nnz(mask) == 1

        D = Tdiag(mask,:);

        if startsWith(D.Status,"OK")

            T.HasRegistration(i) = true;

            T.ScannerX(i) = D.ScannerX;
            T.ScannerY(i) = D.ScannerY;
            T.ScannerZ(i) = D.ScannerZ;

            T.RotationX_deg(i) = D.RotationX_deg;
            T.RotationY_deg(i) = D.RotationY_deg;
            T.RotationZ_deg(i) = D.RotationZ_deg;

            if T.Nraw(i) ~= D.Nraw
                error('Point count differs from A01.');
            end

        end

    end

end

fprintf('Scan inventory constructed.\n');
fprintf('Registered entries: %d\n', ...
    nnz(T.HasRegistration));

fprintf('Unregistered entries: %d\n\n', ...
    nnz(~T.HasRegistration));

%% 4. Identify potential duplicate point files

% Exact duplicate files must have identical byte lengths.
% Check all matching file-size groups, including same-area
% duplicates and scans acquired at different recorded times.
%
% Also calculate timestamp and raw-point-count similarities
% to identify possible non-identical versions of acquisitions.

[~,~,sizeGroup] = unique(T.PointsBytes);

groupCounts = accumarray(sizeGroup,1);

hashRequired = groupCounts(sizeGroup) > 1;

% Record pairs with similar acquisition timestamps,
% identical point counts or identical file sizes.

candidateRows = zeros(0,5);

for i = 1:nScans-1

    for j = i+1:nScans

        sameSize = ...
            T.PointsBytes(i) == T.PointsBytes(j);

        sameCount = ...
            T.Nraw(i) == T.Nraw(j);

        dt = NaN;

        if ~isnat(T.AcquisitionTime(i)) && ...
                ~isnat(T.AcquisitionTime(j))

            dt = abs(seconds( ...
                T.AcquisitionTime(j) - ...
                T.AcquisitionTime(i)));

        end

        sameTime = isfinite(dt) && ...
                   dt <= timeTolerance;

        if sameSize || sameCount || sameTime

            candidateRows(end+1,:) = [ ...
                i j dt sameSize sameCount];

        end

    end

end

fprintf('Potential duplicate pairs: %d\n', ...
    size(candidateRows,1));

fprintf('Files requiring checksums: %d\n', ...
    nnz(hashRequired));

fprintf('Data requiring checksum calculation: %.2f GB\n\n', ...
    sum(T.PointsBytes(hashRequired))/1e9);

%% 5. Calculate SHA-256 checksums

checksumFile = fullfile(outDir, ...
    'TLS_point_checksums.mat');

if reuseChecksums && isfile(checksumFile)

    S = load(checksumFile,'Tchecksum');

    old = S.Tchecksum;

    for i = find(hashRequired).'

        match = ...
            old.PointsFile == T.PointsFile(i) & ...
            old.PointsBytes == T.PointsBytes(i) & ...
            old.PointsModified == T.PointsModified(i);

        if nnz(match) == 1

            T.PointsHash(i) = ...
                old.PointsHash(match);

        end

    end

end

hashIndices = find(hashRequired);

fprintf('Calculating point-cloud checksums...\n');

for k = 1:numel(hashIndices)

    i = hashIndices(k);

    if strlength(T.PointsHash(i)) > 0

        fprintf('[%3d/%3d] Cached | %s | %s\n', ...
            k,numel(hashIndices), ...
            char(T.Area(i)),char(T.ScanID(i)));

        continue

    end

    timer = tic;

    T.PointsHash(i) = sha256_local( ...
        T.PointsFile(i),hashBlockBytes);

    fprintf('[%3d/%3d] %s | %s | %s | %.1f s\n', ...
        k,numel(hashIndices), ...
        char(T.Area(i)), ...
        char(T.SurveyName(i)), ...
        char(T.ScanID(i)),toc(timer));

    % Save checksum progress periodically.
    if mod(k,10) == 0

        Tchecksum = T(:,{ ...
            'PointsFile','PointsBytes', ...
            'PointsModified','PointsHash'});

        save(checksumFile,'Tchecksum');

    end

end

Tchecksum = T(:,{ ...
    'PointsFile','PointsBytes', ...
    'PointsModified','PointsHash'});

save(checksumFile,'Tchecksum');

%% 6. Identify confirmed duplicate groups

% Entries with identical complete Points.npy files receive
% the same acquisition group ID.
%
% Unmatched entries are provisionally treated as separate
% acquisitions. This is not proof of distinct physical
% acquisitions when their binary representations differ.

T.AcquisitionGroup = zeros(nScans,1);

nextGroup = 0;

for i = 1:nScans

    if T.AcquisitionGroup(i) > 0
        continue
    end

    nextGroup = nextGroup + 1;

    if strlength(T.PointsHash(i)) > 0

        match = T.PointsHash == T.PointsHash(i);

    else

        match = false(nScans,1);
        match(i) = true;

    end

    T.AcquisitionGroup(match) = nextGroup;

end

nGroups = nextGroup;

acquisitionCounts = accumarray( ...
    T.AcquisitionGroup,1,[nGroups 1]);

T.GroupSize = acquisitionCounts( ...
    T.AcquisitionGroup);

nDuplicateGroups = nnz(acquisitionCounts > 1);

nDuplicateEntries = nnz(T.GroupSize > 1);

nRedundantEntries = sum( ...
    acquisitionCounts-1);

fprintf('\nDUPLICATE ACQUISITION SUMMARY\n');
fprintf('Archive scan entries:       %d\n',nScans);
fprintf('Distinct binary groups:     %d\n',nGroups);
fprintf('Confirmed duplicate groups: %d\n',nDuplicateGroups);
fprintf('Entries in duplicate groups:%d\n',nDuplicateEntries);
fprintf('Redundant archive entries:  %d\n\n',nRedundantEntries);

%% 7. Construct candidate-pair table

nCandidates = size(candidateRows,1);

if nCandidates > 0

    ia = candidateRows(:,1);
    ib = candidateRows(:,2);

else

    ia = zeros(0,1);
    ib = zeros(0,1);

end

Tcandidates = table( ...
    ia,ib, ...
    T.Area(ia),T.Area(ib), ...
    T.SurveyName(ia),T.SurveyName(ib), ...
    T.ScanID(ia),T.ScanID(ib), ...
    candidateRows(:,3), ...
    logical(candidateRows(:,4)), ...
    logical(candidateRows(:,5)), ...
    'VariableNames',{ ...
        'IndexA','IndexB', ...
        'AreaA','AreaB', ...
        'SurveyA','SurveyB', ...
        'ScanA','ScanB', ...
        'TimeDifference_s', ...
        'SameFileSize','SamePointCount'});

Tcandidates.SameTimestamp = ...
    isfinite(Tcandidates.TimeDifference_s) & ...
    Tcandidates.TimeDifference_s <= timeTolerance;

Tcandidates.ExactPointDuplicate = ...
    T.AcquisitionGroup(ia) == ...
    T.AcquisitionGroup(ib);

% Timestamp matches without identical point files require
% additional inspection and are not automatically merged.

Tunresolved = Tcandidates( ...
    Tcandidates.SameTimestamp & ...
    ~Tcandidates.ExactPointDuplicate,:);

fprintf('Timestamp matches without exact point match: %d\n', ...
    height(Tunresolved));

%% 8. Compare confirmed duplicate pairs

Tduplicates = Tcandidates( ...
    Tcandidates.ExactPointDuplicate,:);

nPairs = height(Tduplicates);

Tduplicates.Nraw = ...
    T.Nraw(Tduplicates.IndexA);

Tduplicates.ClassificationCompared = ...
    false(nPairs,1);

Tduplicates.N_ClassificationDifferent = ...
    nan(nPairs,1);

Tduplicates.ClassificationDifferent_pct = ...
    nan(nPairs,1);

Tduplicates.Class0_A_pct = nan(nPairs,1);
Tduplicates.Class0_B_pct = nan(nPairs,1);

Tduplicates.N_Class0Both = nan(nPairs,1);
Tduplicates.N_Class0OnlyA = nan(nPairs,1);
Tduplicates.N_Class0OnlyB = nan(nPairs,1);

Tduplicates.BothRegistered = ...
    false(nPairs,1);

Tduplicates.ScannerDifference_m = ...
    nan(nPairs,1);

Tduplicates.ScannerHorizontalDifference_m = ...
    nan(nPairs,1);

Tduplicates.ScannerVerticalDifference_m = ...
    nan(nPairs,1);

Tduplicates.RelativeRotation_deg = ...
    nan(nPairs,1);

Tduplicates.RelativeTranslationX_m = ...
    nan(nPairs,1);

Tduplicates.RelativeTranslationY_m = ...
    nan(nPairs,1);

Tduplicates.RelativeTranslationZ_m = ...
    nan(nPairs,1);

% Retain complete relative matrices for subsequent analysis.
relativeTransforms = nan(4,4,nPairs);

% Save classification transitions for each duplicate pair.
classificationTransitions = cell(nPairs,1);

fprintf('\nComparing confirmed duplicate pairs...\n');

for k = 1:nPairs

    i = Tduplicates.IndexA(k);
    j = Tduplicates.IndexB(k);

    fprintf('[%2d/%2d] %s | %s <-> %s | %s\n', ...
        k,nPairs, ...
        char(T.Area(i)), ...
        char(T.ScanID(i)), ...
        char(T.Area(j)), ...
        char(T.ScanID(j)));

    %% 8.1 Classification comparison

    if compareClassification && ...
            isfile(T.ClassFile(i)) && ...
            isfile(T.ClassFile(j))

        [counts,nDifferent] = ...
            compareClassification_local( ...
                T.ClassFile(i), ...
                T.ClassFile(j), ...
                T.Nraw(i), ...
                classBlockBytes);

        classificationTransitions{k} = counts;

        n = T.Nraw(i);

        Tduplicates.ClassificationCompared(k) = true;

        Tduplicates.N_ClassificationDifferent(k) = ...
            nDifferent;

        Tduplicates.ClassificationDifferent_pct(k) = ...
            100*nDifferent/n;

        % Class 0 is stored in row/column index 1.
        Tduplicates.Class0_A_pct(k) = ...
            100*sum(counts(1,:))/n;

        Tduplicates.Class0_B_pct(k) = ...
            100*sum(counts(:,1))/n;

        Tduplicates.N_Class0Both(k) = counts(1,1);

        Tduplicates.N_Class0OnlyA(k) = ...
            sum(counts(1,2:end));

        Tduplicates.N_Class0OnlyB(k) = ...
            sum(counts(2:end,1));

    end

    %% 8.2 Registration comparison

    if T.HasRegistration(i) && ...
            T.HasRegistration(j)

        Tduplicates.BothRegistered(k) = true;

        A = transformFromTable_local(T,i);
        B = transformFromTable_local(T,j);

        % Relative mapping from registered frame A to frame B.
        %
        % pA = A * pScanner
        % pB = B * pScanner
        %
        % Therefore:
        % pB = B * inv(A) * pA

        TAB = B / A;

        relativeTransforms(:,:,k) = TAB;

        % Direct coordinate difference between scanner origins.
        %
        % This is not a physical displacement because the
        % coordinates may belong to different reference frames.

        dp = B(1:3,4) - A(1:3,4);

        Tduplicates.ScannerDifference_m(k) = ...
            norm(dp);

        Tduplicates.ScannerHorizontalDifference_m(k) = ...
            hypot(dp(1),dp(2));

        Tduplicates.ScannerVerticalDifference_m(k) = ...
            dp(3);

        Tduplicates.RelativeRotation_deg(k) = ...
            rotationAngle_local(TAB(1:3,1:3));

        Tduplicates.RelativeTranslationX_m(k) = ...
            TAB(1,4);

        Tduplicates.RelativeTranslationY_m(k) = ...
            TAB(2,4);

        Tduplicates.RelativeTranslationZ_m(k) = ...
            TAB(3,4);

    end

    fprintf('    Classification difference: %.4f %%\n', ...
        Tduplicates.ClassificationDifferent_pct(k));

    fprintf('    Relative rotation: %.4f degrees\n', ...
        Tduplicates.RelativeRotation_deg(k));

end

%% 9. Summarize duplicated survey projects

% A survey pair may share all scans or only a subset.
%
% A common transformation is estimated only for survey
% pairs with at least two registered duplicated scans.
%
% It is calculated from the relative scan transformations,
% not by re-registering the point clouds.
%
% The mean rotation is projected onto SO(3), and the
% translation is fitted to the paired scanner origins.

surveyKeyA = ...
    Tduplicates.AreaA + "|" + ...
    Tduplicates.SurveyA;

surveyKeyB = ...
    Tduplicates.AreaB + "|" + ...
    Tduplicates.SurveyB;

pairKey = surveyKeyA + " <-> " + surveyKeyB;

[uniquePairs,~,surveyGroup] = unique(pairKey);

nSurveyPairs = numel(uniquePairs);

surveyRows = struct([]);

commonTransforms = nan(4,4,nSurveyPairs);

Tduplicates.CommonScannerResidual_m = ...
    nan(nPairs,1);

Tduplicates.CommonHorizontalResidual_m = ...
    nan(nPairs,1);

Tduplicates.CommonVerticalResidual_m = ...
    nan(nPairs,1);

Tduplicates.CommonRotationResidual_deg = ...
    nan(nPairs,1);

fprintf('\nAnalyzing shared survey projects...\n');

for g = 1:nSurveyPairs

    rows = find(surveyGroup == g);

    first = rows(1);

    areaA = Tduplicates.AreaA(first);
    areaB = Tduplicates.AreaB(first);

    surveyA = Tduplicates.SurveyA(first);
    surveyB = Tduplicates.SurveyB(first);

    totalA = nnz( ...
        T.Area == areaA & ...
        T.SurveyName == surveyA);

    totalB = nnz( ...
        T.Area == areaB & ...
        T.SurveyName == surveyB);

    indicesA = unique( ...
        Tduplicates.IndexA(rows));

    indicesB = unique( ...
        Tduplicates.IndexB(rows));

    sharedA = numel(indicesA);
    sharedB = numel(indicesB);

    s = struct();

    s.AreaA = areaA;
    s.AreaB = areaB;

    s.SurveyA = surveyA;
    s.SurveyB = surveyB;

    s.N_ScansA = totalA;
    s.N_ScansB = totalB;

    s.N_SharedScansA = sharedA;
    s.N_SharedScansB = sharedB;

    s.N_DuplicatePairs = numel(rows);

    s.SharedFractionA_pct = ...
        100*sharedA/totalA;

    s.SharedFractionB_pct = ...
        100*sharedB/totalB;

    s.AllScansShared = ...
        sharedA == totalA && sharedB == totalB;

    s.ClassificationDifference_pct = NaN;

    classRows = rows( ...
        Tduplicates.ClassificationCompared(rows));

    if ~isempty(classRows)

        s.ClassificationDifference_pct = ...
            100*sum( ...
            Tduplicates.N_ClassificationDifferent(classRows)) ...
            /sum(Tduplicates.Nraw(classRows));

    end

    %% Initialize common transformation diagnostics

    s.N_RegisteredPairs = 0;

    s.CommonRotation_deg = NaN;

    s.CommonTranslationX_m = NaN;
    s.CommonTranslationY_m = NaN;
    s.CommonTranslationZ_m = NaN;

    s.ScannerResidualRMSE_cm = NaN;
    s.HorizontalResidualRMSE_cm = NaN;
    s.VerticalResidualRMSE_cm = NaN;

    s.MaxScannerResidual_cm = NaN;

    s.RotationResidualRMSE_deg = NaN;
    s.MaxRotationResidual_deg = NaN;

    s.MaxPotentialResidualAt50m_cm = NaN;
    s.MaxPotentialResidualAt100m_cm = NaN;

    valid = rows( ...
        Tduplicates.BothRegistered(rows));

    s.N_RegisteredPairs = numel(valid);

    if numel(valid) >= 2

        nValid = numel(valid);

        PA = zeros(nValid,3);
        PB = zeros(nValid,3);

        Rsum = zeros(3);

        for k = 1:nValid

            row = valid(k);

            i = Tduplicates.IndexA(row);
            j = Tduplicates.IndexB(row);

            PA(k,:) = [ ...
                T.ScannerX(i), ...
                T.ScannerY(i), ...
                T.ScannerZ(i)];

            PB(k,:) = [ ...
                T.ScannerX(j), ...
                T.ScannerY(j), ...
                T.ScannerZ(j)];

            Rsum = Rsum + ...
                relativeTransforms(1:3,1:3,row);

        end

        % Project mean rotation onto the set of valid
        % rotation matrices.
        [U,~,V] = svd(Rsum);

        correction = eye(3);
        correction(3,3) = det(U*V.');

        Rcommon = U*correction*V.';

        % Fit translation using paired scanner origins.
        tCommon = mean( ...
            PB - PA*Rcommon.',1).';

        C = eye(4);

        C(1:3,1:3) = Rcommon;
        C(1:3,4) = tCommon;

        commonTransforms(:,:,g) = C;

        %% Residual scanner coordinates

        predicted = PA*Rcommon.' + tCommon.';

        residual = PB - predicted;

        horizontalResidual = hypot( ...
            residual(:,1),residual(:,2));

        scannerResidual = sqrt( ...
            sum(residual.^2,2));

        rotationResidual = nan(nValid,1);

        for k = 1:nValid

            row = valid(k);

            Ractual = ...
                relativeTransforms(1:3,1:3,row);

            Rresidual = Ractual*Rcommon.';

            rotationResidual(k) = ...
                rotationAngle_local(Rresidual);

        end

        Tduplicates.CommonScannerResidual_m(valid) = ...
            scannerResidual;

        Tduplicates.CommonHorizontalResidual_m(valid) = ...
            horizontalResidual;

        Tduplicates.CommonVerticalResidual_m(valid) = ...
            residual(:,3);

        Tduplicates.CommonRotationResidual_deg(valid) = ...
            rotationResidual;

        %% Survey-level results

        s.CommonRotation_deg = ...
            rotationAngle_local(Rcommon);

        s.CommonTranslationX_m = tCommon(1);
        s.CommonTranslationY_m = tCommon(2);
        s.CommonTranslationZ_m = tCommon(3);

        s.ScannerResidualRMSE_cm = ...
            100*sqrt(mean(scannerResidual.^2));

        s.HorizontalResidualRMSE_cm = ...
            100*sqrt(mean(horizontalResidual.^2));

        s.VerticalResidualRMSE_cm = ...
            100*sqrt(mean(residual(:,3).^2));

        s.MaxScannerResidual_cm = ...
            100*max(scannerResidual);

        s.RotationResidualRMSE_deg = ...
            sqrt(mean(rotationResidual.^2));

        s.MaxRotationResidual_deg = ...
            max(rotationResidual);

        % Conservative upper bounds on the difference
        % between the common and scan-specific mappings
        % at the specified scanner ranges.
        %
        % Not measured elevation errors.
        %
        % Bound = scanner-origin residual +
        %         2*r*sin(rotation residual / 2).

        s.MaxPotentialResidualAt50m_cm = ...
            100*max(scannerResidual + ...
            2*50*sind(rotationResidual/2));

        s.MaxPotentialResidualAt100m_cm = ...
            100*max(scannerResidual + ...
            2*100*sind(rotationResidual/2));

    end

    if isempty(surveyRows)
        surveyRows = s;
    else
        surveyRows(end+1) = s;
    end

end

if isempty(surveyRows)

    TsharedSurveys = table();

else

    TsharedSurveys = struct2table(surveyRows);

end

%% 10. Identify distinct point-count totals

% Count each exact binary acquisition group only once.
% If arrays differ at binary level, entries remain separate.

firstEntry = false(nScans,1);

[~,idx] = unique(T.AcquisitionGroup,'first');

firstEntry(idx) = true;

nRawArchive = sum(T.Nraw);
nRawDistinct = sum(T.Nraw(firstEntry));

fprintf('\nPOINT-COUNT SUMMARY\n');
fprintf('All archive entries:     %.4f billion\n', ...
    nRawArchive/1e9);

fprintf('Distinct binary groups:  %.4f billion\n', ...
    nRawDistinct/1e9);

fprintf('Repeated observations:   %.4f billion\n', ...
    (nRawArchive-nRawDistinct)/1e9);

fprintf('Repeated fraction:       %.2f %%\n', ...
    100*(nRawArchive-nRawDistinct)/nRawArchive);

%% 11. Save output tables

writetable(T,fullfile(outDir, ...
    'TLS_acquisition_inventory.csv'));

writetable(Tcandidates,fullfile(outDir, ...
    'TLS_duplicate_candidates.csv'));

writetable(Tduplicates,fullfile(outDir, ...
    'TLS_confirmed_duplicate_pairs.csv'));

writetable(Tunresolved,fullfile(outDir, ...
    'TLS_unresolved_timestamp_matches.csv'));

if ~isempty(TsharedSurveys)

    writetable(TsharedSurveys,fullfile(outDir, ...
        'TLS_shared_survey_projects.csv'));

end

% Save every entry belonging to a duplicated acquisition.
TduplicateEntries = T(T.GroupSize > 1,:);

writetable(TduplicateEntries,fullfile(outDir, ...
    'TLS_duplicate_scan_entries.csv'));

save(fullfile(outDir, ...
    'TLS_duplicate_analysis.mat'), ...
    'T','Tcandidates','Tduplicates', ...
    'Tunresolved','TsharedSurveys', ...
    'TduplicateEntries', ...
    'relativeTransforms','commonTransforms', ...
    'classificationTransitions', ...
    'uniquePairs','surveyGroup', ...
    'nGroups','nDuplicateGroups', ...
    'nRedundantEntries','nRawArchive', ...
    'nRawDistinct','timeTolerance');

%% 13. Final numerical report

fprintf('\n========================================\n');
fprintf('TLS DUPLICATE ANALYSIS SUMMARY\n');
fprintf('========================================\n');

fprintf('Archive scan entries:      %d\n',nScans);

fprintf('Distinct binary groups:    %d\n',nGroups);

fprintf('Confirmed duplicate pairs: %d\n',nPairs);

fprintf('Duplicate scan groups:     %d\n', ...
    nDuplicateGroups);

fprintf('Redundant entries:         %d\n', ...
    nRedundantEntries);

fprintf('Shared survey projects:    %d\n', ...
    nSurveyPairs);

fprintf('Unresolved time matches:   %d\n', ...
    height(Tunresolved));

if ~isempty(TsharedSurveys)

    fprintf('\nSHARED SURVEY PROJECTS\n\n');

    disp(TsharedSurveys(:,{ ...
        'AreaA','AreaB', ...
        'SurveyA','SurveyB', ...
        'N_ScansA','N_ScansB', ...
        'N_SharedScansA','N_SharedScansB', ...
        'AllScansShared', ...
        'ClassificationDifference_pct'}));

    fprintf('\nCOMMON REFERENCE-FRAME TRANSFORMATIONS\n\n');

    disp(TsharedSurveys(:,{ ...
        'AreaA','AreaB','SurveyA', ...
        'N_RegisteredPairs', ...
        'CommonRotation_deg', ...
        'CommonTranslationX_m', ...
        'CommonTranslationY_m', ...
        'CommonTranslationZ_m', ...
        'HorizontalResidualRMSE_cm', ...
        'VerticalResidualRMSE_cm', ...
        'RotationResidualRMSE_deg', ...
        'MaxPotentialResidualAt100m_cm'}));

end

if ~isempty(Tunresolved)

    fprintf('\nUNRESOLVED TIMESTAMP MATCHES\n\n');

    disp(Tunresolved(:,{ ...
        'AreaA','AreaB', ...
        'SurveyA','SurveyB', ...
        'ScanA','ScanB', ...
        'TimeDifference_s', ...
        'SamePointCount'}));

end

fprintf('\nResults saved to:\n%s\n',outDir);



fprintf('\nDuplicate acquisition analysis completed.\n');


end

%% Local functions

function hash = sha256_local(filename,blockBytes)
% Calculate SHA-256 of a complete binary file.
% Java is included in standard desktop MATLAB installations.

    fid = fopen(filename,'rb');

    if fid < 0
        error('Cannot open file: %s',char(filename));
    end

    cleanup = onCleanup(@() fclose(fid));

    md = java.security.MessageDigest.getInstance( ...
        'SHA-256');

    info = dir(filename);
    remaining = info.bytes;
    while remaining>0
        n = min(blockBytes,remaining);
        [bytes,nRead] = fread(fid,n,'*uint8');
        assert(nRead==n,'Incomplete checksum read.');
        md.update(typecast(bytes(:),'int8'));
        remaining = remaining-nRead;
    end

    raw = typecast(int8(md.digest()),'uint8');

    hash = string(lower(reshape( ...
        dec2hex(raw,2).',1,[])));

end

function H = readNPYHeader_local(filename)
% Read numerical NPY metadata without loading array values.

    fid = fopen(filename,'rb','ieee-le');

    if fid < 0
        error('Cannot open NPY file: %s', ...
            char(filename));
    end

    cleanup = onCleanup(@() fclose(fid));

    magic = fread(fid,6,'*uint8').';

    if ~isequal(magic,uint8([147 78 85 77 80 89]))
        error('Invalid NPY signature.');
    end

    version = fread(fid,2,'uint8=>double');

    if numel(version) ~= 2
        error('Incomplete NPY version information.');
    end

    switch version(1)

        case 1
            headerLength = fread(fid,1,'uint16');

        case {2,3}
            headerLength = fread(fid,1,'uint32');

        otherwise
            error('Unsupported NPY version.');

    end

    bytes = fread(fid,headerLength,'*uint8');

    if numel(bytes) ~= headerLength
        error('Incomplete NPY header.');
    end

    header = char(bytes.');

    shapeToken = regexp(header, ...
        '''shape''\s*:\s*\(([^)]*)\)', ...
        'tokens','once');

    descriptor = regexp(header, ...
        '''descr''\s*:\s*''([^'']+)''', ...
        'tokens','once');

    orderToken = regexp(header, ...
        '''fortran_order''\s*:\s*(True|False)', ...
        'tokens','once');

    if isempty(shapeToken) || isempty(descriptor) || ...
            isempty(orderToken)

        error('Cannot parse NPY header.');

    end

    H.shape = sscanf( ...
        strrep(shapeToken{1},',',' '),'%f').';

    H.descr = descriptor{1};

    H.fortranOrder = ...
        strcmp(orderToken{1},'True');

    H.dataOffset = ftell(fid);

end

function [counts,nDifferent] = ...
    compareClassification_local(fileA,fileB,n,blockSize)
% Compare point-by-point classification values.
%
% Rows correspond to classification in file A.
% Columns correspond to classification in file B.
%
% Only used after exact point-file duplication is verified.

    HA = readNPYHeader_local(fileA);
    HB = readNPYHeader_local(fileB);

    if ~strcmp(HA.descr,'|u1') || ...
            ~strcmp(HB.descr,'|u1')

        error('Unexpected classification data type.');

    end

    if prod(HA.shape) ~= n || ...
            prod(HB.shape) ~= n

        error('Classification point counts differ.');

    end

    infoA = dir(fileA);
    infoB = dir(fileB);

    if infoA.bytes ~= HA.dataOffset+n || ...
            infoB.bytes ~= HB.dataOffset+n

        error('Classification file size mismatch.');

    end

    fa = fopen(fileA,'rb');

    if fa < 0
        error('Cannot open classification file A.');
    end

    cleanupA = onCleanup(@() fclose(fa));

    fb = fopen(fileB,'rb');

    if fb < 0
        error('Cannot open classification file B.');
    end

    cleanupB = onCleanup(@() fclose(fb));

    fseek(fa,HA.dataOffset,'bof');
    fseek(fb,HB.dataOffset,'bof');

    counts = zeros(256,256);

    nDifferent = 0;

    for first = 1:blockSize:n

        number = min(blockSize,n-first+1);

        a = fread(fa,number,'*uint8');
        b = fread(fb,number,'*uint8');

        if numel(a) ~= number || ...
                numel(b) ~= number

            error('Incomplete classification arrays.');

        end

        nDifferent = nDifferent + nnz(a ~= b);

        idx = double(a)+1+256*double(b);

        blockCounts = accumarray( ...
            idx,1,[256*256 1]);

        counts = counts + ...
            reshape(blockCounts,256,256);

    end

    if sum(counts(:)) ~= n
        error('Classification count conservation failed.');
    end

end

function M = transformFromTable_local(T,i)
% Reconstruct the archived PyDAR transformation.
%
% Rotation convention follows SingleScan.read_transform():
% R = Rz * Rx * Ry.
%
% Transformation is applied once to scanner-local points.

    u = deg2rad(T.RotationX_deg(i));
    v = deg2rad(T.RotationY_deg(i));
    w = deg2rad(T.RotationZ_deg(i));

    Rx = [1 0 0; ...
          0 cos(u) -sin(u); ...
          0 sin(u) cos(u)];

    Ry = [cos(v) 0 sin(v); ...
          0 1 0; ...
          -sin(v) 0 cos(v)];

    Rz = [cos(w) -sin(w) 0; ...
          sin(w) cos(w) 0; ...
          0 0 1];

    M = eye(4);

    M(1:3,1:3) = Rz*Rx*Ry;

    M(1:3,4) = [ ...
        T.ScannerX(i); ...
        T.ScannerY(i); ...
        T.ScannerZ(i)];

end

function angle = rotationAngle_local(R)
% Calculate the principal angle of a rotation matrix.

    value = (trace(R)-1)/2;

    % Protect against numerical roundoff.
    value = max(-1,min(1,value));

    angle = acosd(value);

end

function formatAxis_local(ax,fontName,fontSize)

    set(ax, ...
        'FontName',fontName, ...
        'FontSize',fontSize, ...
        'Box','on', ...
        'TickDir','out', ...
        'LineWidth',0.8);

    grid(ax,'off');

end
