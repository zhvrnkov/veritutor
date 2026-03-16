
module reg_file #(
  parameter ADDR_BITS = 5,
  parameter DATA_BITS = 32
) (
  input wire clk,
  input wire reset,

  input wire we,
  input wire [ADDR_BITS-1:0] waddr0,
  input wire [DATA_BITS-1:0] wdata0,

  input wire [ADDR_BITS-1:0] raddr0,
  input wire [ADDR_BITS-1:0] raddr1,
  output reg [DATA_BITS-1:0] rdata0,
  output reg [DATA_BITS-1:0] rdata1
);
  reg [DATA_BITS-1:0] data [0:(1 << ADDR_BITS)-1];

  always @(posedge clk) begin
    if (reset) begin
      for (int i = 0; i < (1 << ADDR_BITS); i++) begin
        data[i] <= 0;
      end
    end else if (we && waddr0 != 0) begin
      data[waddr0] <= wdata0;
    end
  end

  assign rdata0 = data[raddr0];
  assign rdata1 = data[raddr1];
endmodule

