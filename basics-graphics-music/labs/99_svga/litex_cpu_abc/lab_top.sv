`include "config.svh"

module lab_top
# (
    parameter  clk_mhz       = 50,
               w_key         = 4,
               w_sw          = 8,
               w_led         = 8,
               w_digit       = 8,
               w_gpio        = 100,

               screen_width  = 640,
               screen_height = 480,

               w_red         = 4,
               w_green       = 4,
               w_blue        = 4,

               w_x           = $clog2 ( screen_width  ),
               w_y           = $clog2 ( screen_height ),

               // 115200 8N1 delivers one byte about every 87 us. busy falls
               // this long after the last byte. On the board the host may
               // pause while the port drains, so synthesis waits 1 s.
               // Simulation keeps 200 us: 1 s of simulated silence is several
               // minutes of Verilator time.
               `ifdef SYNTHESIS
               hex_timeout_us = 1_000_000
               `else
               hex_timeout_us = 200
               `endif
)
(
    input                        clk,
    input                        slow_clk,
    input                        rst,

    input        [w_key   - 1:0] key,
    input        [w_sw    - 1:0] sw,
    output logic [w_led   - 1:0] led,

    output logic [          7:0] abcdefgh,
    output logic [w_digit - 1:0] digit,

    input        [w_x     - 1:0] x,
    input        [w_y     - 1:0] y,

    output logic [w_red   - 1:0] red,
    output logic [w_green - 1:0] green,
    output logic [w_blue  - 1:0] blue,

    input        [         23:0] mic,
    output       [         15:0] sound,
    input                        mic_we,

    input                        uart_rx,
    output                       uart_tx,

    inout        [w_gpio  - 1:0] gpio
);

    localparam int CLK_HZ             = clk_mhz * 1_000_000;
    localparam int BAUD               = 115200;
    localparam int HEX_TIMEOUT_CYCLES = hex_timeout_us * clk_mhz;
    localparam int VRAM_BYTES         = 4096;

    //------------------------------------------------------------------------
    // Reset and processor start
    // rst and key[0] are active-high. proc_start stays 0 until the hex
    // parser has been busy and then idle (end of the file plus the timeout).

    logic reset_with_key = 1'b0;
    logic proc_start     = 1'b0;
    logic hex_busy;
    logic hex_busy_d     = 1'b0;

    assign abcdefgh = '0;
    assign digit    = '0;
    assign sound    = '0;

    always_ff @(posedge clk) begin
        reset_with_key <= rst | key[0];

        if (reset_with_key) begin
            proc_start <= 1'b0;
            hex_busy_d <= 1'b0;
        end else begin
            hex_busy_d <= hex_busy;
            if (hex_busy_d & ~hex_busy)
                proc_start <= 1'b1;
        end
    end

    //------------------------------------------------------------------------
    // Board UART. Before proc_start the stream is the hex file.
    // After proc_start it is the program's echo channel.

    logic       rx_byte_valid;
    logic [7:0] rx_byte_data;
    logic       tx_byte_ready;
    logic [7:0] tx_byte_data;
    logic       tx_byte_valid;

    uart_receiver
    # (
        .clk_frequency ( CLK_HZ ),
        .baud_rate     ( BAUD   )
    )
    uart_receiver_inst
    (
        .clk,
        .reset      ( reset_with_key ),
        .rx         ( uart_rx        ),
        .byte_valid ( rx_byte_valid  ),
        .byte_data  ( rx_byte_data   )
    );

    uart_transmitter
    # (
        .clk_frequency ( CLK_HZ ),
        .baud_rate     ( BAUD   )
    )
    uart_transmitter_inst
    (
        .clk,
        .reset      ( reset_with_key ),
        .tx         ( uart_tx        ),
        .byte_ready ( tx_byte_ready  ),
        .byte_valid ( tx_byte_valid  ),
        .byte_data  ( tx_byte_data   )
    );

    //------------------------------------------------------------------------
    // Hex load into dpram port 1. The parser packs the first byte of the
    // file into out_data[31:24]. RAM is little-endian, so the bytes are swapped.

    logic        hex_out_valid;
    logic [31:0] hex_out_address;
    logic [31:0] hex_out_data;
    logic        hex_error;

    logic [11:0] dpram_adr;
    logic [31:0] dpram_dat_w;
    logic [31:0] dpram_dat_r;
    logic [ 3:0] dpram_we;

    hex_parser
    # (
        .address_width  ( 32                 ),
        .data_width     ( 32                 ),
        .char_width     ( 8                  ),
        .clk_frequency  ( CLK_HZ             ),
        .timeout_cycles ( HEX_TIMEOUT_CYCLES )
    )
    hex_parser_inst
    (
        .clk,
        .reset       ( reset_with_key                         ),
        .in_valid    ( rx_byte_valid & ~proc_start            ),
        .in_char     ( rx_byte_data                           ),
        .out_valid   ( hex_out_valid                          ),
        .out_address ( hex_out_address                        ),
        .out_data    ( hex_out_data                           ),
        .busy        ( hex_busy                               ),
        .error       ( hex_error                              )
    );

    assign dpram_adr   = hex_out_address[13:2];
    assign dpram_dat_w = { hex_out_data[7:0],
                           hex_out_data[15:8],
                           hex_out_data[23:16],
                           hex_out_data[31:24] };
    assign dpram_we    = (hex_out_valid & ~proc_start & ~reset_with_key) ? 4'hF : 4'h0;

    //------------------------------------------------------------------------
    // SoC UART stream. A received byte is one cycle wide, so hold it until
    // the SoC accepts it. Nothing is presented until the CPU is running,
    // otherwise the hex file would sit in the UART FIFO.

    logic       serial_sink_valid;
    logic       serial_sink_ready;
    logic [7:0] serial_sink_data;
    logic       serial_source_valid;
    logic       serial_source_ready;
    logic [7:0] serial_source_data;

    logic       sink_hold_valid = 1'b0;
    logic [7:0] sink_hold_data;

    always_ff @(posedge clk) begin
        if (reset_with_key | ~proc_start) begin
            sink_hold_valid <= 1'b0;
        end else if (rx_byte_valid) begin
            sink_hold_data  <= rx_byte_data;
            sink_hold_valid <= 1'b1;
        end else if (sink_hold_valid & serial_sink_ready) begin
            sink_hold_valid <= 1'b0;
        end
    end

    assign serial_sink_valid  = proc_start & sink_hold_valid;
    assign serial_sink_data   = sink_hold_data;
    assign serial_source_ready = tx_byte_ready;
    assign tx_byte_valid      = serial_source_valid;
    assign tx_byte_data       = serial_source_data;

    //------------------------------------------------------------------------
    // Wishbone mmap_m -> byte write port of the text memory.
    // Word address 0x2800_0000 is byte 0xA000_0000. sel[0] is the low byte.
    // Reads are acknowledged and return 0. The display keeps the read port.

    logic        mmap_m_ack = 1'b0;
    logic [29:0] mmap_m_adr;
    logic [31:0] mmap_m_dat_w;
    logic [31:0] mmap_m_dat_r;
    logic [ 3:0] mmap_m_sel;
    logic        mmap_m_cyc;
    logic        mmap_m_stb;
    logic        mmap_m_we;
    logic [ 2:0] mmap_m_cti;
    logic [ 1:0] mmap_m_bte;
    logic        mmap_m_err;

    logic [31:0] soc_led;
    logic [31:0] gpio_in;
    logic [31:0] gpio_out;
    logic [ 7:0] debug;

    logic [1:0]  vram_lane;
    logic [31:0] vram_off;
    logic        vram_accept;
    logic        vram_write;

    assign gpio_in = '0;
    assign led     = { soc_led[w_led-1:0], proc_start, hex_busy, reset_with_key };

    assign mmap_m_dat_r = '0;
    assign mmap_m_err   = 1'b0;

    always_comb begin
        if (mmap_m_sel[0])
            vram_lane = 2'd0;
        else if (mmap_m_sel[1])
            vram_lane = 2'd1;
        else if (mmap_m_sel[2])
            vram_lane = 2'd2;
        else
            vram_lane = 2'd3;
    end

    assign vram_off    = {6'd0, mmap_m_adr[25:0], 2'b00} + vram_lane;
    assign vram_accept = mmap_m_cyc & mmap_m_stb & ~mmap_m_ack & ~reset_with_key;
    assign vram_write  = vram_accept & mmap_m_we & (vram_off < VRAM_BYTES);

    always_ff @(posedge clk) begin
        if (reset_with_key)
            mmap_m_ack <= 1'b0;
        else
            mmap_m_ack <= vram_accept;
    end

    logic [11:0] video_w_addr;
    logic [ 7:0] video_w_data;
    logic        video_w_valid;

    assign video_w_valid = vram_write;
    assign video_w_addr  = vram_off[11:0];
    assign video_w_data  = mmap_m_dat_w[8*vram_lane +: 8];

    litex_soc_top_m2 litex_soc_top_m2_inst
    (
        .clk,
        .debug,
        .dpram_adr,
        .dpram_dat_r,
        .dpram_dat_w,
        .dpram_we,
        .gpio_in,
        .gpio_out,
        .led                     ( soc_led            ),
        .mmap_m_ack,
        .mmap_m_adr,
        .mmap_m_bte,
        .mmap_m_cti,
        .mmap_m_cyc,
        .mmap_m_dat_r,
        .mmap_m_dat_w,
        .mmap_m_err,
        .mmap_m_sel,
        .mmap_m_stb,
        .mmap_m_we,
        .proc_start,
        .reset_p                 ( reset_with_key     ),
        .serial_sink_data,
        .serial_sink_ready,
        .serial_sink_valid,
        .serial_source_data,
        .serial_source_ready,
        .serial_source_valid
    );

    //------------------------------------------------------------------------
    // Text display, same pipeline as svga_abc. Glyphs are green 12'h0F0.
    // The outer 16 pixels are forced black, so column 0, column 63,
    // row 0 and row 47 are stored but not visible.

    logic [11:0]      color_q;
    logic [w_x - 1:0] pixel_x;
    logic [w_y - 1:0] pixel_y;
    logic [w_x - 1:0] pixel_x_q;
    logic [w_x - 1:0] pixel_x_q2;

    logic [11:0] video_r_addr;
    logic [ 7:0] video_r_data;
    logic        video_reset_done;

    logic [7:0] index;
    logic [2:0] sub_index;
    logic [7:0] bitmap_out;

    assign pixel_x   = x;
    assign pixel_y   = y;
    assign sub_index = pixel_y[3:1];
    assign video_r_addr = { pixel_y[9:4], pixel_x[9:4] };
    assign index = video_r_data;

    assign red   = color_q[11:8];
    assign green = color_q[7:4];
    assign blue  = color_q[3:0];

    text_rom i_text_rom
    (
        .clock      ( clk        ),
        .index      ( index      ),
        .sub_index  ( sub_index  ),
        .bitmap_out ( bitmap_out )
    );

    always_ff @(posedge clk) begin
        pixel_x_q  <= pixel_x;
        pixel_x_q2 <= pixel_x_q;

        if (pixel_y > 15 && pixel_x > 15 && pixel_x < (1024-16) && pixel_y < (768-16))
            color_q <= bitmap_out[pixel_x_q2[3:1]] ? 12'h0F0 : 12'h000;
        else
            color_q <= '0;
    end

    video_memory
    # (
        .INIT_VALUE ( 8'h20 )
    )
    i_video_memory
    (
        .clk        ( clk              ),
        .reset_p    ( reset_with_key   ),
        .reset_done ( video_reset_done ),
        .r_addr     ( video_r_addr     ),
        .r_data     ( video_r_data     ),
        .w_addr     ( video_w_addr     ),
        .w_data     ( video_w_data     ),
        .w_valid    ( video_w_valid    )
    );

endmodule
