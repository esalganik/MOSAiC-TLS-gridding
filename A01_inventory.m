function A01_inventory(repoDir,dataDir)

%% A01_inventory.m
% Inventory the complete MOSAiC terrestrial laser scanning (TLS) archive.
%
% The script identifies survey directories, extracts acquisition dates
% from LAS filenames, inventories LAS and NPY files, and checks the
% availability of scanner metadata and transformation files.
%
% Original data are not modified.
% No point clouds are loaded.
% No additional MATLAB toolboxes are required.



%% 1. Configuration



outDir = fullfile(repoDir, 'processed', 'inventory');

if ~isfolder(dataDir)
    error('Data directory not found: %s', dataDir);
end

if ~isfolder(outDir)
    mkdir(outDir);
end

%% 2. Discover survey directories

surveyDirs = dir(fullfile(dataDir, '**', '*.RiSCAN'));
surveyDirs = surveyDirs([surveyDirs.isdir]);

if isempty(surveyDirs)
    error('No RiSCAN survey directories found.');
end

nSurveys = numel(surveyDirs);

fprintf('MOSAiC TLS dataset inventory\n');
fprintf('Data directory: %s\n', dataDir);
fprintf('Survey directories found: %d\n\n', nSurveys);

surveyRows = struct([]);
scanRows = struct([]);

iScan = 0;

%% 3. Inventory individual surveys

for i = 1:nSurveys

    surveyName = string(surveyDirs(i).name);

    surveyPath = fullfile( ...
        surveyDirs(i).folder, surveyDirs(i).name);

    relativePath = string(erase( ...
        surveyPath, [dataDir filesep]));

    pathParts = split(relativePath, filesep);
    area = upper(pathParts(1));

    fprintf('[%3d/%3d] %-8s %s\n', ...
        i, nSurveys, char(area), char(surveyName));

    % Inventory files without loading their contents.
    allFiles = dir(fullfile(surveyPath, '**', '*'));
    allFiles = allFiles(~[allFiles.isdir]);

    lasFiles = dir(fullfile( ...
        surveyPath, 'lasfiles', '*.las'));

    datFiles = dir(fullfile( ...
        surveyPath, 'ScanPos*.DAT'));

    npyDirs = dir(fullfile( ...
        surveyPath, 'npyfiles_archive', 'ScanPos*'));
    npyDirs = npyDirs([npyDirs.isdir]);

    transformDirs = dir(fullfile( ...
        surveyPath, 'transforms', 'ScanPos*'));
    transformDirs = transformDirs([transformDirs.isdir]);

    npyFiles = dir(fullfile( ...
        surveyPath, 'npyfiles_archive', '**', '*'));
    npyFiles = npyFiles(~[npyFiles.isdir]);

    transformFiles = dir(fullfile( ...
        surveyPath, 'transforms', '**', '*'));
    transformFiles = transformFiles(~[transformFiles.isdir]);

    % Extract unique scan identifiers.
    lasIDs = extractScanIDs({lasFiles.name});
    datIDs = extractScanIDs({datFiles.name});
    npyIDs = extractScanIDs({npyDirs.name});
    transformIDs = extractScanIDs({transformDirs.name});

    scanIDs = unique([lasIDs; datIDs; ...
                      npyIDs; transformIDs]);

    %% 4. Extract acquisition dates from LAS filenames

    acquisitionTimes = NaT(numel(lasFiles), 1);

    for j = 1:numel(lasFiles)
        acquisitionTimes(j) = ...
            extractScanTime(lasFiles(j).name);
    end

    validTimes = acquisitionTimes(~isnat(acquisitionTimes));

    if isempty(validTimes)
        surveyStart = NaT;
        surveyEnd = NaT;
        surveyDate = NaT;
    else
        surveyStart = min(validTimes);
        surveyEnd = max(validTimes);
        surveyDate = dateshift(surveyStart, 'start', 'day');
    end

    %% 5. Inventory individual scan positions

    nMissingLAS = 0;
    nMissingDAT = 0;
    nMissingNPY = 0;
    nMissingTransform = 0;
    nDuplicateLAS = 0;

    requiredNPY = [
        "Amplitude.npy"
        "Classification.npy"
        "NumberOfReturns.npy"
        "PointId.npy"
        "Points.npy"
        "Reflectance.npy"
        "ReturnIndex.npy"
    ];

    for j = 1:numel(scanIDs)

        id = scanIDs(j);

        % Match LAS files by exact scan identifier.
        lasMask = false(numel(lasFiles), 1);

        for k = 1:numel(lasFiles)
            thisID = extractScanIDs(lasFiles(k).name);

            if ~isempty(thisID)
                lasMask(k) = thisID(1) == id;
            end
        end

        scanLAS = lasFiles(lasMask);

        nLAS = numel(scanLAS);

        hasLAS = nLAS > 0 && all([scanLAS.bytes] > 0);

        % Scanner metadata.
        datPath = fullfile(surveyPath, ...
            [char(id) '.DAT']);

        hasDAT = isNonemptyFile(datPath);

        % NPY archive.
        npyPath = fullfile(surveyPath, ...
            'npyfiles_archive', char(id));

        npyPresent = false(numel(requiredNPY), 1);

        for k = 1:numel(requiredNPY)
            npyPresent(k) = isNonemptyFile( ...
                fullfile(npyPath, char(requiredNPY(k))));
        end

        hasNPY = all(npyPresent);

        missingNPY = strjoin( ...
            requiredNPY(~npyPresent), '; ');

        hasHistory = isNonemptyFile(fullfile( ...
            npyPath, 'raw_history_dict.txt'));

        % Transformation files.
        transformPath = fullfile(surveyPath, ...
            'transforms', char(id));

        hasTransformNPY = isNonemptyFile(fullfile( ...
            transformPath, 'current_transform.npy'));

        hasTransformTXT = isNonemptyFile(fullfile( ...
            transformPath, 'current_transform.txt'));

        % Scan acquisition time.
        scanTimes = acquisitionTimes(lasMask);
        scanTimes = scanTimes(~isnat(scanTimes));

        if isempty(scanTimes)
            scanTime = NaT;
        else
            scanTime = min(scanTimes);
        end

        % Collect potential structural problems.
        issues = strings(0, 1);

        if ~hasLAS
            issues(end+1) = "Missing or empty LAS";
            nMissingLAS = nMissingLAS + 1;
        end

        if nLAS > 1
            issues(end+1) = "Multiple LAS files";
            nDuplicateLAS = nDuplicateLAS + 1;
        end

        if ~hasDAT
            issues(end+1) = "Missing or empty DAT";
            nMissingDAT = nMissingDAT + 1;
        end

        if ~hasNPY
            issues(end+1) = "Incomplete NPY archive";
            nMissingNPY = nMissingNPY + 1;
        end

        if ~hasHistory
            issues(end+1) = "Missing processing history";
        end

        if ~hasTransformNPY || ~hasTransformTXT
            issues(end+1) = "Incomplete transforms";
            nMissingTransform = nMissingTransform + 1;
        end

        if isnat(scanTime)
            issues(end+1) = "Unknown acquisition time";
        end

        if isempty(issues)
            status = "OK";
        else
            status = strjoin(issues, '; ');
        end

        % Save scan-level inventory.
        iScan = iScan + 1;

        scanRows(iScan).Area = area;
        scanRows(iScan).SurveyName = surveyName;
        scanRows(iScan).ScanID = id;
        scanRows(iScan).AcquisitionTime = scanTime;
        scanRows(iScan).N_LAS = nLAS;

        scanRows(iScan).LAS_Size_MB = ...
            sum([scanLAS.bytes]) / 1e6;

        scanRows(iScan).HasLAS = hasLAS;
        scanRows(iScan).HasDAT = hasDAT;
        scanRows(iScan).HasNPY = hasNPY;
        scanRows(iScan).HasHistory = hasHistory;
        scanRows(iScan).HasTransformNPY = hasTransformNPY;
        scanRows(iScan).HasTransformTXT = hasTransformTXT;
        scanRows(iScan).MissingNPY = missingNPY;
        scanRows(iScan).Status = status;

    end

    %% 6. Save survey-level inventory

    surveyRows(i).Area = area;
    surveyRows(i).SurveyName = surveyName;
    surveyRows(i).SurveyDate = surveyDate;
    surveyRows(i).StartTime = surveyStart;
    surveyRows(i).EndTime = surveyEnd;

    surveyRows(i).DurationHours = ...
        hours(surveyEnd - surveyStart);

    surveyRows(i).N_Scans = numel(scanIDs);
    surveyRows(i).N_LAS = numel(lasFiles);
    surveyRows(i).N_DAT = numel(datFiles);
    surveyRows(i).N_NPY = numel(npyDirs);
    surveyRows(i).N_Transforms = numel(transformDirs);

    surveyRows(i).LAS_Size_GB = ...
        sum([lasFiles.bytes]) / 1e9;

    surveyRows(i).NPY_Size_GB = ...
        sum([npyFiles.bytes]) / 1e9;

    surveyRows(i).Transform_Size_MB = ...
        sum([transformFiles.bytes]) / 1e6;

    surveyRows(i).Total_Size_GB = ...
        sum([allFiles.bytes]) / 1e9;

    surveyRows(i).N_Files = numel(allFiles);

    surveyRows(i).N_EmptyFiles = ...
        sum([allFiles.bytes] == 0);

    surveyRows(i).HasTiepoints = isNonemptyFile( ...
        fullfile(surveyPath, 'tiepoints.csv'));

    surveyRows(i).N_MissingLAS = nMissingLAS;
    surveyRows(i).N_MissingDAT = nMissingDAT;
    surveyRows(i).N_MissingNPY = nMissingNPY;
    surveyRows(i).N_MissingTransform = nMissingTransform;
    surveyRows(i).N_DuplicateLAS = nDuplicateLAS;

    surveyRows(i).SurveyPath = relativePath;

end

%% 7. Convert results to tables

Tsurvey = struct2table(surveyRows);

if isempty(scanRows)
    error('No scan positions were identified.');
end

Tscan = struct2table(scanRows);

Tsurvey = sortrows(Tsurvey, ...
    {'Area', 'SurveyDate', 'SurveyName'});

Tscan = sortrows(Tscan, ...
    {'Area', 'AcquisitionTime', 'SurveyName', 'ScanID'});

Tissues = Tscan(Tscan.Status ~= "OK", :);

%% 8. Generate area summary

areas = unique(Tsurvey.Area);
areaRows = struct([]);

for i = 1:numel(areas)

    mask = Tsurvey.Area == areas(i);
    S = Tsurvey(mask, :);

    dates = S.SurveyDate(~isnat(S.SurveyDate));

    areaRows(i).Area = areas(i);
    areaRows(i).N_Surveys = height(S);
    areaRows(i).N_SurveyDays = numel(unique(dates));
    areaRows(i).N_Scans = sum(S.N_Scans);
    areaRows(i).N_LAS = sum(S.N_LAS);
    areaRows(i).N_Files = sum(S.N_Files);

    if isempty(dates)
        areaRows(i).FirstSurvey = NaT;
        areaRows(i).LastSurvey = NaT;
    else
        areaRows(i).FirstSurvey = min(dates);
        areaRows(i).LastSurvey = max(dates);
    end

    areaRows(i).LAS_Size_GB = sum(S.LAS_Size_GB);
    areaRows(i).NPY_Size_GB = sum(S.NPY_Size_GB);
    areaRows(i).Total_Size_GB = sum(S.Total_Size_GB);

    areaRows(i).N_MissingLAS = sum(S.N_MissingLAS);
    areaRows(i).N_MissingDAT = sum(S.N_MissingDAT);
    areaRows(i).N_MissingNPY = sum(S.N_MissingNPY);
    areaRows(i).N_MissingTransform = ...
        sum(S.N_MissingTransform);

    areaRows(i).N_EmptyFiles = sum(S.N_EmptyFiles);

end

Tarea = struct2table(areaRows);

%% 9. Save results

writetable(Tsurvey, fullfile(outDir, ...
    'TLS_survey_inventory.csv'));

writetable(Tscan, fullfile(outDir, ...
    'TLS_scan_inventory.csv'));

writetable(Tarea, fullfile(outDir, ...
    'TLS_area_summary.csv'));

writetable(Tissues, fullfile(outDir, ...
    'TLS_inventory_issues.csv'));

save(fullfile(outDir, 'TLS_inventory.mat'), ...
    'Tsurvey', 'Tscan', 'Tarea', 'Tissues', 'dataDir');

%% 10. Display summary

fprintf('\n========================================\n');
fprintf('TLS DATASET SUMMARY\n');
fprintf('========================================\n\n');

disp(Tarea(:, { ...
    'Area', ...
    'N_Surveys', ...
    'N_SurveyDays', ...
    'N_Scans', ...
    'N_LAS', ...
    'LAS_Size_GB', ...
    'NPY_Size_GB', ...
    'Total_Size_GB'}));

allDates = Tsurvey.SurveyDate( ...
    ~isnat(Tsurvey.SurveyDate));

fprintf('Total survey areas:       %d\n', height(Tarea));
fprintf('Total survey directories: %d\n', height(Tsurvey));
fprintf('Unique survey days:       %d\n', ...
    numel(unique(allDates)));

fprintf('Total scan positions:     %d\n', height(Tscan));
fprintf('Total LAS files:          %d\n', sum(Tsurvey.N_LAS));
fprintf('Total files:              %d\n', sum(Tsurvey.N_Files));

fprintf('LAS volume:               %.2f GB\n', ...
    sum(Tsurvey.LAS_Size_GB));

fprintf('NPY volume:               %.2f GB\n', ...
    sum(Tsurvey.NPY_Size_GB));

fprintf('Total survey volume:      %.2f GB\n', ...
    sum(Tsurvey.Total_Size_GB));

fprintf('\nSTRUCTURAL CHECKS\n\n');

fprintf('Missing LAS:              %d\n', ...
    sum(Tsurvey.N_MissingLAS));

fprintf('Missing DAT:              %d\n', ...
    sum(Tsurvey.N_MissingDAT));

fprintf('Incomplete NPY archives:  %d\n', ...
    sum(Tsurvey.N_MissingNPY));

fprintf('Incomplete transforms:    %d\n', ...
    sum(Tsurvey.N_MissingTransform));

fprintf('Duplicate LAS positions:  %d\n', ...
    sum(Tsurvey.N_DuplicateLAS));

fprintf('Empty files:              %d\n', ...
    sum(Tsurvey.N_EmptyFiles));

fprintf('Scan positions flagged:   %d\n', height(Tissues));

fprintf('\nResults saved to:\n%s\n', outDir);
fprintf('\nInventory completed.\n');


%% Extract registration metadata without reading point coordinates.
Tdiag = Tscan(:,{'Area','SurveyName','ScanID','AcquisitionTime'});
n = height(Tdiag);
Tdiag.Nraw = nan(n,1);
Tdiag.ScannerX = nan(n,1); Tdiag.ScannerY = nan(n,1); Tdiag.ScannerZ = nan(n,1);
Tdiag.RotationX_deg = nan(n,1); Tdiag.RotationY_deg = nan(n,1); Tdiag.RotationZ_deg = nan(n,1);
Tdiag.Status = strings(n,1);
for i = 1:n
    mask = Tsurvey.Area==Tdiag.Area(i) & Tsurvey.SurveyName==Tdiag.SurveyName(i);
    assert(nnz(mask)==1,'Ambiguous survey path.');
    p = fullfile(dataDir,char(Tsurvey.SurveyPath(mask)));
    scan = char(Tdiag.ScanID(i));
    hp = readNPYHeader_local(fullfile(p,'npyfiles_archive',scan,'Points.npy'));
    hc = readNPYHeader_local(fullfile(p,'npyfiles_archive',scan,'Classification.npy'));
    assert(strcmp(hp.descr,'<f4') && ~hp.fortranOrder && numel(hp.shape)==2 && hp.shape(2)==3);
    assert(strcmp(hc.descr,'|u1') && prod(hc.shape)==hp.shape(1));
    assert(hp.fileBytes==hp.dataOffset+12*hp.shape(1),'Incomplete Points.npy.');
    assert(hc.fileBytes==hc.dataOffset+hp.shape(1),'Incomplete Classification.npy.');
    Tdiag.Nraw(i) = hp.shape(1);
    f = fullfile(p,'transforms',scan,'current_transform.npy');
    if ~isfile(f)
        assert(Tdiag.Area(i)=="MET",'Missing registration outside MET: %s',f);
        Tdiag.Status(i) = "SKIPPED: No registration";
        continue
    end
    t = readTransformNPY_local(f);
    Tdiag{i,{'ScannerX','ScannerY','ScannerZ'}} = t(1:3).';
    Tdiag{i,{'RotationX_deg','RotationY_deg','RotationZ_deg'}} = rad2deg(t(4:6)).';
    Tdiag.Status(i) = "OK";
end
assert(height(Tsurvey)==48 && n==306 && nnz(Tdiag.Status=="OK")==304, ...
    'Unexpected source archive inventory.');
p = fullfile(repoDir,'processed','diagnostics');
if ~isfolder(p), mkdir(p); end
save(fullfile(p,'TLS_diagnostics.mat'),'Tdiag');
writetable(Tdiag,fullfile(p,'TLS_scan_registration.csv'));
fprintf('Registration metadata extracted for 304 scans.\n');

end

%% Local functions

function ids = extractScanIDs(names)
% Extract unique scanner position identifiers.

    names = string(names);
    ids = strings(0, 1);

    for k = 1:numel(names)

        token = regexpi(char(names(k)), ...
            'ScanPos(\d+)', 'tokens', 'once');

        if ~isempty(token)
            ids(end+1, 1) = string(sprintf( ...
                'ScanPos%03d', str2double(token{1})));
        end

    end

    ids = unique(ids);

end

function t = extractScanTime(filename)
% Extract YYMMDD_HHMMSS acquisition time from a LAS filename.

    t = NaT;

    token = regexp(char(filename), ...
        '(\d{6})_(\d{6})(?=\.las$)', ...
        'tokens', 'once', 'ignorecase');

    if isempty(token)
        return
    end

    try
        t = datetime(['20' token{1} token{2}], ...
            'InputFormat', 'yyyyMMddHHmmss');
    catch
        t = NaT;
    end

end

function tf = isNonemptyFile(filename)
% Check whether a file exists and contains at least one byte.

    info = dir(filename);

    tf = ~isempty(info) && ...
         ~info(1).isdir && ...
         info(1).bytes > 0;

end

function H = readNPYHeader_local(filename)
% Read NPY header without loading array contents.
% Supports standard numerical and structured NumPy arrays.

    fid = fopen(filename, 'r', 'ieee-le');

    if fid < 0
        error('Cannot open NPY file: %s', filename);
    end

    cleanup = onCleanup(@() fclose(fid));

    magic = fread(fid, 6, 'uint8=>uint8').';

    if ~isequal(magic, uint8([147 78 85 77 80 89]))
        error('Invalid NPY signature: %s', filename);
    end

    version = fread(fid, 2, 'uint8=>double');

    if numel(version) ~= 2
        error('Incomplete NPY version information.');
    end

    switch version(1)

        case 1
            headerLength = fread(fid, 1, 'uint16');

        case {2, 3}
            headerLength = fread(fid, 1, 'uint32');

        otherwise
            error('Unsupported NPY version.');

    end

    if isempty(headerLength)
        error('Missing NPY header length.');
    end

    headerBytes = fread(fid, ...
        headerLength, 'uint8=>uint8');

    if numel(headerBytes) ~= headerLength
        error('Incomplete NPY header.');
    end

    H.header = char(headerBytes.');

    H.version = version;
    H.dataOffset = ftell(fid);

    shapeToken = regexp(H.header, ...
        '''shape''\s*:\s*\(([^)]*)\)', ...
        'tokens', 'once');

    orderToken = regexp(H.header, ...
        '''fortran_order''\s*:\s*(True|False)', ...
        'tokens', 'once');

    if isempty(shapeToken) || isempty(orderToken)
        error('Cannot parse NPY array dimensions.');
    end

    shape = sscanf( ...
        strrep(shapeToken{1}, ',', ' '), '%f').';

    if isempty(shape)
        shape = 1;
    end

    if any(shape < 0) || any(shape ~= floor(shape))
        error('Invalid NPY array dimensions.');
    end

    H.shape = shape;

    H.fortranOrder = ...
        strcmp(orderToken{1}, 'True');

    % Standard arrays have a single quoted descriptor.
    % Structured arrays have a list of named field descriptors.

    descriptor = regexp(H.header, ...
        '''descr''\s*:\s*''([^'']+)''', ...
        'tokens', 'once');

    if isempty(descriptor)

        H.descr = '';
        H.isStructured = true;

    else

        H.descr = descriptor{1};
        H.isStructured = false;

    end

    info = dir(filename);

    H.fileBytes = info.bytes;

end


function t = readTransformNPY_local(filename)
% Read PyDAR structured NPY registration transformations.
%
% Actual archive header:
% descr = [('x0','<f8'), ('y0','<f8'), ('z0','<f8'),
%          ('u0','<f8'), ('v0','<f8'), ('w0','<f8')]
% shape = (1,)
%
% Each field is a little-endian float64.
% The six numerical values occupy 48 bytes.

    H = readNPYHeader_local(filename);

    if ~H.isStructured
        error('Expected structured PyDAR transformation.');
    end

    if prod(H.shape) ~= 1
        error('Unexpected number of transformation records.');
    end

    fields = regexp(H.header, ...
        '\(''([^'']+)'',\s*''([^'']+)''\)', ...
        'tokens');

    expectedNames = {'x0','y0','z0','u0','v0','w0'};

    if numel(fields) ~= 6
        error('Unexpected transformation field count.');
    end

    for k = 1:6

        if ~strcmp(fields{k}{1}, expectedNames{k})
            error('Unexpected transformation field order.');
        end

        if ~strcmp(fields{k}{2}, '<f8')
            error('Unexpected transformation field type.');
        end

    end

    expectedBytes = H.dataOffset + 6*8;

    if H.fileBytes ~= expectedBytes
        error('Transformation file size mismatch.');
    end

    fid = fopen(filename, 'r', 'ieee-le');

    if fid < 0
        error('Cannot open transformation file.');
    end

    cleanup = onCleanup(@() fclose(fid));

    if fseek(fid, H.dataOffset, 'bof') ~= 0
        error('Cannot locate transformation values.');
    end

    t = fread(fid, 6, 'double=>double');

    if numel(t) ~= 6 || any(~isfinite(t))
        error('Incomplete or invalid transformation.');
    end

end
