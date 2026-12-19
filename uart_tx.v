	imescale 1ns/1ps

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

