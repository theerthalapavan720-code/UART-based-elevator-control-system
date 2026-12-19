`timescale 1ns/1ps
// Standalone regression: enter 8, 7, 6 and expect stops 6, 7, 8.
module tb_smart_scheduler;
    reg clk, reset, rx;
    wire tx, door_open;
    wire [6:0] seg;
    wire [3:0] current_floor;
    integer stops;
    always #5 clk=~clk;
    top_uart_elevator #(
        .CLKS_PER_BIT(14), .START_CYCLES(500), .MOVE_CYCLES(3000),
        .SETTLE_CYCLES(50), .OPEN_CYCLES(250), .WAIT_CYCLES(500),
        .CLOSE_CYCLES(270)
    ) dut (.clk(clk), .reset(reset), .rx(rx), .tx(tx), .seg(seg),
           .current_floor(current_floor), .door_open(door_open));
    task send_floor;
        input integer floor_num;
        reg [7:0] data;
        integer bit_num;
        begin
            data = 8'h30 + floor_num;
            @(negedge clk); rx=0; #140;
            for (bit_num=0; bit_num<8; bit_num=bit_num+1) begin
                rx=data[bit_num]; #140;
            end
            rx=1; #140;
        end
    endtask
    always @(posedge door_open) begin
        if ((stops == 0 && current_floor != 6) ||
            (stops == 1 && current_floor != 7) ||
            (stops == 2 && current_floor != 8)) begin
            $display("FAIL: stop %0d at floor %0d", stops+1, current_floor);
            $finish;
        end
        $display("STOP %0d: floor %0d", stops+1, current_floor);
        stops = stops + 1;
    end
    initial begin
        clk=0; reset=1; rx=1; stops=0;
        repeat (5) @(negedge clk);
        reset=0;
        send_floor(8); send_floor(7); send_floor(6);
        wait (stops == 3);
        wait (dut.elevator_ready);
        $display("PASS: stop order 6, 7, 8");
        $finish;
    end
    initial begin
        #2000000;
        $display("FAIL: timeout after %0d stops", stops);
        $finish;
    end
endmodule
