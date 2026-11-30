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
| `DEVICE_IP` / `DEVICE_PORT` | `192.168.202.100` / `10001` | Ethernet transport via the S-LINK's internal Lantronix xPort. Set this **or** `DEVICE_SERIAL`, not both |
| `DEVICE_SERIAL` | unset | USB transport (FT232R), e.g. `/dev/serial/by-id/usb-FTDI_FT232R_USB_UART_<serial>-if00-port0`. Port fixed at 921600 8N1, no flow control, `clocal=Y`. Comment out `DEVICE_IP` when used |
| `STATUS_SCAN` | `5 second` | Background poll of `:Status`, suppressed while any channel streams. RBVs are also refreshed after any setter, when streaming stops and on asyn reconnect |
| `RANGE_HIGH` | `0.9` | MINOR alarm on `:RangeFraction` (reading / range full scale) |
| `RANGE_HIHI` | `1.0` | MAJOR alarm on `:RangeFraction` (over-metering / saturation) |

`acquisition.db` also takes `ZERO_RUN` (default `5`): consecutive zero readings that latch `:ZeroLock`. Not passed from `st.cmd`.

### Over-metering state (per head)
`:RangeFraction` alarms only while the reading is high. These PVs latch the event so it can't be missed. Clear a latch by writing `0` to it. Each latch's timestamp is its most recent event.

| PV | Meaning |
|---|---|
| `:OverMeter` | MAJOR, latched: a reading reached `RangeFraction.HIHI` (`RANGE_HIHI`) of full scale |
| `:OverMeterLevel` | Range fraction of the last over-range reading (e.g. `1.40` = 140 % of scale) |
| `:OverMeterCount` | Over-range pulses since IOC start |
| `:ZeroLock` | MAJOR, latched: `ZERO_RUN` consecutive readings of exactly 0. Only active in energy mode with Reactive metering, where a line is only sent for a real pulse |
| `:ZeroRun` | Current run of consecutive zero readings |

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

Commissioned per head in `ioc/iocBoot/iocgentec/head.substitutions`: scale unit (`EGU`, e.g. `mJ`), Energy/Power intent (`MEASUREMENT`, readable as `$(device):$(head):CommissionedMeasurement`), trigger level (`TRIGLEV`), metering mode (`METERING`), graphing range in that unit (`GS_LOW`/`GS_HIGH`).

### Units follow the hardware scale
The S-LINK reports readings in base SI (J/W). The hardware scale (`:Scale`, read back from `*ST`) is the source of truth. On every scale readback, `:UnitConvert` (aSub `scaleUnits`, `scale_mapper.c`) does the following:

- Sets `:Value.ASLO` (StreamDevice applies it to the `%g` reading) and the EGU of `:Value`, `:CalibratedValue` and `:PollValue` to the live range unit. For example, the 1 mJ range gives `mJ` and the 1 J range gives `J`.
- Rescales `GS_LOW`/`GS_HIGH` from the commissioned EGU into `:CalibratedValue` `LOPR`/`HOPR`.

`:RangeFraction`, `:CalibratedValue`, `:measurement` and the RMS statistics are all in the live unit (realtime display).

`:ScaledValue` is the DataAcquisition destination metric. It is always in the commissioned `EGU` from `head.substitutions` (`PREC` 4), whatever the range: `CalibratedValue` × `UnitConvert.VALF` (live → commissioned factor). Its EGU is fixed (`UnitConvert.VALG`) and its `LOPR`/`HOPR` are `GS_LOW`/`GS_HIGH` as written. Archive `:ScaledValue` for unit-stable history. `MultiplierFactor` is unitless. `OffsetFactor` is in the live unit. Archived values change unit when the scale changes; the EGU tells you which unit applies. Before the first scale readback the commissioned unit is used. Reset the RMS statistics after a scale change, otherwise they mix units.

### Acquisition model
`StartAcquisition` / `StopAcquisition` drive the hardware (`*SS…1`, `*VNP`, `*CA` / `*CS`). In streaming mode the S-LINK pushes one ASCII line per laser pulse; `:Value` is `I/O Intr` and processes once per pulse. While any channel streams (`$(device):Streaming` = 1), solicited reads on the shared port (status, name, serial, range) are suppressed, and the setters that need `*CS` first (scale, scale up/down, external trigger, energy mode) are disabled on the streaming head.

### Metering mode (commissioned per head)
`METERING` and `SCAN_RATE` in `head.substitutions` select how `:Value` is fed. `:Value` stays `I/O Intr` in both modes, so its downstream chain and PV names are unchanged.

| `METERING` | Start sends | Data path | `$(device):Streaming` |
|---|---|---|---|
| `Reactive` (default) | `*SS…1`, `*VNP`, `*CA` | S-LINK pushes one line per pulse | 1 while Started (status polls suppressed) |
| `Proactive` | `*SS…1`, `*VNM`, `*CA` | `:PollValue` sends `*CV` at the `SCAN_RATE` scan menu choice (`"1 second"`, `"10 second"`; `"Passive"` = don't scan); `:Value` parses the reply | 0 (status polls continue) |

`*VNP`/`*VNM` are global on the S-LINK, so both heads must be commissioned with the same `METERING`.

### Overall status (trafficLight.db, headPresence.db)
`$(DEVICE_NAME)$(TFL):OverallStatus`, evaluated every second:

| Value | State | Condition |
|---|---|---|
| 0 | `Disconnected` | `$(DEVICE_NAME):asyn.CNCT` not connected (TCP/IP down, or manual asyn Disconnect) |
| 2 | `ControllerDown` (MAJOR) | Connected, but a loaded head's `:Detached` = 1 |
| 1 | `Connected` | Healthy |

- `:Detached` (per loaded head) = 1 when the last `*NA` read failed or timed out (`:Name` INVALID) or the reply was empty. It is 1 at startup until the first good read. `:NamePoll` re-reads `:Name` at `STATUS_SCAN` while no channel streams. During Reactive streaming the last result is held.
- `NOHeadn` positions are ignored: st.cmd sets `HEADn_DETACHED` to `0`.
- MPS PLC names: `$(DEVICE_NAME)$(TFL)_OK` (bi, 1 only when `Connected`, MAJOR when 0) and `$(DEVICE_NAME)$(TFL)_HB` (alias of `$(DEVICE_NAME):HEARTBEAT`, toggles 0/1 at 1 Hz).

### DataAcquisition alias (head.substitutions `ALIAS`)
For each loaded head, `$(ALIAS):CalibratedValue` and `$(ALIAS):ScaledValue` alias `$(DEVICE_NAME):$(head):CalibratedValue` / `:ScaledValue`. Example: `FAC-EAR-D-EMH-1:CalibratedValue`. st.cmd loads `head.substitutions` after `acquisition.db` (alias targets must exist) and passes `HEADn_SKIP` (`""` loaded, `#` for `NOHeadn`). If `HEADn_SKIP` is not passed, no alias is created.

### Readback aliases
`Wavelength_RBV`, `Scale_RBV` (scale string, e.g. `10nJ`), `TrigLev_RBV`, `Attenuator_RBV`, `ExtTrig_RBV`, `Anticipation_RBV`, `EnergyMode_RBV` alias the existing readback records; the original names are unchanged.
