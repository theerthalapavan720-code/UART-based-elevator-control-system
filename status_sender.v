	imescale 1ns/1ps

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

