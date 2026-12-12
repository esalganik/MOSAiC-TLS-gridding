
function A08_plot_dataset(repoDir)
%% A08_plot_dataset.m
% Overview figures for the MOSAiC gridded TLS dataset.
%
% Requires only the published NetCDF files.
%
% Figures:
%   1. Representative surface elevation maps
%   2. Temporal survey availability and observed area
%   3. Spatial repeat coverage for ROV and Snow1
%
% Original coordinates and elevations are not modified.
% Median subtraction is used for visualization only.
%
% Repeat coverage is evaluated in the original registered
% coordinate frames. It does not imply perfect alignment
% or continuous observation of the same physical ice.
%
% No Mapping Toolbox or external colormaps required.

%% 1. Configuration

if nargin < 1

    repoDir = fileparts(mfilename('fullpath'));

end

ncDir = fullfile(repoDir,'publication','netcdf');

figDir = fullfile(repoDir,'figures','A08');

if ~isfolder(figDir)
    mkdir(figDir);
end

fontSize = 12;

exportDPI = 300;

keepFiguresOpen = false;

areas = ["ROV","SNOW1","RS"];

areaLabels = ["ROV / Snow2","Snow1","RS"];

colors = [
    0.267 0.467 0.667
    0.800 0.400 0.467
    0.133 0.533 0.200
];

elevationLimits = [0 2];

elevationCmap = parula(256);
coverageCmap = parula(256);
dateCmap = parula(256);
spanCmap = parula(256);

% Use scientific colormaps if available.

if exist('crameri','file')==2

    try

        elevationCmap = crameri('batlow',256);
        coverageCmap = crameri('batlow',256);
        dateCmap = crameri('batlow',256);
        spanCmap = crameri('batlow',256);

    catch

        % Built-in MATLAB colormaps remain available.

    end

end

fprintf('MOSAiC TLS dataset visualization\n\n');

%% 2. Read NetCDF survey inventory

D = dir(fullfile(ncDir,'*.nc'));

assert(~isempty(D), ...
    'No NetCDF files found in %s',ncDir);

nFiles = numel(D);

rows = struct([]);

for k = 1:nFiles

    file = fullfile(ncDir,D(k).name);

    s = struct();

    s.FileName = string(D(k).name);

    s.FilePath = string(file);

    s.ProductID = string( ...
        ncreadatt(file,'/','product_id'));

    s.AcquisitionID = string( ...
        ncreadatt(file,'/','acquisition_id'));

    s.Area = upper(string( ...
        ncreadatt(file,'/','archive_area')));

    s.Date = datetime( ...
        ncreadatt(file,'/','survey_date'), ...
        'InputFormat','yyyy-MM-dd');

    s.Latitude = double( ...
        ncreadatt(file,'/','survey_latitude'));

    s.Longitude = double( ...
        ncreadatt(file,'/','survey_longitude'));

    s.ObservedArea_km2 = double( ...
        ncreadatt(file,'/','observed_area_km2'));

    s.Resolution_m = double( ...
        ncreadatt(file,'/','grid_resolution_m'));

    x = ncread(file,'x');

    y = ncread(file,'y');

    s.Xmin = min(x);

    s.Xmax = max(x);

    s.Ymin = min(y);

    s.Ymax = max(y);

    if isempty(rows)

        rows = s;

    else

        rows(end+1) = s;

    end

end

T = struct2table(rows);

T = sortrows(T,{'Date','Area','ProductID'});

assert(all(abs(T.Resolution_m-0.5)<1e-8), ...
    'Unexpected grid resolution.');

assert(all(ismember(T.Area,areas)), ...
    'Unexpected survey area.');

firstDate = min(T.Date);

lastDate = max(T.Date);

fprintf('NetCDF products: %d\n',height(T));

fprintf('Unique acquisitions: %d\n', ...
    numel(unique(T.AcquisitionID)));

fprintf('Observation period: %s to %s\n\n', ...
    char(string(firstDate,'dd MMM yyyy')), ...
    char(string(lastDate,'dd MMM yyyy')));


%% 3. Figure 1: representative elevation maps

targetDates = [
    datetime(2020,2,4)
    datetime(2020,2,6)
    datetime(2020,4,17)
];

% Read the selected surveys first to establish
% consistent physical map scales.

maps = cell(3,1);

for a = 1:numel(areas)

    A = T(T.Area==areas(a),:);

    if isempty(A)
        continue
    end

    [~,i] = min(abs(days(A.Date-targetDates(a))));

    file = char(A.FilePath(i));

    S = struct();

    S.x = double(ncread(file,'x'));
    S.y = double(ncread(file,'y'));
    S.Z = double(ncread(file,'elevation').');

    S.Date = A.Date(i);

    % Apply the reconstructed February reference
    % where available. Otherwise retain original
    % registered elevations.

    S.ReferenceAvailable = logical( ...
        ncreadatt(file,'/', ...
        'february_reference_available'));

    if S.ReferenceAvailable

        z0 = double(ncreadatt(file,'/', ...
            'reference_offset_m'));

        bx = double(ncreadatt(file,'/', ...
            'reference_gradient_x_m_per_m'));

        by = double(ncreadatt(file,'/', ...
            'reference_gradient_y_m_per_m'));

        [X,Y] = meshgrid(S.x,S.y);

        S.Z = S.Z-(z0+bx*X+by*Y);

    end

    S.Width = range(S.x);
    S.Height = range(S.y);

    maps{a} = S;

end

% Common spatial scale for the two large survey areas.
% RS is displayed at the same physical scale.

maxWidth = 0;
maxHeight = 0;

for a = 1:numel(maps)

    if isempty(maps{a})
        continue
    end

    maxWidth = max(maxWidth,maps{a}.Width);
    maxHeight = max(maxHeight,maps{a}.Height);

end

fig = figure( ...
    'Color','w', ...
    'Units','centimeters', ...
    'Position',[2 2 30 14]);

panelPositions = [
    0.075 0.24 0.26 0.66
    0.380 0.24 0.34 0.66
    0.770 0.24 0.19 0.66
];

% Determine a common physical scale in cm/m.
% Different axes widths are allowed, but a given
% distance occupies the same physical length.

figWidth = fig.Position(3);
figHeight = fig.Position(4);

scale = Inf;

for a = 1:numel(maps)

    if isempty(maps{a})
        continue
    end

    scale = min(scale, ...
        panelPositions(a,3)*figWidth/maps{a}.Width);

    scale = min(scale, ...
        panelPositions(a,4)*figHeight/maps{a}.Height);

end

for a = 1:numel(areas)

    if isempty(maps{a})
        continue
    end

    S = maps{a};

    slot = panelPositions(a,:);

    w = S.Width*scale/figWidth;
    h = S.Height*scale/figHeight;

    xpos = slot(1)+(slot(3)-w)/2;
    ypos = slot(2)+(slot(4)-h)/2;

    ax = axes('Parent',fig, ...
        'Position',[xpos ypos w h]);

    if S.ReferenceAvailable

        plotLimits = elevationLimits;

    else

        plotLimits = [-1 1];

        % Round original elevation limits outward
        % to the nearest 0.1 m.

        z = S.Z(isfinite(S.Z));

        plotLimits = [
            floor(prctile(z,1)*10)/10
            ceil(prctile(z,99)*10)/10
        ];

        rsLimits = plotLimits;

    end

    rgb = rgb_local( ...
        S.Z,elevationCmap,plotLimits);

    image(ax,[S.x(1) S.x(end)], ...
        [S.y(1) S.y(end)],rgb);

    set(ax,'YDir','normal');

    axis(ax,'image');

    xlim(ax,[S.x(1) S.x(end)]);
    ylim(ax,[S.y(1) S.y(end)]);

    xlabel(ax,'X (m)');

    if a==1
        ylabel(ax,'Y (m)');
    end

    title(ax,{ ...
        sprintf('(%c) %s', ...
            char(96+a),char(areaLabels(a))), ...
        char(string(S.Date,'dd MMM yyyy'))}, ...
        'FontWeight','normal', ...
        'FontSize',fontSize);

    formatAxis_local(ax,fontSize);

    % Avoid excessive tick labels in small panels.

    xticks(ax, ...
        ceil(min(S.x)/200)*200:200: ...
        floor(max(S.x)/200)*200);

    yticks(ax, ...
        ceil(min(S.y)/200)*200:200: ...
        floor(max(S.y)/200)*200);

    if a==3

        xticks(ax, ...
            ceil(min(S.x)/100)*100:100: ...
            floor(max(S.x)/100)*100);

        yticks(ax, ...
            ceil(min(S.y)/100)*100:100: ...
            floor(max(S.y)/100)*100);

    end

    addScaleBar_local(ax,100,fontSize);

end

manualScale_local(fig, ...
    [0.15 0.10 0.45 0.022], ...
    elevationCmap,elevationLimits, ...
    0:0.5:2, ...
    [], ...
    'February-referenced elevation (m)', ...
    fontSize);

manualScale_local(fig, ...
    [0.76 0.10 0.20 0.022], ...
    elevationCmap,rsLimits, ...
    linspace(rsLimits(1),rsLimits(2),3), ...
    [], ...
    'Original elevation (m)', ...
    fontSize);

saveFigure_local(fig,figDir, ...
    'TLS_spatial_overview', ...
    exportDPI,keepFiguresOpen);

%% 4. Figure 2: temporal survey availability

fig = figure( ...
    'Color','w', ...
    'Units','centimeters', ...
    'Position',[2 2 24 16]);

ax1 = axes('Parent',fig, ...
    'Position',[0.14 0.59 0.82 0.32]);

ax2 = axes('Parent',fig, ...
    'Position',[0.14 0.12 0.82 0.34]);

hold(ax1,'on');

hold(ax2,'on');

maxArea = max(T.ObservedArea_km2);

for a = 1:numel(areas)

    A = T(T.Area==areas(a),:);

    if isempty(A)
        continue
    end

    % Marker area proportional to observed area,
    % with a small minimum for visibility.

    markerSize = 15 + ...
        130*A.ObservedArea_km2/maxArea;

    % Thin lines indicate the first-to-last
    % acquisition interval, not continuous coverage.

    plot(ax1,[min(A.Date) max(A.Date)], ...
        [a a],'-', ...
        'Color',0.65+0.35*colors(a,:), ...
        'LineWidth',2);

    scatter(ax1,A.Date, ...
        repmat(a,height(A),1), ...
        markerSize,colors(a,:), ...
        'filled', ...
        'MarkerEdgeColor','w', ...
        'LineWidth',0.4);

    % Individual survey areas, without interpolation.

    scatter(ax2,A.Date,A.ObservedArea_km2, ...
        40,colors(a,:), ...
        'filled', ...
        'DisplayName',char(areaLabels(a)));

end

yticks(ax1,1:numel(areas));

yticklabels(ax1,cellstr(areaLabels));

ylim(ax1,[0.4 numel(areas)+0.6]);

set(ax1,'YDir','reverse');

title(ax1, ...
    '(a) Survey availability', ...
    'FontWeight','normal');

title(ax2, ...
    '(b) Observed area per survey', ...
    'FontWeight','normal');

ylabel(ax2,'Observed area (km^2)');

xlabel(ax2,'Survey date');

ylim(ax2,[0 1.1*maxArea]);

legend(ax2, ...
    'Location','northwest', ...
    'Box','off');

linkaxes([ax1 ax2],'x');

xlim(ax1,[firstDate-days(7),lastDate+days(7)]);

monthTicks = ...
    dateshift(firstDate,'start','month'): ...
    calmonths(1): ...
    dateshift(lastDate,'end','month');

xticks(ax1,monthTicks);

xticks(ax2,monthTicks);

xtickformat(ax2,'MMM yyyy');

ax1.XTickLabel = [];

formatAxis_local(ax1,fontSize);

formatAxis_local(ax2,fontSize);

saveFigure_local(fig,figDir, ...
    'TLS_temporal_overview', ...
    exportDPI,keepFiguresOpen);

%% 5. Figure 3: spatial repeat coverage

% Only ROV and Snow1 are processed here.
%
% RS products are excluded because common temporal
% alignment between the RS surveys is not established.
%
% No interpolation or additional registration is used.
% Coordinates must align exactly to the 0.5 m lattice.

repeatAreas = ["ROV","SNOW1"];

dx = 0.5;

maxGridCells = 2e7;

dateLimits = [0 days(lastDate-firstDate)];

maxCount = max([
    nnz(T.Area=="ROV")
    nnz(T.Area=="SNOW1")
]);

% Calendar ticks for the first/last observation maps.

dateTicks = firstDate + ...
    days(linspace(0,dateLimits(2),5));

dateTickValues = days(dateTicks-firstDate);

dateTickLabels = cellstr( ...
    string(dateTicks,'dd MMM'));

summaryRows = struct([]);
spanLimits = [0 days(lastDate-firstDate)];

fig = figure( ...
    'Color','w', ...
    'Units','centimeters', ...
    'Position',[2 2 34 17]);

% Shared physical map extent for both areas.
% Coordinates remain in their original local frames.

commonWidth = 0;
commonHeight = 0;

for a = 1:numel(repeatAreas)

    A = T(T.Area==repeatAreas(a),:);

    commonWidth = max(commonWidth, ...
        max(A.Xmax)-min(A.Xmin));

    commonHeight = max(commonHeight, ...
        max(A.Ymax)-min(A.Ymin));

end

for a = 1:numel(repeatAreas)

    A = T(T.Area==repeatAreas(a),:);

    if isempty(A)
        continue
    end

    %% 5.1 Common coordinate lattice

    ixMin = round(min(A.Xmin)/dx);

    ixMax = round(max(A.Xmax)/dx);

    iyMin = round(min(A.Ymin)/dx);

    iyMax = round(max(A.Ymax)/dx);

    xCommon = (ixMin:ixMax)*dx;

    yCommon = (iyMin:iyMax)*dx;

    nx = numel(xCommon);

    ny = numel(yCommon);

    assert(nx*ny<=maxGridCells, ...
        'Repeat coverage grid exceeds memory limit.');

    count = zeros(ny,nx,'uint16');

    firstObserved = nan(ny,nx,'single');

    lastObserved = nan(ny,nx,'single');

    %% 5.2 Accumulate coverage from each survey

    for k = 1:height(A)

        file = char(A.FilePath(k));

        x = double(ncread(file,'x'));

        y = double(ncread(file,'y'));

        N = ncread(file,'point_count').';

        assert(all(abs(x/dx-round(x/dx))<1e-8));

        assert(all(abs(y/dx-round(y/dx))<1e-8));

        ix = round(x/dx)-ixMin+1;

        iy = round(y/dx)-iyMin+1;

        % Use observed cells only.

        observed = N>0;

        [r,c] = find(observed);

        % Convert local grid indices to indices on
        % the common coordinate lattice.

        rr = iy(r);

        cc = ix(c);

        idx = sub2ind( ...
            [ny nx],rr(:),cc(:));

        % First observation date.

        newCells = idx(count(idx)==0);

        dayNumber = single( ...
            days(A.Date(k)-firstDate));

        firstObserved(newCells) = dayNumber;

        % Last observation date.

        lastObserved(idx) = dayNumber;

        % Number of survey products observing cell.

        count(idx) = count(idx)+uint16(1);

    end

    %% 5.3 Calculate repeat-coverage statistics

    observed = count>0;

    span = lastObserved-firstObserved;

    s = struct();

    s.Area = repeatAreas(a);

    s.N_Surveys = height(A);

    s.FirstSurvey = min(A.Date);

    s.LastSurvey = max(A.Date);

    s.UnionArea_km2 = ...
        nnz(observed)*dx^2/1e6;

    s.RepeatedArea_km2 = ...
        nnz(count>=2)*dx^2/1e6;

    s.AtLeast5Surveys_km2 = ...
        nnz(count>=5)*dx^2/1e6;

    s.AtLeast10Surveys_km2 = ...
        nnz(count>=10)*dx^2/1e6;

    s.SpanAtLeast30Days_km2 = ...
        nnz(span>=30)*dx^2/1e6;

    s.SpanAtLeast60Days_km2 = ...
        nnz(span>=60)*dx^2/1e6;

    s.SpanAtLeast90Days_km2 = ...
        nnz(span>=90)*dx^2/1e6;

    s.SpanAtLeast120Days_km2 = ...
        nnz(span>=120)*dx^2/1e6;

    s.SpanAtLeast150Days_km2 = ...
        nnz(span>=150)*dx^2/1e6;

    if isempty(summaryRows)

        summaryRows = s;

    else

        summaryRows(end+1) = s;

    end

   
    %% 5.4 Prepare maps

    countMap = single(count);

    countMap(~observed) = NaN;

    spanMap = span;

    % Cells observed only once have no repeat
    % observation interval.

    spanMap(count<2) = NaN;

    maps = {
        countMap
        firstObserved
        lastObserved
        spanMap
    };

    limits = {
        [1 maxCount]
        dateLimits
        dateLimits
        spanLimits
    };

    cmaps = {
        coverageCmap
        dateCmap
        dateCmap
        spanCmap
    };

    panelNames = [
        "Number of surveys"
        "First observation"
        "Last observation"
        "Observation span"
    ];

    % Common physical extent ensures the same
    % map scale in both survey areas.

    xc = mean([xCommon(1) xCommon(end)]);
    yc = mean([yCommon(1) yCommon(end)]);

    xLimits = xc+[-0.5 0.5]*commonWidth;
    yLimits = yc+[-0.5 0.5]*commonHeight;

    left = 0.065;
    panelWidth = 0.215;
    panelHeight = 0.32;
    horizontalGap = 0.020;

    for j = 1:4

        xpos = left+(j-1)* ...
            (panelWidth+horizontalGap);

        ypos = 0.56-(a-1)*0.37;

        ax = axes('Parent',fig, ...
            'Position',[xpos ypos ...
                        panelWidth panelHeight]);

        rgb = rgb_local( ...
            maps{j},cmaps{j},limits{j});

        image(ax,[xCommon(1) xCommon(end)], ...
            [yCommon(1) yCommon(end)],rgb);

        set(ax,'YDir','normal');

        axis(ax,'image');

        xlim(ax,xLimits);
        ylim(ax,yLimits);

        panel = char(96+(a-1)*4+j);

        % Column headings shown only once.

        if a==1

            title(ax, ...
                char(panelNames(j)), ...
                'FontWeight','normal', ...
                'FontSize',fontSize);

        end

        % Small panel identifiers.

        text(ax,0.025,0.97, ...
            sprintf('(%c)',panel), ...
            'Units','normalized', ...
            'VerticalAlignment','top', ...
            'HorizontalAlignment','left', ...
            'FontSize',fontSize, ...
            'Color','k');

        if j==1

            if a==1
                rowLabel = 'ROV / Snow2';
            else
                rowLabel = 'Snow1';
            end

            ylabel(ax,{rowLabel,'Y (m)'});

        else

            ax.YTickLabel = [];

        end

        xticks(ax, ...
            ceil(xLimits(1)/500)*500:500: ...
            floor(xLimits(2)/500)*500);

        yticks(ax, ...
            ceil(yLimits(1)/500)*500:500: ...
            floor(yLimits(2)/500)*500);

        if a==2

            xlabel(ax,'X (m)');

        else

            ax.XTickLabel = [];

        end

        formatAxis_local(ax,fontSize);

    end

end


%% 5.5 Manual color scales

% Number of observations: column 1.

manualScale_local(fig, ...
    [0.085 0.085 0.175 0.020], ...
    coverageCmap,[1 maxCount], ...
    unique([1 5 10 15 20 maxCount]), ...
    [],'Number of surveys',fontSize);

% Common date scale: columns 2 and 3.

calendarTicks = [
    datetime(2019,11,1)
    datetime(2020,1,1)
    datetime(2020,3,1)
    datetime(2020,5,1)
];

calendarValues = days(calendarTicks-firstDate);

calendarLabels = cellstr( ...
    string(calendarTicks,'dd MMM'));

manualScale_local(fig, ...
    [0.320 0.085 0.385 0.020], ...
    dateCmap,dateLimits, ...
    calendarValues,calendarLabels, ...
    'Observation date',fontSize);

% Observation time span: column 4.

manualScale_local(fig, ...
    [0.780 0.085 0.175 0.020], ...
    spanCmap,spanLimits, ...
    0:50:floor(spanLimits(2)/50)*50, ...
    [],'Observation span (days)',fontSize);

saveFigure_local(fig,figDir, ...
    'TLS_spatial_repeat_coverage', ...
    exportDPI,keepFiguresOpen);


%% 6. Save temporal coverage summary

Tcoverage = struct2table(summaryRows);

writetable(Tcoverage,fullfile(figDir, ...
    'TLS_repeat_coverage_summary.csv'));

disp(Tcoverage);

fprintf('\nAll dataset overview figures generated.\n');

fprintf('Figure directory:\n%s\n',figDir);

end

%% Local functions

function rgb = rgb_local(Z,cmap,limits)
% Convert numerical maps to RGB.
% Missing cells are shown in light gray.

    valid = isfinite(Z);

    n = size(cmap,1);

    index = ones(size(Z),'uint16');

    values = (double(Z(valid))-limits(1)) ...
        /diff(limits);

    values = min(1,max(0,values));

    index(valid) = uint16( ...
        1+round((n-1)*values));

    rgb = zeros( ...
        size(Z,1),size(Z,2),3,'uint8');

    for k = 1:3

        channel = reshape( ...
            cmap(double(index(:)),k),size(Z));

        channel(~valid) = 0.94;

        rgb(:,:,k) = uint8(round(255*channel));

    end

end

function manualScale_local(fig,pos,cmap, ...
    limits,ticks,tickLabels,label,fontSize)
% Manual RGB scale to avoid MATLAB ColorBar
% graphics problems.

    ax = axes('Parent',fig,'Position',pos);

    n = size(cmap,1);

    rgb = uint8(round( ...
        255*reshape(cmap,[1 n 3])));

    rgb = repmat(rgb,[8 1 1]);

    image(ax,limits,[0 1],rgb);

    set(ax,'YDir','normal', ...
        'YTick',[], ...
        'Box','on', ...
        'FontName','Arial', ...
        'FontSize',fontSize);

    xlim(ax,limits);

    ylim(ax,[0 1]);

    ticks = ticks(ticks>=limits(1) & ...
                  ticks<=limits(2));

    xticks(ax,ticks);

    if ~isempty(tickLabels)

        xticklabels(ax,tickLabels);

    end

    xlabel(ax,label);

end

function addScaleBar_local(ax,length_m,fontSize)
% Draw a horizontal scale bar in local coordinates.

    xl = xlim(ax);

    yl = ylim(ax);

    x0 = xl(1)+0.08*diff(xl);

    y0 = yl(1)+0.08*diff(yl);

    hold(ax,'on');

    plot(ax,[x0 x0+length_m],[y0 y0], ...
        'w-','LineWidth',4);

    plot(ax,[x0 x0+length_m],[y0 y0], ...
        'k-','LineWidth',1.8);

    text(ax,x0+length_m/2, ...
        y0+0.025*diff(yl), ...
        sprintf('%d m',length_m), ...
        'HorizontalAlignment','center', ...
        'VerticalAlignment','bottom', ...
        'FontSize',fontSize-1, ...
        'Color','k');

end

function formatAxis_local(ax,fontSize)

    set(ax, ...
        'FontName','Arial', ...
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

function saveFigure_local(fig,figDir, ...
    name,dpi,keepOpen)

    axesHandles = findall(fig,'Type','axes');

    for k = 1:numel(axesHandles)

        try

            axesHandles(k).Toolbar.Visible = 'off';

        catch

        end

    end

    exportgraphics(fig, ...
        fullfile(figDir,[name '.png']), ...
        'Resolution',dpi, ...
        'BackgroundColor','white');

    fprintf('Saved %s.png\n',name);

    if ~keepOpen

        close(fig);

    end

end
