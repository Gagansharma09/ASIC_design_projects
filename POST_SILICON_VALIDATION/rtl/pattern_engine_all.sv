// pattern_engine_all.sv - complete design: package, memory, sequencer, checker, top.
// Same code as the five separate files. Compile this OR those, never both.
`timescale 1ns/1ps

// ====================================================================
// pe_pkg.sv - shared types for the pattern engine
package pe_pkg;

  localparam int PINS   = 16;   // tester channels
  localparam int ADDR_W = 10;   // 1024 vectors
  localparam int VEC_W  = 128;

  localparam logic [3:0] CMD_NEXT = 4'd0;  // go to the next address
  localparam logic [3:0] CMD_LOOP = 4'd1;  // jump back to target, count times
  localparam logic [3:0] CMD_END  = 4'd2;  // finish after this vector

  // One test vector. First field is the most significant.
  typedef struct packed {
    logic [3:0]      cmd;      // [127:124]
    logic [11:0]     target;   // [123:112] LOOP: address to jump back to
    logic [15:0]     count;    // [111:96]  NEXT/END: extra repeats. LOOP: extra passes
    logic [15:0]     strobe;   // [95:80]   sample time in clocks, 1..period. 0 = no sample
    logic [15:0]     period;   // [79:64]   vector length in clocks, minimum 2
    logic [PINS-1:0] mask;     // [63:48]   1 = compare this pin
    logic [PINS-1:0] expected; // [47:32]
    logic [PINS-1:0] oe;       // [31:16]   1 = tester drives this pin
    logic [PINS-1:0] stim;     // [15:0]
  } vec_t;

endpackage

// ====================================================================
// pattern_mem.sv - vector memory, one write port and one read port.
// Two extra bits per vector hold checks made when it was written (see top).
// Written so synthesis can infer block RAM: synchronous read, no reset.
module pattern_mem
  import pe_pkg::*;
(
  input  logic              clk,
  input  logic              we,
  input  logic [ADDR_W-1:0] waddr,
  input  logic [VEC_W+1:0]  wdata,
  input  logic [ADDR_W-1:0] raddr,
  output logic [VEC_W+1:0]  rdata    // valid one clock after raddr
);

  logic [VEC_W+1:0] mem [0:(1<<ADDR_W)-1];

  always_ff @(posedge clk) begin
    if (we) mem[waddr] <= wdata;
    rdata <= mem[raddr];
  end

endmodule

// ====================================================================
// pattern_sequencer.sv - fetches vectors, drives pins, generates the strobe.
//
// Timing rule: pins change at clock edge E0. "strobe = k" samples the DUT at
// edge E0 + k clocks. The next vector starts at E0 + period, with no gap.
// The next vector is fetched while the current one runs, which needs two
// clocks, so the minimum period is 2.
module pattern_sequencer
  import pe_pkg::*;
(
  input  logic              clk,
  input  logic              rst_n,
  input  logic              start,
  input  logic              abort,
  output logic [ADDR_W-1:0] mem_addr,
  input  logic [VEC_W-1:0]  mem_data,
  input  logic              mem_legal,    // checked when the vector was written
  input  logic              mem_count_nz, // count field is not zero
  output logic [PINS-1:0]   pin_o,
  output logic [PINS-1:0]   pin_oe,
  output logic              sample,     // high in the clock before the sample edge
  output logic [PINS-1:0]   expected,
  output logic [PINS-1:0]   mask,
  output logic [ADDR_W-1:0] vec_addr,
  output logic              active,
  output logic              cfg_err,    // illegal vector, held until next start
  output logic [ADDR_W-1:0] cfg_err_addr
);

  typedef enum logic [1:0] {S_IDLE, S_FETCH, S_LAUNCH, S_RUN} state_t;
  state_t state;

  vec_t        nxt;                    // vector coming out of memory
  logic [15:0] period_q, strobe_q, rep_q, tick;
  logic        end_q;
  logic        loop_on;
  logic [15:0] loop_cnt;
  logic [ADDR_W-1:0] loop_addr;

  assign nxt    = vec_t'(mem_data);
  assign active = (state != S_IDLE);
  assign sample = (state == S_RUN) && (tick == strobe_q);

  // Field checks were done at write time, which keeps this path short. Only
  // the nested-loop rule depends on what is running now.
  logic bad;
  assign bad = !mem_legal ||
               ((nxt.cmd == CMD_LOOP) && loop_on && (loop_addr != mem_addr));

  logic last_tick, launch, jump;
  assign last_tick = (state == S_RUN) && (tick == period_q);
  assign launch    = (state == S_LAUNCH) ||
                     (last_tick && rep_q == 16'd0 && !end_q);
  assign jump      = (nxt.cmd == CMD_LOOP) &&
                     (loop_on ? (loop_cnt != 16'd0) : mem_count_nz);

  always_ff @(posedge clk) begin
    if (!rst_n) begin
      state        <= S_IDLE;
      mem_addr     <= '0;
      pin_o        <= '0;
      pin_oe       <= '0;             // all pins released
      expected     <= '0;
      mask         <= '0;
      vec_addr     <= '0;
      period_q     <= '0;
      strobe_q     <= '0;
      rep_q        <= '0;
      tick         <= '0;
      end_q        <= 1'b0;
      loop_on      <= 1'b0;
      loop_cnt     <= '0;
      loop_addr    <= '0;
      cfg_err      <= 1'b0;
      cfg_err_addr <= '0;
    end else begin
      case (state)
        S_IDLE: if (start && !abort) begin
          mem_addr <= '0;
          loop_on  <= 1'b0;
          cfg_err  <= 1'b0;
          state    <= S_FETCH;
        end
        S_FETCH: state <= S_LAUNCH;    // memory reads address 0
        default: ;                     // LAUNCH and RUN are handled below
      endcase

      if (state == S_RUN) begin
        tick <= tick + 16'd1;
        if (last_tick && rep_q != 16'd0) begin
          rep_q <= rep_q - 16'd1;
          tick  <= 16'd1;
        end
      end

      if (launch) begin
        if (bad) begin
          cfg_err      <= 1'b1;
          cfg_err_addr <= mem_addr;
          state        <= S_IDLE;
          pin_oe       <= '0;
          pin_o        <= '0;
        end else begin
          state    <= S_RUN;
          tick     <= 16'd1;
          pin_o    <= nxt.stim;
          pin_oe   <= nxt.oe;
          expected <= nxt.expected;
          mask     <= nxt.mask;
          period_q <= nxt.period;
          strobe_q <= nxt.strobe;
          rep_q    <= (nxt.cmd == CMD_LOOP) ? 16'd0 : nxt.count;
          end_q    <= (nxt.cmd == CMD_END);
          vec_addr <= mem_addr;
          mem_addr <= jump ? nxt.target[ADDR_W-1:0] : mem_addr + 1'b1;
          if (nxt.cmd == CMD_LOOP) begin
            loop_on   <= jump;
            loop_addr <= mem_addr;
            loop_cnt  <= loop_on ? loop_cnt - 16'd1 : nxt.count - 16'd1;
          end
        end
      end else if (last_tick && rep_q == 16'd0) begin   // END vector finished
        state  <= S_IDLE;
        pin_oe <= '0;
        pin_o  <= '0;
      end

      if (abort) begin                 // highest priority: release the DUT
        state  <= S_IDLE;
        pin_oe <= '0;
        pin_o  <= '0;
      end
    end
  end

endmodule

// ====================================================================
// response_checker.sv - samples DUT pins, compares, counts and logs failures.
//
// DUT outputs are asynchronous to clk, so they pass through two flip-flops.
// The first one takes the sample; the second gives it time to settle.
// The expected value travels alongside in a matching pipeline.
module response_checker
  import pe_pkg::*;
(
  input  logic              clk,
  input  logic              rst_n,
  input  logic              clear,
  input  logic [PINS-1:0]   pin_i,
  input  logic              sample,
  input  logic [PINS-1:0]   expected,
  input  logic [PINS-1:0]   mask,
  input  logic [ADDR_W-1:0] vec_addr,
  // one entry per sample, for a result FIFO later
  output logic              cap_valid,
  output logic [ADDR_W-1:0] cap_addr,
  output logic [PINS-1:0]   cap_data,
  output logic              cap_fail,
  // summary
  output logic [31:0]       cmp_count,
  output logic [31:0]       fail_count,
  output logic [PINS-1:0]   fail_pins,       // every pin that ever failed
  output logic [ADDR_W-1:0] first_fail_addr,
  output logic [PINS-1:0]   first_fail_data
);

  (* ASYNC_REG = "TRUE" *) logic [PINS-1:0] meta, sync;
  logic              v1, v2;
  logic [PINS-1:0]   exp1, exp2, msk1, msk2;
  logic [ADDR_W-1:0] adr1, adr2;

  always_ff @(posedge clk) begin
    meta <= pin_i;     sync <= meta;
    exp1 <= expected;  exp2 <= exp1;
    msk1 <= mask;      msk2 <= msk1;
    adr1 <= vec_addr;  adr2 <= adr1;
    if (!rst_n || clear) begin
      v1 <= 1'b0;
      v2 <= 1'b0;
    end else begin
      v1 <= sample;
      v2 <= v1;
    end
  end

  logic [PINS-1:0] diff;
  assign diff      = (sync ^ exp2) & msk2;
  assign cap_valid = v2;
  assign cap_addr  = adr2;
  assign cap_data  = sync;

  // Written as "pass only if exactly zero" so an unknown (X) in simulation
  // counts as a failure instead of being hidden.
  always_comb begin
    if (diff == '0) cap_fail = 1'b0;
    else            cap_fail = v2;
  end

  always_ff @(posedge clk) begin
    if (!rst_n || clear) begin
      cmp_count       <= '0;
      fail_count      <= '0;
      fail_pins       <= '0;
      first_fail_addr <= '0;
      first_fail_data <= '0;
    end else if (v2 && msk2 != '0) begin
      cmp_count <= cmp_count + 32'd1;
      if (cap_fail) begin
        fail_count <= fail_count + 32'd1;
        fail_pins  <= fail_pins | diff;
        if (fail_count == 32'd0) begin
          first_fail_addr <= adr2;
          first_fail_data <= sync;
        end
      end
    end
  end

endmodule

// ====================================================================
// pattern_engine.sv - top of the reusable digital test engine.
// Pin tristate buffers and AXI-Lite belong in a wrapper around this module.
module pattern_engine
  import pe_pkg::*;
(
  input  logic              clk,
  input  logic              rst_n,
  // vector loading (ignored while busy)
  input  logic              we,
  input  logic [ADDR_W-1:0] waddr,
  input  logic [VEC_W-1:0]  wdata,
  // control
  input  logic              start,
  input  logic              abort,
  output logic              busy,
  output logic              done,     // held until the next start
  output logic              pass,     // valid when done = 1
  // DUT pins
  output logic [PINS-1:0]   pin_o,
  output logic [PINS-1:0]   pin_oe,
  input  logic [PINS-1:0]   pin_i,
  // results
  output logic              cap_valid,
  output logic [ADDR_W-1:0] cap_addr,
  output logic [PINS-1:0]   cap_data,
  output logic              cap_fail,
  output logic [31:0]       cmp_count,
  output logic [31:0]       fail_count,
  output logic [PINS-1:0]   fail_pins,
  output logic [ADDR_W-1:0] first_fail_addr,
  output logic [PINS-1:0]   first_fail_data,
  output logic              cfg_err,
  output logic [ADDR_W-1:0] cfg_err_addr,
  output logic              aborted
);

  logic              go, active, sample;
  logic [ADDR_W-1:0] mem_addr, vec_addr;
  logic [VEC_W-1:0]  mem_data;
  logic              mem_legal, mem_count_nz;
  logic [PINS-1:0]   expected, mask;
  logic [2:0]        drain;           // lets the last sample reach the counters

  assign go   = start && !busy && !abort;
  assign pass = done && !cfg_err && !aborted &&
                (fail_count == 32'd0) && (cmp_count != 32'd0);

  always_ff @(posedge clk) begin
    if (!rst_n) begin
      busy    <= 1'b0;
      done    <= 1'b0;
      aborted <= 1'b0;
      drain   <= '0;
    end else if (go) begin
      busy    <= 1'b1;
      done    <= 1'b0;
      aborted <= 1'b0;
      drain   <= '0;
    end else if (busy) begin
      if (abort) aborted <= 1'b1;
      // Sampling to counting takes 2 clocks; waiting longer is just margin.
      drain <= active ? 3'd0 : drain + 3'd1;
      if (drain == 3'd4) begin
        busy <= 1'b0;
        done <= 1'b1;
      end
    end
  end

  // Check each vector as it is written. An address that was never written reads
  // as all zeros, so its legal bit is 0 and running into it stops with an error.
  vec_t wv;
  logic w_legal, w_count_nz;
  assign wv         = vec_t'(wdata);
  assign w_count_nz = (wv.count != 16'd0);
  assign w_legal    = (wv.period >= 16'd2) && (wv.strobe <= wv.period) &&
                      (wv.cmd <= CMD_END) &&
                      // loops go backwards only
                      !((wv.cmd == CMD_LOOP) && (wv.target > 12'(waddr))) &&
                      // the last address must be END, or the address would wrap
                      !((&waddr) && (wv.cmd != CMD_END));

  pattern_mem u_mem (
    .clk, .we(we && !busy), .waddr, .wdata({w_count_nz, w_legal, wdata}),
    .raddr(mem_addr), .rdata({mem_count_nz, mem_legal, mem_data})
  );

  pattern_sequencer u_seq (
    .clk, .rst_n, .start(go), .abort,
    .mem_addr, .mem_data, .mem_legal, .mem_count_nz,
    .pin_o, .pin_oe,
    .sample, .expected, .mask, .vec_addr,
    .active, .cfg_err, .cfg_err_addr
  );

  response_checker u_chk (
    .clk, .rst_n, .clear(go),
    .pin_i, .sample, .expected, .mask, .vec_addr,
    .cap_valid, .cap_addr, .cap_data, .cap_fail,
    .cmp_count, .fail_count, .fail_pins,
    .first_fail_addr, .first_fail_data
  );

endmodule
