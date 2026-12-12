
# MOSAiC TLS gridded surface elevations

## Overview

This repository provides a reproducible MATLAB workflow for generating
0.5 m gridded surface elevations from terrestrial laser scanning (TLS)
observations of Arctic sea ice acquired during the MOSAiC expedition
between October 2019 and May 2020.

The workflow converts the original registered TLS point clouds into
47 losslessly compressed NetCDF4 files representing 45 distinct
acquisition sets.

The original TLS observations are described in
[Clemens-Sewall et al. (2024), Scientific Data](https://doi.org/10.1038/s41597-023-02882-w).

The original point-cloud archive is available from the
[Arctic Data Center](https://arcticdata.io/data/10.18739/A26688K9D/mosaic_lidar_archive/).

## Dataset overview

| Parameter | Value |
|---|---:|
| Observation period | October 2019 – May 2020 |
| Grid resolution | 0.5 m |
| Survey products | 47 |
| Distinct acquisition sets | 45 |
| Registered scan entries | 304 |
| Distinct registered scans | 276 |
| Accepted TLS points | 5.176 billion |
| Observed grid cells | 38.064 million |
| Summed observed survey area | 9.516 km² |
| Original archive size | 372 GB |
| Compressed gridded dataset size | 243 MB |
| Output format | NetCDF4 |

The summed observed area and accepted point count include repeated
observations and products retained in different registration frames.

## Spatial and temporal coverage

### Spatial overview

![Spatial overview](figures/TLS_spatial_overview.png)

Representative surface elevation maps of the ROV/Snow2, Snow1 and RS
survey areas. Original local coordinate systems are preserved.
February-referenced elevations are shown where approximate vertical
references are available.

### Temporal overview

![Temporal overview](figures/TLS_temporal_overview.png)

Temporal distribution of TLS surveys and observed area per survey.

### Spatial repeat coverage

![Spatial repeat coverage](figures/TLS_spatial_repeat_coverage.png)

Spatial distribution of the number of surveys, first and last
observation dates, and observation spans within the ROV/Snow2
and Snow1 coordinate frames.

Repeat coverage represents overlapping observations in the original
registered coordinate systems. It does not necessarily imply
continuous observations, perfect temporal registration, or absence
of sea-ice deformation.

## Requirements

- MATLAB with NetCDF4 and Java support.
- Original MOSAiC TLS archive downloaded from the Arctic Data Center.
- Sufficient disk space for the original archive and intermediate
  processing results.

No external MATLAB packages, Mapping Toolbox, or Python installation
are required for the main processing workflow.

The minimum supported MATLAB release has not been established.

## Usage

### 1. Download the original TLS archive

Download the original archive and preserve its directory structure,
including the survey area, project and scan directories.

For example:

    TLS/
        ROV/
        Snow1/
        RS/
        MET/

Required input files include the original NPY point coordinates,
point classifications, registration transformations, LAS files
used for acquisition timestamp extraction, reflector tiepoint
CSV files and scanner transformation DAT files.

The original archive is not included in this repository.
Automatic downloading and remote file-size verification are
not part of the processing workflow.

### 2. Configure the input directory

Open `config.m` and specify the location of the downloaded archive:

    cfg.dataDir = 'D:\TLS';

For standalone processing, leave the optional reference NetCDF
directory empty:

    cfg.referenceNetCDFDir = '';

A reference directory can optionally be specified to compare
the generated NetCDF files with an existing dataset.

### 3. Run the processing workflow

Navigate to the repository directory in MATLAB and run:

    run_all

All required processing stages are executed automatically.
Intermediate processing results are saved in `processed/`,
and the final NetCDF files are saved in `publication/netcdf/`.

Publication inventories and validation summaries are also
generated automatically.

### 4. Dataset visualization

The processing workflow automatically generates spatial and
temporal overview figures and repeat-coverage statistics
in `figures/`.

The figures can also be regenerated independently by running:

    A08_plot_dataset

This script requires only the NetCDF files.

## Repository structure

    MOSAiC-TLS-gridding/
        run_all.m
        config.m
        A01_inventory.m
        A02_duplicate_acquisitions.m
        A03_grid_elevations.m
        A04_vertical_reference.m
        A05_publication_metadata.m
        A06_export_netcdf.m
        A07_validate_netcdf.m
        A08_plot_dataset.m
        compare_reference.m
        private/
        examples/
        figures/
        README.md
        .gitignore

The `private/` directory contains auxiliary functions required
for vertical reference reconstruction.

The `examples/` directory contains MATLAB and Python examples
for reading the published NetCDF files.

The `processed/` and `publication/` directories are created
automatically and are not included in the repository.

## Processing workflow

| Script | Description |
|---|---|
| `run_all.m` | Execution of the complete processing workflow |
| `config.m` | Processing configuration and input directory |
| `A01_inventory.m` | Archive inventory and registration metadata extraction |
| `A02_duplicate_acquisitions.m` | Identification of shared acquisitions and comparison of registration frames |
| `A03_grid_elevations.m` | Single-pass gridding of registered TLS point clouds |
| `A04_vertical_reference.m` | Reconstruction of approximate February vertical reference planes |
| `A05_publication_metadata.m` | Preparation of survey and publication metadata |
| `A06_export_netcdf.m` | Lossless NetCDF export and numerical verification |
| `A07_validate_netcdf.m` | Dataset validation and SHA-256 checksum generation |
| `A08_plot_dataset.m` | Spatial and temporal dataset visualization |
| `compare_reference.m` | Optional numerical comparison with reference NetCDF files |

## Processing methodology

### Point-cloud filtering and registration

Only finite points with classification 0 and a scanner-local
three-dimensional range of up to 200 m are retained.

The original archived scan transformations are applied using
the rotation convention `Rz * Rx * Ry`.

No additional spatial registration or modification of the
original coordinate systems is performed.

### Gridding

The registered point clouds are rasterized onto a regular
0.5 m grid, with grid-cell centers located at integer
multiples of 0.5 m.

Points are assigned to their nearest grid cell. For each
individual scan, the arithmetic mean elevation is calculated
within each occupied cell.

The final grid-cell elevation is calculated as the arithmetic
mean of the contributing scan mean elevations, giving equal
weight to each contributing scan.

The sample standard deviation of individual scan mean
elevations is calculated where at least two scans contribute
to a grid cell.

No spatial interpolation or gap filling is performed.
Unobserved grid cells remain empty.

### Vertical reference

Original registered elevations are retained in all NetCDF files.

Approximate February vertical reference planes are reconstructed
for the ROV/Snow2 and Snow1 coordinate frames using archived
registration information and reflector heights published in
Table 2 of Clemens-Sewall et al. (2024).

Where available, the reference coefficients are included
as NetCDF global attributes.

February-referenced elevation can be calculated as:

    F_reference = elevation - (a + b*x + c*y)

where:

- `a` is `reference_offset_m`;
- `b` is `reference_gradient_x_m_per_m`;
- `c` is `reference_gradient_y_m_per_m`.

These reference planes are provisional. Their applicability
to other survey dates has not been independently validated.
February-referenced elevation should therefore not be
interpreted as validated contemporaneous total freeboard.

No vertical reference correction is applied to the stored
elevation arrays.

## NetCDF file format

Each survey product is stored in a separate NetCDF4 file.

### Variables

| Variable | Description | Units | Data type |
|---|---|---|---|
| `x` | Local ice-fixed x coordinate | m | float64 |
| `y` | Local ice-fixed y coordinate | m | float64 |
| `elevation` | Equal-scan-weighted surface elevation | m | float32 |
| `point_count` | Number of contributing TLS points | 1 | uint32 |
| `scan_count` | Number of contributing TLS scans | 1 | uint16 |
| `scan_elevation_std` | Sample standard deviation of individual scan mean elevations | m | float32 |

The coordinates represent original local ice-fixed coordinate
systems rather than geographically referenced eastings
and northings.

Two-dimensional variables are stored in `(y, x)` order for
conventional NetCDF and Python readers. MATLAB `ncread`
returns these variables in `(x, y)` order.

Unobserved elevations are represented by NaN, and count
variables are zero in unobserved cells.

The `scan_elevation_std` variable is NaN where fewer than
two scans contribute.

### Metadata

Each NetCDF file includes global attributes describing:

- Dataset title, authors, affiliations and contact information.
- Survey identifiers, acquisition dates and approximate locations.
- Original project and registration coordinate frame.
- Gridding methodology and point-cloud filtering.
- Survey coverage and sampling statistics.
- Shared acquisitions.
- Approximate February vertical references, where available.
- Source dataset and associated publication.
- Processing history and scientific limitations.

Approximate survey locations are transcribed from Table B.1
of the original TLS investigator's doctoral thesis.

### Compression

NetCDF files use lossless deflate compression with compression
level 5 and byte shuffling.

No lossy compression or numerical quantization is applied
during NetCDF export.

## Shared acquisitions and excluded observations

The surveys acquired on 6 December 2019 and 6 February 2020
are available in both the ROV/Snow2 and Snow1 registration
frames.

Both versions are retained as separate survey products,
with shared acquisition identifiers allowing users to identify
the corresponding observations.

The MET survey is excluded because its two scans do not
have the required archived registration transformations.

## Dataset validation

The complete processing workflow was successfully executed
against the original 372 GB TLS archive in MATLAB.

All 47 resulting NetCDF files passed:

- File inventory and structural validation.
- Exact numerical comparison with intermediate grids.
- Coordinate and missing-value consistency checks.
- Point count and scan count validation.
- Between-scan standard deviation validation.
- Metadata validation.
- Sampling consistency checks.
- Compression checks.
- Shared acquisition consistency checks.

SHA-256 checksums are generated for every NetCDF file.

The optional `compare_reference.m` function allows numerical
reproducibility to be assessed against an existing set of
reference NetCDF files.

## Scientific limitations

- Individual grid cells are not geographically referenced.
- Survey-level geographic positions are approximate.
- The time zone of the original acquisition timestamps
  has not been independently confirmed.
- The original temporal registration is preserved and may
  contain residual alignment errors.
- Spatial overlap does not necessarily indicate observations
  of the same undeformed physical ice surface.
- Surface returns may include poles, equipment and other
  installations.
- Between-scan elevation standard deviation characterizes
  local agreement between contributing scans and is not
  an estimate of absolute elevation uncertainty.
- The reconstructed February vertical references are
  approximate and do not provide independently validated
  contemporaneous freeboard.

## Authors

**Evgenii Salganik**

Alfred Wegener Institute, Helmholtz Centre for Polar and
Marine Research, Bremerhaven, Germany.

Email: evgenii.salganik@awi.de

**David Clemens-Sewall**

Institute of Arctic and Alpine Research (INSTAAR),
University of Colorado Boulder, Boulder, Colorado, USA.

Email: David.Clemens-Sewall@colorado.edu

## Acknowledgements

We acknowledge the original TLS data contributors and all
participants of the Multidisciplinary drifting Observatory
for the Study of Arctic Climate (MOSAiC) expedition for
their contributions to the collection of the original
observations.

## References and data availability

- Clemens-Sewall et al. (2024). Original MOSAiC terrestrial
  laser scanning data publication.
  [Scientific Data](https://doi.org/10.1038/s41597-023-02882-w).

- Original MOSAiC TLS point-cloud archive.
  [Arctic Data Center](https://arcticdata.io/data/10.18739/A26688K9D/mosaic_lidar_archive/).

The gridded NetCDF dataset is intended for publication
in a separate data repository.

## License

The software license will be specified before public release.

The original TLS observations remain subject to the terms
of their original data publication.
