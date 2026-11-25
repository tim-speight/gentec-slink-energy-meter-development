# slink energymeter

slink-energy-meter repository is destined for Gentec-EO PC S-Link with a 1 port or two port head.


## Installation

### IOC
Before installation make sure that you have installed EPICS properly. Dependencies: ASYN, STREAM, AUTOSAVE, CALC, SSCAN, IOCSTATS, UTILITIES, OPCUA (see `ioc/configure/RELEASE`), plus PVA/QSRV from EPICS base and libpcre (`PCRE_LIB` in `ioc/configure/CONFIG_SITE`).

```sh
make
```

When it's done, IOC is ready to use from st.cmd. You will need to setup a procServ service runner and template from st.cmd
To start IOC:

```sh
cd ioc/iocBoot/iocgentec
./st.cmd
```

### st.cmd environment variables

| Variable | Default | Purpose |
|---|---|---|
| `STATUS_SCAN` | `5 second` | Background poll of `:Status`, suppressed while any channel streams. RBVs are also refreshed after any setter, when streaming stops and on asyn reconnect |
| `RANGE_HIGH` | `0.9` | MINOR alarm on `:RangeFraction` (reading / range full scale) |
| `RANGE_HIHI` | `1.0` | MAJOR alarm on `:RangeFraction` (over-metering / saturation) |

`channel.db` also takes `RESET_SETTLE` (default `2`, seconds): the wait after a device reset (`$(device):reset`, `*RST`) before each head re-applies its settings. Not passed from `st.cmd`; set it on the `channel.db` load line if the S-LINK needs longer after `*RST`.

### Device reset
`*RST` returns the S-LINK to its defaults. After each reset (`$(device):ResetCount` increments), every loaded head waits `RESET_SETTLE`, then returns to its commissioned state and is left Stopped:

```
*CS<n>                 StopAcquisition
*EM<n><0|1>            energy mode from the head's MEASUREMENT: Energy -> 1, Power -> 0
*TL<n>...              commissioned TRIGLEV (format from set_triglev)
```

Acquisition does not restart on its own. Check `EnergyMode_RBV` / `TrigLev_RBV`, then press Start.

Heads not loaded (`HEADn=NOHeadn`) are not touched. Scale and wavelength are not re-applied.

Commissioned per head in `ioc/iocBoot/iocgentec/head.substitutions`: base unit (`EGU`), Energy/Power intent (`MEASUREMENT`, readable as `$(device):$(head):CommissionedMeasurement`), trigger level (`TRIGLEV`), metering mode (`METERING`), graphing range (`GS_LOW`/`GS_HIGH`).

### Acquisition model
`StartAcquisition` / `StopAcquisition` drive the hardware (`*SS…1`, `*VNP`, `*CA` / `*CS`). In streaming mode the S-LINK pushes one ASCII line per laser pulse; `:Value` is `I/O Intr` and processes once per pulse. While any channel streams (`$(device):Streaming` = 1), solicited reads on the shared port (status, name, serial, range) are suppressed, and the setters that need `*CS` first (scale, scale up/down, external trigger, energy mode) are disabled on the streaming head.

### Metering mode (commissioned per head)
`METERING` and `SCAN_RATE` in `head.substitutions` select how `:Value` is fed. `:Value` stays `I/O Intr` in both modes, so its downstream chain and PV names are unchanged.

| `METERING` | Start sends | Data path | `$(device):Streaming` |
|---|---|---|---|
| `Reactive` (default) | `*SS…1`, `*VNP`, `*CA` | S-LINK pushes one line per pulse | 1 while Started (status polls suppressed) |
| `Proactive` | `*SS…1`, `*VNM`, `*CA` | `:PollValue` sends `*CV` every `SCAN_RATE` s (`1`, `10`; `0` = don't scan); `:Value` parses the reply | 0 (status polls continue) |

`*VNP`/`*VNM` are global on the S-LINK, so both heads must be commissioned with the same `METERING`.

### Readback aliases
`Wavelength_RBV`, `Scale_RBV` (scale string, e.g. `10nJ`), `TrigLev_RBV`, `Attenuator_RBV`, `ExtTrig_RBV`, `Anticipation_RBV`, `EnergyMode_RBV` alias the existing readback records; the original names are unchanged.
