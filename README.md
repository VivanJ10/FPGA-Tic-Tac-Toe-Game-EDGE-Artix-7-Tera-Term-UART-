# FPGA Tic-Tac-Toe Game (EDGE Artix-7 + Tera Term UART)

A hardware implementation of the classic two-player **Tic-Tac-Toe** game written in synthesizable **Verilog-2001** for the **EDGE Artix-7 FPGA (`xc7a35tftg256-1`)** development board.

Players pick a grid position with the onboard slide switches and confirm the move with a debounced pushbutton. The live game board appears in **Tera Term** over USB-UART, drawn with ANSI escape sequences.

---

## Features

* **Two-player hardware logic:** Player 1 (`X`) and Player 2 (`O`), with automatic turn switching.
* **Illegal move protection:** a move is ignored if more than one switch is ON, no switch is ON, or the selected cell is already taken.
* **Instant win and draw detection:** combinational logic continuously checks all 8 winning lines (3 rows, 3 columns, 2 diagonals) and whether the board is full.
* **Hardware debouncing:** a 15 ms debounce filter with rising-edge detection stops one button press from being counted several times.
* **In-place Tera Term UI:** ANSI clear-screen (`ESC[2J`) and cursor-home (`ESC[H`) commands over **115200 baud (8-N-1)** UART redraw the board in place instead of scrolling.

---

## Repository Structure

```text
├── tictactoe_top.v        # Top module: game controller FSM + submodule instances
├── debounce.v             # 15 ms debouncer + rising-edge detector
├── uart_screen_printer.v  # Converts the board into ASCII + ANSI escape codes
├── uart_tx.v              # 8-N-1 UART transmitter (115200 baud @ 50 MHz)
├── tb_tictactoe.v         # Testbench for behavioral simulation
├── tictactoe.xdc          # Pin constraints for the EDGE Artix-7
├── sim_waveform.png       # Simulation result
└── README.md
```

---

## Hardware & Pin Mapping (EDGE Artix-7)

Target FPGA part: **`xc7a35tftg256-1`**
System clock: **50 MHz**

| Signal Name | FPGA Pin | Peripheral | Function |
| :--- | :---: | :--- | :--- |
| `clk` | `N11` | Onboard oscillator | 50 MHz system clock |
| `btn_move` | `L14` | Pushbutton | Confirm / lock in current move (active-high) |
| `btn_reset` | `M12` | Pushbutton | Reset board & start a new game (active-high) |
| `sw[0]` | `L5` | Slide switch 0 | Cell 1 (top-left) |
| `sw[1]` | `L4` | Slide switch 1 | Cell 2 (top-middle) |
| `sw[2]` | `M4` | Slide switch 2 | Cell 3 (top-right) |
| `sw[3]` | `M2` | Slide switch 3 | Cell 4 (middle-left) |
| `sw[4]` | `M1` | Slide switch 4 | Cell 5 (centre) |
| `sw[5]` | `N3` | Slide switch 5 | Cell 6 (middle-right) |
| `sw[6]` | `N2` | Slide switch 6 | Cell 7 (bottom-left) |
| `sw[7]` | `N1` | Slide switch 7 | Cell 8 (bottom-middle) |
| `sw[8]` | `P1` | Slide switch 8 | Cell 9 (bottom-right) |
| `uart_tx` | `C4` | USB-UART bridge | Serial TX line to PC (Tera Term) |

> **Note:** Always double-check `sw[0]`–`sw[8]` against the silkscreen on your EDGE Artix-7 board revision.

### Switch-to-cell layout

```
 sw[0] | sw[1] | sw[2]
-------+-------+-------
 sw[3] | sw[4] | sw[5]
-------+-------+-------
 sw[6] | sw[7] | sw[8]
```

---

## How to Play

1. Connect the board over USB and open **Tera Term** (see setup below).
2. Press **`btn_reset`** to clear the board. Player **X** moves first.
3. Turn **exactly one** slide switch ON for the cell you want.
4. Press **`btn_move`** to lock in the move. The board in Tera Term updates.
5. Turn that switch **OFF** again, and the next player picks their cell the same way.
6. The game announces a **winner** as soon as someone gets three in a row, or a **draw** when all 9 cells are full.
7. Press **`btn_reset`** to play again.

---

## Project Architecture

```text
tictactoe_top.v
├── debounce (u_deb_reset)        // 15 ms debouncer + edge detector for reset
├── debounce (u_deb_move)         // 15 ms debouncer + edge detector for move
├── Game Controller FSM           // 18-bit board memory, one-hot decoder, win/draw check
├── uart_screen_printer           // Board-to-ASCII formatter & ANSI escape sequencer
└── uart_tx                       // 8-N-1 UART Transmitter (115200 baud @ 50 MHz)
```

### Data flow

```
 btn_move ──► debounce ──► move_pulse ──┐
 btn_reset ─► debounce ──► reset_pulse ─┤
                                        ▼
 sw[8:0] ──► one-hot check ──► ┌────────────────────┐   board[17:0], turn,
                               │ Game Controller FSM│── winner, draw ──┐
                               │ + win/draw logic   │                  │
                               └────────────────────┘  print_request   ▼
                                                            ┌──────────────────────┐
                                                            │ uart_screen_printer  │
                                                            └──────────┬───────────┘
                                                                byte + │ start / busy
                                                                       ▼
                                                            ┌──────────────────────┐
                                                            │ uart_tx (115200 8N1) │──► uart_tx pin ──► Tera Term
                                                            └──────────────────────┘
```

---

## How It Works

### 1. Debouncer + Edge Detector (`debounce`)
A mechanical pushbutton doesn't switch cleanly. For a few milliseconds its contacts **bounce**, and the signal flickers between 0 and 1. Without a filter, one press could register as several moves.

Each button goes through its own `debounce` instance:

1. **Synchronizer:** two flip-flops bring the asynchronous button signal into the 50 MHz clock domain, which prevents metastability.
2. **Stability counter:** the debounced output only changes after the input has stayed at the new level for **15 ms**:
   ```
   15 ms × 50 MHz = 750,000 clock cycles
   ```
   Any bounce resets the counter, so only a steady press gets through.
3. **Rising-edge detector:** the stable signal is compared with its value one clock earlier. A single-cycle pulse (`move_pulse` / `reset_pulse`) is produced only on the 0 → 1 change. Holding the button down therefore counts as **one** move.

### 2. Board Memory (18-bit register)
The 3×3 board is stored in one **18-bit register**, with **2 bits per cell** (9 cells × 2 bits = 18):

| Code | Meaning |
|:----:|---------|
| `00` | Empty |
| `01` | `X` (Player 1) |
| `10` | `O` (Player 2) |

Cell *n* sits in bits `[2n+1 : 2n]`, so cell 1 (top-left) is `board[1:0]` and cell 9 (bottom-right) is `board[17:16]`.

### 3. One-Hot Move Validation
A move is only accepted if **exactly one** switch is ON. That means `sw[8:0]` must be **one-hot** (`000000001`, `000000010`, …, `100000000`).

A neat way to check this in hardware:
```
valid_one_hot = (sw != 0) && ((sw & (sw - 1)) == 0)
```
`sw & (sw - 1)` clears the lowest 1-bit. If the result is zero, there was only one bit set.

The one-hot value is then **decoded** into a cell index (0–8). The FSM checks that cell in the board register: if it's not `00` (already taken), the move is **rejected**.

So a move is accepted only when **all** of these are true:
- `move_pulse` = 1 (button pressed)
- the switches are one-hot (exactly one ON)
- the chosen cell is empty
- the game is not already over (no winner, no draw)

### 4. Game Controller FSM
The controller keeps track of **whose turn it is** and the **game status**:

| State | What happens | Leaves when |
|-------|--------------|-------------|
| **PLAYING** | Waits for a valid move. On a valid move it writes `X` or `O` into the board, switches turns, and asks for a screen refresh | win → **WIN**, board full → **DRAW** |
| **WIN** | Winner shown on screen; further moves are ignored | `reset_pulse` → **PLAYING** (board cleared) |
| **DRAW** | "Draw" shown on screen; further moves are ignored | `reset_pulse` → **PLAYING** (board cleared) |

On reset, the board is cleared to all `00`, the turn goes back to **X**, and the screen is redrawn.

### 5. Win & Draw Detection (combinational)
There are only **8 ways** to win Tic-Tac-Toe:

```
Rows:       (1,2,3)  (4,5,6)  (7,8,9)
Columns:    (1,4,7)  (2,5,8)  (3,6,9)
Diagonals:  (1,5,9)  (3,5,7)
```

For each line, the logic checks whether all three cells hold the same **non-empty** symbol:
```
line_win = (a != 00) && (a == b) && (b == c)
```
The 8 results are ORed together to get `winner_found`. Because this is pure combinational logic, the result is ready in the **same clock cycle** the board changes, with no extra delay.

A **draw** is when every cell is non-empty **and** there is no winner.

### 6. Screen Printer (`uart_screen_printer`)
This module turns the 18-bit board into text that Tera Term can show. When the FSM asks for a refresh, it sends a fixed sequence of bytes one at a time:

1. `ESC[2J`: clear the whole terminal screen
2. `ESC[H`: move the cursor to the top-left corner
3. The 3 rows of the board, with each cell's code converted to an ASCII character (`X`, `O`, or a blank/number for empty cells), plus the grid lines and `\r\n` line breaks
4. A status line: whose turn it is, the winner, or a draw

Because the screen is cleared and the cursor sent home every time, **the board redraws in the same place**, like a real game screen, instead of printing new copies further down.

The printer waits for `uart_tx` to finish each byte (a `busy`/`done` handshake) before sending the next one.

### 7. UART Transmitter (`uart_tx`)
UART sends each byte as a series of bits at a fixed speed. **8-N-1** means **8 data bits, no parity, 1 stop bit**:

```
 idle  start  D0 D1 D2 D3 D4 D5 D6 D7  stop  idle
 ──1───┐ 0 ┌───────── data (LSB first) ────┐ 1 ┌───
       └───┘                                  
```

- The line sits at **1** (idle) when nothing is being sent.
- Each byte = 1 start bit + 8 data bits + 1 stop bit = **10 bits**.
- At **115200 baud**, each bit lasts:
  ```
  Clocks per bit = 50,000,000 / 115,200 ≈ 434 clock cycles  (≈ 8.68 µs)
  Time per byte  = 10 × 8.68 µs ≈ 86.8 µs
  ```
- A full screen of about 100+ characters therefore takes roughly **10 ms** to send.

---

## Simulation Results

![Simulation waveform](sim_waveform.png)

The testbench drives the switches and the move button the way a player would. Reading the waveform from left to right:

| Time | What happens | What it shows |
|------|--------------|---------------|
| **0–15 ms** | `sw = 000`, no button pressed | `uart_tx` stays at **1**, the UART idle level. Nothing is sent. |
| **15 ms** | `sw[0] = 1` (`sw = 001`, cell 1) and `btn_move` pressed | Player **X** chooses the **top-left** cell. |
| **15–30 ms** | `btn_move` held, nothing on `uart_tx` | The **debouncer** is waiting for the button to stay stable for 15 ms. |
| **30 ms** | Debounced `move_pulse` fires | Exactly **15 ms** after the press, so the debounce timing is correct. The move is valid (one-hot, empty cell), so `X` is written to cell 1. |
| **30–40 ms** | Bright, dense activity on `uart_tx` | The **screen printer** is sending the whole updated board to Tera Term. Each thin edge is one UART bit, and the burst lasts **~10 ms**, which matches the 86.8 µs per byte worked out above. |
| **35 ms** | `btn_move` released | Releasing the button does nothing. The edge detector only reacts to presses. |
| **40–50 ms** | `uart_tx` back to idle **1** | Transmission finished. |
| **50 ms** | `sw = 008` (`sw[3]`, cell 4) and `btn_move` pressed again | Player **O** chooses the **middle-left** cell. |

> The simulation stops at **60.5 ms**, before the second move's 15 ms debounce period ends (at ~65 ms). That's why no second UART burst is visible. Running to about **80 ms** would show O's move being printed.

---

## Tera Term Setup

1. Connect the board's USB-UART port to the PC.
2. Open **Tera Term** → **Serial** → choose the board's **COM port**.
3. **Setup** → **Serial port…** and set:
   - Speed: **115200**
   - Data: **8 bit**
   - Parity: **none**
   - Stop bits: **1 bit**
   - Flow control: **none**
4. Press **`btn_reset`** on the board. The empty board should appear.

> If you see strange characters instead of the board, the baud rate is wrong. If nothing appears, check that you picked the correct COM port and that `uart_tx` is mapped to the right pin.

---

## How to Run

### Simulation
1. Create a Vivado project for **`xc7a35tftg256-1`**.
2. Add all `.v` design files as **design sources** and `tb_tictactoe.v` as a **simulation source**.
3. Flow Navigator → **Run Simulation** → **Run Behavioral Simulation**.
4. Run for about **80 ms** (`run 80 ms`) to see two complete moves.

### On the board
1. Add `tictactoe.xdc` as a constraints file.
2. **Run Synthesis** → **Run Implementation** → **Generate Bitstream**.
3. **Open Hardware Manager** → **Program Device**.
4. Open Tera Term (115200 8-N-1), press **reset**, and play.

---

## Possible Improvements

- Show the board on **LEDs or the 7-segment display** as well as on the terminal.
- Highlight the **winning line** on screen.
- Keep a **score** across multiple games.
- Add a **single-player mode** with a simple FPGA-based opponent.
- Use a **UART receiver** so moves can also be typed from the keyboard (keys 1–9).
