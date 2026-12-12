function compare_reference(repoDir,referenceDir)
% Compare all six arrays and every scientific/global and variable attribute.
% Only processing_script and history may differ after repository restructuring.
newDir = fullfile(repoDir,'publication','netcdf');
assert(isfolder(referenceDir),'Reference directory missing.');
a = dir(fullfile(referenceDir,'*.nc')); b = dir(fullfile(newDir,'*.nc'));
assert(numel(a)==47 && isequal(sort(string({a.name})),sort(string({b.name}))));
vars = {'x','y','elevation','point_count','scan_count','scan_elevation_std'};
for k=1:numel(a)
    old = fullfile(referenceDir,a(k).name); new = fullfile(newDir,a(k).name);
    for j=1:numel(vars)
        v = vars{j};
        assert(isequaln(ncread(old,v),ncread(new,v)),'Numerical mismatch: %s / %s',a(k).name,v);
        I = ncinfo(old,v); J = ncinfo(new,v);
        assert(strcmp(I.Datatype,J.Datatype) && isequal(I.Size,J.Size));
        assert(isequal(string({I.Dimensions.Name}),string({J.Dimensions.Name})));
        compare_attributes(old,new,v,I.Attributes,J.Attributes,strings(0,1));
    end
    I = ncinfo(old); J = ncinfo(new);
    compare_attributes(old,new,'/',I.Attributes,J.Attributes,["processing_script","history"]);
    fprintf('[%d/47] EXACT: %s\n',k,a(k).name);
end
fprintf('All 47 reference files match numerically and in scientific metadata.\n');
end

function compare_attributes(old,new,v,A,B,ignore)
    an = string({A.Name}); bn = string({B.Name});
    an = sort(setdiff(an,ignore)); bn = sort(setdiff(bn,ignore));
    assert(isequal(an,bn),'Attribute inventory mismatch: %s / %s',new,v);
    for k=1:numel(an)
        x = ncreadatt(old,v,char(an(k))); y = ncreadatt(new,v,char(an(k)));
        assert(isequaln(x,y),'Attribute mismatch: %s / %s / %s',new,v,char(an(k)));
    end
end
