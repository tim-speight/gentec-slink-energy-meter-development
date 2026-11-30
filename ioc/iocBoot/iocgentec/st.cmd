#!../../bin/linux-x86_64/gentec

## You may have to change gentec to something else
## everywhere it appears in this file

< envPaths

cd "${TOP}"

## Register all support components
dbLoadDatabase "dbd/gentec.dbd"
gentec_registerRecordDeviceDriver pdbbase

epicsEnvSet("STREAM_PROTOCOL_PATH", "$(TOP)/protocols")
epicsEnvSet("PORT","EM")
epicsEnvSet("DEVICE_NAME","GENTEC-EM")
# Transport: set exactly ONE of DEVICE_IP (Ethernet, Lantronix xPort) or
# DEVICE_SERIAL (USB, FT232R). Comment out DEVICE_IP when deploying on USB.
epicsEnvSet("DEVICE_IP","192.168.202.100")
epicsEnvSet("DEVICE_PORT","10001")
# USB: prefer the stable udev name over /dev/ttyUSBn, which can renumber on replug
#epicsEnvSet("DEVICE_SERIAL","/dev/serial/by-id/usb-FTDI_FT232R_USB_UART_<serial>-if00-port0")
epicsEnvSet("STS", "-STS")
epicsEnvSet("TFL", "-TFL")

epicsEnvSet("NUM_CHANNEL", "1")
epicsEnvSet("HEAD1", "Head1")   # use Head1 to load and NOHead1 to not load
epicsEnvSet("HEAD2", "NOHead2")   # use Head2 to load and NOHead2 to not load
epicsEnvSet("HEAD1_NAME", "Head1")
epicsEnvSet("HEAD2_NAME", "DeadLink")

# Data path ~ Value is I/O Intr, one sample per laser pulse from the *CA stream.
# Telemetry rate (EPICS scan menu string); suppressed while any channel streams.
epicsEnvSet("STATUS_SCAN", "5 second")    # :Status background poll; RBVs also refresh on set/stream stop/reconnect
# Over-metering alarm thresholds on :RangeFraction (reading / range full scale)
epicsEnvSet("RANGE_HIGH", "0.8")          # MINOR
epicsEnvSet("RANGE_HIHI", "0.96")          # MAJOR

stringiftest("_USB_NEEDED", "$(DEVICE_SERIAL=)", 2)
stringiftest("_TCP_NEEDED", "$(DEVICE_IP=)", 2)

# Ethernet (xPort serial-to-Ethernet bridge)
$(IF_TCP_NEEDED) drvAsynIPPortConfigure("$(PORT)", "$(DEVICE_IP):$(DEVICE_PORT)")

# USB (FT232R): 921600 8N1 fixed by the S-LINK PC interface, no flow control.
# clocal=Y: the FT232R does not drive CTS/DSR/DCD, so ignore modem lines.
# Terminators are handled in gentecSLink.proto (CR LF), same as Ethernet.
$(IF_USB_NEEDED) drvAsynSerialPortConfigure("$(PORT)", "$(DEVICE_SERIAL)", 0, 0, 0)
$(IF_USB_NEEDED) asynSetOption("$(PORT)", 0, "baud",    "921600")
$(IF_USB_NEEDED) asynSetOption("$(PORT)", 0, "bits",    "8")
$(IF_USB_NEEDED) asynSetOption("$(PORT)", 0, "parity",  "none")
$(IF_USB_NEEDED) asynSetOption("$(PORT)", 0, "stop",    "1")
$(IF_USB_NEEDED) asynSetOption("$(PORT)", 0, "clocal",  "Y")
$(IF_USB_NEEDED) asynSetOption("$(PORT)", 0, "crtscts", "N")
$(IF_USB_NEEDED) asynSetOption("$(PORT)", 0, "ixon",    "N")
$(IF_USB_NEEDED) asynSetOption("$(PORT)", 0, "ixoff",   "N")

# Expose asyn record for connection information
dbLoadRecords("db/asynRecord.db","P=$(DEVICE_NAME):,R=asyn,PORT=$(PORT),ADDR=0,OMAX=256,IMAX=256")

# Conditionally Load the heads for SLINK-2
# HEADn_DETACHED feeds the overall status (trafficLight.db): a loaded head's
# Detached record, or 0 so a NOHeadn position is ignored.
stringiftest("_HEAD1_NEEDED", "$(HEAD1)", 5, "Head1")
epicsEnvSet("HEAD1_DETACHED", "0")
$(IF_HEAD1_NEEDED) epicsEnvSet("HEAD1_DETACHED", "$(DEVICE_NAME):$(HEAD1):Detached")
$(IF_HEAD1_NEEDED) dbLoadRecords("db/channel.db", "device=$(DEVICE_NAME),head=$(HEAD1),channel=1,port=$(PORT), head_name=$(HEAD1_NAME),STATUS_SCAN='$(STATUS_SCAN)'")
$(IF_HEAD1_NEEDED) dbLoadRecords("db/acquisition.db", "device=$(DEVICE_NAME),head=$(HEAD1),channel=1,port=$(PORT),RANGE_HIGH=$(RANGE_HIGH),RANGE_HIHI=$(RANGE_HIHI)")
$(IF_HEAD1_NEEDED) dbLoadRecords("db/rms.db", "device=$(DEVICE_NAME),head=$(HEAD1)")
$(IF_HEAD1_NEEDED) dbLoadRecords("db/headPresence.db", "device=$(DEVICE_NAME),head=$(HEAD1),STATUS_SCAN='$(STATUS_SCAN)'")

stringiftest("_HEAD2_NEEDED", "$(HEAD2)", 5, "Head2")
epicsEnvSet("HEAD2_DETACHED", "0")
$(IF_HEAD2_NEEDED) epicsEnvSet("HEAD2_DETACHED", "$(DEVICE_NAME):$(HEAD2):Detached")
$(IF_HEAD2_NEEDED) dbLoadRecords("db/channel.db", "device=$(DEVICE_NAME),head=$(HEAD2),channel=2,port=$(PORT), head_name=$(HEAD2_NAME),STATUS_SCAN='$(STATUS_SCAN)'")
$(IF_HEAD2_NEEDED) dbLoadRecords("db/acquisition.db", "device=$(DEVICE_NAME),head=$(HEAD2),channel=2,port=$(PORT),RANGE_HIGH=$(RANGE_HIGH),RANGE_HIHI=$(RANGE_HIHI)")
$(IF_HEAD2_NEEDED) dbLoadRecords("db/rms.db", "device=$(DEVICE_NAME),head=$(HEAD2)")
$(IF_HEAD2_NEEDED) dbLoadRecords("db/headPresence.db", "device=$(DEVICE_NAME),head=$(HEAD2),STATUS_SCAN='$(STATUS_SCAN)'")

# Commissioned graphing range and DataAcquisition ALIAS, one row per head (edit values in head.substitutions).
# Loaded after acquisition.db: the ALIAS targets (CalibratedValue/ScaledValue) must already exist.
# HEADn_SKIP comments out the aliases of a NOHeadn row.
dbLoadTemplate("$(TOP)/iocBoot/iocgentec/head.substitutions", "device=$(DEVICE_NAME),HEAD1=$(HEAD1),HEAD2=$(HEAD2),HEAD1_SKIP=$(IF_HEAD1_NEEDED),HEAD2_SKIP=$(IF_HEAD2_NEEDED)")

dbLoadRecords("db/slink.db", "device=$(DEVICE_NAME),port=$(PORT)")

#Connection state and monitoring
dbLoadRecords("db/iocAdminSoft.db", "IOC=$(DEVICE_NAME)$(STS)")
# OverallStatus: Disconnected (asyn.CNCT) / Connected / ControllerDown (loaded head detached).
# $(DEVICE_NAME)$(TFL)_OK (1 = Connected) and _HB (heartbeat alias) are the MPS PLC names.
dbLoadRecords("db/trafficLight.db", "device=$(DEVICE_NAME), TFL-PREFIX=$(DEVICE_NAME)$(TFL), TFL=$(TFL), HEAD1_DETACHED=$(HEAD1_DETACHED), HEAD2_DETACHED=$(HEAD2_DETACHED)")
dbLoadRecords("db/heartbeat.db", "device=$(DEVICE_NAME), TFL-PREFIX=$(DEVICE_NAME)$(TFL)")

#autosave
set_savefile_path("$(TOP)/autoSaveRestore")
set_requestfile_path("$(TOP)/autoSaveRestore")
set_pass0_restoreFile("energy_meter_two_heads.sav")
set_pass1_restoreFile("energy_meter_two_heads.sav")

# deploy machine protection if needed 
epicsEnvSet("MPS_DEPLOYMENT_SCRIPT", "NoMPS")
< ${TOP}/iocBoot/${IOC}/${MPS_DEPLOYMENT_SCRIPT}

cd ${TOP}/iocBoot/${IOC}

iocInit

## Start any sequence programs
#seq sncxxx,"user=swdev"

#Live comms - Debugging
#asynSetTraceMask("$(PORT)",-1,0x9)
#asynSetTraceIOMask("$(PORT)",-1,0x2)

# Stop acquisition at the hardware (*CS) to avoid undefined state on IOC reboot
#epicsThreadSleep(1)
$(IF_HEAD1_NEEDED) dbpf $(DEVICE_NAME):$(HEAD1):StopAcquisition.PROC 1
$(IF_HEAD2_NEEDED) dbpf $(DEVICE_NAME):$(HEAD2):StopAcquisition.PROC 1
#epicsThreadSleep(1)

# autosave monitor set, 5 sec period
create_monitor_set("energy_meter_two_heads.req", 5, "HEAD1=$(DEVICE_NAME):$(HEAD1), HEAD2=$(DEVICE_NAME):$(HEAD2)")

epicsThreadSleep(1)
