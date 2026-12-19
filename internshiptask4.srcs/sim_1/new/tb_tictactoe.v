`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 18.12.2026 21:08:46
// Design Name: 
// Module Name: tb_tictactoe
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////
`timescale 1ns / 1ps

module tb_tictactoe;

    reg        clk = 0;
    reg        btn_reset = 0;
    reg        btn_move = 0;
    reg  [8:0] sw = 9'd0;
    wire       uart_tx;

    // Speed up debounce & baud rate in simulation only
    tictactoe_top #(
        .CLK_FREQ  (1_000_000),
        .BAUD_RATE (100_000)
    ) dut (
        .clk       (clk),
        .btn_reset (btn_reset),
        .btn_move  (btn_move),
        .sw        (sw),
        .uart_tx   (uart_tx)
    );

    always #10 clk = ~clk;

    task press_move;
        input [8:0] switch_val;
        begin
            sw = switch_val;
            #50000;
            btn_move = 1;
            #20000000; // >15ms debounce
            btn_move = 0;
            #15000000; // Wait for UART frame transmission
        end
    endtask

    initial begin
        #15000000;
        // Player X plays Cell 1 (sw[0])
        press_move(9'b000000001);
        // Player O plays Cell 4 (sw[3])
        press_move(9'b000001000);
        // Player X plays Cell 2 (sw[1])
        press_move(9'b000000010);
        // Player O plays Cell 5 (sw[4])
        press_move(9'b000010000);
        // Player X plays Cell 3 (sw[2]) -> X WINS top row!
        press_move(9'b000000100);

        #20000000;
        $finish;
    end

endmodule
