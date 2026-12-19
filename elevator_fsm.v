	imescale 1ns/1ps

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

