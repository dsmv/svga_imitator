`include "config.svh"

// True dual-port RAM, READ_FIRST, one clock, byte writes.
//
// Each byte is its own RAM with a full-word write. Quartus does not infer
// one array that is written from two processes through a byte slice: it
// keeps the array as registers and then rejects the two drivers. A whole
// byte written from each process is the template it does infer, and the
// same text is what Vivado and Yosys turn into block RAM.
//
// The array has no reset. A parameter cannot be the text of a synthesis
// attribute, so the Intel block name is the macro CPU_MEMORY_RAMSTYLE.
// Override it from the compiler command line. The default is M9K, the
// block on Cyclone IV (rzrd_svga, EP4CE6). ram_style = "block" is what
// Vivado and Yosys, including a Lattice flow, use to pick block RAM.

`ifndef CPU_MEMORY_RAMSTYLE
`define CPU_MEMORY_RAMSTYLE "M9K"
`endif

module cpu_memory
# (
    parameter int SIZE_KB = 16
)
(
    input                        clk,

    input        [$clog2(SIZE_KB * 256) - 1:0] a_addr,
    input        [31:0]                        a_din,
    input        [ 3:0]                        a_we,
    output logic [31:0]                        a_dout,

    input        [$clog2(SIZE_KB * 256) - 1:0] b_addr,
    input        [31:0]                        b_din,
    input        [ 3:0]                        b_we,
    output logic [31:0]                        b_dout
);

    localparam int WORDS = SIZE_KB * 256;

    (* ram_style = "block" *)
    (* ramstyle = `CPU_MEMORY_RAMSTYLE *)
    reg [7:0] mem0 [0:WORDS-1];

    (* ram_style = "block" *)
    (* ramstyle = `CPU_MEMORY_RAMSTYLE *)
    reg [7:0] mem1 [0:WORDS-1];

    (* ram_style = "block" *)
    (* ramstyle = `CPU_MEMORY_RAMSTYLE *)
    reg [7:0] mem2 [0:WORDS-1];

    (* ram_style = "block" *)
    (* ramstyle = `CPU_MEMORY_RAMSTYLE *)
    reg [7:0] mem3 [0:WORDS-1];

    always @(posedge clk) begin
        if (a_we[0]) mem0[a_addr] <= a_din[ 7: 0];
        a_dout[ 7: 0] <= mem0[a_addr];
    end
    always @(posedge clk) begin
        if (b_we[0]) mem0[b_addr] <= b_din[ 7: 0];
        b_dout[ 7: 0] <= mem0[b_addr];
    end

    always @(posedge clk) begin
        if (a_we[1]) mem1[a_addr] <= a_din[15: 8];
        a_dout[15: 8] <= mem1[a_addr];
    end
    always @(posedge clk) begin
        if (b_we[1]) mem1[b_addr] <= b_din[15: 8];
        b_dout[15: 8] <= mem1[b_addr];
    end

    always @(posedge clk) begin
        if (a_we[2]) mem2[a_addr] <= a_din[23:16];
        a_dout[23:16] <= mem2[a_addr];
    end
    always @(posedge clk) begin
        if (b_we[2]) mem2[b_addr] <= b_din[23:16];
        b_dout[23:16] <= mem2[b_addr];
    end

    always @(posedge clk) begin
        if (a_we[3]) mem3[a_addr] <= a_din[31:24];
        a_dout[31:24] <= mem3[a_addr];
    end
    always @(posedge clk) begin
        if (b_we[3]) mem3[b_addr] <= b_din[31:24];
        b_dout[31:24] <= mem3[b_addr];
    end

endmodule
