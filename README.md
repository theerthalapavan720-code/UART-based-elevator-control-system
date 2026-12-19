# UART-Based Elevator Control System

A Verilog elevator simulation with UART input and status output, floor request scheduling, a movement and door state machine, and a seven-segment display.

## Files

- top_uart_elevator.v — top-level module
- uart_rx.v — UART receiver
- uart_tx.v — UART transmitter
- command_decoder.v — floor command decoder
- pending_scheduler.v — pending floor scheduler
- elevator_fsm.v — elevator state machine
- display.v — seven-segment decoder
- status_sender.v — status message sender
- tb_smart_scheduler.v — scheduling testbench

## Simulation

Compile all Verilog files together and select tb_smart_scheduler as the simulation top. The testbench sends requests for floors 8, 7 and 6 and checks for stops in the order 6, 7 and 8.

With Icarus Verilog installed, run from this folder

```sh
iverilog -g2012 -s tb_smart_scheduler -o simulation *.v
## Block Diagram

```mermaid
flowchart TD
    A[UART Input] --> B[UART RX]
    B --> C[Command Decoder]
    C --> D[Pending Scheduler]
    D --> E[Elevator FSM]
    E --> D
    E --> F[Display Decoder]
    F --> G[7-Segment Display]
    E --> H[Status Sender]
    H --> I[UART TX]
    I --> J[UART Output]
```

vvp simulation
```

The expected final message is PASS: stop order 6, 7, 8. The design defaults to a 100 MHz clock and 9600 baud. The testbench overrides timing parameters for a faster simulation.

This is an educational simulation model.
