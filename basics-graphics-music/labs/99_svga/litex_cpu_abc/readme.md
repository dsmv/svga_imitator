# LITEX_CPU_ABC Example

## Description

This example is built from two examples:
* 98_1_litex_demo
* svga_abc

The project contains a processor that has access to video memory.
The video controller is unchanged: it uses the second port of the video memory and a character generator to form the image.
The processor has changed. Instead of ROM, a single 16 KB dual-port memory block is used.
Port 0 is used by the processor to fetch instructions and data. Port 1 is used to load the program.
The serial port has changed. The UART controllers are placed directly in lab_top and are connected to the processor through 8-bit parallel buses.

Program loading is handled by the hex_parser component. After the firmware is loaded, or after a reset through button 0, the state machine
starts receiving the data stream, assembling 32-bit words, and writing them into processor memory starting at address 0.
The state machine watches for a pause after each transmitted byte. If the pause exceeds 1 second, the state machine treats the load as finished.
It then disconnects from the RX line and releases the processor from reset. The processor starts executing the program from address 0.

The hex_parser component expects a stream of ASCII characters and converts hexadecimal digits into bytes.
Line breaks are skipped. If an invalid character is encountered, the busy signal is asserted.

The program basics-graphics-music/labs/99_svga/litex_cpu_abc/application/cmake/mkhex.py converts a .bin file into a .hex file.
The .hex file is a plain sequence of hexadecimal digits. It is not Intel HEX format.

The terminal must be set up for 115200 baud:
```
sudo stty -F /dev/ttyUSB0 115200 cs8 -cstopb -parenb raw -echo -ixon -opost
```

The program can be loaded with `cat`:
```
sudo sh -c 'cat application/app/app_01_hello/app_01_hello.hex > /dev/ttyUSB0'
```

The program basics-graphics-music/labs/99_svga/litex_cpu_abc/application/app/app_01_hello prints the string
"Hello from PicoRV32!" in the center of the screen.


The program then receives a byte over UART, sends it back over UART, and displays it on the screen on the line below "Hello from PicoRV32!".

Command files:
* load_program.sh — loads the program
* load_echo.sh — sends the string "012345"


## Structure

![](./doc/litex_cpu_abc.png)


## Main Components

* VIDEO_MEMORY — alphanumeric display memory
* TEXT_ROM — character-generator memory
* VGA — VGA controller
    - located outside the lab_top component
* PicoRV32 — processor with built-in 16 KB RAM
* HEX_PARSER — state machine that loads the processor
* uart_receiver — serial receive state machine
* uart_transmitter — serial transmit state machine



## Simulation

* run_sim_vivado/sim_01 — simulation directory for Vivado
* run_sim_verilator/sim_01 — simulation directory for Verilator

Simulation runs together with the SVGA_IMITATOR program, which shows the image being formed.
The string "Hello from PicoRV32!" appears on frame 50.

Simulation scenario:
* Reset
* Program loading
* Display of the string "Hello from PicoRV32!"
* Transmission and reception of the six characters "012345" over UART
    * the transmitted character is compared with the received one
    * the characters must appear on the screen


Simulation in Vivado stops after the string is displayed and a byte is received. The cause is unknown.
Simulation in Verilator runs to completion.


## Resulting Image

![](./doc/svga_1.png)

## Program View

![](./doc/screenshot_2.png)
