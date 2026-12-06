# SPDX-License-Identifier: Apache-2.0
#
# Power-grid check after Project.ExtendPowerStripes (see
# librelane_plugin_jsasic_pdn.py). The same check_power_grid call as
# LibreLane's pdn.tcl, on the grid as it stands after the stripes have been
# run across the memory blocks.
source $::env(SCRIPTS_DIR)/openroad/common/io.tcl
read_current_odb

# The supply nets are taken from the database (special nets marked POWER or
# GROUND), which is where the generator put them.
set supply_nets [list]
foreach db_net [[ord::get_db_block] getNets] {
    set sig [$db_net getSigType]
    if { $sig == "POWER" || $sig == "GROUND" } {
        lappend supply_nets [$db_net getName]
    }
}
foreach {net} $supply_nets {
    set report_file $::env(STEP_DIR)/$net-grid-errors.rpt
    set f [open $report_file "w"]
    puts $f ""
    close $f
    if { [catch {check_power_grid -net $net -error_file $report_file} err] } {
        puts stderr "\[WARNING\] Grid check for $net failed: $err"
    }
}
