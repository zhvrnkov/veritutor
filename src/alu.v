localparam 
  ALU_ADD  = 3'b000,
  ALU_SLL  = 3'b001,
  ALU_SLT  = 3'b010,
  ALU_SLTU = 3'b011,
  ALU_XOR  = 3'b100,
  ALU_SRL  = 3'b101,
  ALU_OR   = 3'b110,
  ALU_AND  = 3'b111;


module alu #(
  parameter DATA_BITS = 8
) (
    input wire clk,
    input wire reset,
    input wire enable,
    input wire [2:0] opcode,
    input wire inverse,
    input wire [DATA_BITS-1:0] x,
    input wire [DATA_BITS-1:0] y,
    output wire [DATA_BITS-1:0] out,

    output reg [3:0] znoc
);

reg [DATA_BITS-1:0] out_reg;

assign out = out_reg;
always @(posedge clk) begin
  if (reset) begin
    out_reg <= 0;
    znoc <= 0;
  end else if (enable) begin
    case (opcode)
      ALU_ADD: begin
        if (inverse) begin
          out_reg = x - y;
          znoc[3] <= out_reg == {DATA_BITS{1'b0}};
          znoc[2] <= out_reg[DATA_BITS-1];
          znoc[1] <= (x[DATA_BITS-1] != y[DATA_BITS-1]) && (out_reg[DATA_BITS-1] != x[DATA_BITS-1]);
        end else begin
          out_reg <= x + y;
        end
      end
      ALU_SLL: begin
        out_reg <= x << y;
      end
      ALU_SLTU: begin
        out_reg <= x < y;
      end
      ALU_XOR : begin
        out_reg <= x ^ y;
      end
      ALU_SRL: begin
        if (inverse) begin
          out_reg <= $signed(x) >> $signed(y);
        end else begin
          out_reg <= x >> y;
        end
      end
      ALU_AND : begin
        out_reg <= x & y;
      end
      ALU_OR  : begin
        out_reg <= x | y;
      end
    endcase
  end
end


endmodule
