function A03_grid_elevations(repoDir,dataDir)
% Single-pass 0.5 m rasterization of registered MOSAiC TLS points.
% Grid geometry: original A03 lattice and occupied bounding box.
% Numerical estimator: original A13 chunk and scan accumulation order.
% No interpolation, re-registration or vertical correction.
load(fullfile(repoDir,'processed','inventory','TLS_inventory.mat'),'Tsurvey');
load(fullfile(repoDir,'processed','diagnostics','TLS_diagnostics.mat'),'Tdiag');
T = Tsurvey(ismember(Tsurvey.Area,["ROV","SNOW1","RS"]),:);
T = sortrows(T,{'Area','SurveyDate'});
assert(height(T)==47,'Expected 47 registered projects.');
outDir = fullfile(repoDir,'processed','final_grids_0p5m');
if ~isfolder(outDir), mkdir(outDir); end
dx = 0.5; dy = dx; maxRange = 200; validClasses = uint8(0);
chunkSize = 2000000; maxGridCells = 20000000;
rows = struct([]);
for k = 1:height(T)
    timer = tic;
    area = T.Area(k); surveyName = T.SurveyName(k); surveyDate = T.SurveyDate(k);
    fprintf('[%d/%d] %s | %s\n',k,height(T),char(area),char(surveyName));
    Td = Tdiag(Tdiag.Area==area & Tdiag.SurveyName==surveyName & Tdiag.Status=="OK",:);
    % Keep original inventory row order: A13 did not sort individual scans.
    assert(height(Td)==T.N_Scans(k));
    xyz = [Td.ScannerX,Td.ScannerY,Td.ScannerZ];
    ixMin = floor((min(xyz(:,1))-maxRange)/dx)-1;
    ixMax = ceil((max(xyz(:,1))+maxRange)/dx)+1;
    iyMin = floor((min(xyz(:,2))-maxRange)/dy)-1;
    iyMax = ceil((max(xyz(:,2))+maxRange)/dy)+1;
    x = (ixMin:ixMax)*dx; y = ((iyMin:iyMax)*dy).';
    nx = numel(x); ny = numel(y); nGrid = nx*ny;
    assert(nGrid<=maxGridCells,'Unexpected grid size.');
    Npoint = zeros(nGrid,1,'uint32'); Nscan = zeros(nGrid,1,'uint16');
    sumScanZ = zeros(nGrid,1); sumScanZ2 = zeros(nGrid,1);
    totalRaw = 0; totalAccepted = 0;
    projectPath = fullfile(dataDir,char(T.SurveyPath(k)));
    for j = 1:height(Td)
        scanDir = fullfile(projectPath,'npyfiles_archive',char(Td.ScanID(j)));
        [fp,Hp] = openNPY_local(fullfile(scanDir,'Points.npy'));
        closePoints = onCleanup(@() fclose(fp));
        [fc,Hc] = openNPY_local(fullfile(scanDir,'Classification.npy'));
        closeClasses = onCleanup(@() fclose(fc));
        assert(strcmp(Hp.Descr,'<f4') && ~Hp.FortranOrder && numel(Hp.Shape)==2 && Hp.Shape(2)==3);
        assert(strcmp(Hc.Descr,'|u1') && prod(Hc.Shape)==Hp.Shape(1));
        nRaw = Hp.Shape(1); totalRaw = totalRaw+nRaw;
        R = rotation_local(Td(j,:)); translation = xyz(j,:);
        scanN = sparse(nGrid,1); scanSumZ = sparse(nGrid,1);
        nRead = 0; nAcceptedScan = 0;
        while nRead<nRaw
            nChunk = min(chunkSize,nRaw-nRead);
            p = fread(fp,[3 nChunk],'*single').';
            cls = fread(fc,nChunk,'*uint8');
            assert(size(p,1)==nChunk && numel(cls)==nChunk,'Incomplete NPY data.');
            nRead = nRead+nChunk;
            range = hypot(hypot(p(:,1),p(:,2)),p(:,3));
            accepted = all(isfinite(p),2) & ismember(cls,validClasses) & range<=maxRange;
            if ~any(accepted), continue; end
            p = p(accepted,:);
            q = double(p)*R.'+translation;
            assert(all(isfinite(q(:))));
            ix = floor(q(:,1)/dx+0.5)-ixMin+1;
            iy = floor(q(:,2)/dy+0.5)-iyMin+1;
            assert(all(ix>=1 & ix<=nx & iy>=1 & iy<=ny),'Point outside conservative grid.');
            ind = iy+(ix-1)*ny;
            [u,~,group] = unique(ind); nUnique = numel(u);
            counts = accumarray(group,1,[nUnique 1],@sum);
            zSum = accumarray(group,q(:,3),[nUnique 1],@sum);
            Npoint(u) = Npoint(u)+uint32(counts);
            scanN = scanN+sparse(u,ones(nUnique,1),counts,nGrid,1);
            scanSumZ = scanSumZ+sparse(u,ones(nUnique,1),zSum,nGrid,1);
            nAcceptedScan = nAcceptedScan+numel(ind);
        end
        clear closePoints closeClasses
        occupied = find(scanN);
        scanMeans = full(scanSumZ(occupied))./full(scanN(occupied));
        Nscan(occupied) = Nscan(occupied)+uint16(1);
        sumScanZ(occupied) = sumScanZ(occupied)+scanMeans;
        sumScanZ2(occupied) = sumScanZ2(occupied)+scanMeans.^2;
        totalAccepted = totalAccepted+nAcceptedScan;
        fprintf('  %s: %d accepted points\n',char(Td.ScanID(j)),nAcceptedScan);
    end
    observed = Npoint>0; multipleScans = Nscan>=2;
    assert(any(observed) && isequal(observed,Nscan>0));
    Z = nan(nGrid,1,'single'); Zscan_std = nan(nGrid,1,'single');
    Z(observed) = single(sumScanZ(observed)./double(Nscan(observed)));
    n = double(Nscan(multipleScans));
    ss = sumScanZ2(multipleScans)-sumScanZ(multipleScans).^2./n;
    Zscan_std(multipleScans) = single(sqrt(max(ss,0)./(n-1)));
    % Crop to the rectangular extent of actual observed cells.
    N = reshape(Npoint,[ny nx]); Nscan = reshape(Nscan,[ny nx]);
    Z = reshape(Z,[ny nx]); Zscan_std = reshape(Zscan_std,[ny nx]);
    [iy,ix] = find(N>0); ix = min(ix):max(ix); iy = min(iy):max(iy);
    x = x(ix); y = y(iy); N = N(iy,ix); Nscan = Nscan(iy,ix);
    Z = Z(iy,ix); Zscan_std = Zscan_std(iy,ix);
    assert(sum(double(N(:)))==totalAccepted && all(Nscan(:)<=N(:)));
    assert(isequal(isfinite(Z),N>0) && isequal(isfinite(Zscan_std),Nscan>=2));
    projectID = regexprep(char(surveyName),'(?i)(\.RiSCAN)+$','');
    filename = sprintf('%s_%s_%s_0p5m_final.mat',char(area),char(string(surveyDate,'yyyyMMdd')),projectID);
    areaDir = fullfile(outDir,char(area)); if ~isfolder(areaDir), mkdir(areaDir); end
    s = struct(); s.Area = area; s.SurveyName = surveyName; s.SurveyDate = surveyDate;
    s.N_Scans = height(Td); s.N_RawPoints = totalRaw; s.N_AcceptedPoints = totalAccepted;
    s.N_ObservedCells = nnz(N); s.ObservedArea_km2 = nnz(N)*dx*dy/1e6;
    s.MultiScanCoverage_pct = 100*nnz(Nscan>=2)/nnz(N);
    s.FileName = string(filename); s.ProcessingTime_s = toc(timer);
    surveySummary = s;
    save(fullfile(areaDir,filename),'x','y','dx','dy','Z','N','Nscan','Zscan_std', ...
        'area','surveyName','surveyDate','surveySummary','-v7.3');
    if isempty(rows), rows = s; else, rows(end+1) = s; end
end
Tfinal = struct2table(rows);
save(fullfile(outDir,'TLS_final_grid_summary.mat'),'Tfinal');
writetable(Tfinal,fullfile(outDir,'TLS_final_grid_summary.csv'));
assert(height(Tfinal)==47);
fprintf('Single-pass gridding complete: %d products.\n',height(Tfinal));
end

function [fid,H] = openNPY_local(file)
% Open a standard NumPy NPY array.
% Supports format versions 1, 2 and 3.
% Returns the file positioned at the binary data.

    fid = fopen(file,'rb','ieee-le');

    assert(fid>=0, ...
        'Cannot open NPY file: %s',file);

    try

        magic = fread(fid,6,'*uint8').';

        assert(isequal(magic, ...
            uint8([147 double('NUMPY')])), ...
            'Invalid NPY signature.');

        version = fread(fid,2,'*uint8');

        assert(numel(version)==2, ...
            'Invalid NPY version.');

        switch version(1)

            case 1

                headerLength = ...
                    fread(fid,1,'uint16=>double');

            case {2,3}

                headerLength = ...
                    fread(fid,1,'uint32=>double');

            otherwise

                error('Unsupported NPY version.');

        end

        header = char(fread(fid, ...
            headerLength,'*uint8').');

        token = regexp(header, ...
            '''descr''\s*:\s*''([^'']+)''', ...
            'tokens','once');

        assert(~isempty(token), ...
            'Cannot identify NPY datatype.');

        H.Descr = token{1};

        token = regexp(header, ...
            '''fortran_order''\s*:\s*(True|False)', ...
            'tokens','once');

        assert(~isempty(token), ...
            'Cannot identify NPY storage order.');

        H.FortranOrder = strcmp(token{1},'True');

        token = regexp(header, ...
            '''shape''\s*:\s*\(([^)]*)\)', ...
            'tokens','once');

        assert(~isempty(token), ...
            'Cannot identify NPY shape.');

        dims = regexp(token{1}, ...
            '\d+','match');

        H.Shape = str2double(dims);

        H.DataOffset = ftell(fid);

    catch ME

        fclose(fid);

        rethrow(ME);

    end

end

function R = rotation_local(row)
% Original pydar rotation convention:
% R = Rz * Rx * Ry.

    u = deg2rad(row.RotationX_deg);

    v = deg2rad(row.RotationY_deg);

    w = deg2rad(row.RotationZ_deg);

    Rx = [
        1 0 0
        0 cos(u) -sin(u)
        0 sin(u) cos(u)
    ];

    Ry = [
        cos(v) 0 sin(v)
        0 1 0
        -sin(v) 0 cos(v)
    ];

    Rz = [
        cos(w) -sin(w) 0
        sin(w) cos(w) 0
        0 0 1
    ];

    R = Rz*Rx*Ry;

end

