// axi_test_regs.sv - smallest useful AXI4-Lite slave: one register and an ID.
`timescale 1ns/1ps

module axi_test_regs (
  input  logic        clk,
  input  logic        rst_n,
  input  logic [11:0] awaddr,
  input  logic        awvalid,
  output logic        awready,
  input  logic [31:0] wdata,
  input  logic [3:0]  wstrb,
  input  logic        wvalid,
  output logic        wready,
  output logic [1:0]  bresp,
  output logic        bvalid,
  input  logic        bready,
  input  logic [11:0] araddr,
  input  logic        arvalid,
  output logic        arready,
  output logic [31:0] rdata,
  output logic [1:0]  rresp,
  output logic        rvalid,
  input  logic        rready,
  output logic        led
);
  logic [31:0] scratch;
  logic        take;

  assign bresp   = 2'b00;
  assign rresp   = 2'b00;
  assign led     = scratch[0];
  // Address and data are accepted together, once both are present.
  assign take    = awvalid && wvalid && !bvalid;
  assign awready = take;
  assign wready  = take;
  assign arready = !rvalid;

  always_ff @(posedge clk) begin
    if (!rst_n) begin
      scratch <= '0;
      bvalid  <= 1'b0;
      rvalid  <= 1'b0;
      rdata   <= '0;
    end else begin
      if (take) begin
        bvalid <= 1'b1;
        if (awaddr == 12'h000)
          for (int i = 0; i < 4; i++)
            if (wstrb[i]) scratch[8*i +: 8] <= wdata[8*i +: 8];
      end else if (bready) begin
        bvalid <= 1'b0;
      end
      if (arvalid && arready) begin
        rvalid <= 1'b1;
        case (araddr)
          12'h000: rdata <= scratch;
          12'h030: rdata <= 32'h5045_0001;
          default: rdata <= 32'd0;
        endcase
      end else if (rready) begin
        rvalid <= 1'b0;
      end
    end
  end
endmodule
