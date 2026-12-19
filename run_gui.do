onerror {puts "Demo setup failed. See the error above."}
vlib work
vlog $::env(ELEVATOR_SOURCE)
vlog $::env(ELEVATOR_TESTBENCH)
vsim -t 1ps -voptargs=+acc work.tb_phone_bridge
view wave
add wave -divider {UART input}
add wave sim:/tb_phone_bridge/reset
add wave sim:/tb_phone_bridge/rx
add wave -radix hex sim:/tb_phone_bridge/dut/rx_data
add wave sim:/tb_phone_bridge/dut/rx_ready
add wave -radix unsigned sim:/tb_phone_bridge/dut/floor_cmd
add wave -divider {Elevator}
add wave -radix unsigned sim:/tb_phone_bridge/current_floor
add wave -radix binary sim:/tb_phone_bridge/dut/sch_inst/pending
add wave -radix unsigned sim:/tb_phone_bridge/dut/active_target
add wave sim:/tb_phone_bridge/dut/moving
add wave sim:/tb_phone_bridge/dut/direction
add wave sim:/tb_phone_bridge/door_open
add wave -radix unsigned sim:/tb_phone_bridge/dut/fsm_inst/state
add wave -divider {UART output}
add wave sim:/tb_phone_bridge/tx
add wave -radix hex sim:/tb_phone_bridge/dut/tx_inst/tx_data
add wave -radix hex sim:/tb_phone_bridge/phone_byte
add wave sim:/tb_phone_bridge/phone_ready

# Larger batches reduce repeated GUI/run overhead. The log measures pacing.
set ::demo_running 1
set ::demo_follow 1
set ::demo_ticks 0
set ::demo_wall_start [clock milliseconds]
puts "Live phone simulation started. Press Ctrl+C in the launcher to stop."
while {$::demo_running} {
    if {[catch {run 500 ms} err]} {
        set ::demo_running 0
        puts "Live simulation paused: $err"
        break
    }
    incr ::demo_ticks
    if {$::demo_follow && ($::demo_ticks % 4 == 0 || $::demo_ticks == 1)} {
        # Each batch is 500 ms. Time resolution is 1 ps.
        set right [expr {$::demo_ticks * 500000000000}]
        set left [expr {max(0, $right - 1000000000000)}]
        catch {wave zoom range $left $right}
    }
    update
    set remaining [expr {$::demo_wall_start + $::demo_ticks * 500 - [clock milliseconds]}]
    if {$remaining > 0} {after $remaining}
    if {$::demo_ticks % 10 == 0} {
        set wall_ms [expr {[clock milliseconds] - $::demo_wall_start}]
        set log [open "pace.log" a]
        puts $log "sim_seconds=[expr {$::demo_ticks / 2.0}] wall_seconds=[expr {$wall_ms / 1000.0}]"
        close $log
    }
}
