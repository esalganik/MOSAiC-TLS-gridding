function A04_vertical_reference(repoDir,dataDir)
% Reconstruct the fixed February datum and fit the original candidate planes.
% These are provisional references, not contemporaneous water levels.
reconstruct_reference(repoDir,dataDir);
refine_reference(repoDir,dataDir);
end
