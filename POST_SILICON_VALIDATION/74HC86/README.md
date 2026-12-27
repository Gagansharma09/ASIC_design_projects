# Post-silicon validation of a 74HC86 with a Cora Z7 FPGA

[![74HC86 quad XOR gate pinout](badges/xor.svg)](#bench-and-wiring) [![16 of 16 truth-table checks passed across four gates](badges/truth-table.svg)](#functional-results) [![Zero errors in 4,000,000 repeated functional comparisons](badges/repeat.svg)](results/gate_summary.csv) [![Gate 4 FPGA launch to capture including wiring and chip, 18 to 23 ns](badges/gate4-path.svg)](#gate-4-timing)

I built a SystemVerilog pattern engine on a **Digilent Cora Z7-07S** to test a physical **74HC86 quad XOR**. Python on the Zynq processor loads test vectors. The FPGA drives two inputs, samples the output at a programmed clock edge and records mismatches. I tested the four gates on one IC individually and used gate 4 to study timing.

**All 16 truth-table checks passed.** The most revealing measurement came from changing how quickly the tester asked for the next answer. At **22 ns per vector**, both alternating patterns with the other input held low passed. With the other input held high, both patterns produced errors at 22 ns and passed at **24 ns**. These thresholds describe the complete bench setup.

| Test | Result | Scope |
|:---|:---|:---|
| Exhaustive logic test | 16/16 matched | Four input pairs on each of four gates |
| Directed patterns | 0 mismatches in 12 comparisons | Three ATPG vectors per gate under normal wiring |
| Pseudorandom responses | 0 wrong in 1,020 responses | 255 sequence positions per gate, captured by replay |
| Repeated functional test | 0 errors in 4,000,000 comparisons | 1,000,000 per gate |
| Switching confirmation | 0 errors in 4,000,000 comparisons | Gate 4, 1,000,000 checks per alternating pattern at its passing period |
| Launch-to-sample timing | 18–23 ns across eight transitions | FPGA output, wiring, gate 4 and FPGA input |
| Estimated gate delay | 4–10 ns across the inferred intervals | Mean of eight estimates ≈ 6.4 ns |

The two sets of four million comparisons used different patterns and timing on the same IC. The switching total counts only the final confirmations. The sweep also found failing settings, and a separate fault run failed two of four checks.

[Tester design](#tester-design) · [Wiring](#bench-and-wiring) · [Logic and faults](#functional-results) · [Timing](#gate-4-timing) · [Switching](#switching-rate) · [Reproduction](#reproducing-the-experiment) · [Data](#result-files)

[Shared tester and connection guide](../README.md) · [RTL](../rtl/) · [Constraints](../constraints/) · [Jupyter notebook](hc86_tests.ipynb) · [Result files](results/)

<a name="tester-design"></a>

## 🧩 Tester design

```mermaid
flowchart TD
    Host["Jupyter and Python on Zynq ARM"] -->|AXI3 to AXI4-Lite| Reg["Control and status registers"]
    Reg -->|Write vectors| Mem["pattern_mem · 1024 vectors"]
    Reg -->|Start or abort| Seq["pattern_sequencer"]
    Mem -->|Vector| Seq
    Seq -->|Read address| Mem
    Seq -->|JA1 and JA2| DUT["74HC86 · one XOR gate"]
    Seq -->|Strobe, expected value, mask and address| Check["response_checker"]
    DUT -->|JA3| Check
    Check -->|Counters and first failure| Reg
```

The host sets up a run and reads the results. The FPGA schedules each sample in hardware, independently of Python execution time. The reusable core has 16 logical channels. This board wrapper drives two physical outputs and listens on one input.

- **Vector memory** stores up to 1,024 instructions of 128 bits each (16 KiB of payload). The RTL also stores two flags per entry for vector legality and a nonzero count. A loop can repeat a short program many times without another host write.
- **Sequencer** drives the stimulus, fetches the next vector and emits a sample strobe. It supports `NEXT`, `LOOP` and `END`. A period is at least two clocks. Strobe zero disables sampling.
- **Response checker** pipelines the pin sample alongside the corresponding expected value, mask and vector address. It compares `(captured ^ expected) & mask` and counts a mismatch if any selected bit differs. It retains the first failing address and captured data, plus a cumulative mask of failing pins.
- **Completion** waits for pending comparisons. A pass requires at least one comparison, zero failures, no configuration error and no abort.

<details>
<summary>128-bit vector format and timing example</summary>

| Bits | Field | Meaning |
|---|---|---|
| 127–124 | `cmd` | 0 = next, 1 = loop, 2 = end |
| 123–112 | `target` | Loop destination |
| 111–96 | `count` | Additional repetitions or loop passes |
| 95–80 | `strobe` | Clocks from launch to sample |
| 79–64 | `period` | Clocks per vector |
| 63–48 | `mask` | Channels to compare |
| 47–32 | `expected` | Expected response bits |
| 31–16 | `oe` | Output enables |
| 15–0 | `stim` | Drive values |

At 100 MHz, a vector with `period=100` and `strobe=50` lasts 1 µs and samples 500 ns after launch. Logical channels 0, 1 and 2 carry A, B and Y respectively. The tables write the pair as **AB**, while the driver packs the stimulus as `A | (B << 1)`.

</details>

<a name="bench-and-wiring"></a>

## 🔌 Bench and wiring

| Item | Setup |
|---|---|
| Device under test (DUT) | One 14-pin IC marked `74HC86`, containing four independent two-input XOR gates |
| Controller | Cora Z7-07S, Zynq processing system, PYNQ Linux, Python and Jupyter |
| Logic | SystemVerilog pattern engine, AXI register interface, OpenXC7 FPGA build |
| Interconnect | Breadboard and jumpers from Pmod JA |
| Supply | Nominal 3.3 V from JA6 to pin 14, JA5 ground to pin 7 |
| Test clock | Up to 100 MHz, with clock changes during the fine sweep |
| Unmeasured conditions | Actual supply voltage, temperature, capacitive load and input slew |

### Normal connections

![Gate 4 top view with JA1 driving pin 12, JA2 driving pin 13 and JA3 sensing pin 11](gate4_wiring.svg)

Pin numbers refer to the 14-pin device viewed from above. In each row, JA1 and JA2 drive the selected inputs. JA3 is the FPGA input that observes the selected output.

| Gate | JA1 → A | JA2 → B | JA3 ← Y |
|:---:|---:|---:|---:|
| 1 | 1 | 2 | 3 |
| 2 | 4 | 5 | 6 |
| 3 | 9 | 10 | 8 |
| 4 | 12 | 13 | 11 |

> [!WARNING]
> Power down before rewiring. Use the matching Cora bitstream and verify the connector orientation. This build drives JA1 and JA2 low when idle and uses JA3 only as an input. Keep 5 V off the Pmod signals. Tie unused CMOS inputs to a defined level, leave unused outputs open and remove any ground jumper from an input before driving it. Never connect two actively driven outputs together.

### Gate 4 timing connections

| Stage | JA1 | JA2 | JA3 | Purpose |
|:---|---:|---:|---:|:---|
| `normal` | 12 | 13 | 11 | Observe Y through the entire path |
| `ref_A` | 12 | 13 | 12 | Observe A at the same node as JA1 |
| `ref_B` | 12 | 13 | 13 | Observe B at the same node as JA2 |
| `swapped` | 13 | 12 | 11 | Exchange the two drive paths and observe Y again |

In both reference stages, disconnect JA3 from pin 11 before moving it. Only the input probe shares a drive node. Verify the final swap visually because XOR is symmetric. A correct truth table cannot confirm the swap.

<a name="functional-results"></a>

## 🧪 Functional results

The expected output is **Y = A ⊕ B**. Each gate should report high only when the two inputs differ.

| A | B | Expected Y | Gate 1 | Gate 2 | Gate 3 | Gate 4 |
|:-:|:-:|:-:|:-:|:-:|:-:|:-:|
| 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| 0 | 1 | 1 | 1 | 1 | 1 | 1 |
| 1 | 0 | 1 | 1 | 1 | 1 | 1 |
| 1 | 1 | 0 | 0 | 0 | 0 | 0 |

| Gate | ATPG mismatches | LFSR mismatches | 16-bit signature | Repeated errors |
|:---:|---:|---:|:---:|---:|
| 1 | 0 / 3 | 0 / 255 | `0x7F0E` | 0 / 1,000,000 |
| 2 | 0 / 3 | 0 / 255 | `0x7F0E` | 0 / 1,000,000 |
| 3 | 0 / 3 | 0 / 255 | `0x7F0E` | 0 / 1,000,000 |
| 4 | 0 / 3 | 0 / 255 | `0x7F0E` | 0 / 1,000,000 |

The long test forms a 1,000-vector block by repeating and truncating the 255-step sequence, then loops that block 1,000 times per gate. At the default 100 MHz clock, the period is 1 µs and the sample offset is 500 ns. This checks repeatability at a generous settling time. The switching sweep below uses much shorter periods.

<a name="could-the-tester-catch-an-error"></a>

### 🔎 Could the tester catch an error?

A separate gate 4 run produced the following four observations. The first two requests passed, so stopping after those would have missed the problem.

| Requested AB | Expected Y | Captured Y | Result |
|:---:|:---:|:---:|:---:|
| `00` | 0 | 0 | ✅ Pass |
| `01` | 1 | 1 | ✅ Pass |
| `10` | 1 | 0 | ❌ Fail |
| `11` | 0 | 1 | ❌ Fail |

Both failures occurred when **A was requested high**. The captured output followed B, exactly as it would for `0 XOR B`. The operator reported a physical stuck-at-zero test. The recorded pattern is consistent with A held low. It cannot by itself distinguish a wiring fault, incorrect drive or an internal device fault. The test routine stops after a failed truth table to avoid interpreting a bad setup as timing data.

### Fault models and test generation

Automatic test pattern generation (ATPG) enumerated subsets of the four input pairs. The model covers six single stuck-at faults at the A, B and Y terminals. The smallest complete sets contain three pairs. The bench used `00`, `01` and `10`.

| Modelled fault | Detecting AB pairs | Why it changes the output |
|:---|:---|:---|
| A stuck at 0 | `10`, `11` | The requested A is 1 |
| A stuck at 1 | `00`, `01` | The requested A is 0 |
| B stuck at 0 | `01`, `11` | The requested B is 1 |
| B stuck at 1 | `00`, `10` | The requested B is 0 |
| Y stuck at 0 | `01`, `10` | The correct output is 1 |
| Y stuck at 1 | `00`, `11` | The correct output is 0 |

The three-vector set detects **6/6 modelled terminal faults in simulation**. For an independent check on the bench, the FPGA deliberately drove one input at a fixed value while retaining the original expected outputs. The [saved notebook](hc86_tests.ipynb) shows **4/4 emulated input faults detected on each gate**. Internal transistor defects and physical shorts are outside this coverage claim.

<details>
<summary>Supplementary bridge fault simulation</summary>

The software also evaluated simplified wired-AND and wired-OR models. For input-to-output bridges it assumes the driven input retains its value. The table lists which requested pairs produce a mismatch under each model. No physical pins were shorted for this calculation.

| Modelled bridge | Wired-AND | Wired-OR |
|---|---|---|
| A to B | `01`, `10` | `01`, `10` |
| A to Y | `01` | `11` |
| B to Y | `10` | `11` |

</details>

### Pseudorandom testing and signatures

Python generates 255 positions using an 8-bit linear feedback shift register (LFSR), seed `0x01`, with feedback polynomial x⁸ + x⁶ + x⁵ + x⁴ + 1. A and B come from bits 0 and 4. The sequence visits 255 nonzero register states but still presents only four distinct input pairs to the gate.

The engine stores counters and first-failure information. To recover the response at position *i*, the driver replays the sequence with only position *i* enabled for comparison against zero. A mismatch at that position encodes a captured one. The software checks the recovered bits individually before compressing them.

- Each gate produced the expected signature **`0x7F0E`**.
- Combining the four captures in software produced the expected multiple-input signature register (MISR) value **`0x53BE`**. Gate 1 supplies bit 0 and gate 4 supplies bit 3. The captures were sequential.

<details>
<summary>Recalculate the two expected signatures locally with Python</summary>

This reference calculation uses the ideal XOR outputs. It can check the sequence and packing convention without an FPGA.

```python
def signature(words):
    s = 0xFFFF
    for word in words:
        feedback = 0x1021 if s & 0x8000 else 0
        s = ((s << 1) ^ feedback ^ word) & 0xFFFF
    return s

state = 1
expected = []
for _ in range(255):
    a, b = state & 1, (state >> 4) & 1
    expected.append(a ^ b)
    fb = ((state >> 7) ^ (state >> 5) ^ (state >> 4) ^ (state >> 3)) & 1
    state = ((state << 1) & 0xFF) | fb

assert state == 1
assert signature(expected) == 0x7F0E
assert signature(0xF * bit for bit in expected) == 0x53BE
```

</details>

<a name="gate-4-timing"></a>

## ⏱️ Gate 4 timing

The tester sweeps the wait time between launching a new input and sampling the expected output. That interval includes the FPGA pins, breadboard wiring and the XOR gate. To estimate the gate contribution, I repeated the measurement with the sense wire at the relevant input pin.

![Gate 4 timing for eight input changes. Measured path brackets span 18 to 23 ns and reference-subtracted estimates span 4 to 10 ns.](results/gate4_timing.svg)

### How the sweep works

1. Hold the starting input pair, change exactly one input and sample Y at a chosen strobe. The other input remains fixed.
2. Find a coarse bracket with a 100 MHz clock (10 ns per tick). Change the clock period and strobe count around the edge to obtain sample offsets spaced roughly 1 ns apart where available. The offset in ns is `1000 × strobe_ticks / clock_MHz`. The script checks the 100 and 50 MHz settings against the board’s Linux clock. Both share a crystal, so this checks consistency only.
3. Run 10 fine rounds with 1,000 samples per transition and setting per round. For each round, bracket the boundary between the last sampled offset with an error and the next tested offset with zero errors.
4. Report the outer bounds over the rounds and the mean and sample standard deviation of their midpoints. A zero SD means the midpoints repeated at this resolution. The timing sweep cannot resolve sub-step jitter.
5. Match each transition to the reference for the **input that changed and its direction**. For example, `11 → 01` is an A falling edge even though Y rises.

### Single-input transitions

All timing columns are in nanoseconds. Every row includes 10 fine rounds. The path columns describe the full setup. The last two columns use reference subtraction.

| AB change | Y | Path bracket | Mean midpoint | SD | Inferred bracket | Estimate |
|:---|:---|---:|---:|---:|---:|---:|
| `00 → 01` | Rise | 19–20 | 19.50 | 0.00 | 5–7 | 6.0 |
| `00 → 10` | Rise | 20–21 | 20.50 | 0.00 | 6–8 | 7.0 |
| `01 → 00` | Fall | 18–19 | 18.50 | 0.00 | 4–6 | 5.0 |
| `01 → 11` | Fall | 19–20 | 19.50 | 0.00 | 5–7 | 6.0 |
| `10 → 00` | Fall | 19–20 | 19.50 | 0.00 | 4–6 | 5.0 |
| `10 → 11` | Fall | 19–20 | 19.50 | 0.00 | 5–7 | 6.0 |
| `11 → 01` | Rise | 21–23 | 21.80 | 0.48 | 6–9 | 7.3 |
| `11 → 10` | Rise | 22–23 | 22.50 | 0.00 | 8–10 | 9.0 |

**Worked example.** For `00 → 10`, the entire path measured 20–21 ns. The A rising reference measured 13–14 ns. Subtracting opposite endpoints gives a lower estimate of `20 − 14 = 6 ns` and an upper estimate of `21 − 13 = 8 ns`. The difference of the means is `20.50 − 13.50 = 7.00 ns`.

The two reference captures in the [notebook](hc86_tests.ipynb) give the following corrections. The direction in this table refers to the probed input.

| Probe | Rising bracket | Rising mean | Falling bracket | Falling mean |
|:---|---:|---:|---:|---:|
| `ref_A` at pin 12 | 13–14 ns | 13.50 ns | 14–15 ns | 14.50 ns |
| `ref_B` at pin 13 | 13–14 ns | 13.50 ns | 13–14 ns | 13.50 ns |

Across the eight transitions the estimated output rise and fall delays averaged about **7.3 ns** and **5.5 ns**, respectively. The overall mean was **6.4 ns**. These values describe one gate under the bench conditions. The brackets do not include all systematic measurement uncertainty.

### Swapped paths and simultaneous transitions

Exchanging the two drive wires helps distinguish effects that follow the IC input from effects that follow the FPGA channel. The analysis assumes that the other contributions stay stable between runs.

| Y edge | Estimated chip A − B | Estimated tester JA1 − JA2 |
|:---|---:|---:|
| Rise | +0.07 ns | +0.07 ns |
| Fall | +0.25 ns | +0.25 ns |

Both differences are below the effective 1–2 ns step size. **No input-path asymmetry was resolved.**

For `00 ↔ 11`, Y should remain low. For `01 ↔ 10`, Y should remain high. The FPGA saw no incorrect levels in either direction at the tested offsets from 10 to 120 ns. Short pulses could still occur before the first sample, between sample times or below the receiver's detection threshold.

<a name="switching-rate"></a>

## 📈 Switching rate

For each pattern the tester alternated between two input pairs, sampled at the end of each vector and confirmed a passing setting over one million comparisons. The longest failing period and the shortest confirmed period bracket the observed transition between failing and passing settings.

| Alternating AB | Fixed input | Longest failing period | Shortest confirmed period | Vector rate | Nominal Y frequency | Errors at confirmed period |
|:---|:---|---:|---:|---:|---:|---:|
| `00 ↔ 10` | B = 0 | 20 ns | 22 ns | 45.5 M/s | 22.7 MHz | 0 / 1,000,000 |
| `01 ↔ 11` | B = 1 | 22 ns | 24 ns | 41.7 M/s | 20.8 MHz | 0 / 1,000,000 |
| `00 ↔ 01` | A = 0 | 20 ns | 22 ns | 45.5 M/s | 22.7 MHz | 0 / 1,000,000 |
| `10 ↔ 11` | A = 1 | 22 ns | 24 ns | 41.7 M/s | 20.8 MHz | 0 / 1,000,000 |

One complete Y cycle takes two vectors. At 22 ns per vector the tester applies `1000 / 22 ≈ 45.5` million vectors per second, corresponding to `500 / 22 ≈ 22.7 MHz` at Y. The frequency column follows from the programmed alternation. The sweep establishes a tested rate for this signal path, leaving the IC's standalone maximum frequency unknown.

<a name="comparison-with-published-specifications"></a>

## 📑 Comparison with published specifications

The marking `74HC86` alone cannot identify the supplier of this sample. The TI and Nexperia parts below serve as references.

| Supply | TI SN74HC86 delay (ns) | Nexperia 74HC86 delay (ns) | Source |
|:---|---:|---:|:---|
| 2.0 V | 40 / 100 / 125 | 39 / 120 / 150 | Published |
| 3.3 V | ≈19 / ≈37 / — | ≈21 / ≈44 / — | Local interpolation only |
| 4.5 V | 12 / 20 / 25 | 14 / 24 / 30 | Published |
| 6.0 V | 10 / 17 / 21 | 11 / 20 / 26 | Published |

Each published row lists typical at 25 °C, maximum at 25 °C and maximum over −40 to +85 °C, in that order. The two estimates at 3.3 V use log-log interpolation of the 2.0 V and 4.5 V entries. Neither manufacturer guarantees these interpolated values.

The reference tables use a 50 pF load and defined voltage crossing points. The breadboard load, actual supply voltage, temperature, slew and FPGA switching threshold were unmeasured. Moving the JA3 probe can also change the loading. These differences prevent a meaningful claim of a speed advantage or datasheet compliance from the 6.4 ns estimate.

**What remains open.** The experiment did not measure DC input thresholds, output drive levels, power, rise or fall times, or variations across chips and operating conditions. To validate the delay estimate, probe the DUT input and output together with a calibrated oscilloscope, control the load and supply, and compare the 50% crossings for the same eight transitions.

<a name="reproducing-the-experiment"></a>

## 🔁 Reproducing the experiment

Open [hc86_tests.ipynb](hc86_tests.ipynb) to inspect the original code, saved gate tests, timing measurements and plots. The [shared setup guide](../README.md#connect-the-board-to-jupyter) covers the board environment and required files.

> [!IMPORTANT]
> Use the notebook one stage at a time. It preserves earlier setup attempts, including an empty `%%writefile` cell and an `hc86` import error, followed by successful tests. Skip the setup attempts and history-based file writes when the modules are installed. Each change of gate or timing probe needs a physical wiring check.

1. Set up the Cora Z7-07S with its PYNQ environment. Make the matching `pattern_engine.bit`, `pattern_engine.py`, `hc86.py` and `hc86_characterize.py` available to the notebook. The plotting step uses Matplotlib.
2. With power off, connect the first gate using the normal wiring table. Power up, load the tester and check communication with the pattern engine. Run the self-test before testing the external gate.
3. Run the functional test on the selected gate. Check the four rows before continuing to the generated vectors, signature, coarse timing and repeat tests. Repeat for the remaining gates, powering down before changing connections and reinitializing the engine after each power cycle.
4. Use gate 4 for the four characterization stages, in order. Check wiring physically before each run. The reference runs read the corresponding input directly, so a normal XOR truth-table test is inappropriate while JA3 is on an input.
5. Preserve the baseline files separately from intentional fault runs. The reporting functions select the newest saved files by name. Check the board clock, run dates, completion flags and stage files before generating a report. An interrupted run can leave a partial file.

<details>
<summary>Calls used on the board</summary>

Run this setup block after each boot with the Python modules on the import path. Set the bitstream path to match the board. The example uses the notebook’s project root as the working directory.

```python
from pattern_engine import PatternEngine
import hc86
import hc86_characterize as ch

pe = PatternEngine.from_bitstream("bitstreams/pattern_engine.bit")
print("Self-test passed", pe.selftest(rounds=2))
```

After a successful self-test, run one gate at a time in normal wiring. Set `gate` to the physical gate under test. Use `hc86.test_gate` for XOR. The generic driver’s `truth_table()` expects NAND.

```python
gate = 1
hc86.wiring(gate)
result = hc86.test_gate(pe, gate, marking="74HC86")
print("Complete", result["complete"])
```

For the detailed timing test, select **one** stage per physical wiring setup. The `wire` function prints the required pin connections. It cannot move or verify the jumpers.

```python
gate = 4
stage = "normal"  # Next setups use "ref_A", "ref_B" and "swapped".
ch.wire(stage, gate)
```

After verifying the connections and initializing the tester for that setup, run the following cell.

```python
ch.run_stage(pe, stage, gate)
```

With the saved results and supporting modules present, regenerate the reports without exercising the chip.

```python
hc86.report()
report = ch.datasheet(4, vcc=3.3)
print(report)
```

The original workflow writes per-gate JSON and CSV files to `hc86_data/`, stage CSVs to `hc86_char/`, and generates `74HC86_report.md` and `74HC86_datasheet.md`. Those filenames describe local outputs of the procedure.

</details>

<a name="diagnosing-a-reference-check-failure"></a>

### 🛠️ Diagnosing a reference check failure

During setup the `ref_A` check failed on `11 → 01` at 500 ns. At the end of that transition A is low but XOR is high. This makes the transition useful for checking the sense connection before interpreting any timing results. The later successful A reference run gave the 13–14 ns rising and 14–15 ns falling brackets used above.

| JA3 observes | Captures for requests `00, 01, 10, 11` |
|---|---|
| A directly | `0, 0, 1, 1` |
| B directly | `0, 1, 0, 1` |
| XOR output | `0, 1, 1, 0` |

A pattern can have multiple causes. For example, an A-low fault and probing B directly both give `0, 1, 0, 1`. Check the wiring and test mode before diagnosing the silicon.

<a name="result-files"></a>

## 📂 Result files

These files transcribe the reported results into machine-readable summaries. They preserve the distinction between the baseline run, the separate fault observation, and inferred timing. The [notebook](hc86_tests.ipynb) preserves the displayed outputs. To regenerate the full error-rate curves from scratch, use the original per-strobe logs from the board. The summary CSVs contain only the reported boundaries.

| File | Contents |
|:---|:---|
| [Gate summary](results/gate_summary.csv) | Pin mapping, truth table, normal ATPG and LFSR results, signatures and repeat counts |
| [Separate gate 4 fault run](results/gate4_fault_run.csv) | Requested inputs, expected and captured outputs, and verdicts |
| [Gate 4 timing](results/gate4_timing.csv) | Eight transitions, sample brackets, midpoint statistics and inferred delays |
| [Gate 4 switching](results/gate4_switching.csv) | Four alternating patterns, boundary periods, rates and confirmation counts |
| [Timing plot](results/gate4_timing.svg) | Interval chart drawn from the eight timing summary rows |

<a name="references"></a>

## 📚 References

- [Texas Instruments SN74HC86, SCLS100F](https://www.ti.com/lit/ds/symlink/sn74hc86.pdf) — pin functions, section 6.6 switching characteristics and section 7 measurement conditions.
- [Nexperia 74HC86 and 74HCT86, Rev. 7](https://assets.nexperia.com/documents/data-sheet/74HC_HCT86.pdf) — 74HC86 rows in Table 7 and measurement points in Table 8.
- [Digilent Cora Z7 Reference Manual](https://media.distrelec.com/Web/Downloads/_t/ds/410-370-1_eng_tds.pdf) — Pmod connectors and I/O voltage limits.
