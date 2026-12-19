onerror {quit -code 1 -f}
vlib work
vlog $::env(ELEVATOR_SOURCE)
vlog $::env(ELEVATOR_TESTBENCH)
vsim -voptargs=+acc work.tb_phone_bridge
# Each batch advances 100 ms of simulated time.
set wall_start [clock milliseconds]
set ticks 0
while {1} {
    run 100 ms
    incr ticks
    set remaining [expr {$wall_start + $ticks * 100 - [clock milliseconds]}]
    if {$remaining > 0} {after $remaining}
}
