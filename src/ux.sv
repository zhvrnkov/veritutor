module mux #(
  parameter INPUT_SIZE = 2,
  parameter VEC_SIZE = 8
)
(
  input wire [VEC_SIZE-1:0] inputs [INPUT_SIZE-1:0],
  input wire [INPUT_SIZE-1:0] select,
  output reg [VEC_SIZE-1:0] out
);
always @(*)  begin
  for (int i = INPUT_SIZE-1; i >= 0; i = i - 1) begin
    if (select[i]) begin
      out = inputs[i];
    end
  end
end
endmodule

module bmux #(
  parameter PORTS_SIZE = 2,
  parameter VEC_SIZE = 8
)
(
  inout wire [VEC_SIZE-1:0] x,
  input wire [PORTS_SIZE-1:0] select,
  inout wire [(VEC_SIZE * PORTS_SIZE)-1:0] xs
);
genvar i, j;
generate
  for (i = 0; i < PORTS_SIZE; i = i + 1) begin
    for (j = 0; j < VEC_SIZE; j = j + 1) begin
      tranif1 (xs[i * VEC_SIZE + j], x[j], select[i]);
    end
  end
endgenerate
endmodule


