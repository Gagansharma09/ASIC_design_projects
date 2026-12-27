// axi_reg_slice.sv - registers one valid/ready channel in both directions.
//
// Every output, including ready, comes straight from a flip-flop. Used on the
// ARM port because the open-source tools have no timing data for the PS7 cell:
// signals from PS7 pass at most one small mux before a flip-flop.
`timescale 1ns/1ps

module axi_reg_slice #(
  parameter int W = 1
)(
  input  logic         clk,
  input  logic         rst_n,
  input  logic [W-1:0] s_data,
  input  logic         s_valid,
  output logic         s_ready,
  output logic [W-1:0] m_data,
  output logic         m_valid,
  input  logic         m_ready
);
  // One word can be held in "spare" when the output is stalled.
  logic [W-1:0] spare;
  logic         spare_full;

  always_ff @(posedge clk) begin
    if (!rst_n) begin
      s_ready    <= 1'b0;
      m_valid    <= 1'b0;
      spare_full <= 1'b0;
      m_data     <= '0;
      spare      <= '0;
    end else begin
      if (m_ready || !m_valid) begin
        // The output register can take a new word: the spare one goes first.
        m_data     <= spare_full ? spare : s_data;
        m_valid    <= spare_full || (s_valid && s_ready);
        spare_full <= 1'b0;
        s_ready    <= 1'b1;
      end else if (s_valid && s_ready) begin
        spare      <= s_data;
        spare_full <= 1'b1;
        s_ready    <= 1'b0;
      end else begin
        s_ready    <= !spare_full;
      end
    end
  end
endmodule
