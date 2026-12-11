#!/usr/bin/env python3

#
# LiteX SoC with one 16 KiB RAM and a parallel UART.
#
# PicoRV32 keeps a single bus. That bus is Wishbone: RAM, CSR, UART, GPIO and
# the mmap_m window. The RAM is a true dual-port block at 0x00000000:
#   port 0 — CPU, one-cycle read, READ_FIRST
#   port 1 — raw port (not Wishbone, not AXI-Lite), same timing
# Word address 0 is bytes 0..3. A write uses dat_w and we[3:0]. dat_r shows the
# previous word on the following clock, including when this port writes that
# address (READ_FIRST). The array is not cleared by reset, and port 1 stays
# usable while reset_p is high.
#
# The FPGA netlist does not contain the array. Port 0 is exported as mem_*,
# and cpu_memory (litex/rtl) is the storage, attached by litex_soc_top_m2.
# --sim still builds the array inside this SoC and fills it from the binary.
#
# reset_p = 1 holds the CPU, its bus and the peripherals in reset.
# proc_start = 1 lets the CPU run. Load the flat image through port 1 after
# reset_p falls and before proc_start rises.
#
# `--sim` writes litex/app_01_hello.bin through port 1 and then raises the
# start internally. The console is serial2console. The clock is 1 MHz.
#

import os
import sys

from migen import *
from migen.genlib.cdc import MultiReg

from litex.build.generic_platform import *
from litex.build.io import CRG

from litex.gen import LiteXModule
from litex.soc.cores.gpio import GPIOOut
from litex.soc.integration.soc import *
from litex.soc.integration.builder import *
from litex.soc.interconnect import wishbone
from litex.soc.interconnect import axi
from litex.soc.interconnect.csr import CSRStatus, CSRStorage

SOC_NAME     = "litex_soc_m2"
SYS_CLK_FREQ = int(65e6)
CPU_TYPE     = "picorv32"
CPU_VARIANT  = "minimal"
BUS_STANDARD = "wishbone"
RAM_SIZE     = 0x4000
RAM_ORIGIN   = 0x00000000
NLEDS        = 32
NGPIO        = 32
SIM_CLK_FREQ = int(1e6)

# IOs ----------------------------------------------------------------------------------------------

def get_common_ios():
    return [
        ("clk",        0, Pins(1)),
        ("reset_p",    0, Pins(1)),
        ("proc_start", 0, Pins(1)),
    ]

def get_serial_ios():
    # Byte stream. source_* is SoC -> outside, sink_* is outside -> SoC.
    return [
        ("serial", 0,
            Subsignal("source_valid", Pins(1)),
            Subsignal("source_ready", Pins(1)),
            Subsignal("source_data",  Pins(8)),
            Subsignal("sink_valid",   Pins(1)),
            Subsignal("sink_ready",   Pins(1)),
            Subsignal("sink_data",    Pins(8)),
        )
    ]

def get_debug_ios(debug_width=8):
    return [
        ("debug", 0, Pins(debug_width)),
    ]

def get_led_ios(nleds=NLEDS):
    return [
        ("led", 0, Pins(nleds)),
    ]

def get_gpio_ios(width=NGPIO):
    return [
        ("gpio_out", 0, Pins(width)),
        ("gpio_in",  0, Pins(width)),
    ]

def get_dpram_ios(adr_width):
    # Word address. dat_r is registered, one clock after adr/we/dat_w.
    return [
        ("dpram", 0,
            Subsignal("adr",   Pins(adr_width)),
            Subsignal("dat_w", Pins(32)),
            Subsignal("dat_r", Pins(32)),
            Subsignal("we",    Pins(4)),
        )
    ]

def get_mem_ios(adr_width):
    # CPU side of the external RAM. The SoC drives adr/dat_w/we.
    # dat_r comes back from cpu_memory one clock later.
    return [
        ("mem", 0,
            Subsignal("adr",   Pins(adr_width)),
            Subsignal("dat_w", Pins(32)),
            Subsignal("dat_r", Pins(32)),
            Subsignal("we",    Pins(4)),
        )
    ]

# GPIO ---------------------------------------------------------------------------------------------

class GpioRegs(LiteXModule):
    """CSR names are gpio_out (storage) and gpio_in (status)."""
    def __init__(self, in_pads, out_pads):
        self.out = CSRStorage(len(out_pads), description="GPIO output.")
        self._in = CSRStatus(len(in_pads), description="GPIO input.")
        self.comb += out_pads.eq(self.out.storage)
        self.specials += MultiReg(in_pads, self._in.status)

# RAM ----------------------------------------------------------------------------------------------

class DualPortRam(LiteXModule):
    """16 KiB true dual-port RAM.

    The array is excluded from AutoCSR. Otherwise LiteX adds a third port.

    Port 0 is the Wishbone slave used by the CPU. Port 1 is the raw external
    port. Both reads return the previous contents of the addressed word
    (READ_FIRST), one clock after the address is presented.
    """
    autocsr_exclude = {"mem"}

    def __init__(self, size, bus):
        nwords = size // 4
        self.mem = Memory(32, nwords, name="main_ram")
        port0 = self.mem.get_port(write_capable=True, we_granularity=8, mode=READ_FIRST)
        port1 = self.mem.get_port(write_capable=True, we_granularity=8, mode=READ_FIRST)
        self.specials += self.mem, port0, port1

        self.bus     = bus
        self.ext_adr = Signal(len(port1.adr))
        self.ext_dat_w = Signal(32)
        self.ext_dat_r = Signal(32)
        self.ext_we  = Signal(4)

        self.comb += [
            port0.adr.eq(bus.adr[:len(port0.adr)]),
            port0.dat_w.eq(bus.dat_w),
            bus.dat_r.eq(port0.dat_r),
            bus.err.eq(0),

            port1.adr.eq(self.ext_adr),
            port1.dat_w.eq(self.ext_dat_w),
            port1.we.eq(self.ext_we),
            self.ext_dat_r.eq(port1.dat_r),
        ]
        for byte in range(4):
            self.comb += port0.we[byte].eq(bus.cyc & bus.stb & bus.we & bus.sel[byte])

        # Address is combinational. The RAM captures it on the clock edge, so
        # dat_r and ack are valid on the next cycle.
        self.sync += [
            bus.ack.eq(0),
            If(bus.cyc & bus.stb & ~bus.ack, bus.ack.eq(1)),
        ]

class ExternalRamPort(LiteXModule):
    """Wishbone slave that expects the storage to sit outside the SoC.

    Same timing as DualPortRam: adr/we/dat_w are combinational, dat_r is the
    word captured by the memory on the previous clock, ack arrives with it.
    """
    def __init__(self, size, bus):
        nwords = size // 4
        self.adr   = Signal(log2_int(nwords))
        self.dat_w = Signal(32)
        self.dat_r = Signal(32)
        self.we    = Signal(4)

        self.bus = bus
        self.comb += [
            self.adr.eq(bus.adr[:len(self.adr)]),
            self.dat_w.eq(bus.dat_w),
            bus.dat_r.eq(self.dat_r),
            bus.err.eq(0),
        ]
        for byte in range(4):
            self.comb += self.we[byte].eq(bus.cyc & bus.stb & bus.we & bus.sel[byte])

        self.sync += [
            bus.ack.eq(0),
            If(bus.cyc & bus.stb & ~bus.ack, bus.ack.eq(1)),
        ]

class ImageLoader(LiteXModule):
    """Stand-in for the external master in simulation.

    After sys reset falls, write every word of the flat image through port 1,
    then raise `done`. The CPU is held until `done`.
    """
    def __init__(self, ram, words):
        self.done = Signal()
        count = len(words)
        image = Memory(32, count, init=words, name="sim_image")
        port  = image.get_port(async_read=True)
        self.specials += image, port

        index   = Signal(max=count + 1)
        running = Signal()
        self.comb += [
            running.eq(~ResetSignal("sys")),
            port.adr.eq(Mux(index == count, 0, index)),
            ram.ext_adr.eq(port.adr),
            ram.ext_dat_w.eq(port.dat_r),
            ram.ext_we.eq(Replicate(running & (index != count), 4)),
            self.done.eq(running & (index == count)),
        ]
        self.sync += If(running & (index != count), index.eq(index + 1))

def _hold_cpu_until(soc, run):
    """Keep the CPU in reset until `run` is 1. Peripherals follow reset_p only."""
    target   = soc.cpu.reset
    previous = None
    kept     = []
    for stmt in soc._fragment.comb:
        if getattr(stmt, "l", None) is target:
            previous = stmt.r
            continue
        kept.append(stmt)
    if previous is None:
        raise RuntimeError("PicoRV32 reset is not driven by the SoC controller.")
    soc._fragment.comb = kept
    soc.comb += target.eq(previous | ~run)

def _words_from_bin(path, size):
    with open(path, "rb") as image:
        data = image.read()
    if not data:
        raise SystemExit(f"{path} is empty.")
    if len(data) > size:
        raise SystemExit(f"{path} is {len(data)} bytes, RAM is {size}.")
    if len(data) % 4:
        data += bytes(4 - (len(data) % 4))
    return [int.from_bytes(data[i:i + 4], "little") for i in range(0, len(data), 4)]

# Platform -----------------------------------------------------------------------------------------

class Platform(GenericPlatform):
    def build(self, fragment, build_dir, build_name, **kwargs):
        os.makedirs(build_dir, exist_ok=True)
        os.chdir(build_dir)
        conv_output = self.get_verilog(fragment, name=build_name)
        conv_output.write(f"{build_name}.v")

# SoC ----------------------------------------------------------------------------------------------

class LiteXSoCM2(SoCMini):
    def __init__(self, name=SOC_NAME, sys_clk_freq=SYS_CLK_FREQ, sim=False, ram_init=None, **kwargs):
        self.mem_map = {
            "rom"      : RAM_ORIGIN,
            "sram"     : 0x01000000,
            "main_ram" : RAM_ORIGIN,
        }

        if sim:
            from litex.build.sim import SimPlatform
            # Verilator's LiteX harness always elaborates a top module named "sim".
            platform = SimPlatform("SIM", [("sys_clk", 0, Pins(1))], name="sim")
            platform.add_extension(get_serial_ios())
            self.submodules.crg = CRG(clk=platform.request("sys_clk"))
        else:
            platform = Platform(device="", io=get_common_ios())
            platform.name = name
            platform.add_extension(get_serial_ios())
            self.submodules.crg = CRG(
                clk = platform.request("clk"),
                rst = platform.request("reset_p"),
            )
        kwargs["uart_name"] = "sim"
        # One RAM, added below. Drop the integrated memories even if the CLI asks.
        kwargs["integrated_rom_size"]       = 0
        kwargs["integrated_sram_size"]      = 0
        kwargs["integrated_main_ram_size"]  = 0
        kwargs["integrated_rom_init"]       = [0]
        kwargs["cpu_reset_address"]         = RAM_ORIGIN

        platform.add_extension(get_led_ios())
        platform.add_extension(get_gpio_ios())

        SoCCore.__init__(self, platform, clk_freq=sys_clk_freq, ident=f"LiteX standalone SoC - {name}", **kwargs)
        # Libraries are built with the ROM flow. There is no ROM and no BIOS.
        self.cpu.use_rom = True

        self.leds = GPIOOut(pads=platform.request("led"))
        self.gpio = GpioRegs(
            in_pads  = platform.request("gpio_in"),
            out_pads = platform.request("gpio_out"),
        )

        ram_bus = wishbone.Interface(
            data_width    = self.bus.data_width,
            address_width = self.bus.address_width,
            addressing    = self.bus.addressing,
            bursting      = self.bus.bursting,
        )
        if sim:
            self.ram = DualPortRam(size=RAM_SIZE, bus=ram_bus)
        else:
            # The array is cpu_memory, instantiated next to this module.
            # Port 0 leaves through mem_*. Port 1 is the wrapper's dpram pins:
            # the loader and the memory are both outside this netlist.
            self.ram = ExternalRamPort(size=RAM_SIZE, bus=ram_bus)
        self.bus.add_slave(
            name   = "main_ram",
            slave  = ram_bus,
            region = SoCRegion(origin=RAM_ORIGIN, size=RAM_SIZE, mode="rwx"),
        )

        if sim:
            if not ram_init:
                raise SystemExit("Simulation needs the flat RAM image.")
            self.loader = ImageLoader(self.ram, _words_from_bin(ram_init, RAM_SIZE))
            cpu_run = self.loader.done
        else:
            platform.add_extension(get_mem_ios(len(self.ram.adr)))
            pads = platform.request("mem")
            self.comb += [
                pads.adr.eq(self.ram.adr),
                pads.dat_w.eq(self.ram.dat_w),
                pads.we.eq(self.ram.we),
                self.ram.dat_r.eq(pads.dat_r),
            ]
            cpu_run = platform.request("proc_start")
        _hold_cpu_until(self, cpu_run)

        # CPU reaches external logic through this window.
        m_bus = {
            "wishbone": wishbone.Interface(),
            "axi-lite": axi.AXILiteInterface(),
        }[kwargs["bus_standard"]]
        self.bus.add_slave(
            name   = "mmap_m",
            slave  = m_bus,
            region = SoCRegion(origin=0xa000_0000, size=0x1000_0000, cached=False),
        )
        platform.add_extension(m_bus.get_ios("mmap_m"))
        self.comb += m_bus.connect_to_pads(platform.request("mmap_m"), mode="master")

        platform.add_extension(get_debug_ios())
        debug_pads = platform.request("debug")
        self.comb += [
            debug_pads[0].eq(0),
            debug_pads[1].eq(1),
        ]

# Build --------------------------------------------------------------------------------------------

def main():
    from litex.build.parser import LiteXArgumentParser
    parser = LiteXArgumentParser(description="LiteX SoC litex_soc_m2, 16 KiB dual-port RAM.")
    target_group = parser.add_argument_group(title="Generator options")
    target_group.add_argument("--name",         default=SOC_NAME, help="SoC name.")
    target_group.add_argument("--build",        action="store_true", help="Generate the Verilog and the software support.")
    target_group.add_argument("--sim",          action="store_true", help="Build and run this SoC in Verilator.")
    target_group.add_argument("--non-interactive", action="store_true", help="Run the simulation without reading the terminal.")
    target_group.add_argument("--sys-clk-freq", default=SYS_CLK_FREQ, type=float, help="System clock frequency.")
    target_group.add_argument("--ram-init",     default=None, help="Flat binary loaded through the external RAM port in --sim.")
    builder_args(parser)
    soc_core_args(parser)
    parser.set_defaults(
        cpu_type                 = CPU_TYPE,
        cpu_variant              = CPU_VARIANT,
        bus_standard             = BUS_STANDARD,
        integrated_rom_size      = 0,
        integrated_sram_size     = 0,
        integrated_main_ram_size = 0,
        cpu_reset_address        = RAM_ORIGIN,
    )
    args = parser.parse_args()

    sys_clk_freq = int(float(args.sys_clk_freq))
    if args.sim and sys_clk_freq == SYS_CLK_FREQ:
        sys_clk_freq = SIM_CLK_FREQ

    ram_init = args.ram_init
    if args.sim and ram_init is None:
        ram_init = os.path.join(os.path.dirname(os.path.abspath(__file__)), "app_01_hello.bin")

    soc = LiteXSoCM2(
        name         = args.name,
        sys_clk_freq = sys_clk_freq,
        sim          = args.sim,
        ram_init     = ram_init,
        **soc_core_argdict(args)
    )

    builder_kwargs = builder_argdict(args)
    if args.sim and not builder_kwargs.get("output_dir"):
        builder_kwargs["output_dir"] = os.path.join("build", args.name + "_sim")
    builder = Builder(soc, **builder_kwargs)
    if args.sim:
        from litex.build.sim.config import SimConfig
        sim_config = SimConfig()
        sim_config.add_clocker("sys_clk", freq_hz=sys_clk_freq)
        sim_config.add_module("serial2console", "serial")
        builder.build(
            run         = True,
            sim_config  = sim_config,
            interactive = not args.non_interactive,
        )
    else:
        builder.build(build_name=args.name, run=args.build)

if __name__ == "__main__":
    main()
