// apb_regfile.sv
// APB3 slave: 7 read/write registers plus a read-only ID register.
//
// Register map (byte addresses, 32-bit registers):
//   0x00 - 0x18  REG0 - REG6   read/write, reset to 0
//   0x1C         ID            read-only, returns ID_VALUE
//
// Error response (PSLVERR = 1 during the access phase):
//   - address at or above 0x20
//   - address not 4-byte aligned
//   - any write to the ID register
// A transfer that errors has no side effects, and a read that errors returns 0.
//
// PREADY is tied high, so every transfer completes with zero wait states.
//
// Compile with +define+INJECT_BUG to plant a deliberate bug for debug practice.

`timescale 1ns/1ps

module apb_regfile #(
  parameter logic [31:0] ID_VALUE = 32'hA9B0_0001
) (
  input  logic        pclk,
  input  logic        presetn,
  input  logic        psel,
  input  logic        penable,
  input  logic        pwrite,
  input  logic [7:0]  paddr,
  input  logic [31:0] pwdata,
  output logic [31:0] prdata,
  output logic        pready,
  output logic        pslverr
);

  localparam int NUM_RW = 7;

  logic [31:0] regs [0:NUM_RW-1];

  logic [2:0] idx;
  logic       aligned, in_range, is_id, bad, access, wr_en;

  assign idx      = paddr[4:2];
  assign aligned  = (paddr[1:0] == 2'b00);
  assign in_range = (paddr < 8'h20);
  assign is_id    = (idx == 3'd7);
  assign bad      = !aligned || !in_range || (pwrite && is_id);
  assign access   = psel && penable;

  assign pready   = 1'b1;
  assign pslverr  = access && bad;
  assign wr_en    = access && pwrite && !bad;

  always_ff @(posedge pclk or negedge presetn) begin
    if (!presetn) begin
      for (int i = 0; i < NUM_RW; i++)
        regs[i] <= '0;
    end else if (wr_en) begin
`ifdef INJECT_BUG
      if (idx == 3'd5)
        regs[idx] <= {1'b0, pwdata[30:0]};
      else
        regs[idx] <= pwdata;
`else
      regs[idx] <= pwdata;
`endif
    end
  end

  always_comb begin
    prdata = '0;
    if (psel && !pwrite && !bad)
      prdata = is_id ? ID_VALUE : regs[idx];
  end

endmodule
