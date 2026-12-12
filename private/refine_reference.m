function refine_reference(repoDir,dataDir)

%% A11b_refine_waterline_reference.m
% Evaluate alternative reconstructions of the published
% Figure 2 vertical reference in the aligned ROV frame.
%
% Clemens-Sewall et al. (2024), Table 2 and Figure 2.
%
% No additional registration is performed.
% No original elevation grids are modified.
% No freeboard grids are generated at this stage.



%% 1. Configuration



outDir = fullfile(repoDir, ...
    'processed','freeboard_reference');



load(fullfile(repoDir, ...
    'processed','inventory','TLS_inventory.mat'), ...
    'Tsurvey');

load(fullfile(repoDir, ...
    'processed','diagnostics','TLS_diagnostics.mat'), ...
    'Tdiag');

load(fullfile(outDir,'TLS_waterline_reference.mat'), ...
    'Tpublished','referencePlanes');

projects = [
    "mosaic_rov_040220.RiSCAN"
    "mosaic_01_060220.RiSCAN"
];

projectDates = datetime(2020,2,[4 6]);

fontSize = 12;
exportDPI = 250;

fprintf('TLS reference refinement\n\n');

rows = struct([]);

%% 2. Reconstruct reflector positions

for p = 1:numel(projects)

    project = projects(p);

    mask = upper(string(Tsurvey.Area))=="ROV" & ...
        string(Tsurvey.SurveyName)==project;

    assert(nnz(mask)==1, ...
        'Project not uniquely identified.');

    projectPath = fullfile(dataDir, ...
        char(Tsurvey.SurveyPath(mask)));

    T = readtable(fullfile(projectPath,'tiepoints.csv'), ...
        'Delimiter',',', ...
        'VariableNamingRule','preserve', ...
        'TextType','string');

    names = strip(string(T.('Name')));

    [found,loc] = ismember( ...
        names,Tpublished.Reflector);

    T = T(found,:);
    names = names(found);
    loc = loc(found);

    heights = Tpublished.PoleHeight_m(loc);

    xyz = [
        double(T.('X[m]'))
        double(T.('Y[m]'))
        double(T.('Z[m]'))
    ];

    xyz = reshape(xyz,height(T),3);

    % Explicit coordinate construction.
    xyz = [double(T.('X[m]')), ...
           double(T.('Y[m]')), ...
           double(T.('Z[m]'))];

    P = [xyz,ones(height(T),1)].';

    mask = upper(string(Tdiag.Area))=="ROV" & ...
        string(Tdiag.SurveyName)==project & ...
        isfinite(Tdiag.ScannerX) & ...
        isfinite(Tdiag.ScannerY) & ...
        isfinite(Tdiag.ScannerZ);

    Td = Tdiag(mask,:);

    assert(~isempty(Td),'No registered scans.');

    Q = nan(height(T),3,height(Td));

    for j = 1:height(Td)

        SOP = readmatrix(fullfile(projectPath, ...
            char(string(Td.ScanID(j))+".DAT")), ...
            'FileType','text');

        assert(isequal(size(SOP),[4 4]), ...
            'Invalid SOP matrix.');

        Tc = transform_local(Td(j,:));

        A = Tc/SOP;

        q = A*P;

        Q(:,:,j) = q(1:3,:).';

    end

    Qmean = mean(Q,3);

    Qstd = std(Q,0,3);

    for j = 1:height(T)

        s = struct();

        s.Project = project;

        s.Date = projectDates(p);

        s.Reflector = names(j);

        s.X_m = Qmean(j,1);
        s.Y_m = Qmean(j,2);
        s.Z_m = Qmean(j,3);

        s.PublishedHeight_m = heights(j);

        s.ReferenceZ_m = ...
            Qmean(j,3)-heights(j);

        s.OriginalReferenceZ_m = ...
            xyz(j,3)-heights(j);

        s.ReflectorZSpread_cm = ...
            100*Qstd(j,3);

        if isempty(rows)
            rows = s;
        else
            rows(end+1) = s;
        end

    end

    fprintf('%s: %d reflectors, %d scans\n', ...
        char(project),height(T),height(Td));

    fprintf('Original project reference SD: %.3f cm\n', ...
        100*std(xyz(:,3)-heights));

end

Tref = struct2table(rows);

%% 3. Reference models

X = Tref.X_m;
Y = Tref.Y_m;
z = Tref.ReferenceZ_m;

xc = mean(X);
yc = mean(Y);

A = [ones(height(Tref),1),X-xc,Y-yc];

models = [
    "A11 February plane"
    "Constant - all reflectors"
    "Plane - 4 February"
    "Plane - 6 February"
    "Plane - all reflectors"
];

nModels = numel(models);

B = nan(3,nModels);

mask4 = Tref.Date==projectDates(1);
mask6 = Tref.Date==projectDates(2);

assert(rank(A(mask4,:))==3);
assert(rank(A(mask6,:))==3);

%% Model 1: original A11 plane

b = referencePlanes.ROV.Coefficients(:);

B(:,1) = [
    b(1)+b(2)*xc+b(3)*yc
    b(2)
    b(3)
];

%% Model 2: constant reference

B(:,2) = [mean(z);0;0];

%% Model 3: plane fitted to 4 February

B(:,3) = A(mask4,:)\z(mask4);

%% Model 4: plane fitted to 6 February

B(:,4) = A(mask6,:)\z(mask6);

%% Model 5: plane fitted to all reflectors

B(:,5) = A\z;

%% 4. Model diagnostics

predicted = A*B;

residual = z-predicted;

summaryRows = struct([]);

for k = 1:nModels

    r = residual(:,k);

    s = struct();

    s.Model = models(k);

    s.OffsetAtOrigin_m = B(1,k) ...
        -B(2,k)*xc-B(3,k)*yc;

    s.GradientX_m_per_m = B(2,k);

    s.GradientY_m_per_m = B(3,k);

    s.Gradient_cm_per100m = ...
        10000*hypot(B(2,k),B(3,k));

    s.RMSE_All_cm = ...
        100*sqrt(mean(r.^2));

    s.RMSE_Feb04_cm = ...
        100*sqrt(mean(r(mask4).^2));

    s.RMSE_Feb06_cm = ...
        100*sqrt(mean(r(mask6).^2));

    s.Bias_Feb04_cm = ...
        100*mean(r(mask4));

    s.Bias_Feb06_cm = ...
        100*mean(r(mask6));

    s.MaxResidual_cm = ...
        100*max(abs(r));

    if isempty(summaryRows)
        summaryRows = s;
    else
        summaryRows(end+1) = s;
    end

end

Tmodels = struct2table(summaryRows);

fprintf('\nREFERENCE MODEL COMPARISON\n\n');

disp(Tmodels);

%% 5. Leave-one-reflector-out validation

% Each reflector is withheld before fitting.
% This tests model sensitivity to reflector selection.
% It does not independently validate the physical
% sea-surface elevation.

cvConstant = nan(height(Tref),1);
cvPlane = nan(height(Tref),1);

for j = 1:height(Tref)

    train = Tref.Reflector~=Tref.Reflector(j);

    cvConstant(j) = z(j)-mean(z(train));

    if rank(A(train,:))==3

        b = A(train,:)\z(train);

        cvPlane(j) = z(j)-A(j,:)*b;

    end

end

Tcv = table( ...
    ["Constant";"Plane"], ...
    100*[sqrt(mean(cvConstant.^2,'omitnan')); ...
         sqrt(mean(cvPlane.^2,'omitnan'))], ...
    100*[mean(abs(cvConstant),'omitnan'); ...
         mean(abs(cvPlane),'omitnan')], ...
    'VariableNames',{'Model','RMSE_cm','MAE_cm'});

fprintf('\nLEAVE-ONE-REFLECTOR-OUT VALIDATION\n\n');

disp(Tcv);

%% 6. Cross-project validation

% Fit each model to one acquisition and predict the
% reflector reference elevations of the other.

cvRows = struct([]);

for p = 1:2

    train = Tref.Date==projectDates(p);

    test = ~train;

    bConstant = [mean(z(train));0;0];

    bPlane = A(train,:)\z(train);

    coefficients = [bConstant bPlane];

    for k = 1:2

        r = z(test)-A(test,:)*coefficients(:,k);

        s = struct();

        s.TrainingDate = projectDates(p);

        s.ValidationDate = projectDates(3-p);

        if k==1
            s.Model = "Constant";
        else
            s.Model = "Plane";
        end

        s.N_Train = nnz(train);

        s.N_Test = nnz(test);

        s.Bias_cm = 100*mean(r);

        s.RMSE_cm = 100*sqrt(mean(r.^2));

        s.MAE_cm = 100*mean(abs(r));

        if isempty(cvRows)
            cvRows = s;
        else
            cvRows(end+1) = s;
        end

    end

end

TcrossProject = struct2table(cvRows);

fprintf('\nCROSS-PROJECT VALIDATION\n\n');

disp(TcrossProject);

%% 7. Save results

Tref.ConstantLOOResidual_cm = 100*cvConstant;

Tref.PlaneLOOResidual_cm = 100*cvPlane;

for k = 1:nModels

    Tref.(sprintf('Model%dResidual_cm',k)) = ...
        100*residual(:,k);

end

save(fullfile(outDir, ...
    'TLS_refined_reference_diagnostics.mat'), ...
    'Tref','Tmodels','Tcv','TcrossProject', ...
    'B','xc','yc','models','projectDates', ...
    'referencePlanes');

writetable(Tref,fullfile(outDir, ...
    'TLS_refined_reference_reflectors.csv'));

writetable(Tmodels,fullfile(outDir, ...
    'TLS_reference_model_comparison.csv'));

writetable(Tcv,fullfile(outDir, ...
    'TLS_reference_model_crossvalidation.csv'));

writetable(TcrossProject,fullfile(outDir, ...
    'TLS_reference_crossproject_validation.csv'));



end

%% Local functions
function T = transform_local(row)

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

    T = [
        R [row.ScannerX;row.ScannerY;row.ScannerZ]
        0 0 0 1
    ];

end
