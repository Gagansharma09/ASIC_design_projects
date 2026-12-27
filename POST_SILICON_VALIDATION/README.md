# FPGA tester for post-silicon validation

[![Cora Z7-07S board setup](badges/cora-z7.svg)](#connect-the-board-to-jupyter) [![SystemVerilog RTL sources](badges/systemverilog.svg)](rtl/) [![FCLK0 target of 100 MHz in the Cora XDC](badges/clock.svg)](constraints/pattern_engine.xdc) [![All five RTL testbenches passed in simulation](badges/rtl-tests.svg)](#rtl-simulation-checks)

A **Cora Z7-07S** drives the inputs of a physical logic IC and checks its response at a programmed clock edge. Python on the Zynq processor loads vectors and collects results. The FPGA handles the timing, so the interval between driving and sampling does not depend on Python execution speed.

[Connect the board](#connect-the-board-to-jupyter) · [Wire the chip](#connect-the-74hc86) · [Change the timing probe](#gate-4-timing-connections) · [Choose RTL and constraints](#rtl-and-constraints) · [Check the AXI interface](#axi-registers)

<a name="experiments"></a>

## 🧪 Experiments

| Device | What was tested | Evidence |
|:---|:---|:---|
| [74HC86 quad XOR](74HC86/README.md) | Four gates tested individually on one chip. All 16 truth-table checks passed. Gate 4 was used for the timing sweep. | [Jupyter notebook](74HC86/hc86_tests.ipynb) · [CSVs and timing plot](74HC86/results/) |

The [RTL](rtl/) and [constraints](constraints/) implement the shared tester. Each chip directory contains its own setup, notebook and results. The 74HC86 is the external device under test.

**What changed at 22 ns?** When the fixed input was low, both alternating patterns passed one million comparisons at 22 ns per vector. When the fixed input was high, both failed at 22 ns and passed at 24 ns. These periods apply to the full FPGA–breadboard–chip path. The [timing analysis](74HC86/README.md#gate-4-timing) explains how input reference measurements help estimate the gate contribution.

<a name="connect-the-board-to-jupyter"></a>

## 💻 Connect the board to Jupyter

To inspect the experiment offline, open the [saved notebook](74HC86/hc86_tests.ipynb) or [report](74HC86/README.md). To repeat it on hardware, use a Cora Z7-07S with a compatible PYNQ Linux microSD image, an Ethernet connection, a breadboard, jumper wires and a 14-pin 74HC86.

1. **Prepare the board.** Start with the chip disconnected. Boot the Cora from microSD and connect its Ethernet port to the host or local network. Open the Jupyter address configured for that image in a browser. The Python kernel must run on the Zynq processor.
2. **Check the files.** The recorded project root was `/home/xilinx/jupyter_notebooks/openxc7_pattern_engine`. Adjust the paths if the notebook is copied elsewhere. The board needs the matching `bitstreams/pattern_engine.bit` and `python/pattern_engine.py` from the OpenXC7 project. These two runtime files are separate from the RTL in this directory.
3. **Prepare the XOR modules.** The notebook contains the source for `hc86.py` and `hc86_characterize.py`. Save those definitions under `python/` if needed. Only use the source cells headed with the corresponding module names. Skip the empty `%%writefile` cell and the cells that rewrite files from kernel history.
4. **Check the tester.** Run the following block with the full pattern-engine design. A successful self-test checks communication and internal operation. The external chip and the wires still need a truth-table test.
5. **Connect one gate.** Shut down Linux and disconnect power before wiring. After each power cycle, reconnect to Jupyter and repeat the initialization block. Run the relevant gate or stage only. **Do not run the entire notebook unattended.** Several cells require different physical connections.

```python
from pathlib import Path
import sys

root = Path("/home/xilinx/jupyter_notebooks/openxc7_pattern_engine")
sys.path.insert(0, str(root / "python"))
from pattern_engine import PatternEngine

pe = PatternEngine.from_bitstream(str(root / "bitstreams" / "pattern_engine.bit"))
print("Self-test passed", pe.selftest(rounds=2))
```

<a name="connect-the-74hc86"></a>

## 🔌 Connect the 74HC86

> [!WARNING]
> Disconnect power before moving a jumper. Use the **3.3 V** supply and the matching Cora bitstream. Keep 5 V off every Pmod signal. Never join two driven outputs or leave a ground jumper on an input that the FPGA will drive. Check the JA pin 1 marking and the IC notch before powering up.

![Gate 4 normal wiring. JA1 to pin 12, JA2 to pin 13, JA3 from pin 11, JA5 to pin 7 and JA6 to pin 14.](74HC86/gate4_wiring.svg)

Read the chip from the top, with the notch up. Pin 1 is at the upper left. The **JA numbers** are connector positions, **Y18/Y19/Y16** are FPGA package pins and the **numeric IC pins** are the legs of the 74HC86.

| Pmod JA | FPGA pin | Direction at FPGA | Connect to the IC |
|:---|:---:|:---|:---|
| JA1 | Y18 | Output `ja1`, channel 0 | Selected input A |
| JA2 | Y19 | Output `ja2`, channel 1 | Selected input B |
| JA3 | Y16 | Input `ja3`, channel 2 | Selected output Y in normal wiring |
| JA5 | GND | Ground | Pin 7 and the breadboard ground rail |
| JA6 | 3.3 V | Supply | Pin 14 (VCC) |

The [board constraints](constraints/pattern_engine.xdc) use LVCMOS33, 4 mA drive and slow slew on JA1 and JA2, plus a pull-down on JA3. The [board top](rtl/cora_z7_top.sv) drives JA1 and JA2 low when idle. JA3 can only sense a signal.

### Select one gate

Choose one row. Keep the power connections fixed. Tie the listed unused inputs to the common ground rail and leave the unused outputs unconnected. **Remove the previous input grounds before moving to a different gate.**

| Gate | JA1 → A | JA2 → B | JA3 ← Y | Ground unused inputs | Leave outputs open |
|:---:|---:|---:|---:|:---|:---|
| 1 | 1 | 2 | 3 | 4, 5, 9, 10, 12, 13 | 6, 8, 11 |
| 2 | 4 | 5 | 6 | 1, 2, 9, 10, 12, 13 | 3, 8, 11 |
| 3 | 9 | 10 | 8 | 1, 2, 4, 5, 12, 13 | 3, 6, 11 |
| 4 | 12 | 13 | 11 | 1, 2, 4, 5, 9, 10 | 3, 6, 8 |

After initialization, use the XOR helper for the gate you wired. The generic driver's `truth_table()` expects a NAND gate.

```python
import hc86

gate = 4
hc86.wiring(gate)  # Print the expected connections and check the jumpers.
```

Once the wiring matches, run the test. Confirm that the requested pairs `00, 01, 10, 11` give `0, 1, 1, 0` before interpreting timing data.

```python
result = hc86.test_gate(pe, gate, marking="74HC86")
print("Complete", result["complete"])
```

<a name="gate-4-timing-connections"></a>

### 🔁 Gate 4 timing connections

Keep the same ground, supply and unused-input wiring as gate 4 above. Change the connections **with power off** between stages. The last column is the expected JA3 reading for the four drive requests `00, 01, 10, 11` in that order.

| Stage | JA1 | JA2 | JA3 | Physical change at the IC | JA3 sequence |
|:---|---:|---:|---:|:---|:---:|
| `normal` | 12 | 13 | 11 | Measure the XOR output | `0110` |
| `ref_A` | 12 | 13 | 12 | Disconnect JA3 from 11 and put it on the same node as JA1 | `0011` |
| `ref_B` | 12 | 13 | 13 | Move only JA3 to the same node as JA2 | `0101` |
| `swapped` | 13 | 12 | 11 | Return JA3 to 11, then exchange JA1 and JA2 | `0110` |

For both reference runs, pin 11 is open. Only the high-impedance sense lead shares a drive node. **Check the swap visually.** Exchanging A and B preserves XOR, so the truth table cannot detect a forgotten swap.

After reinitializing for each wiring change, set `stage` to the matching row and check the printed pin numbers before starting the sweep.

```python
import hc86_characterize as ch

stage = "normal"
ch.wire(stage, 4)
```

```python
ch.run_stage(pe, stage, 4)
```

If `ref_A` fails the 500 ns check on `11 → 01`, the final A level should be **0** while Y should be **1**. Verify where JA3 is connected before treating the failure as a chip defect. See [reference diagnosis](74HC86/README.md#diagnosing-a-reference-check-failure).

<a name="rtl-and-constraints"></a>

## 🧩 RTL and constraints

The Cora implementation uses the Zynq processing system's AXI GP0 port. Five register slices pipeline the AXI channels. The bridge converts AXI3 transactions to AXI4-Lite register accesses. The engine then runs the stored vectors and reports counts and the first failure.

| Compile order for the full tester | Role |
|:---|:---|
| 1. [pattern_engine_all.sv](rtl/pattern_engine_all.sv) | Package, 1,024-vector memory, sequencer, response checker and `pattern_engine` core |
| 2. [pattern_engine_axi.sv](rtl/pattern_engine_axi.sv) | AXI4-Lite register file and core wrapper |
| 3. [axi_reg_slice.sv](rtl/axi_reg_slice.sv) | Pipeline stage reused on each AXI channel |
| 4. [axi3_lite_bridge.sv](rtl/axi3_lite_bridge.sv) | AXI3 to AXI4-Lite bridge |
| 5. [cora_z7_top.sv](rtl/cora_z7_top.sv) | Zynq PS7, clock buffer, reset synchronization and JA mapping |

Select **one** build target and its matching constraints. The Cora tops use Xilinx `PS7` and `BUFG` primitives. The original board project used OpenXC7 with Yosys, nextpnr-xilinx and Project X-Ray.

| Target | Top and source selection | Constraints |
|:---|:---|:---|
| Full Cora tester | `cora_z7_top` with all five sources above | [pattern_engine.xdc](constraints/pattern_engine.xdc) |
| Standalone core | `pattern_engine` from `pattern_engine_all.sv` only | [pattern_engine.sdc](constraints/pattern_engine.sdc) |
| LED diagnostic | [led_test_top.sv](rtl/led_test_top.sv) alone | [led_test.xdc](constraints/led_test.xdc) |
| AXI diagnostic | [axi_test_top.sv](rtl/axi_test_top.sv), [axi_test_regs.sv](rtl/axi_test_regs.sv), register slice and bridge | [axi_test.xdc](constraints/axi_test.xdc) |

The three XDC files are the original board constraints. They target a **10 ns FCLK0 period (100 MHz)** on the internal `clk` net. The standalone SDC was derived from that target for the core's external `clk` port. It defines only the clock. Before timing sign-off, supply the integration-specific input and output delays, clock uncertainty, drive and load. The board XDC and the core SDC apply to different top levels.

<a name="rtl-simulation-checks"></a>

<details>
<summary>✅ RTL simulation checks</summary>

Five testbenches from the OpenXC7 project passed with the original RTL. Icarus Verilog 13 rejected two enum assignments in the bridge, so the two tests that exercise it ran in Verilator 5.046.

| Testbench | Simulator | Result |
|:---|:---|:---|
| `tb_led_test` | Icarus | Passed |
| `tb_pattern_engine` | Icarus | 49 checks passed |
| `tb_pattern_engine_axi` | Icarus | 40 checks passed |
| `tb_axi_test` | Verilator | 72 checks passed |
| `tb_cora_z7_top` | Verilator | 64 checks passed |

The board testbench uses simulated PS7 and I/O behavior, including loopback and a NAND model. The [physical XOR results](74HC86/README.md#functional-results) come from the board notebook.

</details>

<a name="axi-registers"></a>

## 📋 AXI registers

The board driver uses a 4 KiB MMIO window at `0x43C00000`. These offsets apply to the full tester. **Never access MMIO with the LED-only design loaded.** It has no AXI slave. The AXI diagnostic uses the same ID as the tester, so confirm which bitstream you loaded before using the control registers.

| Offset | Register | Purpose |
|:---|:---|:---|
| `0x00` | CTRL | Start on bit 0 or abort on bit 1 |
| `0x04` | STATUS | Bits 0–4 report busy, done, pass, configuration error and aborted |
| `0x08` | VEC_ADDR | Select the instruction address |
| `0x0C–0x18` | VEC_W0–W3 | Write four 32-bit words, low word first. W3 commits and advances the address |
| `0x1C, 0x20, 0x24` | CMP_COUNT, FAIL_COUNT, FAIL_PINS | Count comparisons and failures and identify affected channels |
| `0x28` | FIRST_FAIL | First failing address in bits 25–16 and sampled pins in bits 15–0 |
| `0x2C` | CFG_ERR_ADDR | Address of an invalid vector |
| `0x30` | ID | Expected value `0x50450001` |

For the vector bit fields, loop operation and strobe timing, see [tester design](74HC86/README.md#tester-design).

<a name="hardware-references"></a>

## 📚 Hardware references

- [Digilent Cora Z7 reference manual](https://media.distrelec.com/Web/Downloads/_t/ds/410-370-1_eng_tds.pdf) for Pmod orientation and voltage limits.
- [Digilent Cora Z7-07S master XDC](https://github.com/Digilent/digilent-xdc/blob/master/Cora-Z7-07S-Master.xdc) for FPGA package pins.
- [TI SN74HC86 datasheet](https://www.ti.com/lit/ds/symlink/sn74hc86.pdf) for device pin functions and operating conditions.
