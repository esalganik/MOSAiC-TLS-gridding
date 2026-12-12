"""Read a survey file: python read_netcdf.py path/to/survey.nc"""
import sys
import xarray as xr
import matplotlib.pyplot as plt
with xr.open_dataset(sys.argv[1]) as ds:
    assert ds.elevation.dims == ('y', 'x')
    ds.elevation.plot()
    plt.gca().set_aspect('equal')
    plt.show()
