# 8-Floor Elevator Controller

A Verilog elevator controller implemented in **Xilinx Vivado** for the **Digilent Nexys A7-100T** FPGA board, based on the Artix-7 XC7A100T-1CSG324C. The design models an elevator serving eight floors (0–7), records floor requests, selects a travel direction, controls door timing, and responds to safety-related inputs.
<img width="1897" height="1058" alt="Screenshot 2026-12-19 233604" src="https://github.com/user-attachments/assets/5ad0f2f2-7ecb-40c6-918b-1c373b20e5f5" />


## Project overview

The controller is built around a six-state finite state machine (FSM). Floor-call switches create requests that are stored until served. The FSM checks requests above and below the current floor, controls floor-by-floor movement, and manages the door sequence at requested floors.

A single 100 MHz board clock is used throughout the design. Counters generate one-cycle clock-enable pulses for slower operations such as input debounce, movement timing, door timing, display scanning, and LED blinking.

## Main features

- Eight floor requests, mapped to SW[7:0]
- Six FSM states: IDLE, MOVE_UP, MOVE_DOWN, DOOR_OPEN, DOOR_CLOSING, and EMERGENCY
- LOOK-style direction scheduling that serves requests ahead before changing direction
- Two-flip-flop input synchronizers and switch/button debouncing
- Latched floor requests with automatic clearing when a floor is served
- Timed door opening and closing behavior
- Emergency stop, door hold, force-close, obstruction, and overweight controls
- Fast operation, maintenance mode, auto-parking, and a floor-0 recall request
- LED, RGB LED, and multiplexed seven-segment status outputs

## Architecture and signal flow

```mermaid
flowchart TD
    INPUTS["Board inputs<br/>Clock, reset, switches, buttons"]
    RESET["Reset synchronizer"]
    TIMING["clk_en_gen<br/>Clock-enable pulses"]
    CONDITION["input_cond<br/>Synchronize, debounce, detect events"]
    REQUESTS["request_latch<br/>pending[7:0]"]
    FSM["elevator_fsm<br/>Floor, direction, state, door timer"]
    DISPLAY["ssd_mux<br/>Eight-digit display"]
    RGB["rgb_status<br/>RGB indicators"]
    LEDS["LED mapping<br/>Requests and status"]

    INPUTS --> RESET
    INPUTS --> CONDITION
    RESET --> TIMING
    RESET --> CONDITION
    RESET --> REQUESTS
    RESET --> FSM
    TIMING -->|"en_1ms"| CONDITION
    TIMING -->|"en_fsm, en_1s"| FSM
    TIMING -->|"en_ssd"| DISPLAY
    TIMING -->|"en_blink"| LEDS
    CONDITION -->|"Floor-call pulses"| REQUESTS
    CONDITION -->|"Safety and control inputs"| FSM
    REQUESTS -->|"Pending calls"| FSM
    FSM -->|"Clear served request"| REQUESTS
    FSM -->|"Timer restart"| TIMING
    FSM -->|"Floor, direction, state"| DISPLAY
    FSM -->|"State"| RGB
    FSM -->|"Door and movement status"| LEDS
    REQUESTS -->|"Pending-call indicators"| LEDS
```

### Module responsibilities

| Module | Responsibility |
|---|---|
| elevator_top | Connects modules, synchronizes reset release, and maps signals to board outputs. |
| clk_en_gen | Generates enable pulses for debounce, movement, door timing, display scanning, and blinking. |
| input_cond | Synchronizes and debounces switches/buttons, then generates pulses for momentary actions. |
| request_latch | Stores floor requests in pending[7:0] until they are served. |
| elevator_fsm | Controls floor movement, direction, doors, auto-parking, and emergency behavior. |
| ssd_mux | Scans display digits and selects floor, direction, target, and status characters. |
| rgb_status | Drives RGB indicators based on the current FSM state. |

## Operating sequence

1. **Condition inputs:** Switches and buttons are synchronized to the FPGA clock and debounced using the 1 ms enable.
2. **Capture requests:** A debounced rising edge on a floor switch generates a one-cycle pulse. The request latch sets the corresponding pending bit.
3. **Select direction:** The FSM checks for calls at, above, or below the current floor and chooses its next action.
4. **Move and serve:** The elevator advances one floor per movement enable. At a requested floor, it opens the door, starts the door timer, and clears the served call.
5. **Update outputs:** The display, LEDs, and RGB indicators show floor, direction, pending calls, door status, and FSM state.

## Finite state machine

| State | Function |
|---|---|
| IDLE | Waits for a request at the current floor, above, or below. Auto-parking can start after the idle timer expires. |
| MOVE_UP | Moves upward one floor per movement enable and stops at requested floors. |
| MOVE_DOWN | Moves downward one floor per movement enable and stops at requested floors. |
| DOOR_OPEN | Keeps the door open while the timer counts down. Door hold and overweight pause the countdown. |
| DOOR_CLOSING | Runs the closing interval before movement or idle. Hold, obstruction, overweight, or a call at the current floor can reopen the door. |
| EMERGENCY | Stops normal FSM operation until the emergency-stop button is pressed again. |

## Board controls

| Input | Function |
|---|---|
| SW[7:0] | Request floors 0 through 7 respectively. For example, SW3 requests floor 3. |
| SW[8] | Select normal or fast timing. |
| SW[9] | Maintenance mode: accepts floor 0 requests and suppresses requests for floors 1–7. |
| SW[10] | Enables auto-parking toward floor 0 after idle time. |
| SW[11] | Fire-recall request: replaces pending calls with a request for floor 0. |
| BTNC | Emergency-stop toggle: press once to enter emergency, then again to return to idle. |
| BTNU | Holds the door open by reloading its timer. |
| BTND | Requests force-close while the door is open. |
| BTNL | Obstruction input; reopens the door while it is closing. |
| BTNR | Overweight input; blocks departure and pauses the open-door countdown. |
| CPU_RESETN | Active-low master reset. |

## Board outputs

- **LED[7:0]** — pending floor requests; each bit represents one floor.
- **LED[12:8]** — door-timer bar indication.
- **LED[13]** — door-open indicator.
- **LED[14]** — blinking indicator while moving down.
- **LED[15]** — blinking indicator while moving up.
- **AN[7:0] and SEG[6:0]** — multiplexed display for current floor, direction, target floor, and status.
- **rgb16 and rgb17** — RGB status indicators driven by the FSM state.
- **dp** — held high, turning off the decimal point for the active-low display.

## Timing design

Default timing assumes a 100 MHz input clock.

| Activity | Default |
|---|---:|
| Travel between floors, normal mode | 2.0 seconds per floor |
| Travel between floors, fast mode | 0.5 seconds per floor |
| Door timer, normal mode | Five 1-second steps |
| Door timer, fast mode | Five 0.25-second steps |
| Input debounce | Approximately 11 ms after a stable input change |
| Display scan enable | Approximately 763 Hz per digit step |
| Direction indicator | Approximately 6 Hz blink |

Timing limits are parameters on elevator_top and are passed to clk_en_gen. Slower operations use clock-enable pulses instead of separate generated clocks.

## Xilinx Vivado implementation

The design targets the Nexys A7-100T FPGA, part xc7a100tcsg324-1.

1. Create a Vivado RTL project for the target part.
2. Add the Verilog source and select elevator_top as the top module.
3. Add an XDC constraints file that maps top-level ports to the correct board pins.
4. Run synthesis and implementation, generate the bitstream, and program the FPGA.
5. Release reset, set one or more floor-request switches, and observe the board outputs.

The XDC constraints must match the actual board and the top-level port names. The RTL does not define FPGA pin locations.

## Important implementation details

- The design uses one clock domain. Clock-enable pulses control slower functions.
- Switches and buttons pass through two flip-flops for synchronization before debounce and event detection.
- Floor-call switches create a pulse on a debounced rising edge. The request remains pending until the controller clears it.
- SW[11] replaces the pending-call vector with a floor-0 request. It is implemented in request_latch, not as a separate emergency-priority input to the FSM.
- This is an FPGA controller demonstration. It does not drive real elevator motors, doors, or certified safety systems.
