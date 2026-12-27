# Digital Design, Verification & physical design 

**Author:** Gagan Sharma  
**GitHub:** [Gagansharma09](https://github.com/Gagansharma09)  
**Institute:** IIT Madras — BS Electronic Systems

A collection of projects covering digital design, SystemVerilog, ASIC design, embedded systems, sensors, and hardware-oriented applications.

## Projects
### 1. Sensor Outlier Detection(improved)@SCL 0.8un pdk 
### 2. CMOS BASED 2 STAGE PROGRAMMBLE GAIN AMPLIFIER @0.8un pdk 
### 3. Earth quake Detection System using zynq based FPga
### 4. Uart DV and RTL to gds @ 130nm pdk 


<a name="5-post-silicon-validation-with-a-cora-z7-07s"></a>

### 5. 🔬 [Post-silicon validation with a Cora Z7-07S](POST_SILICON_VALIDATION/README.md)

[![Cora Z7-07S board setup](POST_SILICON_VALIDATION/badges/cora-z7.svg)](POST_SILICON_VALIDATION/README.md#connect-the-board-to-jupyter) [![SystemVerilog RTL sources](POST_SILICON_VALIDATION/badges/systemverilog.svg)](POST_SILICON_VALIDATION/rtl/) [![74HC86 quad XOR gate pinout](POST_SILICON_VALIDATION/74HC86/badges/xor.svg)](POST_SILICON_VALIDATION/74HC86/README.md#bench-and-wiring) [![16 of 16 truth-table checks passed across four gates](POST_SILICON_VALIDATION/74HC86/badges/truth-table.svg)](POST_SILICON_VALIDATION/74HC86/README.md#functional-results)

A SystemVerilog pattern engine drives a physical **74HC86 quad XOR** from Pmod JA. All 16 truth-table checks passed across four gates. The gate 4 timing sweep measured **18–23 ns** from FPGA launch to capture, including the breadboard and FPGA I/O.

[Connection guide](POST_SILICON_VALIDATION/README.md#connect-the-74hc86) · [RTL](POST_SILICON_VALIDATION/rtl/) · [XDC and SDC](POST_SILICON_VALIDATION/constraints/) · [74HC86 report](POST_SILICON_VALIDATION/74HC86/README.md) · [Notebook](POST_SILICON_VALIDATION/74HC86/hc86_tests.ipynb) · [Results](POST_SILICON_VALIDATION/74HC86/results/)

<details>
<summary>🔌 How to connect the Cora Z7 to the 74HC86</summary>

Boot the Cora with its PYNQ image and connect the host by Ethernet to open Jupyter on the board. Use the matching pattern-engine bitstream. **Power off before connecting or moving wires.** Connect JA6 (3.3 V) to pin 14 and JA5 (ground) to pin 7. Use only 3.3 V logic. Ground unused inputs, remove those grounds before driving a new gate and leave unused outputs open.

| Gate | JA1 drives A | JA2 drives B | JA3 senses Y |
|:---:|---:|---:|---:|
| 1 | 1 | 2 | 3 |
| 2 | 4 | 5 | 6 |
| 3 | 9 | 10 | 8 |
| 4 | 12 | 13 | 11 |

![Gate 4 normal wiring, 14-pin top view](POST_SILICON_VALIDATION/74HC86/gate4_wiring.svg)

For gate 4, move **only JA3** from 11 to 12 for `ref_A`, then to 13 for `ref_B`. For `swapped`, return JA3 to 11 and exchange JA1 and JA2 at pins 12 and 13. Check the swap by eye. XOR gives the same truth table either way.

</details>
