# 8-Floor Elevator Controller

A Verilog elevator controller implemented in **Xilinx Vivado** for the **Digilent Nexys A7-100T** (Artix-7, `XC7A100T-1CSG324C`). It controls an eight-floor elevator model, tracks floor requests, chooses a direction, manages door timing, and responds to safety inputs.

The project is demonstrated on the FPGA board. The repository will include a video showing the board outputs; it does not present simulation results.

## Project highlights

- Eight floors, numbered 0 through 7
- LOOK-style request scheduling using a six-state finite state machine
- Debounced switch and button inputs
- Door timing and safety-related controls
- Xilinx Vivado synthesis and FPGA board implementation
- LEDs, RGB LEDs, and an eight-digit seven-segment display for live status

## Architecture and signal flow

```mermaid
flowchart TD
    IN["Board inputs<br/>floor switches, buttons, clock, reset"]
    RST["Reset synchronizer"]
    TIMING["clk_en_gen<br/>slow clock-enable pulses"]
    COND["input_cond<br/>synchronization, debounce, event pulses"]
    REQ["request_latch<br/>pending floor requests"]
    FSM["elevator_fsm<br/>state, floor, direction, door timer"]
    DISP["ssd_mux<br/>eight-digit display"]
    RGB["rgb_status<br/>RGB indicators"]
    LED["LED mapping<br/>requests and movement/door status"]

    IN --> RST
    IN --> COND
    RST --> TIMING
    RST --> COND
    RST --> REQ
    RST --> FSM
    TIMING -->|en_1ms| COND
    TIMING -->|en_fsm, en_1s| FSM
    TIMING -->|en_ssd| DISP
    TIMING -->|en_blink| LED
    COND -->|floor call pulses| REQ
    COND -->|safety/control inputs| FSM
    REQ -->|pending requests| FSM
    FSM -->|clear served request| REQ
    FSM -->|timer restart| TIMING
    FSM -->|floor, direction, state| DISP
    FSM -->|state| RGB
    FSM -->|status| LED
    REQ -->|pending requests| LED
```



### Module hierarchy

```text
elevator_top
├── clk_en_gen      Generates timing enables from the board clock
├── input_cond      Synchronizes/debounces inputs and creates event pulses
├── request_latch   Stores pending floor calls
├── elevator_fsm    Controls motion, doors, modes, and safety responses
├── ssd_mux         Scans and drives the seven-segment display
└── rgb_status      Drives the RGB status indicators
```
### Main operating flow

1. **Read inputs:** the design synchronizes switches and buttons to the FPGA clock and debounces them.
2. **Register requests:** a floor-switch rising edge becomes a pulse and sets the matching bit in `pending[7:0]`.
3. **Choose action:** the FSM checks requests above, below, and at the current floor, then selects movement, door service, idle, or emergency behavior.
4. **Serve a floor:** the controller opens the door at a requested floor and clears that floor's pending request.
5. **Show status:** the display, LEDs, and RGB indicators show floor, direction, pending calls, door state, and controller status.

## Main controller states

| State | Function |
|---|---|
| `IDLE` | Waits for floor requests; can begin auto-parking when enabled. |
| `MOVE_UP` | Moves upward one floor per FSM enable and stops at requested floors. |
| `MOVE_DOWN` | Moves downward one floor per FSM enable and stops at requested floors. |
| `DOOR_OPEN` | Holds the door open while the countdown runs; hold and overweight pause the countdown. |
| `DOOR_CLOSING` | Completes the closing interval before moving or becoming idle; safety inputs can reopen the door. |
| `EMERGENCY` | Stops normal FSM operation until the emergency-stop button is pressed again. |

## Controls

| Board input | Function in the RTL |
|---|---|
| `SW[7:0]` | Request floors 0–7 respectively; for example, `SW3` requests floor 3. |
| `SW[8]` | Select normal or fast timing. |
| `SW[9]` | Maintenance mode: accepts floor 0 requests and suppresses calls for floors 1–7. |
| `SW[10]` | Enables auto-parking toward floor 0 after idle time. |
| `SW[11]` | Replaces pending calls with a floor-0 request (fire-recall request). |
| `BTNC` | Emergency-stop toggle: enter emergency, then press again to return to idle. |
| `BTNU` | Hold the door open by reloading its timer. |
| `BTND` | Request force-close while the door is open. |
| `BTNL` | Obstruction input; reopens a closing door. |
| `BTNR` | Overweight input; blocks departure and pauses door countdown. |
| `CPU_RESETN` | Active-low master reset. |
## Board outputs

- **`LED[7:0]`** — pending floor calls.
- **`LED[12:8]`** — door-timer bar indication.
- **`LED[13]`** — door-open state.
- **`LED[14]` / `LED[15]`** — blinking down/up movement indicators.
- **`AN[7:0]`, `SEG[6:0]`** — multiplexed display for current floor, direction, target, and status.
- **`rgb16`, `rgb17`** — state-dependent RGB status indicators.
- **`dp`** — held high (decimal point off for an active-low display).

## Timing behavior

Defaults assume a 100 MHz input clock.

| Activity | Default |
|---|---:|
| Floor travel, normal | 2.0 seconds per floor |
| Floor travel, fast | 0.5 seconds per floor |
| Door timer, normal | Five 1-second steps |
| Door timer, fast | Five 0.25-second steps |
| Input debounce | Approximately 11 ms after a stable input change |
| Display scan enable | Approximately 763 Hz per digit step |
| Direction LED toggle | Approximately 6 Hz |

The timing limits are parameters in `elevator_top`, which also makes it easier to adjust the design for different clock rates or hardware demonstrations.

## Xilinx Vivado and board setup

1. Create a Vivado RTL project for the Nexys A7-100T part `xc7a100tcsg324-1`.
2. Add the Verilog source and set `elevator_top` as the top module.
3. Add an `.xdc` constraints file matching the Nexys A7 pins and the top-level port names.
4. Run synthesis and implementation, generate the bitstream, and program the FPGA.
5. Release reset, set a floor switch, and observe the physical board outputs.

Use a constraints file that matches the actual board and the port names in the project. The RTL alone does not specify FPGA pin locations.

## Repository layout

Update this example to reflect the files you actually commit:

```text
.
├── elevator_top.v
├── nexys_a7_elevator.xdc
├── docs/
│   └── vivado-schematic.png
├── video-link.md
└── README.md
```

## Implementation notes

- This project uses **Xilinx Vivado** and targets the Nexys A7-100T as described in the supplied project text. If your actual board is a different Xilinx board, update the device, constraints, and README board name.
- `SW[11]` is implemented as a floor-0 request that replaces the current pending-call vector. It is not wired as a dedicated FSM priority input.
- The controller is an FPGA demonstration project. It does not drive real elevator motors or certified safety equipment.
