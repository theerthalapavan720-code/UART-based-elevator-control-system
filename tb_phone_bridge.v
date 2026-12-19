`timescale 1ns/1ps
// Interactive simulated UART endpoint. Files are local to the simulator's working directory.
module tb_phone_bridge;
    // Lightweight simulation clock: 10 kHz, 1000 baud, 10 cycles per bit.
    // The design's hardware defaults remain 100 MHz / 9600 baud.
    localparam BIT_TIME = 1_000_000;
    reg clk;
    reg reset;
    reg rx;
    wire tx, door_open;
    wire [6:0] seg;
    wire [3:0] current_floor;
    wire [7:0] phone_byte;
    wire phone_ready;

    // Use the design's seconds-based defaults at the simulated clock rate.
    top_uart_elevator #(
        .CLK_HZ(10000), .BAUD(1000), .CLKS_PER_BIT(10)
    ) dut (.clk(clk), .reset(reset), .rx(rx), .tx(tx), .seg(seg),
           .current_floor(current_floor), .door_open(door_open));

    // Decode the controller's actual serial TX pin.
    uart_rx #(.CLKS_PER_BIT(10)) phone_rx (
        .clk(clk), .reset(reset), .rx(tx), .data(phone_byte), .ready(phone_ready)
    );

    always #50000 clk = ~clk;
    initial begin
        clk = 0;
        reset = 1;
        rx = 1;
        repeat (5) @(negedge clk);
        reset = 0;
    end

    task send_uart;
        input [7:0] data;
        integer i;
        begin
            @(negedge clk);
            rx = 0; #BIT_TIME;
            for (i=0; i<8; i=i+1) begin
                rx = data[i]; #BIT_TIME;
            end
            rx = 1; #BIT_TIME;
        end
    endtask

    integer next_command;
    integer command_fd, result, requested_floor, line_number;
    initial begin
        next_command = 1;
        wait (reset == 0);
        repeat (10) @(negedge clk);
        forever begin
            command_fd = $fopen("inbox/commands.txt", "r");
            if (command_fd != 0) begin
                // Read the next line only when the phone has queued it.
                result = 1;
                line_number = 0;
                while (line_number < next_command && result == 1) begin
                    result = $fscanf(command_fd, "%d", requested_floor);
                    if (result == 1) line_number = line_number + 1;
                end
                $fclose(command_fd);
                if (line_number == next_command && result == 1) begin
                    next_command = next_command + 1;
                end
                if (line_number == next_command - 1 && result == 1 &&
                    requested_floor >= 0 && requested_floor <= 9) begin
                    $display("PHONE -> RX: request floor %0d", requested_floor);
                    // Only the serial RX pin receives this command.
                    send_uart(8'h30 + requested_floor);
                end
            end
            // Poll the bridge every 50 ms of simulated time.
            repeat (500) @(negedge clk);
        end
    end

    reg [2:0] packet_index;
    reg [7:0] packet_floor, packet_state, packet_flags;
    integer status_fd;
    always @(posedge clk) begin
        if (reset) begin
            packet_index <= 0;
        end else if (phone_ready) begin
            case (packet_index)
                0: if (phone_byte == 8'hAA) packet_index <= 1;
                1: begin packet_floor <= phone_byte; packet_index <= 2; end
                2: begin packet_state <= phone_byte; packet_index <= 3; end
                3: begin packet_flags <= phone_byte; packet_index <= 4; end
                4: begin
                    if (phone_byte == 8'h55 && packet_floor <= 9 && packet_state <= 6) begin
                        // Dashboard reads only the decoded TX packet.
                        status_fd = $fopen("status.txt", "w");
                        if (status_fd != 0) begin
                            $fdisplay(status_fd, "%0d %0d %0d",
                                      packet_floor, packet_state, packet_flags);
                            $fclose(status_fd);
                        end
                        $display("TX -> PHONE: floor=%0d state=%0d flags=%0d",
                                 packet_floor, packet_state, packet_flags);
                    end
                    packet_index <= 0;
                end
                default: packet_index <= 0;
            endcase
        end
    end
endmodule
