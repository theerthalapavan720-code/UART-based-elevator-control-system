	imescale 1ns/1ps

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

