# SVGA_ABC Example

## Description

This example shows how an alphanumeric display works with video memory and a character generator.
The video memory stores the data for one screen. The screen is divided into characters, and each character takes one byte.
Because the memory stores a whole character rather than an individual pixel, the video memory of an alphanumeric display is much smaller than that of a graphics display. A separate memory is required for the character generator.
The character-generator memory holds the graphical representation of the characters.

The video memory has two ports. One port is used by a CPU or a finite-state machine.
The other port is used by the video controller.
The character address is formed from the PIXEL_Y and PIXEL_X signals. The lower bits are discarded, and the resulting memory index goes to the upper bits of the character-generator address. The lower bits of PIXEL_Y go to the lower bits of the character-generator address, which produces the character line by line.

The character generator stores character images as 8 rows of 8 pixels.
At a display resolution of 1024x768 this gives a screen of 96 rows by 128 characters.
The characters would be very small and hard to read.
This example therefore ignores bit 0 of PIXEL_X and PIXEL_Y, and the screen is 48 rows by 64 characters.

The video-memory component contains a state machine that fills the memory with a given initial value.

This example implements a state machine that writes a repeating row of digits from 0 to 9 on the top line.
The bottom line shows uppercase and lowercase letters. The center of the screen shows the string "Hello, world!"


## Structure

![](./doc/svga_abc.png)


## Main Components

* VIDEO_MEMORY — alphanumeric display memory
* TEXT_ROM — character-generator memory
* VGA — VGA controller
    - located outside the lab_top component
* CPU or FSM — source that fills the video memory

## Simulation

* run_sim_vivado/sim_01 — simulation directory for Vivado
* run_sim_verilator/sim_01 — simulation directory for Verilator

Simulation runs together with the SVGA_IMITATOR program, which shows the image being formed. The run produces the file svga_o.png

## Resulting Image

![](./doc/svga_0.png)
