	imescale 1ns/1ps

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

