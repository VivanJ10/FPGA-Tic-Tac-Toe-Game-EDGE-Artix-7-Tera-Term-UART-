`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 14.12.2026 17:02:28
// Design Name: 
// Module Name: tictactoe_top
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

// ============================================================================
// Top-Level Module: EDGE Artix-7 Tic-Tac-Toe over UART (Tera Term)
// ============================================================================
module tictactoe_top #(
    parameter integer CLK_FREQ  = 50_000_000, // EDGE Artix-7 50 MHz Oscillator
    parameter integer BAUD_RATE = 115_200
)(
    input  wire       clk,       // Pin N11 (50 MHz)
    input  wire       btn_reset, // Pin M12 (Reset Game)
    input  wire       btn_move,  // Pin L14 (Confirm Move)
    input  wire [8:0] sw,        // Slide switches SW0..SW8 (Cells 1..9)
    output wire       uart_tx    // Pin C4  (USB-UART TX)
);

    wire reset_pulse;
    wire move_pulse;

    debounce #(.CLK_FREQ(CLK_FREQ)) u_deb_reset (
        .clk       (clk),
        .btn_in    (btn_reset),
        .btn_pulse (reset_pulse)
    );

    debounce #(.CLK_FREQ(CLK_FREQ)) u_deb_move (
        .clk       (clk),
        .btn_in    (btn_move),
        .btn_pulse (move_pulse)
    );

    // 2 bits per cell: 00 = Empty, 01 = X, 10 = O
    reg  [17:0] board;
    reg         turn;          // 0 = Player 1 (X), 1 = Player 2 (O)
    reg  [1:0]  status;        // 00 = Playing, 01 = X Wins, 10 = O Wins, 11 = Draw
    reg         refresh_pulse;

    function [1:0] get_cell;
        input [17:0] b;
        input [3:0]  idx;
        begin
            get_cell = b[idx*2 +: 2];
        end
    endfunction

    function check_winner;
        input [17:0] b;
        input [1:0]  p;
        begin
            check_winner =
                // Rows
                ((get_cell(b,0)==p) && (get_cell(b,1)==p) && (get_cell(b,2)==p)) ||
                ((get_cell(b,3)==p) && (get_cell(b,4)==p) && (get_cell(b,5)==p)) ||
                ((get_cell(b,6)==p) && (get_cell(b,7)==p) && (get_cell(b,8)==p)) ||
                // Columns
                ((get_cell(b,0)==p) && (get_cell(b,3)==p) && (get_cell(b,6)==p)) ||
                ((get_cell(b,1)==p) && (get_cell(b,4)==p) && (get_cell(b,7)==p)) ||
                ((get_cell(b,2)==p) && (get_cell(b,5)==p) && (get_cell(b,8)==p)) ||
                // Diagonals
                ((get_cell(b,0)==p) && (get_cell(b,4)==p) && (get_cell(b,8)==p)) ||
                ((get_cell(b,2)==p) && (get_cell(b,4)==p) && (get_cell(b,6)==p));
        end
    endfunction

    function check_full;
        input [17:0] b;
        begin
            check_full = (get_cell(b,0) != 2'b00) && (get_cell(b,1) != 2'b00) &&
                         (get_cell(b,2) != 2'b00) && (get_cell(b,3) != 2'b00) &&
                         (get_cell(b,4) != 2'b00) && (get_cell(b,5) != 2'b00) &&
                         (get_cell(b,6) != 2'b00) && (get_cell(b,7) != 2'b00) &&
                         (get_cell(b,8) != 2'b00);
        end
    endfunction

    // One-hot switch decoder (requires exactly 1 switch UP)
    reg [3:0] sel_idx;
    reg       valid_sw;
    always @(*) begin
        valid_sw = 1'b1;
        case (sw)
            9'b000000001: sel_idx = 4'd0;
            9'b000000010: sel_idx = 4'd1;
            9'b000000100: sel_idx = 4'd2;
            9'b000001000: sel_idx = 4'd3;
            9'b000010000: sel_idx = 4'd4;
            9'b000100000: sel_idx = 4'd5;
            9'b001000000: sel_idx = 4'd6;
            9'b010000000: sel_idx = 4'd7;
            9'b100000000: sel_idx = 4'd8;
            default: begin
                sel_idx  = 4'd0;
                valid_sw = 1'b0;
            end
        endcase
    end

    reg [17:0] next_board;
    reg [1:0]  player_mark;

    initial begin
        board         = 18'd0;
        turn          = 1'b0;
        status        = 2'b00;
        refresh_pulse = 1'b1;
    end

    always @(posedge clk) begin
        refresh_pulse <= 1'b0;

        if (reset_pulse) begin
            board         <= 18'd0;
            turn          <= 1'b0;
            status        <= 2'b00;
            refresh_pulse <= 1'b1;
        end else if (move_pulse && (status == 2'b00) && valid_sw) begin
            if (get_cell(board, sel_idx) == 2'b00) begin
                player_mark = (turn == 1'b0) ? 2'b01 : 2'b10;
                next_board  = board;
                next_board[sel_idx*2 +: 2] = player_mark;
                board <= next_board;

                if (check_winner(next_board, 2'b01)) begin
                    status <= 2'b01; // X Wins
                end else if (check_winner(next_board, 2'b10)) begin
                    status <= 2'b10; // O Wins
                end else if (check_full(next_board)) begin
                    status <= 2'b11; // Draw
                end else begin
                    turn <= ~turn;
                end

                refresh_pulse <= 1'b1;
            end
        end
    end

    wire [7:0] tx_byte;
    wire       tx_start;
    wire       tx_busy;

    uart_screen_printer u_printer (
        .clk       (clk),
        .trigger   (refresh_pulse),
        .board     (board),
        .turn      (turn),
        .status    (status),
        .tx_busy   (tx_busy),
        .tx_byte   (tx_byte),
        .tx_start  (tx_start)
    );

    uart_tx #(
        .CLK_FREQ  (CLK_FREQ),
        .BAUD_RATE (BAUD_RATE)
    ) u_uart_tx (
        .clk       (clk),
        .tx_start  (tx_start),
        .tx_data   (tx_byte),
        .tx_serial (uart_tx),
        .tx_busy   (tx_busy)
    );

endmodule


// ============================================================================
// ASCII Screen Formatter FSM for Tera Term
// ============================================================================
module uart_screen_printer (
    input  wire        clk,
    input  wire        trigger,
    input  wire [17:0] board,
    input  wire        turn,
    input  wire [1:0]  status,
    input  wire        tx_busy,
    output reg  [7:0]  tx_byte,
    output reg         tx_start
);

    function [7:0] cell_char;
        input [1:0] val;
        input [7:0] default_num;
        begin
            case (val)
                2'b01:   cell_char = "X";
                2'b10:   cell_char = "O";
                default: cell_char = default_num;
            endcase
        end
    endfunction

    function [7:0] get_char;
        input [6:0] idx;
        begin
            case (idx)
                // ANSI Clear Screen (ESC[2J) + Cursor Home (ESC[H)
                7'd0:  get_char = 8'h1B; 7'd1:  get_char = "[";
                7'd2:  get_char = "2";   7'd3:  get_char = "J";
                7'd4:  get_char = 8'h1B; 7'd5:  get_char = "[";
                7'd6:  get_char = "H";

                // Title Banner
                7'd7:  get_char = "="; 7'd8:  get_char = "="; 7'd9:  get_char = " ";
                7'd10: get_char = "F"; 7'd11: get_char = "P"; 7'd12: get_char = "G"; 7'd13: get_char = "A";
                7'd14: get_char = " "; 7'd15: get_char = "T"; 7'd16: get_char = "I"; 7'd17: get_char = "C";
                7'd18: get_char = "-"; 7'd19: get_char = "T"; 7'd20: get_char = "A"; 7'd21: get_char = "C";
                7'd22: get_char = "-"; 7'd23: get_char = "T"; 7'd24: get_char = "O"; 7'd25: get_char = "E";
                7'd26: get_char = " "; 7'd27: get_char = "="; 7'd28: get_char = "=";
                7'd29: get_char = 8'h0D; 7'd30: get_char = 8'h0A;
                7'd31: get_char = 8'h0D; 7'd32: get_char = 8'h0A;

                // Row 1
                7'd33: get_char = " "; 7'd34: get_char = " ";
                7'd35: get_char = cell_char(board[1:0], "1");
                7'd36: get_char = " "; 7'd37: get_char = "|"; 7'd38: get_char = " ";
                7'd39: get_char = cell_char(board[3:2], "2");
                7'd40: get_char = " "; 7'd41: get_char = "|"; 7'd42: get_char = " ";
                7'd43: get_char = cell_char(board[5:4], "3");
                7'd44: get_char = 8'h0D; 7'd45: get_char = 8'h0A;

                // Divider 1
                7'd46: get_char = " "; 7'd47: get_char = "-"; 7'd48: get_char = "-"; 7'd49: get_char = "-";
                7'd50: get_char = "+"; 7'd51: get_char = "-"; 7'd52: get_char = "-"; 7'd53: get_char = "-";
                7'd54: get_char = "+"; 7'd55: get_char = "-"; 7'd56: get_char = "-"; 7'd57: get_char = "-";
                7'd58: get_char = 8'h0D; 7'd59: get_char = 8'h0A;

                // Row 2
                7'd60: get_char = " "; 7'd61: get_char = " ";
                7'd62: get_char = cell_char(board[7:6], "4");
                7'd63: get_char = " "; 7'd64: get_char = "|"; 7'd65: get_char = " ";
                7'd66: get_char = cell_char(board[9:8], "5");
                7'd67: get_char = " "; 7'd68: get_char = "|"; 7'd69: get_char = " ";
                7'd70: get_char = cell_char(board[11:10], "6");
                7'd71: get_char = 8'h0D; 7'd72: get_char = 8'h0A;

                // Divider 2
                7'd73: get_char = " "; 7'd74: get_char = "-"; 7'd75: get_char = "-"; 7'd76: get_char = "-";
                7'd77: get_char = "+"; 7'd78: get_char = "-"; 7'd79: get_char = "-"; 7'd80: get_char = "-";
                7'd81: get_char = "+"; 7'd82: get_char = "-"; 7'd83: get_char = "-"; 7'd84: get_char = "-";
                7'd85: get_char = 8'h0D; 7'd86: get_char = 8'h0A;

                // Row 3
                7'd87: get_char = " "; 7'd88: get_char = " ";
                7'd89: get_char = cell_char(board[13:12], "7");
                7'd90: get_char = " "; 7'd91: get_char = "|"; 7'd92: get_char = " ";
                7'd93: get_char = cell_char(board[15:14], "8");
                7'd94: get_char = " "; 7'd95: get_char = "|"; 7'd96: get_char = " ";
                7'd97: get_char = cell_char(board[17:16], "9");
                7'd98: get_char = 8'h0D; 7'd99: get_char = 8'h0A;
                7'd100: get_char = 8'h0D; 7'd101: get_char = 8'h0A;

                // Status Line
                7'd102: get_char = (status == 2'b00) ? "T" : (status == 2'b11) ? "G" : "P";
                7'd103: get_char = (status == 2'b00) ? "U" : (status == 2'b11) ? "A" : "L";
                7'd104: get_char = (status == 2'b00) ? "R" : (status == 2'b11) ? "M" : "A";
                7'd105: get_char = (status == 2'b00) ? "N" : (status == 2'b11) ? "E" : "Y";
                7'd106: get_char = (status == 2'b00) ? ":" : (status == 2'b11) ? " " : "E";
                7'd107: get_char = (status == 2'b00) ? " " : (status == 2'b11) ? "D" : "R";
                7'd108: get_char = (status == 2'b00) ? (turn ? "O" : "X") :
                                   (status == 2'b01) ? "X" :
                                   (status == 2'b10) ? "O" : "R";
                7'd109: get_char = (status == 2'b00) ? " " : (status == 2'b11) ? "A" : " ";
                7'd110: get_char = (status == 2'b00) ? " " : (status == 2'b11) ? "W" : "W";
                7'd111: get_char = (status == 2'b00) ? " " : (status == 2'b11) ? "!" : "I";
                7'd112: get_char = (status == 2'b00) ? " " : (status == 2'b11) ? " " : "N";
                7'd113: get_char = (status == 2'b00) ? " " : (status == 2'b11) ? " " : "S";
                7'd114: get_char = 8'h0D;
                7'd115: get_char = 8'h0A;

                default: get_char = " ";
            endcase
        end
    endfunction

    localparam S_IDLE = 2'd0,
               S_SEND = 2'd1,
               S_WAIT = 2'd2;

    reg [1:0] state = S_IDLE;
    reg [6:0] char_idx = 7'd0;

    always @(posedge clk) begin
        tx_start <= 1'b0;

        case (state)
            S_IDLE: begin
                if (trigger) begin
                    char_idx <= 7'd0;
                    state    <= S_SEND;
                end
            end

            S_SEND: begin
                if (!tx_busy) begin
                    tx_byte  <= get_char(char_idx);
                    tx_start <= 1'b1;
                    state    <= S_WAIT;
                end
            end

            S_WAIT: begin
                if (!tx_busy && !tx_start) begin
                    if (char_idx == 7'd115) begin
                        state <= S_IDLE;
                    end else begin
                        char_idx <= char_idx + 7'd1;
                        state    <= S_SEND;
                    end
                end
            end
        endcase
    end

endmodule


// ============================================================================
// Standard 8-N-1 UART Transmitter
// ============================================================================
module uart_tx #(
    parameter integer CLK_FREQ  = 50_000_000,
    parameter integer BAUD_RATE = 115_200
)(
    input  wire       clk,
    input  wire       tx_start,
    input  wire [7:0] tx_data,
    output reg        tx_serial = 1'b1,
    output wire       tx_busy
);

    localparam integer CLKS_PER_BIT = CLK_FREQ / BAUD_RATE;

    localparam ST_IDLE  = 2'd0,
               ST_START = 2'd1,
               ST_DATA  = 2'd2,
               ST_STOP  = 2'd3;

    reg [1:0]  state    = ST_IDLE;
    reg [15:0] clk_cnt  = 16'd0;
    reg [2:0]  bit_idx  = 3'd0;
    reg [7:0]  data_reg = 8'd0;

    assign tx_busy = (state != ST_IDLE);

    always @(posedge clk) begin
        case (state)
            ST_IDLE: begin
                tx_serial <= 1'b1;
                clk_cnt   <= 16'd0;
                bit_idx   <= 3'd0;
                if (tx_start) begin
                    data_reg <= tx_data;
                    state    <= ST_START;
                end
            end

            ST_START: begin
                tx_serial <= 1'b0;
                if (clk_cnt < CLKS_PER_BIT - 1) begin
                    clk_cnt <= clk_cnt + 16'd1;
                end else begin
                    clk_cnt <= 16'd0;
                    state   <= ST_DATA;
                end
            end

            ST_DATA: begin
                tx_serial <= data_reg[bit_idx];
                if (clk_cnt < CLKS_PER_BIT - 1) begin
                    clk_cnt <= clk_cnt + 16'd1;
                end else begin
                    clk_cnt <= 16'd0;
                    if (bit_idx < 3'd7) begin
                        bit_idx <= bit_idx + 3'd1;
                    end else begin
                        bit_idx <= 3'd0;
                        state   <= ST_STOP;
                    end
                end
            end

            ST_STOP: begin
                tx_serial <= 1'b1;
                if (clk_cnt < CLKS_PER_BIT - 1) begin
                    clk_cnt <= clk_cnt + 16'd1;
                end else begin
                    clk_cnt <= 16'd0;
                    state   <= ST_IDLE;
                end
            end
        endcase
    end

endmodule


// ============================================================================
// Button Debouncer + Rising-Edge Pulse Generator (~15ms window)
// ============================================================================
module debounce #(
    parameter integer CLK_FREQ = 50_000_000
)(
    input  wire clk,
    input  wire btn_in,
    output reg  btn_pulse = 1'b0
);

    localparam integer MAX_COUNT = (CLK_FREQ / 1000) * 15;

    reg        sync_0 = 1'b0, sync_1 = 1'b0;
    reg        stable = 1'b0, stable_d = 1'b0;
    reg [21:0] count  = 22'd0;

    always @(posedge clk) begin
        sync_0 <= btn_in;
        sync_1 <= sync_0;

        if (sync_1 == stable) begin
            count <= 22'd0;
        end else begin
            if (count < MAX_COUNT) begin
                count <= count + 22'd1;
            end else begin
                stable <= sync_1;
                count  <= 22'd0;
            end
        end

        stable_d  <= stable;
        btn_pulse <= stable && !stable_d;
    end

endmodule
