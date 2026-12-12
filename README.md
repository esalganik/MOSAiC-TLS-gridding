# MOSAiC TLS gridded elevation — reproducibility workflow

This MATLAB workflow converts the downloaded, registered MOSAiC TLS archive into 47 losslessly compressed 0.5 m NetCDF4 survey products (45 unique registered acquisition sets). The input archive is described in Clemens-Sewall et al. (2024), [Scientific Data](https://doi.org/10.1038/s41597-023-02882-w); the input download path is [the original archive](https://arcticdata.io/data/10.18739/A26688K9D/mosaic_lidar_archive/). The survey positions are transcribed from Table B.1 of Clemens-Sewall's thesis; reflector heights are from Table 2 of the data paper. The source archive is not bundled. The existing output metadata use DOI 10.18739/A26688K9D; the supplied newer metadata record 10.18739/A20863712 should be reconciled with the archive version before release. See the upstream record for its citation and terms.

## Run

1. Download/extract the original archive, preserving the area/project/scan directories (e.g. `D:/TLS/ROV/mosaic_...RiSCAN/npyfiles_archive/ScanPos001/Points.npy`). The workflow assumes the full archive used in the original validation; it does not download the archive or perform remote file-size verification. Required inputs include NPY points, classifications and transforms, the LAS filenames (for acquisition timestamps), tiepoints CSV and SOP DAT files.
2. Use desktop MATLAB (a modern release supporting string arrays, NetCDF4, and Java; the minimum release has not been tested). Set `cfg.dataDir` in `config.m`. No Mapping Toolbox or Python is required for the mandatory workflow.
3. Set `cfg.referenceNetCDFDir` to the original validated `TLS_full/publication/netcdf` directory for the first reproducibility test. Leave blank for subsequent standalone runs.
4. Run `run_all` in MATLAB. Outputs are placed in `processed/` and `publication/netcdf/`. Optional overview figures are disabled by default. A fresh output directory is recommended; the gridding stage overwrites its intermediate grids, and export reuses only files passing its checks. Do not point the reference directory at the new output.

## Mandatory stages

| File | Purpose |
|---|---|
| A01_inventory.m | Original inventory plus header-only transformation extraction |
| A02_duplicate_acquisitions.m | Original duplicate-point-file hashing and registration comparison |
| A03_grid_elevations.m | Single-pass gridding; replaces original A03 and A13 |
| A04_vertical_reference.m | Calls two private reference reconstruction functions derived from A11 and A11b |
| A05_publication_metadata.m | Survey locations, timestamps, identifiers, reference coefficients |
| A06_export_netcdf.m | Lossless export and immediate read-back |
| A07_validate_netcdf.m | Full numerical/metadata validation and SHA-256 manifest |
| compare_reference.m | Optional exact comparison against previous NetCDF release |

## Scientific settings

Class 0, finite points, scanner-local 3-D range <=200 m, original archived transformation (`Rz*Rx*Ry`, angles converted through degrees as in the original workflow). Grid centers at multiples of 0.5 m, nearest-cell binning, 2 million point chunks. Each scan contributes its arithmetic mean to each occupied cell; final elevation is the mean of contributing scan means. Between-scan sample SD is available only for two or more scans. No interpolation, new registration, or elevation-to-freeboard correction is applied. The conservative initial bounds are cropped to occupied cells. The alternative point-weighted elevation, scanner range arrays and other exploratory diagnostics are not generated in the main workflow.

## Outputs

Each NetCDF file contains `x`, `y`, `elevation`, `point_count`, `scan_count`, `scan_elevation_std`. Coordinates are local ice-fixed meters, not georeferenced eastings/northings. Elevations and SD are float32, counts uint32/uint16, coordinates float64. Grid arrays are `(y,x)` for Python, `(x,y)` in MATLAB `ncread`. Missing floating values are NaN; counts are zero for unobserved cells. Compression is lossless NetCDF4 deflate 5 with shuffle. See `examples/`.

The 6 December and 6 February acquisitions are retained in both registration frames with shared acquisition IDs. MET is excluded because its two scans lack archived registration. Survey positions have two decimal places and are not cell-level GPS coordinates. Time zone of the original timestamps is unconfirmed. The fixed February reference planes in ROV and Snow1 are provisional; do not interpret them as independently validated contemporaneous freeboard. Reference conversion is optional and does not change elevations. Between-scan SD measures agreement, not absolute accuracy. Surface returns may include installations.

## Reproducibility status

This refactored code was derived from the validated development scripts, but has not been executed against the full raw archive in MATLAB. The original workflow produced 47 files (242.6 MB), 304 registered scan entries, 276 distinct scans and 5.176 billion accepted points. The new workflow must pass `compare_reference` against those files before release. Binary hashes can differ because of processing-history metadata or NetCDF library versions; scientific arrays and scientific attributes must match exactly. Original A04, A06–A10, A11c–A12 are exploratory/validation scripts and are not needed to generate NetCDF files. Preserve the original development repository for those analyses and the data paper. Do not claim that the simplified workflow reproduces the reference until tested.

## Before public release

Confirm timestamp time zones, vertical reference interpretation, source dataset version/DOI and author-approved software license/citation. This package is a publication candidate, not an already licensed release. No author or license has been assigned without approval.
