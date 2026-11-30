TOP=../..
include $(TOP)/configure/CONFIG
#----------------------------------------
#  ADD MACRO DEFINITIONS AFTER THIS LINE

#----------------------------------------------------
#  Optimization of db files using dbst (DEFAULT: NO)
#DB_OPT = YES

#----------------------------------------------------
# Create and install (or just install) into <top>/db
# databases, templates, substitutions like this
DB += slink.db
DB += head.template
DB += channel.db
DB += acquisition.db
DB += rms.db
DB += heartbeat.db
DB += trafficLight.db
DB += headPresence.db

DB_INSTALLS += $(ASYN)/db/asynRecord.db
DB_INSTALLS += $(IOCSTATS)/db/iocAdminSoft.db

#----------------------------------------------------
# If <anyname>.db template is not named <anyname>*.template add
# <anyname>_template = <templatename>

include $(TOP)/configure/RULES
#----------------------------------------
#  ADD RULES AFTER THIS LINE

