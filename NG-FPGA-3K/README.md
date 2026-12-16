# NG-FPGA-3K

A custom FPGA fabric and an open-source toolchain wrapper for compiling Verilog into configuration bitstreams.

**Status** — Project planning. The initial target is a 64-LUT4 prototype emulated on a PYNQ-Z2. The longer-term target is 3,072 LUT4s in 384 eight-LUT clusters arranged in a 16 × 24 grid.

## First milestone — reconfigure a running prototype

Build the PYNQ-Z2 host bitstream once. Load two different user designs through the Zynq ARM processor and verify that the LED behaviour changes while the host bitstream stays unchanged.

- [ ] Generate an eight-cluster prototype with [FABulous](https://github.com/FPGA-Research/FABulous).
- [ ] Verify LUT input ordering, register reset and programmable routing in simulation.
- [ ] Compile a counter and a second design with a different blink rate using Yosys, nextpnr-generic and the FABulous bitstream generator.
- [ ] Load both bitstreams into the simulated fabric and compare outputs against the original RTL.
- [ ] Repeat on the PYNQ-Z2 and record the measured blink rates.

## Planned source layout

| Directory | Purpose |
| --- | --- |
| `fabric/` | Tile definitions, routing and configuration architecture |
| `rtl/` | Configuration controller and hardware interfaces |
| `verification/` | Testbenches and reference models |
| `toolchain/` | Build scripts and bitstream generation wrapper |
| `examples/` | User designs for the fabric |
| `boards/pynq-z2/` | Host design and ARM loader |

## Scaling to silicon

Measure routing success, timing and configuration size at 64 and 256 LUTs before scaling to 3,072. Use a placed and routed tile to estimate die area before selecting a process or committing to RAM and DSP resources.
