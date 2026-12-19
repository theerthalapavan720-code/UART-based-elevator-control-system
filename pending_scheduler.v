	imescale 1ns/1ps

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

