`include "config.svh"

// litex_soc_m2 with its program RAM beside it.
//
// Port A of cpu_memory is the CPU. Those pins are mem_* on the generated
// core: the core drives the address and the write, the memory drives the
// read data. Port B is the load port. It keeps the dpram_* names lab_top
// already uses, and it does not enter the generated core: both the loader
// and the array are outside that netlist. Wishbone ack stays in the core.

module litex_soc_top_m2
(
    input                        clk,
    output                 [7:0] debug,

    input                 [11:0] dpram_adr,
    output                [31:0] dpram_dat_r,
    input                 [31:0] dpram_dat_w,
    input                  [3:0] dpram_we,

    input                 [31:0] gpio_in,
    output                [31:0] gpio_out,
    output                [31:0] led,

    input                        mmap_m_ack,
    output                [29:0] mmap_m_adr,
    output                 [1:0] mmap_m_bte,
    output                 [2:0] mmap_m_cti,
    output                       mmap_m_cyc,
    input                 [31:0] mmap_m_dat_r,
    output                [31:0] mmap_m_dat_w,
    input                        mmap_m_err,
    output                 [3:0] mmap_m_sel,
    output                       mmap_m_stb,
    output                       mmap_m_we,

    input                        proc_start,
    input                        reset_p,

    input                  [7:0] serial_sink_data,
    output                       serial_sink_ready,
    input                        serial_sink_valid,
    output                 [7:0] serial_source_data,
    input                        serial_source_ready,
    output                       serial_source_valid
);

    logic [11:0] mem_adr;
    logic [31:0] mem_dat_w;
    logic [31:0] mem_dat_r;
    logic [ 3:0] mem_we;

    litex_soc_m2 litex_soc_m2_inst
    (
        .clk,
        .debug,
        .gpio_in,
        .gpio_out,
        .led,
        .mem_adr,
        .mem_dat_r,
        .mem_dat_w,
        .mem_we,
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
        .reset_p,
        .serial_sink_data,
        .serial_sink_ready,
        .serial_sink_valid,
        .serial_source_data,
        .serial_source_ready,
        .serial_source_valid
    );

    cpu_memory
    # (
        .SIZE_KB ( 16 )
    )
    cpu_memory_inst
    (
        .clk,
        .a_addr ( mem_adr     ),
        .a_din  ( mem_dat_w   ),
        .a_we   ( mem_we      ),
        .a_dout ( mem_dat_r   ),
        .b_addr ( dpram_adr   ),
        .b_din  ( dpram_dat_w ),
        .b_we   ( dpram_we    ),
        .b_dout ( dpram_dat_r )
    );

endmodule
