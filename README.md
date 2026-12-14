# MOSAiC TLS gridded surface elevations

MATLAB workflow for generating 0.5 m gridded surface elevations from terrestrial laser scanning (TLS) observations of Arctic sea ice during the MOSAiC expedition.

## Dataset

| Parameter | Value |
|---|---:|
| Observation period | October 2019 – May 2020 |
| Grid resolution | 0.5 m |
| Survey products | 47 |
| Distinct acquisition sets | 45 |
| Distinct registered scans | 276 |
| Summed observed area | 9.52 km² |
| Original archive size | 372 GB |
| Gridded dataset size | 243 MB |
| Output format | NetCDF4 |

## Spatial and temporal coverage

![Spatial overview](figures/TLS_spatial_overview.png)

![Temporal overview](figures/TLS_temporal_overview.png)

![Spatial repeat coverage](figures/TLS_spatial_repeat_coverage.png)

## Requirements

- MATLAB
- [Original MOSAiC TLS archive](https://arcticdata.io/data/10.18739/A26688K9D/mosaic_lidar_archive/)

## Usage

1. Download the original TLS archive, preserving its directory structure.
2. Set the archive location in `config.m`:

   ```matlab
   cfg.dataDir = 'D:\TLS';
   ```

3. Run `run_all.m` in MATLAB.

The workflow generates intermediate results in `processed/`, NetCDF files in `publication/netcdf/`, and overview figures in `figures/`.

MATLAB and Python examples for reading the NetCDF files are provided in `examples/`.

Overview figures can be regenerated independently using `A08_plot_dataset.m`, with bundled [cmocean colormaps](https://doi.org/10.5670/oceanog.2016.66).

## Processing workflow

| Script | Description |
|---|---|
| `A01_inventory.m` | Archive inventory |
| `A02_duplicate_acquisitions.m` | Duplicate acquisition analysis |
| `A03_grid_elevations.m` | Point-cloud gridding |
| `A04_vertical_reference.m` | Vertical reference reconstruction |
| `A05_publication_metadata.m` | Metadata preparation |
| `A06_export_netcdf.m` | NetCDF export |
| `A07_validate_netcdf.m` | Dataset validation |
| `A08_plot_dataset.m` | Dataset visualization |

## Processing methodology

- Retain finite points with classification 0 and scanner-local range ≤200 m.
- Apply the original registration transformations.
- Assign points to the nearest 0.5 m grid cell.
- Calculate cell elevations using equal weighting of contributing scan means.
- Preserve both registration-frame versions of shared acquisitions.

No additional registration, interpolation or gap filling is applied.

## NetCDF variables

| Variable | Description | Units |
|---|---|---|
| `x` | Local X coordinate | m |
| `y` | Local Y coordinate | m |
| `elevation` | Mean surface elevation | m |
| `point_count` | Number of contributing points | 1 |
| `scan_count` | Number of contributing scans | 1 |
| `scan_elevation_std` | Standard deviation of contributing scan mean elevations | m |

## Vertical reference

Original registered elevations are preserved. Approximate February reference planes for ROV/Snow2 (4 February) and Snow1 (6 February) are reconstructed using reflector heights from Table 2 of [Clemens-Sewall et al. (2024)](https://doi.org/10.1038/s41597-023-02882-w). The original reference is the surface of a recently frozen lead, approximating the sea surface.

February-referenced elevation can be calculated as:

```
F = elevation - (a + b*x + c*y)
```

The coefficients are stored as `reference_offset_m`, `reference_gradient_x_m_per_m` and `reference_gradient_y_m_per_m`.

These fixed references do not provide independently validated absolute freeboard for individual survey dates. Temporal comparisons may be affected by registration uncertainties and sea-ice deformation, particularly in Snow1, where fine-scale vertical alignment was not applied.

## Validation

All exported NetCDF variables are checked against the intermediate gridded data. Dataset inventories, validation summaries and SHA-256 checksums are generated automatically.

## Original data

[Clemens-Sewall et al. (2024), Scientific Data](https://doi.org/10.1038/s41597-023-02882-w)

[Arctic Data Center — MOSAiC TLS archive](https://arcticdata.io/data/10.18739/A26688K9D/mosaic_lidar_archive/)

## Authors

- **Evgenii Salganik** — Alfred Wegener Institute, evgenii.salganik@awi.de
- **David Clemens-Sewall** — INSTAAR, University of Colorado Boulder, David.Clemens-Sewall@colorado.edu
