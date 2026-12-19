`timescale 1ns/1ps

// Educational FPGA model. Default timing assumes a 100 MHz clock.
// The testbench overrides the timing counters for a short simulation.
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

module uart_rx #(parameter CLKS_PER_BIT = 10417)(
    input clk, input reset, input rx,
    output reg [7:0] data, output reg ready
);
localparam IDLE=0, START=1, DATA=2, STOP=3;
reg [1:0] state;
reg [31:0] clk_count;
reg [2:0] bit_index;
reg [7:0] rx_shift;
reg rx_meta, rx_sync;

always @(posedge clk) begin
    if (reset) begin
        rx_meta <= 1;
        rx_sync <= 1;
    end else begin
        rx_meta <= rx;
        rx_sync <= rx_meta;
    end
end
always @(posedge clk) begin
    if (reset) begin
        state <= IDLE;
        clk_count <= 0;
        bit_index <= 0;
        rx_shift <= 0;
        data <= 0;
        ready <= 0;
    end else begin
        ready <= 0;
        case (state)
            IDLE: begin
                clk_count <= 0;
                if (!rx_sync) state <= START;
            end
            START: begin
                if (clk_count == (CLKS_PER_BIT/2)-1) begin
                    clk_count <= 0;
                    if (!rx_sync) begin
                        bit_index <= 0;
                        state <= DATA;
                    end else state <= IDLE;
                end else clk_count <= clk_count + 1'b1;
            end
            DATA: begin
                if (clk_count == CLKS_PER_BIT-1) begin
                    clk_count <= 0;
                    rx_shift[bit_index] <= rx_sync;
                    if (bit_index == 7) state <= STOP;
                    else bit_index <= bit_index + 1'b1;
                end else clk_count <= clk_count + 1'b1;
            end
            STOP: begin
                if (clk_count == CLKS_PER_BIT-1) begin
                    clk_count <= 0;
                    state <= IDLE;
                    if (rx_sync) begin
                        data <= rx_shift;
                        ready <= 1;
                    end
                end else clk_count <= clk_count + 1'b1;
            end
            default: state <= IDLE;
        endcase
    end
end
endmodule

module command_decoder(
    input [7:0] data, output reg [3:0] floor, output reg valid
);
always @(*) begin
    if (data >= 8'h30 && data <= 8'h39) begin
        floor = data[3:0];
        valid = 1;
    end else begin
        floor = 0;
        valid = 0;
    end
end
endmodule

// One bit per requested floor. Repeated calls for the same floor are merged.
module pending_scheduler(
    input clk, input reset, input request_valid, input [3:0] request_floor,
    input [3:0] current_floor, input ready, input route_active,
    input direction_up, input [3:0] active_target, input served,
    output reg [3:0] next_floor, output reg valid
);
reg [9:0] pending;
wire [9:0] request_mask = (request_valid && request_floor < 10)
                         ? (10'b1 << request_floor) : 10'b0;
wire [9:0] served_mask = served ? (10'b1 << current_floor) : 10'b0;
always @(posedge clk) begin
    if (reset) pending <= 0;
    else pending <= (pending | request_mask) & ~served_mask;
end

integer i, distance, score, best_score;
always @(*) begin
    valid = 0;
    next_floor = current_floor;
    best_score = 100;
    distance = 0;
    score = 0;
    for (i = 0; i < 10; i = i + 1) begin
        if (pending[i] && !reset) begin
            if (i >= current_floor) distance = i - current_floor;
            else distance = current_floor - i;
            if (ready) begin
                // Serve this floor first, then prefer the existing direction.
                if (i == current_floor) score = 0;
                else if ((direction_up && i > current_floor) ||
                         (!direction_up && i < current_floor)) score = 1 + distance;
                else score = 11 + distance;
                if (score < best_score) begin
                    best_score = score;
                    next_floor = i;
                    valid = 1;
                end
            end else if (route_active &&
                ((direction_up && i > current_floor && i < active_target) ||
                 (!direction_up && i < current_floor && i > active_target))) begin
                // Retarget to the nearest pending floor ahead of the car.
                if (distance < best_score) begin
                    best_score = distance;
                    next_floor = i;
                    valid = 1;
                end
            end
        end
    end
end
endmodule

module elevator_fsm #(
    parameter START_CYCLES = 50_000_000,
    parameter MOVE_CYCLES = 300_000_000,
    parameter SETTLE_CYCLES = 50_000_000,
    parameter OPEN_CYCLES = 250_000_000,
    parameter WAIT_CYCLES = 500_000_000,
    parameter CLOSE_CYCLES = 270_000_000
)(
    input clk, input reset, input [3:0] target, input valid,
    output reg [3:0] current_floor, output reg direction,
    output moving, output door_open, output ready, output [2:0] status_state,
    output route_active, output [3:0] active_target, output served
);
// All cycle parameters must be positive and fit in 32 bits.
localparam IDLE=0, START_WAIT=1, MOVE=2, SETTLE=3,
           DOOR_OPENING=4, DOOR_WAIT=5, DOOR_CLOSING=6;
reg [2:0] state;
reg [31:0] timer;
reg [3:0] target_reg;
assign status_state = state;
assign ready = (state == IDLE);
assign route_active = (state == START_WAIT || state == MOVE);
assign active_target = target_reg;
assign served = (state == SETTLE && timer == 0);
wire [3:0] effective_target = valid ? target : target_reg;
assign moving = (state == MOVE);
// High while the simulated door is fully open.
assign door_open = (state == DOOR_WAIT);

always @(posedge clk) begin
    if (reset) begin
        state <= IDLE;
        timer <= 0;
        current_floor <= 0;
        target_reg <= 0;
        direction <= 1;
    end else begin
        case (state)
            IDLE: begin
                timer <= 0;
                if (valid) begin
                    target_reg <= target;
                    direction <= (target >= current_floor);
                    if (target == current_floor) state <= SETTLE;
                    else state <= START_WAIT;
                end
            end
            START_WAIT: begin
                if (valid) target_reg <= target;
                if (timer == START_CYCLES-1) begin
                    timer <= 0;
                    state <= MOVE;
                end else timer <= timer + 1'b1;
            end
            MOVE: begin
                if (valid) target_reg <= target;
                if (timer == MOVE_CYCLES-1) begin
                    timer <= 0;
                    if (current_floor < effective_target) begin
                        current_floor <= current_floor + 1'b1;
                        if (current_floor + 1'b1 == effective_target) state <= SETTLE;
                    end else if (current_floor > effective_target) begin
                        current_floor <= current_floor - 1'b1;
                        if (current_floor - 1'b1 == effective_target) state <= SETTLE;
                    end else state <= SETTLE;
                end else timer <= timer + 1'b1;
            end
            SETTLE: begin
                if (timer == SETTLE_CYCLES-1) begin
                    timer <= 0;
                    state <= DOOR_OPENING;
                end else timer <= timer + 1'b1;
            end
            DOOR_OPENING: begin
                if (timer == OPEN_CYCLES-1) begin
                    timer <= 0;
                    state <= DOOR_WAIT;
                end else timer <= timer + 1'b1;
            end
            DOOR_WAIT: begin
                if (timer == WAIT_CYCLES-1) begin
                    timer <= 0;
                    state <= DOOR_CLOSING;
                end else timer <= timer + 1'b1;
            end
            DOOR_CLOSING: begin
                if (timer == CLOSE_CYCLES-1) begin
                    timer <= 0;
                    state <= IDLE;
                end else timer <= timer + 1'b1;
            end
            default: begin
                state <= IDLE;
                timer <= 0;
            end
        endcase
    end
end
endmodule

module display(input [3:0] floor, output reg [6:0] seg);
always @(*) begin
    case (floor)
        0: seg=7'b1000000;
        1: seg=7'b1111001;
        2: seg=7'b0100100;
        3: seg=7'b0110000;
        4: seg=7'b0011001;
        5: seg=7'b0010010;
        6: seg=7'b0000010;
        7: seg=7'b1111000;
        8: seg=7'b0000000;
        9: seg=7'b0010000;
        default: seg=7'b1111111;
    endcase
end
endmodule

module uart_tx #(parameter CLKS_PER_BIT = 10417)(
    input clk, input reset, input send, input [7:0] data, output reg tx, output busy
);
localparam IDLE=0, START=1, DATA=2, STOP=3;
reg [1:0] state;
reg [31:0] clk_count;
reg [2:0] bit_index;
reg [7:0] tx_data;
assign busy = (state != IDLE);
always @(posedge clk) begin
    if (reset) begin
        state <= IDLE;
        tx <= 1;
        clk_count <= 0;
        bit_index <= 0;
        tx_data <= 0;
    end else begin
        case (state)
            IDLE: begin
                tx <= 1;
                clk_count <= 0;
                if (send) begin
                    tx_data <= data;
                    state <= START;
                end
            end
            START: begin
                tx <= 0;
                if (clk_count == CLKS_PER_BIT-1) begin
                    clk_count <= 0;
                    bit_index <= 0;
                    state <= DATA;
                end else clk_count <= clk_count + 1'b1;
            end
            DATA: begin
                tx <= tx_data[bit_index];
                if (clk_count == CLKS_PER_BIT-1) begin
                    clk_count <= 0;
                    if (bit_index == 7) state <= STOP;
                    else bit_index <= bit_index + 1'b1;
                end else clk_count <= clk_count + 1'b1;
            end
            STOP: begin
                tx <= 1;
                if (clk_count == CLKS_PER_BIT-1) begin
                    clk_count <= 0;
                    state <= IDLE;
                end else clk_count <= clk_count + 1'b1;
            end
            default: begin
                state <= IDLE;
                tx <= 1;
            end
        endcase
    end
end
endmodule

// Status packet: AA, floor (0-9), state (0-6), flags, 55.
// Flags bit 0 = moving, bit 1 = up direction, bit 2 = door fully open.
// Changes during transmission are coalesced into the next snapshot.
module status_sender(
    input clk, input reset, input [3:0] floor, input [2:0] state,
    input [7:0] flags, input tx_busy, output send, output reg [7:0] data
);
localparam IDLE=0, ISSUE=1;
reg phase;
reg [2:0] index;
reg [14:0] snapshot;
reg have_snapshot;
wire [14:0] live_status = {floor, state, flags};
assign send = (phase == ISSUE) && !tx_busy && !reset;
always @(*) begin
    case (index)
        0: data = 8'hAA;
        1: data = {4'b0, snapshot[14:11]};
        2: data = {5'b0, snapshot[10:8]};
        3: data = snapshot[7:0];
        4: data = 8'h55;
        default: data = 0;
    endcase
end
always @(posedge clk) begin
    if (reset) begin
        phase <= IDLE;
        index <= 0;
        snapshot <= 0;
        have_snapshot <= 0;
    end else begin
        case (phase)
            IDLE: begin
                if (!have_snapshot || live_status != snapshot) begin
                    snapshot <= live_status;
                    have_snapshot <= 1;
                    index <= 0;
                    phase <= ISSUE;
                end
            end
            ISSUE: begin
                if (!tx_busy) begin
                    if (index == 4) phase <= IDLE;
                    else index <= index + 1'b1;
                end
            end
            default: phase <= IDLE;
        endcase
    end
end
endmodule

