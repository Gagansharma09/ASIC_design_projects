// pattern_engine_axi.sv - AXI4-Lite slave around pattern_engine.
//
// 0x00 CTRL  W  bit0 start, bit1 abort (one-clock pulses)
// 0x04 STATUS R bit0 busy, 1 done, 2 pass, 3 cfg_err, 4 aborted
// 0x08 VEC_ADDR RW      0x0C..0x18 VEC_W0..W3 RW, W0 = bits 31:0
//      Writing W3 stores the vector, then VEC_ADDR goes up by one.
// 0x1C CMP_COUNT  0x20 FAIL_COUNT  0x24 FAIL_PINS
// 0x28 FIRST_FAIL (addr 25:16, data 15:0)  0x2C CFG_ERR_ADDR  0x30 ID
//
// Vector writes while busy, partial-word writes, and writes to read-only or
// unused addresses are ignored. Every transaction is answered with OKAY.
`timescale 1ns/1ps

module pattern_engine_axi
  import pe_pkg::*;
#(
  parameter logic [31:0] ID_VALUE = 32'h5045_0001    // "PE", version 1
)(
  input  logic        s_axi_aclk,
  input  logic        s_axi_aresetn,
  input  logic [11:0] s_axi_awaddr,
  input  logic        s_axi_awvalid,
  output logic        s_axi_awready,
  input  logic [31:0] s_axi_wdata,
  input  logic [3:0]  s_axi_wstrb,
  input  logic        s_axi_wvalid,
  output logic        s_axi_wready,
  output logic [1:0]  s_axi_bresp,
  output logic        s_axi_bvalid,
  input  logic        s_axi_bready,
  input  logic [11:0] s_axi_araddr,
  input  logic        s_axi_arvalid,
  output logic        s_axi_arready,
  output logic [31:0] s_axi_rdata,
  output logic [1:0]  s_axi_rresp,
  output logic        s_axi_rvalid,
  input  logic        s_axi_rready,
  output logic [PINS-1:0] pin_o,
  output logic [PINS-1:0] pin_oe,
  input  logic [PINS-1:0] pin_i
);

  logic clk, rst_n;
  assign clk         = s_axi_aclk;
  assign rst_n       = s_axi_aresetn;
  assign s_axi_bresp = 2'b00;
  assign s_axi_rresp = 2'b00;

  logic              busy, done, pass, cfg_err, aborted;
  logic [31:0]       cmp_count, fail_count;
  logic [PINS-1:0]   fail_pins, first_fail_data;
  logic [ADDR_W-1:0] first_fail_addr, cfg_err_addr;

  logic              start, abort, we;
  logic [ADDR_W-1:0] vec_addr;
  logic [31:0]       vec_w [0:3];

  // ------------------------------------------------------------ write channel
  // Address and data may arrive in either order, so each is held until both
  // are present. READY is simply "my holding register is empty".
  logic        aw_full, w_full, do_write;
  logic [11:0] aw_q;
  logic [31:0] w_q;
  logic [3:0]  strb_q;

  assign s_axi_awready = !aw_full;
  assign s_axi_wready  = !w_full;
  assign do_write      = aw_full && w_full && !s_axi_bvalid;

  always_ff @(posedge clk) begin
    if (!rst_n) begin
      aw_full      <= 1'b0;
      w_full       <= 1'b0;
      aw_q         <= '0;
      w_q          <= '0;
      strb_q       <= '0;
      s_axi_bvalid <= 1'b0;
      start        <= 1'b0;
      abort        <= 1'b0;
      we           <= 1'b0;
      vec_addr     <= '0;
      vec_w[0]     <= '0;
      vec_w[1]     <= '0;
      vec_w[2]     <= '0;
      vec_w[3]     <= '0;
    end else begin
      start <= 1'b0;
      abort <= 1'b0;
      we    <= 1'b0;

      if (s_axi_awvalid && s_axi_awready) begin
        aw_full <= 1'b1;
        aw_q    <= s_axi_awaddr;
      end
      if (s_axi_wvalid && s_axi_wready) begin
        w_full <= 1'b1;
        w_q    <= s_axi_wdata;
        strb_q <= s_axi_wstrb;
      end
      if (s_axi_bvalid && s_axi_bready) s_axi_bvalid <= 1'b0;

      if (do_write) begin
        aw_full      <= 1'b0;
        w_full       <= 1'b0;
        s_axi_bvalid <= 1'b1;
        if (strb_q == 4'hF) begin
          case (aw_q)
            12'h000: begin start <= w_q[0]; abort <= w_q[1]; end
            12'h008: if (!busy) vec_addr <= w_q[ADDR_W-1:0];
            12'h00C: if (!busy) vec_w[0] <= w_q;
            12'h010: if (!busy) vec_w[1] <= w_q;
            12'h014: if (!busy) vec_w[2] <= w_q;
            12'h018: if (!busy) begin vec_w[3] <= w_q; we <= 1'b1; end
            default: ;
          endcase
        end
      end
      // we is high for this one clock; the memory uses the current address.
      if (we) vec_addr <= vec_addr + 1'b1;
    end
  end

  // ------------------------------------------------------------- read channel
  assign s_axi_arready = !s_axi_rvalid;

  always_ff @(posedge clk) begin
    if (!rst_n) begin
      s_axi_rvalid <= 1'b0;
      s_axi_rdata  <= '0;
    end else if (s_axi_arvalid && s_axi_arready) begin
      s_axi_rvalid <= 1'b1;
      case (s_axi_araddr)
        12'h004: s_axi_rdata <= {27'd0, aborted, cfg_err, pass, done, busy};
        12'h008: s_axi_rdata <= 32'(vec_addr);
        12'h00C: s_axi_rdata <= vec_w[0];
        12'h010: s_axi_rdata <= vec_w[1];
        12'h014: s_axi_rdata <= vec_w[2];
        12'h018: s_axi_rdata <= vec_w[3];
        12'h01C: s_axi_rdata <= cmp_count;
        12'h020: s_axi_rdata <= fail_count;
        12'h024: s_axi_rdata <= 32'(fail_pins);
        12'h028: s_axi_rdata <= {6'd0, first_fail_addr, first_fail_data};
        12'h02C: s_axi_rdata <= 32'(cfg_err_addr);
        12'h030: s_axi_rdata <= ID_VALUE;
        default: s_axi_rdata <= 32'd0;
      endcase
    end else if (s_axi_rready) begin
      s_axi_rvalid <= 1'b0;
    end
  end

  // ------------------------------------------------------------------- engine
  // Per-sample capture outputs are not stored yet; counters are enough here.
  logic              cap_valid, cap_fail, unused;
  logic [ADDR_W-1:0] cap_addr;
  logic [PINS-1:0]   cap_data;
  assign unused = &{1'b0, cap_valid, cap_fail, cap_addr, cap_data};

  pattern_engine u_engine (
    .clk, .rst_n,
    .we, .waddr(vec_addr), .wdata({vec_w[3], vec_w[2], vec_w[1], vec_w[0]}),
    .start, .abort, .busy, .done, .pass,
    .pin_o, .pin_oe, .pin_i,
    .cap_valid, .cap_addr, .cap_data, .cap_fail,
    .cmp_count, .fail_count, .fail_pins,
    .first_fail_addr, .first_fail_data,
    .cfg_err, .cfg_err_addr, .aborted
  );

endmodule
