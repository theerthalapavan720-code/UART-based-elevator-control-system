	imescale 1ns/1ps

module top_uart_elevator #(
    parameter CLK_HZ = 100_000_000,
    parameter BAUD = 9600,
    parameter CLKS_PER_BIT = (CLK_HZ + BAUD/2) / BAUD,
    parameter START_CYCLES = CLK_HZ / 2,
    parameter MOVE_CYCLES = CLK_HZ * 3,
    parameter SETTLE_CYCLES = CLK_HZ / 2,
    parameter OPEN_CYCLES = (CLK_HZ / 2) * 5,
    parameter WAIT_CYCLES = CLK_HZ * 5,
    parameter CLOSE_CYCLES = (CLK_HZ / 10) * 27
)(
    input clk,
    input reset,
    input rx,
    output tx,
    output [6:0] seg,
    output [3:0] current_floor,
    output door_open
);

wire [7:0] rx_data;
wire rx_ready, cmd_valid;
wire [3:0] floor_cmd, target, active_target;
wire sched_valid, elevator_ready, route_active, served;
wire direction, moving;
wire [2:0] status_state;
wire tx_send, tx_busy;
wire [7:0] tx_byte;
wire [7:0] status_flags = {5'b0, door_open, direction, moving};

uart_rx #(.CLKS_PER_BIT(CLKS_PER_BIT)) rx_inst (
    .clk(clk), .reset(reset), .rx(rx), .data(rx_data), .ready(rx_ready)
);
command_decoder dec_inst (.data(rx_data), .floor(floor_cmd), .valid(cmd_valid));
pending_scheduler sch_inst (
    .clk(clk), .reset(reset), .request_valid(rx_ready && cmd_valid),
    .request_floor(floor_cmd), .current_floor(current_floor),
    .ready(elevator_ready), .route_active(route_active), .direction_up(direction),
    .active_target(active_target), .served(served),
    .next_floor(target), .valid(sched_valid)
);
elevator_fsm #(
    .START_CYCLES(START_CYCLES), .MOVE_CYCLES(MOVE_CYCLES),
    .SETTLE_CYCLES(SETTLE_CYCLES), .OPEN_CYCLES(OPEN_CYCLES),
    .WAIT_CYCLES(WAIT_CYCLES), .CLOSE_CYCLES(CLOSE_CYCLES)
) fsm_inst (
    .clk(clk), .reset(reset), .target(target), .valid(sched_valid),
    .current_floor(current_floor), .direction(direction), .moving(moving),
    .door_open(door_open), .ready(elevator_ready), .status_state(status_state),
    .route_active(route_active), .active_target(active_target), .served(served)
);
display disp_inst (.floor(current_floor), .seg(seg));

// Send a consistent status snapshot on reset and whenever it changes.
status_sender status_inst (
    .clk(clk), .reset(reset), .floor(current_floor), .state(status_state),
    .flags(status_flags), .tx_busy(tx_busy), .send(tx_send), .data(tx_byte)
);
uart_tx #(.CLKS_PER_BIT(CLKS_PER_BIT)) tx_inst (
    .clk(clk), .reset(reset), .send(tx_send), .data(tx_byte),
    .tx(tx), .busy(tx_busy)
);
endmodule

