// axi3_lite_bridge.sv - Zynq M_AXI_GP0 (AXI3) to one AXI4-Lite slave.
//
// The ARM port uses AXI3 with IDs and bursts; pattern_engine_axi is AXI-Lite.
// One transaction at a time per direction. Bursts are split into single words.
// Accesses outside BASE..BASE+4K, and wrapping bursts, are answered with
// DECERR and never reach the slave, so the ARM can never hang on them.
`timescale 1ns/1ps

module axi3_lite_bridge #(
  parameter logic [31:0] BASE = 32'h43C0_0000       // 4 KB aligned
)(
  input  logic        clk,
  input  logic        rst_n,
  // AXI3 slave side (connects to the ARM)
  input  logic [31:0] s_awaddr,
  input  logic [11:0] s_awid,
  input  logic [3:0]  s_awlen,
  input  logic [1:0]  s_awsize,
  input  logic [1:0]  s_awburst,
  input  logic        s_awvalid,
  output logic        s_awready,
  input  logic [31:0] s_wdata,
  input  logic [3:0]  s_wstrb,
  input  logic        s_wvalid,
  output logic        s_wready,
  output logic [11:0] s_bid,
  output logic [1:0]  s_bresp,
  output logic        s_bvalid,
  input  logic        s_bready,
  input  logic [31:0] s_araddr,
  input  logic [11:0] s_arid,
  input  logic [3:0]  s_arlen,
  input  logic [1:0]  s_arsize,
  input  logic [1:0]  s_arburst,
  input  logic        s_arvalid,
  output logic        s_arready,
  output logic [11:0] s_rid,
  output logic [31:0] s_rdata,
  output logic [1:0]  s_rresp,
  output logic        s_rlast,
  output logic        s_rvalid,
  input  logic        s_rready,
  // AXI4-Lite master side (connects to pattern_engine_axi)
  output logic [11:0] m_awaddr,
  output logic        m_awvalid,
  input  logic        m_awready,
  output logic [31:0] m_wdata,
  output logic [3:0]  m_wstrb,
  output logic        m_wvalid,
  input  logic        m_wready,
  input  logic [1:0]  m_bresp,
  input  logic        m_bvalid,
  output logic        m_bready,
  output logic [11:0] m_araddr,
  output logic        m_arvalid,
  input  logic        m_arready,
  input  logic [31:0] m_rdata,
  input  logic [1:0]  m_rresp,
  input  logic        m_rvalid,
  output logic        m_rready
);
  localparam logic [1:0] DECERR = 2'b11;

  // ---------------------------------------------------------------- writes
  typedef enum logic [2:0] {W_IDLE, W_BEAT, W_SEND, W_WAIT, W_RESP} wst_t;
  wst_t        wst;
  logic [11:0] waddr;
  logic [3:0]  wleft;
  logic [1:0]  wsize, wburst;
  logic        whit;

  assign s_awready = (wst == W_IDLE);
  assign s_wready  = (wst == W_BEAT);
  assign s_bvalid  = (wst == W_RESP);
  assign m_bready  = (wst == W_WAIT);
  assign m_awaddr  = {waddr[11:2], 2'b00};

  always_ff @(posedge clk) begin
    if (!rst_n) begin
      wst       <= W_IDLE;
      m_awvalid <= 1'b0;
      m_wvalid  <= 1'b0;
      waddr     <= '0;
      wleft     <= '0;
      wsize     <= '0;
      wburst    <= '0;
      whit      <= 1'b0;
      m_wdata   <= '0;
      m_wstrb   <= '0;
      s_bid     <= '0;
      s_bresp   <= '0;
    end else begin
      case (wst)
        W_IDLE: if (s_awvalid) begin
          s_bid   <= s_awid;
          waddr   <= s_awaddr[11:0];
          wleft   <= s_awlen;
          wsize   <= s_awsize;
          wburst  <= s_awburst;
          whit    <= (s_awaddr[31:12] == BASE[31:12]) && !s_awburst[1];
          s_bresp <= 2'b00;
          wst     <= W_BEAT;
        end
        W_BEAT: if (s_wvalid) begin
          m_wdata <= s_wdata;
          m_wstrb <= s_wstrb;
          if (whit) begin
            m_awvalid <= 1'b1;
            m_wvalid  <= 1'b1;
            wst       <= W_SEND;
          end else begin
            s_bresp <= DECERR;
            wleft   <= wleft - 4'd1;
            if (wleft == 4'd0) wst <= W_RESP;
          end
        end
        W_SEND: begin
          if (m_awready) m_awvalid <= 1'b0;
          if (m_wready)  m_wvalid  <= 1'b0;
          if ((m_awready || !m_awvalid) && (m_wready || !m_wvalid)) wst <= W_WAIT;
        end
        W_WAIT: if (m_bvalid) begin
          s_bresp <= s_bresp | m_bresp;
          if (wburst[0]) waddr <= waddr + (12'd1 << wsize);
          wleft   <= wleft - 4'd1;
          wst     <= (wleft == 4'd0) ? W_RESP : W_BEAT;
        end
        W_RESP: if (s_bready) wst <= W_IDLE;
        default: wst <= W_IDLE;
      endcase
    end
  end

  // ----------------------------------------------------------------- reads
  typedef enum logic [1:0] {R_IDLE, R_SEND, R_WAIT, R_BEAT} rst_t;
  rst_t        rst;
  logic [11:0] raddr;
  logic [3:0]  rleft;
  logic [1:0]  rsize, rburst;
  logic        rhit;

  assign s_arready = (rst == R_IDLE);
  assign s_rvalid  = (rst == R_BEAT);
  assign s_rlast   = (rleft == 4'd0);
  assign m_arvalid = (rst == R_SEND) && rhit;
  assign m_rready  = (rst == R_WAIT);
  assign m_araddr  = {raddr[11:2], 2'b00};

  always_ff @(posedge clk) begin
    if (!rst_n) begin
      rst     <= R_IDLE;
      raddr   <= '0;
      rleft   <= '0;
      rsize   <= '0;
      rburst  <= '0;
      rhit    <= 1'b0;
      s_rid   <= '0;
      s_rdata <= '0;
      s_rresp <= '0;
    end else begin
      case (rst)
        R_IDLE: if (s_arvalid) begin
          s_rid  <= s_arid;
          raddr  <= s_araddr[11:0];
          rleft  <= s_arlen;
          rsize  <= s_arsize;
          rburst <= s_arburst;
          rhit   <= (s_araddr[31:12] == BASE[31:12]) && !s_arburst[1];
          rst    <= R_SEND;
        end
        R_SEND: begin
          if (!rhit) begin
            s_rdata <= 32'd0;
            s_rresp <= DECERR;
            rst     <= R_BEAT;
          end else if (m_arready) begin
            rst <= R_WAIT;
          end
        end
        R_WAIT: if (m_rvalid) begin
          s_rdata <= m_rdata;
          s_rresp <= m_rresp;
          rst     <= R_BEAT;
        end
        R_BEAT: if (s_rready) begin
          if (rburst[0]) raddr <= raddr + (12'd1 << rsize);
          rleft <= rleft - 4'd1;
          rst   <= (rleft == 4'd0) ? R_IDLE : R_SEND;
        end
      endcase
    end
  end
endmodule
