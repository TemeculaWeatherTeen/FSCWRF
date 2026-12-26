# FSCWRF — Southwest U.S. and Eastern Pacific WRF Forecast Model

FSCWRF is a regional numerical weather prediction project built around the **Weather Research and Forecasting (WRF) model, Advanced Research WRF (ARW) core**. The workflow uses the **WRF Preprocessing System (WPS)** to prepare NOAA GFS initial and lateral-boundary conditions, then runs WRF over a custom Southwest U.S. and eastern Pacific domain.

## Model configuration

- **Forecast model:** WRF-ARW
- **Preprocessing:** WPS (Ungrib and Metgrid)
- **Domain:** Southwest United States and eastern Pacific, approximately 136°W–113°W and 29°N–38°N
- **Map projection:** Lambert conformal
- **Horizontal grid spacing:** 15 km
- **Grid dimensions:** 135 × 63 horizontal points
- **Vertical levels:** 45
- **Time step:** 90 seconds
- **Initial conditions and lateral boundaries:** NOAA GFS 0.25° GRIB2
- **Boundary update interval:** 3 hours
- **Forecast length:** 168 hours (7 days)

The GFS data provide the initial atmospheric state and time-varying lateral boundary conditions. WPS processes those data for the configured regional grid, and WRF-ARW performs the regional atmospheric simulation.

## Automated forecast schedule

GitHub Actions is configured to start a forecast four times daily:

| UTC cycle | Forecast length |
| --- | ---: |
| 00Z | 168 hours |
| 06Z | 168 hours |
| 12Z | 168 hours |
| 18Z | 168 hours |

Each scheduled run selects an available GFS cycle, downloads the required 3-hourly files from forecast hour 000 through 168, preprocesses the data, and runs WRF. The workflow can also be started manually from the **Actions** tab; manual runs support selecting a cycle and forecast length.

GitHub Actions scheduled workflows run from the repository's default branch. Actual start times can be delayed by GitHub Actions scheduling and runner availability.

## Outputs and publishing

The workflow is designed to produce and publish:

- Forecast-hour plots and imagery
- Interactive map layers generated from WRF output
- Live run progress and available output files on the `live` branch
- Completed forecast website through GitHub Pages
- Downloadable run artifacts, including model output and logs

The live publisher can update the `live` branch while WRF is running. The completed website and artifacts are published by the workflow after the model run.

## Running the forecast manually

1. Open the repository's **Actions** tab.
2. Select **forecast**.
3. Choose **Run workflow**.
4. Optionally provide a GFS cycle in `YYYYMMDDHH` format.
5. Choose the forecast length. The default is **168 hours**.
6. Start the workflow and monitor its job logs.

## Project status

The repository contains a WRF/WPS execution workflow and a configured 15-km regional domain. The scheduled 168-hour workflow and live-publishing path are configured in GitHub Actions, but a complete seven-day run must succeed before the forecast system can be considered fully operational. Forecast quality and performance should be evaluated against observations and operational model guidance.

## Main project components

- `.github/workflows/forecast.yml` — build, scheduled/manual execution, artifact upload, and Pages deployment
- `config/domain.env` — WRF domain and run settings
- `config/namelist.wps.template` — WPS configuration template
- `config/namelist.input.template` — WRF namelist template
- `scripts/gfs.sh` — GFS cycle selection and input downloads
- `scripts/run_forecast.sh` — WPS preprocessing and WRF execution
- `scripts/publish_wrf_live.sh` — live output publishing
- `scripts/plot.py` and `scripts/tiles.py` — forecast visualization and map tile generation
- `web/` — forecast website pages

## Upstream references

- [WRF Model](https://github.com/wrf-model/WRF)
- [WRF documentation](https://www2.mmm.ucar.edu/wrf/users/)
- [WRF Preprocessing System (WPS)](https://github.com/wrf-model/WPS)
- [NOAA Global Forecast System (GFS)](https://www.ncei.noaa.gov/products/weather-climate-models/global-forecast)
