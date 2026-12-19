# UART-based-elevator-control-system
UART ELEVATOR VERILOG SIMULATION

This version starts the same interactive simulation in the QuestaSim GUI.
Phone commands travel through the simulated UART RX. The dashboard receives
status decoded from UART TX. No FPGA or UART adapter is needed.

Requirements: Windows, Python 3.8+, QuestaSim with a working GUI/license,
and a permitted local network for phone access.

1. Stop the old demo with Ctrl+C in its launcher window and close its Questa GUI.
2. Extract this ZIP into a new folder. Open the elevator_phone_verilog folder.
3. Double-click start.cmd. Wait for the new QuestaSim GUI and Wave window.
4. Open http://localhost:8765 on the PC. On the phone, open
   http://PC-LAN-IP:8765, using the PC's local IPv4 address from ipconfig.
5. Press floors 8, 7, 6 while the elevator is still near floor 0. Watch rx, rx_data, rx_ready, current_floor, moving,
   door_open, tx and phone_byte in the new Wave window.

If vsim is not found, open Command Prompt in this folder and run
  start.cmd --vsim "C:\questasim64_10.7c\win64\vsim.exe"
using your installed path. Do not launch a separate old Questa project.

The scheduler stores one pending bit per floor. It prefers requests in the
current direction and can change to a nearer requested floor ahead while
moving. The original destination remains pending until served. If 8, 7 and 6
arrive before the car passes 6, a car starting at 0 serves 6, then 7, then 8.
Requests for floors already passed wait for a later trip. Duplicate requests
for a pending floor are merged.

The GUI runs short time batches in an explicit loop and follows the most
recent waveform interval. Leave the simulation running while using the phone.
The Questa Transcript reports PHONE -> RX and TX -> PHONE messages.
Stop the demo with Ctrl+C in the launcher before starting another copy.

Timing in this testbench uses a 10 kHz simulated clock and 1000 baud UART
to reduce simulator workload. The synthesizable design defaults to 100 MHz
and 9600 baud for a board. These values must match the actual board and peer.
The design's CLK_HZ parameter calculates the timers for 0.5 s start delay,
3 s per floor, 0.5 s settling, 2.5 s opening, 5 s fully open and 2.7 s closing.
The launcher paces simulation time against wall time when the PC can keep up.
GUI processing, UART transfer and dashboard refresh can add visible latency.

The design and testbenches use Verilog .v files. run_gui.do compiles them
with vlog without SystemVerilog mode. The scheduler regression is optional.
To run it separately in Questa, compile elevator_live.v and
tb_smart_scheduler.v, then simulate work.tb_smart_scheduler and run all.

If the dashboard works but the GUI fails to launch, inspect the launcher and
Questa messages. For the original command-line mode, use
  start.cmd --headless
The headless mode does not show a live GUI waveform.

The dashboard is for a trusted local network. Do not publish it to the internet.
If the phone cannot reach the PC, use the PC dashboard or ask your network
administrator about permitted local access. Stop the demo with Ctrl+C in the
launcher window. Each run creates a new temporary folder under sessions/.
